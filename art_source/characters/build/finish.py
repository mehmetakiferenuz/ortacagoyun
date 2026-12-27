"""Turns a shaped character (see hero_shape.py / bandit_shape.py) into the game model:
face masks, hair, eyes, packed UVs, baked textures, bone weights, cape bones, .glb."""
import math
import os
import random

from common import *
import garments as g
import numpy as np
import paint
from mathutils import Matrix, noise
from mathutils.bvhtree import BVHTree

EYE_FOLDER: str = os.environ.get("MAKEHUMAN_EYES", "makehuman/makehuman/data/eyes")


def landmark(human, name: str) -> Vector:
    members = g.in_group(human, "joint-" + name)
    return sum((human.data.vertices[i].co for i in members), Vector()) / len(members)


def add_eyes(human) -> bpy.types.Object:
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    before = set(bpy.context.scene.objects)
    HumanService.add_mhclo_asset(os.path.join(EYE_FOLDER, "high-poly", "high-poly.mhclo"), human,
                                 asset_type="Eyes", material_type="NONE")
    eyes = next(o for o in bpy.context.scene.objects if o not in before)
    eyes.name = "Eyes"
    eyes.parent = None
    eyes.modifiers.clear()
    # the see-through cornea shell is not needed: a smooth eyeball shines enough
    bm = g.bmesh.new()
    bm.from_mesh(eyes.data)
    uv = bm.loops.layers.uv.active
    shell = [f for f in bm.faces if all(l[uv].uv.x > 0.85 and l[uv].uv.y < 0.15 for l in f.loops)]
    g.bmesh.ops.delete(bm, geom=shell, context="FACES")
    g.bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(eyes.data)
    bm.free()
    g.apply(eyes, eyes.modifiers.new("Fewer", "DECIMATE"), ratio=0.5)
    eyes.vertex_groups.clear()
    eyes.vertex_groups.new(name="mixamorig:Head").add(range(len(eyes.data.vertices)), 1.0, "REPLACE")
    return eyes


def mask(obj, name: str, values) -> None:
    layer = obj.data.attributes.get(name) or obj.data.attributes.new(name, "FLOAT", "POINT")
    layer.data.foreach_set("value", np.asarray(values, dtype=np.float32))


def ease(x: float, low: float, high: float) -> float:
    t = max(0.0, min(1.0, (x - low) / (high - low)))
    return t * t * (3.0 - 2.0 * t)


def group_values(obj, name: str) -> list:
    group = obj.vertex_groups.get(name)
    values = [0.0] * len(obj.data.vertices)
    if group is not None:
        for v in obj.data.vertices:
            for e in v.groups:
                if e.group == group.index:
                    values[v.index] = e.weight
    return values


class Face:
    """Where things are on this particular head."""

    def __init__(self, human, skin, eyes) -> None:
        self.eye = landmark(human, "l-eye")
        self.mouth = landmark(human, "mouth")
        self.top = max(v.co.z for v in skin.data.vertices)
        front = [v.co for v in skin.data.vertices if abs(v.co.x) < 0.004 and v.co.z > self.eye.z - 0.12]
        lips = g.in_group(human, "lips")
        self.lip = sum((human.data.vertices[i].co for i in lips), Vector()) / len(lips)
        self.chin = min((c for c in front if c.y < self.lip.y + 0.03), key=lambda c: c.z).z
        self.nose = min(front, key=lambda c: c.y)
        self.unit = (self.top - self.chin) / 0.25  # 1 for a head 25 cm tall
        self.ball = BVHTree.FromObject(eyes, bpy.context.evaluated_depsgraph_get())


