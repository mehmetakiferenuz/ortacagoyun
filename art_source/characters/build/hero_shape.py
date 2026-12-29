"""The hero's body and clothes: shapes only. Writes a .blend for the next step."""
import math
import random
import sys

from common import *
import garments as g
from mathutils import noise

MACRO = dict(gender=1.0, age=0.62, muscle=0.95, weight=0.66, proportions=0.62, height=0.75, cupsize=0.5,
             firmness=0.5, race=dict(asian=0.1, caucasian=0.75, african=0.15))
TARGETS = {
    "head/head-square": 0.45, "chin/chin-width-incr": 0.45, "chin/chin-prominent-incr": 0.3,
    "chin/chin-jaw-drop-incr": 0.2, "cheek/*-cheek-bones-incr": 0.45, "cheek/*-cheek-volume-decr": 0.3,
    "neck/neck-scale-horiz-incr": 0.6, "neck/neck-scale-depth-incr": 0.3,
    "eyebrows/eyebrows-trans-down": 0.55, "eyebrows/eyebrows-trans-forward": 0.5, "eyebrows/eyebrows-angle-down": 0.3,
    "nose/nose-hump-incr": 0.4, "nose/nose-width2-incr": 0.35, "eyes/*-eye-bag-incr": 0.4,
    "mouth/mouth-scale-horiz-incr": 0.2, "mouth/mouth-angles-down": 0.25,
    "torso/measure-shoulder-dist-incr": 0.35, "torso/torso-scale-depth-incr": 0.3,
    "arms/*-lowerarm-muscle-incr": 0.6, "arms/*-upperarm-muscle-incr": 0.4,
}
BELT_Z = 1.14


