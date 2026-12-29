"""The bandit's body and clothes: shapes only. Leaner and shorter than the hero,
hooded, with a leather jerkin and bracers."""
import math
import sys

from common import *
import garments as g
from hero_shape import (along, bump, clone, joint, make_buckle, make_cowl, make_strap_end, ragged_hem,
                        surface_height)
import hero_shape
from mathutils import noise

MACRO = dict(gender=1.0, age=0.70, muscle=0.66, weight=0.46, proportions=0.45, height=0.5, cupsize=0.5,
             firmness=0.5, race=dict(asian=0.0, caucasian=0.95, african=0.05))
TARGETS = {
    "head/head-oval": 0.4, "head/head-fat-decr": 0.5, "cheek/*-cheek-bones-incr": 0.6, "cheek/*-cheek-volume-decr": 0.7,
    "chin/chin-prominent-incr": 0.35, "chin/chin-triangle": 0.3, "nose/nose-hump-incr": 0.8, "nose/nose-scale-vert-incr": 0.35,
    "nose/nose-point-down": 0.4, "eyebrows/eyebrows-trans-down": 0.7, "eyebrows/eyebrows-angle-down": 0.6,
    "eyes/*-eye-bag-incr": 0.8, "mouth/mouth-angles-down": 0.4, "arms/*-lowerarm-muscle-incr": 0.4,
}
BELT_Z = 1.025