def paint_face(skin, face: Face, beard: float) -> None:
    """Writes the masks that the skin material reads."""
    u = face.unit
    names = ("flush", "stubble", "hair", "brow", "lid", "socket")
    out = {n: [] for n in names}
    scalp = group_values(skin, "scalp")
    ears = group_values(skin, "ears")
    for v in skin.data.vertices:
        p = v.co
        x, y, z = abs(p.x), p.y, p.z
        on_head = ease(z, face.chin - 0.07 * u, face.chin - 0.03 * u)
        flush = 0.0
        flush = max(flush, math.exp(-((p - face.nose).length / (0.022 * u)) ** 2))
        cheek = Vector((0.050 * u, face.eye.y + 0.012 * u, face.eye.z - 0.045 * u))
        flush = max(flush, 0.7 * math.exp(-((Vector((x, y, z)) - cheek).length / (0.026 * u)) ** 2))
        flush = max(flush, 0.8 * ears[v.index])
        if on_head == 0.0:
            flush = 0.35 if x > 0.4 else 0.0  # hands
        # beard: jaw, chin and upper lip, fading into the cheek and down the throat
        line = face.lip.z + 0.012 * u + 0.042 * u * ease(x, 0.028 * u, 0.070 * u)
        s = ease(line - z, -0.006 * u, 0.012 * u) * ease(z, face.chin - 0.045 * u, face.chin - 0.010 * u)
        s *= ease(-y, -0.030 * u - face.eye.y * 0.0 - 0.02, 0.012 * u)
        s *= 1.0 - ears[v.index]
        lip_gap = (Vector((x * 0.55, y, z)) - face.lip).length
        s *= ease(lip_gap, 0.010 * u, 0.017 * u)
        out["stubble"].append(s * beard)
        out["hair"].append(hairline(p, face, scalp[v.index]))
        # brows: an arch above each eye
        t = (x - 0.012 * u) / (0.046 * u)
        arch = face.eye.z + (0.0145 + 0.0060 * math.sin(max(0.0, min(1.0, t)) * 2.2)) * u - 0.004 * u * max(0.0, t - 0.6)
        b = ease(0.0036 * u - abs(z - arch), -0.0030 * u, 0.005 * u) if -0.08 < t < 1.08 and y < face.eye.y + 0.03 else 0.0
        out["brow"].append(b * (1.0 - 0.4 * max(0.0, t)))
        distance = face.ball.find_nearest(p, 0.03)[3]
        near = 1.0 if distance is None else distance / u
        is_lid = y < face.eye.y - 0.002
        out["lid"].append(ease(-near, -0.0024, -0.0010) if is_lid else 0.0)
        out["socket"].append(ease(-near, -0.013, -0.002) if is_lid else 0.0)
        out["flush"].append(flush)
    for name in names:
        mask(skin, name, out[name])
    mask(skin, "lips", group_values(skin, "lips"))
    mask(skin, "nail", group_values(skin, "fingernails"))


def hairline(p: Vector, face: Face, on_scalp: float) -> float:
    """1 where hair grows. Short hair: forehead edge, sideburns, nape."""
    u = face.unit
    x = abs(p.x)
    back = p.y - face.eye.y  # grows towards the back of the head
    edge = face.eye.z + 0.062 * u + 0.012 * u * math.cos(x / u * 38.0) * ease(0.06 * u - x, 0.0, 0.03 * u)
    edge -= 0.075 * u * ease(back, 0.050 * u, 0.080 * u)   # drops in front of the ear
    edge -= 0.055 * u * ease(back, 0.110 * u, 0.165 * u)   # and to the nape
    edge += 0.006 * u * noise.noise(p * 60.0)
    grown = ease(p.z - edge, -0.004 * u, 0.007 * u)
    return grown if p.z > face.chin else 0.0


def keep_visible_skin(skin, face: Face, neck_z: float, wrist_x: float) -> None:
    """Skin under the clothes is never seen, so the game does not need it."""
    bm = g.bmesh.new()
    bm.from_mesh(skin.data)
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        if not (abs(c.x) > wrist_x and c.z > 0.9) and not (c.z > neck_z and abs(c.x) < 0.17 * face.unit):
            drop.append(f)
        elif c.y > face.lip.y + 0.012 and abs(c.x) < 0.03 and abs(c.z - face.lip.z) < 0.03 and c.y < face.lip.y + 0.07:
            drop.append(f)  # inside of the closed mouth
    g.bmesh.ops.delete(bm, geom=drop, context="FACES")
    g.bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(skin.data)
    bm.free()