def build() -> None:
    start()
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    human = make_human(MACRO, TARGETS, 2.0)
    human.name = "Human"
    rig = HumanService.add_builtin_rig(human, "mixamo")
    rig.name = "Armature"
    for m in human.modifiers:
        m.show_viewport = m.show_render = False
    skin = g.cut(human, "Skin", "body", lambda c: True)

    # a light stand-in for the body: what the cloth collides with
    form = g.cut(human, "Form", "helper-tights", lambda c: True)
    form.hide_render = True

    # --- trousers: wool hose, loose at the knee, tucked into the wrappings
    hose = g.cut(human, "Hose", "helper-tights", lambda c: 0.16 < c.z < 1.24 and abs(c.x) < 0.36)
    g.move(hose, lambda p, n: p + n * (0.005 + 0.014 * bump(p.z, 0.70, 0.17)))
    hose_high = clone(hose, "HoseHigh")
    g.subdivide(hose_high, 2)
    g.pin(hose_high, lambda p: 1.0 if p.z > 1.08 or p.z < 0.47 else 0.0)
    g.drape(hose_high, [form], 24, shrink=-0.06, bending=0.4)
    g.push_out(hose_high, [skin], 0.004)
    hose = g.low_from_high(hose_high, hose, "Hose")

    # --- linen shirt: seen at the forearms and the neck
    shirt = g.cut(human, "Shirt", "helper-tights", lambda c: abs(c.x) > 0.33 and c.z > 1.10)
    axis_a, axis_b = joint(human, "l-shoulder"), joint(human, "l-hand")
    g.move(shirt, lambda p, n: p + n * (0.006 + 0.022 * bump(along(p, axis_a, axis_b), 0.80, 0.20)))
    shirt_high = clone(shirt, "ShirtHigh")
    g.subdivide(shirt_high, 3)
    g.pin(shirt_high, lambda p: 1.0 if along(p, axis_a, axis_b) > 0.965 or along(p, axis_a, axis_b) < 0.55 else 0.0)
    g.drape(shirt_high, [form], 28, shrink=-0.16, bending=0.15, mass=0.15)
    g.push_out(shirt_high, [skin], 0.004)
    shirt = g.low_from_high(shirt_high, shirt, "Shirt")

    # --- wool tunic, upper half: short wide sleeves, gathered into the belt
    def bodice(c) -> bool:
        return c.z > BELT_Z - 0.03 and c.z < 1.70 + 0.03 * (c.y > 0) and along(c, axis_a, axis_b) < 0.50
    top = g.cut(human, "TunicTop", "helper-tights", bodice)

    def loosen(p, n):
        sleeve = max(0.0, along(p, axis_a, axis_b) - 0.12) / 0.38
        belly = bump(p.z, 1.27, 0.07)
        waist = max(0.0, 1.0 - (p.z - BELT_Z) / 0.05) if abs(p.x) < 0.3 else 0.0
        return p + n * (0.013 + 0.020 * min(sleeve, 1.0) + 0.012 * belly - 0.007 * min(waist, 1.0))
    g.move(top, loosen)
    g.subdivide(top, 1)
    top_high = clone(top, "TunicTopHigh")
    g.subdivide(top_high, 2)
    g.pin(top_high, lambda p: 1.0 if p.z < BELT_Z + 0.02 and abs(p.x) < 0.35 or p.z > 1.68 else 0.0)
    g.drape(top_high, [form, shirt], 30, shrink=-0.05, bending=0.8, mass=0.35)
    g.push_out(top_high, [form, shirt], 0.007)
    top = g.low_from_high(top_high, top, "TunicTop")

    # --- wool tunic, skirt: from the belt to just above the knee, frayed hem
    skirt = g.cut(human, "TunicSkirt", "helper-skirt", lambda c: 0.66 < c.z < BELT_Z + 0.05)

    def flare(p, n):
        drop = max(0.0, BELT_Z - p.z) / 0.5
        angle = math.atan2(p.y, p.x)
        pleat = math.sin(angle * 13.0) * 0.020 + math.sin(angle * 7.0 + 1.3) * 0.016
        out = 0.006 + 0.060 * drop + pleat * min(1.0, drop * 1.6)
        d = Vector((p.x, p.y, 0.0)).normalized()
        return p + d * out
    g.move(skirt, flare)
    g.subdivide(skirt, 1)
    ragged_hem(skirt, 0.045, 3)
    skirt_high = clone(skirt, "TunicSkirtHigh")
    g.subdivide(skirt_high, 1)
    g.pin(skirt_high, lambda p: 1.0 if p.z > BELT_Z - 0.005 else 0.0)
    g.drape(skirt_high, [hose], 40, shrink=-0.05, bending=0.9, mass=0.4)
    g.push_out(skirt_high, [hose, form], 0.008)
    skirt = g.low_from_high(skirt_high, skirt, "TunicSkirt")

    # --- leather belt, buckle, hanging end, pouch
    belt = g.band("Belt", [top_high, skirt_high], BELT_Z, 0.062, 0.007, 56, gap=0.004)
    for cloth in (top, top_high, skirt, skirt_high):
        tuck_under(cloth, belt)
    front = min((v.co for v in belt.data.vertices), key=lambda c: c.y + abs(c.x) * 2).copy()
    buckle = make_buckle(front)
    tail = make_strap_end(front, [skirt, hose])
    pouch = make_pouch([belt, skirt])

    # --- cloth boots: a shoe, a sole and strips wound up the shin
    shoes = g.cut(human, "Shoes", "helper-tights", lambda c: c.z < 0.20)
    g.move(shoes, lambda p, n: Vector(((p + n * 0.011).x, (p + n * 0.011).y, max((p + n * 0.011).z, 0.004))))
    g.smooth(shoes, 0.5, 4, keep=lambda c: c.z < 0.012 or c.z > 0.17)
    g.subdivide(shoes, 1)
    wraps = []
    for side in (1, -1):
        name = "l" if side > 0 else "r"
        knee, ankle = joint(human, name + "-knee"), joint(human, name + "-ankle")

        def limb(z, a=ankle, b=knee):
            t = (z - a.z) / (b.z - a.z)
            c = a.lerp(b, t)
            return c.x, c.y + 0.012 * max(0.0, 1.0 - t * 4)
        wraps.append(g.wrap("Wrap" + name, [hose, shoes], limb, 0.115, 0.455, 7.5, 0.068, 0.004, 18, seed=side + 2))
        cord = g.wrap("Cord" + name, [hose, shoes, wraps[-1]], limb, 0.40, 0.43, 2.0, 0.012, 0.004, 18, seed=side + 9)
        wraps.append(cord)

    # --- torn cape hanging from the shoulders
    cape_columns, cape_rows = 18, 26
    cape = g.grid("Cape", cape_columns, cape_rows, lambda u, v: cape_start(u, v, surface_height(top)))
    ragged_cape(cape)
    cape_high = clone(cape, "CapeHigh")
    g.subdivide(cape_high, 2)
    g.pin(cape_high, lambda p: 1.0 if p.z > 1.655 else 0.0)
    back = make_back([top, skirt, belt])
    g.drape(cape_high, [back], 60, shrink=-0.04, bending=1.2, mass=0.5, thickness=0.008)
    bpy.data.objects.remove(back)
    cape = g.low_from_high(cape_high, cape, "Cape")
    for _ in range(4):
        g.push_out(cape_high, [top], 0.016)
        g.smooth(cape_high, 0.5, 3, keep=lambda c: c.z < 1.50)
    g.push_out(cape_high, [top], 0.012, 1)
    cape = g.low_from_high(cape_high, cape, "Cape")
    cowl = make_cowl(top)

    g.apply(top, top.modifiers.new("Fewer", "DECIMATE"), ratio=0.52)
    g.apply(shoes, shoes.modifiers.new("Fewer", "DECIMATE"), ratio=0.45)
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.shade_smooth()
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[1])