def build() -> None:
    hero_shape.BELT_Z = BELT_Z
    start()
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    human = make_human(MACRO, TARGETS, 1.80)
    human.name = "Human"
    rig = HumanService.add_builtin_rig(human, "mixamo")
    rig.name = "Armature"
    for m in human.modifiers:
        m.show_viewport = m.show_render = False
    skin = g.cut(human, "Skin", "body", lambda c: True)
    form = g.cut(human, "Form", "helper-tights", lambda c: True)
    form.hide_render = True
    a, b = joint(human, "l-shoulder"), joint(human, "l-hand")
    knee, ankle = joint(human, "l-knee"), joint(human, "l-ankle")

    hose = g.cut(human, "Hose", "helper-tights", lambda c: 0.25 < c.z < BELT_Z + 0.08 and abs(c.x) < 0.34)
    g.move(hose, lambda p, n: p + n * (0.005 + 0.015 * bump(p.z, 0.66, 0.16)))
    hose_high = clone(hose, "HoseHigh")
    g.subdivide(hose_high, 2)
    g.pin(hose_high, lambda p: 1.0 if p.z > BELT_Z - 0.06 or p.z < knee.z - 0.08 else 0.0)
    g.drape(hose_high, [form], 24, shrink=-0.07, bending=0.4)
    g.push_out(hose_high, [form], 0.004)
    hose = g.low_from_high(hose_high, hose, "Hose")

    # a dark wool shirt with long sleeves under everything
    shirt = g.cut(human, "Shirt", "helper-tights", lambda c: abs(c.x) > a.x - 0.045 and c.z > 0.95 and along(c, a, b) < 0.97 and (c.z > 1.20 or abs(c.x) > 0.24))
    g.move(shirt, lambda p, n: p + n * (0.008 + 0.018 * bump(along(p, a, b), 0.42, 0.22)))
    shirt_high = clone(shirt, "ShirtHigh")
    g.subdivide(shirt_high, 3)
    g.pin(shirt_high, lambda p: 1.0 if along(p, a, b) > 0.66 or along(p, a, b) < 0.10 else 0.0)
    g.drape(shirt_high, [form], 28, shrink=-0.10, bending=0.3, mass=0.25)
    g.push_out(shirt_high, [form], 0.004)
    # what the jerkin covers lies flat on the body, so nothing pokes through it
    skin_tree = g.BVHTree.FromObject(form, bpy.context.evaluated_depsgraph_get())
    for v in shirt_high.data.vertices:
        hidden = min(1.0, max(0.0, (a.x + 0.050 - abs(v.co.x)) / 0.040))
        if hidden > 0.0:
            hit, normal, _, _ = skin_tree.find_nearest(v.co)
            v.co = v.co.lerp(hit + normal * 0.004, hidden)
    shirt = g.low_from_high(shirt_high, shirt, "Shirt")

    # stiff leather jerkin, sleeveless, laced at the front
    vest = g.cut(human, "Vest", "helper-tights",
                 lambda c: BELT_Z - 0.03 < c.z < 1.50 and abs(c.x) < a.x - 0.005)
    g.move(vest, lambda p, n: p + n * (0.021 + 0.004 * noise.noise(p * 9.0)
                                       - 0.008 * max(0.0, 1.0 - (p.z - BELT_Z) / 0.05)))
    g.smooth(vest, 0.5, 5)
    g.subdivide(vest, 1)
    vest_high = clone(vest, "VestHigh")
    g.subdivide(vest_high, 1)

    def tooled(p, n):
        lacing = 0.006 * math.exp(-(p.x / 0.012) ** 2) if p.y < 0 else 0.0
        rib = 0.0025 * math.cos(p.x * 95.0) * (1.0 if p.z < 1.38 else 0.0)
        return p + n * (rib - lacing + 0.004 * noise.noise(p * 24.0))
    g.move(vest_high, tooled)
    laces = make_laces(vest)

    skirt = g.cut(human, "TunicSkirt", "helper-skirt", lambda c: 0.66 < c.z < BELT_Z + 0.02)

    def flare(p, n):
        drop = max(0.0, BELT_Z - p.z) / 0.4
        angle = math.atan2(p.y, p.x)
        pleat = math.sin(angle * 11.0 + 0.7) * 0.018 + math.sin(angle * 5.0) * 0.014
        return p + Vector((p.x, p.y, 0.0)).normalized() * (0.004 + 0.045 * drop + pleat * min(1.0, drop * 1.6))
    g.move(skirt, flare)
    g.subdivide(skirt, 1)
    ragged_hem(skirt, 0.080, 8)
    skirt_high = clone(skirt, "TunicSkirtHigh")
    g.subdivide(skirt_high, 1)
    g.pin(skirt_high, lambda p: 1.0 if p.z > BELT_Z - 0.012 else 0.0)
    g.drape(skirt_high, [hose], 36, shrink=-0.05, bending=0.9, mass=0.4)
    g.push_out(skirt_high, [hose, form], 0.008)
    skirt = g.low_from_high(skirt_high, skirt, "TunicSkirt")

    belt = g.band("Belt", [vest_high, skirt_high], BELT_Z, 0.050, 0.006, 56, gap=0.004)
    for cloth in (vest, vest_high, skirt, skirt_high):
        hero_shape.tuck_under(cloth, belt)
    front = min((v.co for v in belt.data.vertices), key=lambda c: c.y + abs(c.x) * 2).copy()
    make_buckle(front)
    make_strap_end(front, [skirt, hose])

    # leather bracers over the sleeves
    bracers = g.cut(human, "Bracers", "helper-tights", lambda c: 0.64 < along(c, a, b) < 0.96 and abs(c.x) > 0.2)
    g.move(bracers, lambda p, n: p + n * 0.016)
    g.smooth(bracers, 0.4, 2)
    g.subdivide(bracers, 1)
    g.push_out(bracers, [shirt], 0.004)

    # tall soft boots with a turned-down top and a strap
    shoes = g.cut(human, "Shoes", "helper-tights", lambda c: c.z < knee.z - 0.09)
    g.move(shoes, lambda p, n: Vector(((p + n * 0.013).x, (p + n * 0.013).y, max((p + n * 0.013).z, 0.004))))
    g.smooth(shoes, 0.5, 4, keep=lambda c: c.z < 0.012)
    g.subdivide(shoes, 1)
    shoes_high = clone(shoes, "ShoesHigh")
    g.subdivide(shoes_high, 1)
    g.move(shoes_high, lambda p, n: p + n * 0.006 * math.sin(p.z * 95.0 + 3.0 * noise.noise(p * 14.0)) * bump(p.z, 0.20, 0.10))
    g.push_out(shoes, [hose], 0.003)
    g.push_out(shoes_high, [hose], 0.003)
    for side in (1, -1):
        name = "l" if side > 0 else "r"
        k, n = joint(human, name + "-knee"), joint(human, name + "-ankle")

        def limb(z, low=n, high=k):
            c = low.lerp(high, (z - low.z) / (high.z - low.z))
            return c.x, c.y
        top_z = knee.z - 0.115
        g.wrap("Cord" + name, [hose, shoes], limb, top_z - 0.03, top_z, 2.0, 0.014, 0.004, 16, seed=side + 9)

    make_hood(human, skin)
    mantle = make_mantle([vest, shirt])
    mantle_high = clone(mantle, "MantleHigh")
    g.subdivide(mantle_high, 2)
    g.pin(mantle_high, lambda p: 1.0 if Vector((p.x, p.y + 0.01, 0)).length < 0.125 else 0.0)
    g.drape(mantle_high, [form], 30, shrink=-0.06, bending=1.0, mass=0.4, thickness=0.022)
    # measured from the body: the open armholes of the jerkin would curl the edge up
    def room(c):  # over the thick jerkin, then down onto the sleeve
        return 0.032 - 0.018 * min(1.0, max(0.0, (abs(c.x) - a.x) / 0.05))
    for _ in range(4):
        g.push_out(mantle_high, [form], room)
        g.smooth(mantle_high, 0.5, 4)
    g.push_out(mantle_high, [form], room, 1)
    mantle = g.low_from_high(mantle_high, mantle, "Mantle")
    make_cowl(vest, 0.095, 0.088, 1.505)

    g.apply(shoes, shoes.modifiers.new("Fewer", "DECIMATE"), ratio=0.45)
    g.apply(vest, vest.modifiers.new("Fewer", "DECIMATE"), ratio=0.6)
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            obj.data.shade_smooth()
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[1])