# --- Hair ------------------------------------------------------------------------

def hair_texture(path: str, color, seed: int = 1, size: int = 512) -> str:
    """Four clumps of strands side by side, root at the bottom, with see-through gaps."""
    rng = np.random.default_rng(seed)
    alpha = np.zeros((size, size), np.float32)
    tone = np.ones((size, size), np.float32)
    rows = np.arange(size)
    t = rows / (size - 1)
    cell = size // 4
    for c in range(4):
        for _ in range(46):
            root = rng.normal(0.5, 0.17)
            tip = 0.5 + (root - 0.5) * rng.uniform(0.2, 0.9) + rng.normal(0, 0.09)
            length = rng.uniform(0.55, 1.0)
            centre = (root + (tip - root) * t ** 1.4) * cell
            width = rng.uniform(2.4, 4.6) * np.clip(1.0 - t / length, 0.0, 1.0) ** 0.6
            shade = rng.uniform(0.55, 1.5)
            for r in rows[t < length]:
                a, b = int(centre[r] - width[r] / 2), int(centre[r] + width[r] / 2) + 1
                a, b = max(a, 1), min(b, cell - 1)
                if a < b:
                    alpha[r, c * cell + a:c * cell + b] = 1.0
                    tone[r, c * cell + a:c * cell + b] = shade
    rgb = np.asarray(color, np.float32)[None, None, :] * tone[..., None]
    rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.power(np.maximum(rgb, 1e-6), 1 / 2.4) - 0.055)
    from PIL import Image
    data = np.dstack([rgb, alpha])[::-1]
    Image.fromarray((np.clip(data, 0, 1) * 255).astype(np.uint8), "RGBA").save(path)
    return path


