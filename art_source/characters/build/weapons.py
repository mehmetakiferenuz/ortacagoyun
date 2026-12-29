"""The hero's zweihander and the bandit's arming sword.

Both are built around the point the game turns them about: the blade runs up the
Z axis (Y in Godot) and its edges look along Y (Z in Godot). The parts of the blade
that hurt keep the measures set in player.tscn and bandit.tscn.
Usage: weapons.py out_folder"""
import math
import os
import sys

from common import *
import garments as g
import paint
from finish import dress, island_scale, pack
from mathutils import noise


def loft(name: str, rings: list) -> bpy.types.Object:
    """Skin over closed rings of points, capped at both ends."""
    bm = g.bmesh.new()
    lines = [[bm.verts.new(p) for p in ring] for ring in rings]
    count = len(rings[0])
    for a, b in zip(lines, lines[1:]):
        for i in range(count):
            j = (i + 1) % count
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(lines[0])))
    bm.faces.new(lines[-1])
    g.bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = g.link(name, bm)
    obj.data.uv_layers.new(name="UVMap")
    return obj


def blade(name: str, low: float, high: float, widths: list, thick: float, fuller: float, nicks: float, seed: int) -> bpy.types.Object:
    """widths: (0..1 along the blade, half width). Flat hexagon with a groove."""
    rings = []
    steps = 46
    for s in range(steps + 1):
        t = s / steps
        z = low + (high - low) * t
        half = widths[-1][1]
        for (t0, w0), (t1, w1) in zip(widths, widths[1:]):
            if t0 <= t <= t1:
                half = w0 + (w1 - w0) * (t - t0) / (t1 - t0)
                break
        th = thick * (1.0 - 0.45 * t) * (1.0 if half > 0.012 else max(half / 0.012, 0.15))
        groove = fuller * (1.0 if 0.02 < t < 0.62 else max(0.0, 1.0 - (t - 0.62) / 0.05) if t >= 0.62 else 0.0)

        def nick(side: int) -> float:
            bite = noise.noise(Vector((z * 21.0, side * 5.0, seed)))
            return max(0.0, bite - 0.38) * nicks if 0.12 < t < 0.97 else 0.0
        front, back = half - nick(1), half - nick(-1)
        rings.append([Vector((0.0, -front, z)), Vector((th * 0.62, -half * 0.60, z)), Vector((th, -half * 0.30, z)),
                      Vector((th - groove, 0.0, z)), Vector((th, half * 0.30, z)), Vector((th * 0.62, half * 0.60, z)),
                      Vector((0.0, back, z)), Vector((-th * 0.62, half * 0.60, z)), Vector((-th, half * 0.30, z)),
                      Vector((-(th - groove), 0.0, z)), Vector((-th, -half * 0.30, z)), Vector((-th * 0.62, -half * 0.60, z))])
    return loft(name, rings)


def rod(name: str, profile: list, sides: int = 12, squash: float = 1.0, twist: float = 0.0) -> bpy.types.Object:
    """Turned shape around the Z axis; profile: (z, radius). twist > 0 adds a cord."""
    rings = []
    for z, r in profile:
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            rr = r * (1.0 + twist * math.sin(a + z * 260.0))
            ring.append(Vector((math.cos(a) * rr * squash, math.sin(a) * rr, z)))
        rings.append(ring)
    return loft(name, rings)


def bar(name: str, points: list, radii: list, sides: int = 8) -> bpy.types.Object:
    """A bent rod in the YZ plane (cross-guard, hooks)."""
    rings = []
    for i, p in enumerate(points):
        a, b = points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)]
        way = (b - a).normalized()
        up = Vector((1, 0, 0))
        side = way.cross(up).normalized()
        rings.append([p + (up * math.cos(math.tau * k / sides) + side * math.sin(math.tau * k / sides)) * radii[i]
                      for k in range(sides)])
    return loft(name, rings)