def surface_height(obj, lowest: float = 1.4):
    """height(x, y) of the topmost surface of obj, or None beside it."""
    tree = g.BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())

    def height(x: float, y: float):
        hit = tree.ray_cast(Vector((x, y, 2.5)), Vector((0, 0, -1)))[0]
        return hit.z if hit is not None and hit.z > lowest else None
    return height


def cape_start(u: float, v: float, height) -> Vector:
    """Lies over the shoulders for the first rows, then falls behind the back."""
    side = u * 2.0 - 1.0  # -1 right shoulder .. 1 left shoulder
    lying = 0.12
    if v <= lying:
        t = v / lying
        x = side * (0.150 + 0.055 * t)
        y = -0.030 + 0.085 * t + 0.02 * (1.0 - side * side)
        found = height(x, y)
        return Vector((x, y, (found if found is not None else 1.66) + 0.012))
    t = (v - lying) / (1.0 - lying)
    width = 0.205 + 0.17 * t ** 0.8
    fold = math.sin(u * math.tau * 4.5) * 0.035 * min(1.0, t * 3.0) + math.sin(u * 17.0) * 0.014 * t
    found = height(side * 0.205, 0.055 + 0.02 * (1.0 - side * side)) or 1.62
    return Vector((side * width, 0.10 + 0.13 * min(1.0, t * 6.0) + 0.03 * t + fold, found + 0.01 - 1.34 * t))


def make_back(bodies) -> bpy.types.Object:
    """A smooth tube around the clothed body, without the ledge of the belt, for
    the cape to slide down on."""
    levels = [0.62 + 0.05 * i for i in range(22)]
    rings = [g.ring_profile(bodies, z, 40, 0.004, reach=0.6) for z in levels]
    radii = [[Vector((p.x, p.y, 0)).length for p in ring] for ring in rings]
    for _ in range(3):
        radii = [[max(radii[k][i], (radii[max(k - 1, 0)][i] + radii[min(k + 1, len(levels) - 1)][i]) / 2)
                  for i in range(40)] for k in range(len(levels))]

    def place(u, v):
        k = min(int(round((1.0 - v) * (len(levels) - 1))), len(levels) - 1)
        i = int(round(u * 40)) % 40
        # the arms are in the way at the sides: keep to the width of the chest
        r = min(radii[k][i], 0.30)
        return Vector((math.cos(math.tau * u) * r, math.sin(math.tau * u) * r, levels[k]))
    return g.grid("Back", 40, len(levels) - 1, place)