def grow_hair(skin, face: Face, count: int, length: float, seed: int, brows: int = 34, beard: int = 0) -> bpy.types.Object:
    """Short tufts that lie close to the head: combed back from the crown, forward at
    the fringe, down at the sides; plus eyebrows and (optionally) a short beard."""
    rng = random.Random(seed)
    u = face.unit
    grown = [d.value for d in skin.data.attributes["hair"].data]
    stubble = [d.value for d in skin.data.attributes["stubble"].data]
    mesh = skin.data
    mesh.update()
    spots, beard_spots = [], []
    for poly in mesh.polygons:
        value = sum(grown[i] for i in poly.vertices) / len(poly.vertices)
        if value > 0.5 and poly.center.z > face.chin:
            spots.append((poly.area, poly))
        value = sum(stubble[i] for i in poly.vertices) / len(poly.vertices)
        if beard and value > 0.45:
            beard_spots.append((poly.area, poly))
    bm = g.bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    crown = Vector((0.0, face.eye.y + 0.125 * u, face.top))
    normal_of = []

    def tuft(root: Vector, normal: Vector, way: Vector, size: float, width: float, lift: float) -> None:
        way = (way - normal * way.dot(normal)).normalized()
        side = normal.cross(way).normalized()
        cell = rng.randrange(4)
        steps = 3
        left, right = [], []
        for s in range(steps + 1):
            t = s / steps
            up = lift * math.sin(t * math.pi * 0.62) + 0.0008
            p = root + way * size * t + normal * (up - 0.0010 * (s == 0)) - Vector((0, 0, 0.18 * size * t * t))
            w = width * (1.0 - 0.35 * t) * 0.5
            left.append(bm.verts.new(p - side * w))
            right.append(bm.verts.new(p + side * w))
            normal_of.extend([(normal + way * 0.35 * t).normalized()] * 2)
        for s in range(steps):
            f = bm.faces.new((left[s], left[s + 1], right[s + 1], right[s]))
            for loop, (a, b) in zip(f.loops, ((0, s), (0, s + 1), (1, s + 1), (1, s))):
                loop[uv].uv = ((cell + 0.04 + 0.92 * a) / 4.0, b / steps)

    def scatter(places, number: int):
        weights = [a for a, _ in places]
        for poly in rng.choices([p for _, p in places], weights, k=number):
            corners = [mesh.vertices[i].co for i in poly.vertices]
            a, b = rng.random(), rng.random()
            low = corners[0].lerp(corners[1], a)
            high = corners[-1].lerp(corners[2 if len(corners) > 3 else 1], a)
            yield low.lerp(high, b), poly.normal.copy()

    for root, normal in scatter(spots, count):
        away = root - crown
        way = Vector((away.x, away.y, 0.0))
        if way.length < 0.01:
            way = Vector((rng.uniform(-1, 1), -1.0, 0.0))
        way = way.normalized() + Vector((0, 0, -1.0)) * ease(crown.z - root.z, 0.0, 0.09 * u) * 1.6
        way += Vector((rng.gauss(0, 0.33), rng.gauss(0, 0.33), rng.gauss(0, 0.2)))
        top = ease(root.z, face.eye.z + 0.03 * u, face.top - 0.02 * u)
        size = length * (0.55 + 0.55 * top) * rng.uniform(0.75, 1.2)
        tuft(root, normal, way, size, 0.013 * u * rng.uniform(0.8, 1.25), 0.0045 + 0.006 * top)
    for root, normal in scatter(beard_spots, beard) if beard and beard_spots else ():
        way = Vector((rng.gauss(0, 0.3), rng.gauss(0, 0.3) - 0.2, -1.0))
        tuft(root, normal, way, length * rng.uniform(0.32, 0.60), 0.0062 * u, 0.003)

    tree = BVHTree.FromObject(skin, bpy.context.evaluated_depsgraph_get())
    for sign in (1, -1):
        for i in range(brows):
            t = i / (brows - 1)
            x = (0.013 + 0.043 * t) * u
            z = face.eye.z + (0.0145 + 0.0060 * math.sin(t * 2.2)) * u - 0.004 * u * max(0.0, t - 0.6) + rng.gauss(0, 0.0013) * u
            hit, normal, _, _ = tree.ray_cast(Vector((sign * x, -1.0, z)), Vector((0, 1, 0)))
            if hit is not None:
                way = Vector((sign * (0.55 + t), 0.15 * t, 0.75 - 1.1 * t))
                tuft(hit, normal, way, 0.0095 * u * rng.uniform(0.7, 1.2), 0.0058 * u, 0.0010)
    hair = g.link("Hair", bm)
    hair.data.shade_smooth()
    hair.data.normals_split_custom_set_from_vertices(normal_of)
    hair.vertex_groups.new(name="mixamorig:Head").add(range(len(hair.data.vertices)), 1.0, "REPLACE")
    return hair


# --- UVs and joining ----------------------------------------------------------------

def island_scale(obj, factor: float) -> None:
    """Gives the UVs the size the faces have in the world, times `factor`."""
    mesh = obj.data
    layer = mesh.uv_layers["UVMap"].data
    area_3d = sum(p.area for p in mesh.polygons)
    area_uv = 0.0
    for p in mesh.polygons:
        points = [layer[i].uv for i in p.loop_indices]
        area_uv += abs(sum(a.x * b.y - b.x * a.y for a, b in zip(points, points[1:] + points[:1]))) / 2
    ratio = math.sqrt(area_3d / max(area_uv, 1e-9)) * factor
    for item in layer:
        item.uv = item.uv * ratio


def pack(objects: list, margin: float = 0.004) -> None:
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in objects)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=margin, margin_method="FRACTION", shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")