def zweihander() -> dict:
    parts = {}
    parts["Blade"] = blade("Blade", 0.20, 1.82, [(0.0, 0.034), (0.135, 0.036), (0.16, 0.056), (0.55, 0.052),
                                                 (0.90, 0.043), (0.955, 0.030), (1.0, 0.003)], 0.0105, 0.0045, 0.030, 3)
    parts["Ricasso"] = rod("Ricasso", [(0.215, 0.030), (0.222, 0.041), (0.31, 0.040), (0.405, 0.040), (0.412, 0.030)], 14, 0.42, 0.02)
    quillon = [Vector((0, y, 0.18 + 0.028 * (abs(y) / 0.25) ** 2.2)) for y in np_line(-0.25, 0.25, 17)]
    radii = [0.017 - 0.006 * (abs(p.y) / 0.25) + (0.009 if abs(p.y) > 0.235 else 0.0) for p in quillon]
    parts["Guard"] = bar("Guard", quillon, radii)
    for side in (1, -1):  # the parrying hooks above the leather
        hook = [Vector((0, side * y, z)) for y, z in ((0.020, 0.428), (0.055, 0.430), (0.082, 0.442), (0.100, 0.466), (0.106, 0.494))]
        parts["Hook%d" % (side + 1)] = bar("Hook%d" % (side + 1), hook, [0.012, 0.013, 0.012, 0.009, 0.002], 6)
    parts["Block"] = rod("Block", [(0.148, 0.018), (0.152, 0.032), (0.204, 0.034), (0.210, 0.020)], 8, 0.8)
    grip = [(z, 0.0165 + 0.0035 * math.sin((z + 0.30) / 0.46 * math.pi)) for z in np_line(-0.300, 0.150, 40)]
    parts["Grip"] = rod("Grip", grip, 12, 0.86, 0.045)
    for i, z in enumerate((-0.292, -0.075, 0.140)):
        parts["Ring%d" % i] = rod("Ring%d" % i, [(z - 0.008, 0.018), (z - 0.006, 0.0245), (z + 0.006, 0.0245), (z + 0.008, 0.018)], 12, 0.9)
    parts["Pommel"] = rod("Pommel", [(-0.372, 0.004), (-0.369, 0.018), (-0.352, 0.033), (-0.332, 0.037), (-0.314, 0.027), (-0.298, 0.017)], 10)
    return parts


def arming_sword() -> dict:
    parts = {}
    parts["Blade"] = blade("Blade", 0.125, 1.06, [(0.0, 0.031), (0.5, 0.027), (0.88, 0.020), (0.95, 0.013), (1.0, 0.002)],
                           0.0070, 0.0030, 0.042, 9)
    quillon = [Vector((0, y, 0.125 + 0.014 * (abs(y) / 0.115) ** 2)) for y in np_line(-0.115, 0.115, 11)]
    parts["Guard"] = bar("Guard", quillon, [0.0095 + (0.004 if abs(p.y) > 0.105 else 0.0) for p in quillon])
    grip = [(z, 0.0145 + 0.002 * math.sin((z + 0.09) / 0.2 * math.pi)) for z in np_line(-0.085, 0.118, 22)]
    parts["Grip"] = rod("Grip", grip, 10, 0.85, 0.05)
    parts["Pommel"] = rod("Pommel", [(-0.135, 0.006), (-0.132, 0.020), (-0.112, 0.027), (-0.092, 0.020), (-0.084, 0.013)], 10)
    return parts


def np_line(a: float, b: float, count: int) -> list:
    return [a + (b - a) * i / (count - 1) for i in range(count)]


def finish(name: str, parts: dict, folder: str, rust: float, steel, wrap, size: int) -> None:
    metal = paint.metal(name + "Steel", steel, rust, 0.36)
    dark = paint.metal(name + "Iron", tuple(c * 0.55 for c in steel), rust + 0.2, 0.5)
    leather = paint.leather(name + "Grip", wrap, tuple(c * 2.2 for c in wrap))
    for key, obj in parts.items():
        dress(obj, metal if key == "Blade" else leather if key in ("Grip", "Ricasso") else dark)
        for o in bpy.context.scene.objects:
            o.select_set(o is obj)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002)
        bpy.ops.object.mode_set(mode="OBJECT")
        island_scale(obj, 1.0)
        obj.data.shade_smooth()
        obj.data.set_sharp_from_angle(angle=math.radians(38 if key != "Blade" else 14))
    everything = list(parts.values())
    pack(everything, 0.006)
    images = {k: paint.new_image(name + k, size, k == "color", (0.5, 0.5, 1, 1) if k == "normal" else (0, 0, 0, 1))
              for k in ("color", "normal", "packed", "shade")}
    for obj in everything:
        paint.bake_pair(obj, None, images)
        paint.bake_shade(obj, everything, images["shade"], 24, 0.06)
    paths = paint.save_maps(images, folder, name, 0.6)
    done = paint.game_material(name, paths)
    for obj in everything:
        dress(obj, done)
        obj.hide_render = False
    from finish import join
    hilt = join([o for k, o in parts.items() if k != "Blade"], "Hilt")
    parts["Blade"].name = "Blade"
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in (hilt, parts["Blade"]))
    print(name, "triangles", [sum(len(p.vertices) - 2 for p in o.data.polygons) for o in (hilt, parts["Blade"])])
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, name + ".glb"), use_selection=True, export_format="GLB",
                              export_yup=True, export_animations=False)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, name + ".blend"), compress=True)


if __name__ == "__main__":
    target = sys.argv[1]
    os.makedirs(target, exist_ok=True)
    start()
    finish("zweihander", zweihander(), target, 0.35, (0.42, 0.42, 0.43), (0.045, 0.024, 0.014), 1024)
    start()
    finish("bandit_sword", arming_sword(), target, 0.75, (0.34, 0.31, 0.28), (0.030, 0.020, 0.013), 512)