def tuck_under(cloth, belt) -> None:
    """Keeps cloth inside the belt that is tied over it."""
    inner = {}
    for v in belt.data.vertices:
        key = int(round(math.atan2(v.co.y, v.co.x) / math.tau * 56)) % 56
        inner[key] = min(inner.get(key, 9.0), Vector((v.co.x, v.co.y, 0)).length)
    for v in cloth.data.vertices:
        if abs(v.co.z - BELT_Z) > 0.034 or abs(v.co.x) > 0.34:
            continue
        key = int(round(math.atan2(v.co.y, v.co.x) / math.tau * 56)) % 56
        r = Vector((v.co.x, v.co.y, 0)).length
        limit = inner[key] - 0.004
        if r > limit:
            v.co.x *= limit / r
            v.co.y *= limit / r
    cloth.data.update()


def ragged_cape(cape) -> None:
    """Tears the lower edge: some faces are gone, the rest of the hem is uneven."""
    rng = random.Random(4)
    bm = g.bmesh.new()
    bm.from_mesh(cape.data)
    low = min(v.co.z for v in bm.verts)
    gone = []
    for f in bm.faces:
        c = f.calc_center_median()
        strip = noise.noise(Vector((c.x * 13.0, 3.0, 0.0))) * 0.5 + 0.5
        if c.z < low + 0.30 * strip ** 1.6:
            gone.append(f)
    g.bmesh.ops.delete(bm, geom=gone, context="FACES")
    for v in bm.verts:
        if v.is_boundary and v.co.z < low + 0.45:
            v.co.z += rng.uniform(-0.02, 0.045)
            v.co.x += rng.uniform(-0.008, 0.008)
    bm.to_mesh(cape.data)
    bm.free()


def make_cowl(top, wide: float = 0.118, deep: float = 0.108, seat: float = 1.665) -> bpy.types.Object:
    """The thick roll of cloth around the neck that the cape hangs from."""
    height = surface_height(top)

    # how high the shoulders are all around the neck, without bumps or gaps
    count = 48
    seats = []
    for i in range(count):
        a = math.tau * i / count
        seats.append(height(math.cos(a) * (wide + 0.02), math.sin(a) * (deep + 0.022)) or seat)
    for _ in range(10):
        seats = [(seats[i - 1] + seats[i] + seats[(i + 1) % count]) / 3.0 for i in range(count)]

    def place(u, v):
        a = u * math.tau
        front = max(0.0, -math.sin(a))
        ring_x, ring_y = wide, deep + 0.012 * front
        x, y = math.cos(a) * ring_x, 0.0 + math.sin(a) * ring_y
        found = seats[int(round(u * count)) % count]
        r = 0.030 + 0.008 * noise.noise(Vector((math.cos(a) * 2, math.sin(a) * 2, 1.0)))
        r *= 1.0 + 0.20 * front
        b = v * math.tau
        crease = 0.013 * math.sin(b * 3 + a * 2.0 + 3.0 * noise.noise(Vector((math.cos(a) * 1.5, math.sin(a) * 1.5, 7.0))))
        rr = r + crease
        out = math.cos(b) * rr * 1.25
        return Vector((x + math.cos(a) * out, y + math.sin(a) * out,
                       found + 0.016 + math.sin(b) * rr * 0.95 - 0.35 * out))
    cowl = g.grid("Cowl", 48, 18, place)
    bm = g.bmesh.new()
    bm.from_mesh(cowl.data)
    g.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
    g.bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(cowl.data)
    bm.free()
    g.smooth(cowl, 0.4, 1)
    return cowl