def make_laces(vest) -> bpy.types.Object:
    tree = g.BVHTree.FromObject(vest, bpy.context.evaluated_depsgraph_get())

    def at(x: float, z: float) -> Vector:
        hit = tree.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)))[0]
        return (hit if hit is not None else Vector((x, -0.12, z))) + Vector((0, -0.004, 0))
    curve = bpy.data.curves.new("Laces", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth, curve.bevel_resolution = 0.0028, 0
    steps = 9
    for flip in (1, -1):
        line = curve.splines.new("POLY")
        points = [at(0.022 * flip * (-1) ** i, 1.40 - i * 0.036) for i in range(steps)]
        line.points.add(steps - 1)
        for point, co in zip(line.points, points):
            point.co = (*co, 1)
    obj = bpy.data.objects.new("LacesCurve", curve)
    bpy.context.scene.collection.objects.link(obj)
    return hero_shape.to_mesh(obj, "Laces")


def make_hood(human, skin) -> bpy.types.Object:
    """A close wool hood: the shape of the head blown up and smoothed, open at the
    face, with a slack point at the back."""
    eye = joint(human, "l-eye")
    centre = Vector((0.0, eye.y + 0.085, eye.z + 0.005))
    tree = g.BVHTree.FromObject(skin, bpy.context.evaluated_depsgraph_get())
    columns, rows = 48, 30

    turn = 1.95  # the dome ends this far (radians) from the top of the head

    def dome(a: float, tilt: float) -> Vector:
        d = Vector((math.sin(a) * math.sin(tilt), math.cos(a) * math.sin(tilt), math.cos(tilt)))
        hit = tree.ray_cast(centre + d * 0.6, -d, 0.6)[0]
        radius = min((hit - centre).length if hit is not None else 0.12, 0.150)
        behind = max(0.0, d.y)
        p = centre + d * (radius + 0.024 + 0.016 * behind + 0.014 * max(0.0, d.z))
        p += Vector((0.0, 0.065, -0.004)) * math.exp(-((d - Vector((0, 0.72, 0.69))).length / 0.40) ** 2)
        folds = noise.noise(Vector((d.x * 2.2, d.y * 2.2, d.z * 7.0))) * 0.012
        folds += math.sin(tilt * 11.0 + 3.0 * noise.noise(d * 2.0)) * 0.005 * (0.3 + behind)
        return p + d * folds

    def place(u, v):
        a = u * math.tau
        if v < 0.68:
            return dome(a, max(v / 0.68, 0.004) * turn)
        t = (v - 0.68) / 0.32
        start = dome(a, turn)
        end = Vector((math.sin(a) * 0.108, -0.004 + math.cos(a) * 0.102, 1.500))
        p = start.lerp(end, t)
        out = Vector((math.sin(a), math.cos(a), 0.0))
        return p + out * (math.sin(t * math.pi) * 0.004 + math.sin(t * 9.0 + a * 2.0) * 0.004)
    hood = g.grid("Hood", columns, rows, place)
    bm = g.bmesh.new()
    bm.from_mesh(hood.data)
    g.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
    bm.to_mesh(hood.data)
    bm.free()
    g.smooth(hood, 0.5, 2)
    bm = g.bmesh.new()
    bm.from_mesh(hood.data)
    gone = []
    for f in bm.faces:
        c = f.calc_center_median() - centre
        across = abs(math.degrees(math.atan2(c.x, -c.y)))
        z = c.z
        if c.y < 0.03:
            wide = 66.0
            if z > 0.050:
                wide *= max(0.0, 1.0 - (z - 0.050) / 0.040)
            elif z < -0.075:
                wide *= max(0.0, 1.0 - (-0.075 - z) / 0.065)
            if across < wide:
                gone.append(f)
    g.bmesh.ops.delete(bm, geom=gone, context="FACES")
    g.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
    g.bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(hood.data)
    bm.free()
    g.smooth(hood, 0.35, 2)
    g.solidify(hood, 0.010)
    g.subdivide(hood, 1)
    g.apply(hood, hood.modifiers.new("Fewer", "DECIMATE"), ratio=0.5)
    return hood


def make_mantle(bodies) -> bpy.types.Object:
    """The short shoulder cape that belongs to the hood."""
    heights = [surface_height(b, 1.05) for b in bodies]
    columns, rows = 44, 8
    above = {}

    def place(u, v):
        a = u * math.tau
        x = math.cos(a) * (0.085 + 0.215 * v)
        y = -0.005 + math.sin(a) * (0.080 + 0.085 * v)
        found = [h(x, y) for h in heights]
        # off the edge of the shoulders the cloth keeps falling instead of floating
        column = round(u * columns)
        last = above.get(column, 1.50)
        z = max([f for f in found if f is not None] or [last - 0.035])
        z = min(last + 0.002, max(z, last - 0.045))
        above[column] = z
        return Vector((x, y, z + 0.022))
    mantle = g.grid("Mantle", columns, rows, place)
    bm = g.bmesh.new()
    bm.from_mesh(mantle.data)
    g.bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0002)
    g.bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for v in bm.verts:
        r = Vector((v.co.x / 0.30, (v.co.y + 0.005) / 0.165, 0.0)).length
        if r > 0.97:
            a = math.atan2(v.co.y, v.co.x)
            pull = 0.90 + 0.12 * noise.noise(Vector((math.cos(a) * 6, math.sin(a) * 6, 2.0)))
            v.co.x *= pull
            v.co.y *= pull
    bm.to_mesh(mantle.data)
    bm.free()
    g.smooth(mantle, 0.4, 2)
    return mantle


if __name__ == "__main__":
    build()