def join(objects: list, name: str) -> bpy.types.Object:
    for obj in bpy.context.scene.objects:
        obj.select_set(obj in objects)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    objects[0].name = name
    objects[0].data.name = name
    return objects[0]


def dress(obj, mat) -> None:
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.material_index = 0


def clear_layers(obj) -> None:
    """Only one UV map and no helper data goes into the game."""
    for layer in [l for l in obj.data.uv_layers if l.name != "UVMap"]:
        obj.data.uv_layers.remove(layer)
    for name in [a.name for a in obj.data.attributes if a.domain == "POINT" and a.data_type == "FLOAT" and not a.is_required]:
        obj.data.attributes.remove(obj.data.attributes[name])


# --- Bones ---------------------------------------------------------------------------

CAPE_ROWS: int = 4


def add_cape_bones(rig, cape) -> None:
    """Three chains down the cape; Godot swings them with SpringBoneSimulator3D."""
    coords = [v.co for v in cape.data.vertices]
    top, low = 1.62, min(c.z for c in coords) + 0.12
    spine = 'mixamorig:Spine2'

    def on_cape(x: float, z: float) -> Vector:
        near = sorted(coords, key=lambda c: abs(c.x - x) + abs(c.z - z) * 1.0)[:8]
        return Vector((x, sum(c.y for c in near) / 8, z))
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    chains = {}
    for name, side in (("L", 1.0), ("C", 0.0), ("R", -1.0)):
        points = []
        for i in range(CAPE_ROWS + 1):
            t = i / CAPE_ROWS
            points.append(on_cape(side * (0.15 + 0.09 * t), top + (low - top) * t))
        previous = rig.data.edit_bones[spine]
        for i in range(CAPE_ROWS):
            bone = rig.data.edit_bones.new("Cape%s%d" % (name, i + 1))
            bone.head, bone.tail = points[i], points[i + 1]
            bone.parent = previous
            bone.use_connect = i > 0
            previous = bone
        chains[name] = points
    bpy.ops.object.mode_set(mode="OBJECT")

    cape.vertex_groups.clear()
    groups = {spine: cape.vertex_groups.new(name=spine)}
    for name in chains:
        for i in range(CAPE_ROWS):
            key = "Cape%s%d" % (name, i + 1)
            groups[key] = cape.vertex_groups.new(name=key)
    for v in cape.data.vertices:
        t = (top - v.co.z) / (top - low)
        half = 0.15 + 0.09 * max(0.0, min(1.0, t))
        s = max(-1.0, min(1.0, v.co.x / half))
        sides = {"L": max(0.0, s), "R": max(0.0, -s), "C": 1.0 - abs(s)}
        along = max(0.0, min(CAPE_ROWS - 0.001, t * CAPE_ROWS)) - 0.5
        first = math.floor(along)
        blend = along - first
        rows = {}
        for index, part in ((first, 1.0 - blend), (first + 1, blend)):
            key = max(-1, min(CAPE_ROWS - 1, index))
            rows[key] = rows.get(key, 0.0) + part
        fixed = 1.0 if t < 0.0 else 0.0
        for side, a in sides.items():
            for row, b in rows.items():
                w = a * b
                if w <= 0.001:
                    continue
                key = spine if fixed or row < 0 else "Cape%s%d" % (side, row + 1)
                groups[key].add([v.index], w, "ADD")


def bind(obj, rig) -> None:
    obj.parent = rig
    obj.matrix_parent_inverse = Matrix.Identity(4)
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    obj.modifiers.new("Armature", "ARMATURE").object = rig


def export(rig, meshes: list, path: str) -> None:
    for obj in bpy.context.scene.objects:
        obj.hide_viewport = False
        obj.hide_set(False)
        obj.select_set(obj is rig or obj in meshes)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_apply=False, export_animations=False, export_skins=True,
                              export_tangents=False, export_def_bones=False, export_image_format="AUTO",
                              export_all_influences=False)