def make_buckle(front: Vector) -> bpy.types.Object:
    curve = bpy.data.curves.new("Buckle", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = 0.0045
    curve.bevel_resolution = 1
    ring = curve.splines.new("POLY")
    corners = [(-0.034, 0.030), (-0.034, -0.030), (-0.028, -0.040), (0.028, -0.040), (0.034, -0.030),
               (0.034, 0.030), (0.028, 0.040), (-0.028, 0.040)]
    ring.points.add(len(corners) - 1)
    for point, (x, z) in zip(ring.points, corners):
        point.co = (x, 0.004 * (abs(x) / 0.034) ** 2, z, 1)
    ring.use_cyclic_u = True
    pin = curve.splines.new("POLY")
    pin.points.add(1)
    pin.points[0].co, pin.points[1].co = (-0.034, -0.003, 0.0, 1), (0.036, -0.006, 0.0, 1)
    obj = bpy.data.objects.new("BuckleCurve", curve)
    obj.location = (0.0, front.y - 0.004, BELT_Z)
    bpy.context.scene.collection.objects.link(obj)
    return to_mesh(obj, "Buckle")


def to_mesh(obj, name) -> bpy.types.Object:
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    mesh.transform(obj.matrix_world)
    made = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(made)
    bpy.data.objects.remove(obj)
    if not mesh.uv_layers:
        mesh.uv_layers.new(name="UVMap")
    mesh.uv_layers[0].name = "UVMap"
    return made


def make_strap_end(front: Vector, bodies) -> bpy.types.Object:
    graph = bpy.context.evaluated_depsgraph_get()
    trees = [g.BVHTree.FromObject(b, graph) for b in bodies]

    def place(u, v):
        x = 0.052 + (u - 0.5) * 0.040 * (1.0 if v < 0.9 else 1.0 - (v - 0.9) * 6) + 0.012 * v
        z = BELT_Z + 0.012 - 0.27 * v
        y = 0.0
        for tree in trees:
            hit = tree.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))[0]
            if hit is not None:
                y = min(y, hit.y)
        return Vector((x, min(y - 0.008, front.y - 0.006 + 0.02 * v), z))
    strap = g.grid("StrapEnd", 2, 10, place)
    g.apply(strap, strap.modifiers.new("Thick", "SOLIDIFY"), thickness=0.005, offset=0.0)
    return strap


def make_pouch(bodies) -> bpy.types.Object:
    """A small leather purse on the right hip."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=1.0)
    pouch = bpy.context.object
    pouch.name = "Pouch"
    graph = bpy.context.evaluated_depsgraph_get()
    tree = g.BVHTree.FromObject(bodies[1], graph)
    angle = math.radians(-146)
    d = Vector((math.cos(angle), math.sin(angle), 0.0))
    z = BELT_Z - 0.085
    hit = tree.ray_cast(Vector((0, 0, z)) + d, -d)[0]
    side = Vector((-d.y, d.x, 0.0))
    centre = hit + d * 0.022
    for v in pouch.data.vertices:
        x, y, h = v.co
        neck = max(0.0, h - 0.35) / 0.65
        wide = 1.0 - 0.55 * neck + 0.05 * math.sin(math.atan2(y, x) * 9) * (0.3 + neck)
        v.co = centre + side * (x * 0.062 * wide) + d * (y * 0.034 * wide) + Vector((0, 0, h * 0.075 - 0.01 * (1 - abs(x))))
    pouch.data.uv_layers[0].name = "UVMap"
    return pouch


def ragged_hem(obj, depth: float, seed: int) -> None:
    """Lifts hem vertices by uneven amounts so the edge looks worn and torn."""
    low = min(v.co.z for v in obj.data.vertices)
    for v in obj.data.vertices:
        near = max(0.0, 1.0 - (v.co.z - low) / 0.10)
        if near > 0.0:
            a = math.atan2(v.co.y, v.co.x)
            v.co.z += near * depth * (0.5 + noise.noise(Vector((math.cos(a) * 9, math.sin(a) * 9, seed))))
    obj.data.update()


def bump(x: float, centre: float, width: float) -> float:
    return math.exp(-((x - centre) / width) ** 2)


def joint(human, name: str) -> Vector:
    members = g.in_group(human, "joint-" + name)
    return sum((human.data.vertices[i].co for i in members), Vector()) / len(members)


def along(p: Vector, a: Vector, b: Vector) -> float:
    """Position along the arm (either side): 0 at the shoulder joint, 1 at the wrist."""
    q = Vector((abs(p.x), p.y, p.z))
    return (q - a).dot(b - a) / (b - a).length_squared


def clone(obj, name: str) -> bpy.types.Object:
    copy = obj.copy()
    copy.data = obj.data.copy()
    copy.name = name
    bpy.context.scene.collection.objects.link(copy)
    return copy


if __name__ == "__main__":
    build()
