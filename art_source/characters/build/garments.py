"""Clothes cut from MakeHuman's helper geometry and draped with cloth simulation.

Every simulated garment exists twice: `high` keeps the simulated folds and is only
used for baking, `low` is what the game gets (the same cloth with fewer faces)."""
import math

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree


def in_group(obj, name) -> set:
    index = obj.vertex_groups[name].index
    return {v.index for v in obj.data.vertices if any(g.group == index for g in v.groups)}


def cut(human, name: str, group: str, keep) -> bpy.types.Object:
    """Copies the faces of `group` for which keep(face centre) holds into a new object.
    Bone weights and UVs come along."""
    obj = human.copy()
    obj.data = human.data.copy()
    obj.name = name
    obj.modifiers.clear()
    bpy.context.scene.collection.objects.link(obj)
    members = in_group(human, group)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = [f for f in bm.faces if not all(v.index in members for v in f.verts) or not keep(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    return obj


def move(obj, function) -> None:
    """function(position, normal) -> new position, for every vertex."""
    obj.data.update()
    normals = [n.vector.copy() for n in obj.data.vertex_normals]
    for v, n in zip(obj.data.vertices, normals):
        v.co = function(v.co.copy(), n)
    obj.data.update()


def subdivide(obj, levels: int) -> None:
    if levels <= 0:
        return
    apply(obj, obj.modifiers.new("Sub", "SUBSURF"), levels=levels, render_levels=levels, boundary_smooth="PRESERVE_CORNERS")


def apply(obj, modifier, **settings) -> None:
    for key, value in settings.items():
        setattr(modifier, key, value)
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def pin(obj, weight) -> None:
    """weight(position) -> 0..1: how firmly the cloth is held there."""
    group = obj.vertex_groups.get("Pin") or obj.vertex_groups.new(name="Pin")
    for v in obj.data.vertices:
        group.add([v.index], max(0.0, min(1.0, weight(v.co))), "REPLACE")


def drape(obj, colliders: list, frames: int, shrink: float = -0.05, stiffness: float = 12.0,
          bending: float = 0.6, mass: float = 0.25, thickness: float = 0.004, gravity: float = 1.0) -> None:
    """Runs a cloth simulation and freezes its last frame into the mesh."""
    scene = bpy.context.scene
    for collider in colliders:
        if collider.modifiers.get("Collision") is None:
            collider.modifiers.new("Collision", "COLLISION")
        collider.collision.thickness_outer = 0.003
        collider.collision.cloth_friction = 12.0
    cloth = obj.modifiers.new("Cloth", "CLOTH")
    s = cloth.settings
    s.quality = 7
    s.mass = mass
    s.tension_stiffness = s.compression_stiffness = stiffness
    s.shear_stiffness = stiffness * 0.4
    s.bending_stiffness = bending
    s.shrink_min = s.shrink_max = shrink  # negative: more cloth than body, so it folds
    s.vertex_group_mass = "Pin"
    s.pin_stiffness = 1.0
    s.effector_weights.gravity = gravity
    s.air_damping = 2.0
    cloth.collision_settings.distance_min = thickness
    cloth.collision_settings.collision_quality = 3
    cloth.collision_settings.use_self_collision = False
    cloth.point_cache.frame_start, cloth.point_cache.frame_end = 1, frames
    scene.frame_start, scene.frame_end = 1, frames
    for frame in range(1, frames + 1):
        scene.frame_set(frame)
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    coords = [v.co.copy() for v in evaluated.data.vertices]
    obj.modifiers.remove(cloth)
    for v, co in zip(obj.data.vertices, coords):
        v.co = co
    obj.data.update()
    for collider in colliders:
        collider.modifiers.remove(collider.modifiers["Collision"])
    scene.frame_set(1)


def low_from_high(high, base, name: str):
    """`base` is the mesh `high` was subdivided from: its vertices come first in
    `high`, so the draped shape carries straight over to it."""
    low = base
    low.name = name
    for v in low.data.vertices:
        v.co = high.data.vertices[v.index].co
    low.data.update()
    return low


def push_out(obj, bodies: list, gap, rounds: int = 2) -> None:
    """Moves vertices that ended up inside (or too close to) other meshes outwards.
    gap: metres, or a function of the position."""
    room = gap if callable(gap) else lambda c: gap
    graph = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(b, graph) for b in bodies]
    for _ in range(rounds):
        for v in obj.data.vertices:
            for tree in trees:
                hit, normal, _, distance = tree.find_nearest(v.co, 0.08)
                if hit is None:
                    continue
                side = (v.co - hit).dot(normal)
                wanted = room(v.co)
                if side < wanted:
                    v.co += normal * (wanted - side)
    obj.data.update()


def smooth(obj, factor: float, rounds: int, keep=None) -> None:
    neighbours = [[] for _ in obj.data.vertices]
    for e in obj.data.edges:
        a, b = e.vertices
        neighbours[a].append(b)
        neighbours[b].append(a)
    for _ in range(rounds):
        old = [v.co.copy() for v in obj.data.vertices]
        for v in obj.data.vertices:
            if not neighbours[v.index] or (keep is not None and keep(old[v.index])):
                continue
            mean = sum((old[i] for i in neighbours[v.index]), Vector()) / len(neighbours[v.index])
            v.co = old[v.index].lerp(mean, factor)
    obj.data.update()


def solidify(obj, thickness: float) -> None:
    apply(obj, obj.modifiers.new("Thick", "SOLIDIFY"), thickness=thickness, offset=-1.0, use_rim=True, use_rim_only=True)


def link(name: str, bm) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def grid(name: str, columns: int, rows: int, place) -> bpy.types.Object:
    """A sheet with UVs; place(u, v) -> position with u, v in 0..1."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    points = [[bm.verts.new(place(c / columns, r / rows)) for c in range(columns + 1)] for r in range(rows + 1)]
    for r in range(rows):
        for c in range(columns):
            face = bm.faces.new((points[r][c], points[r + 1][c], points[r + 1][c + 1], points[r][c + 1]))
            for loop, (cc, rr) in zip(face.loops, ((c, r), (c, r + 1), (c + 1, r + 1), (c + 1, r))):
                loop[uv].uv = (cc / columns, 1.0 - rr / rows)
    return link(name, bm)


def ring_profile(target_objects: list, z: float, segments: int, gap: float, centre=(0.0, 0.0),
                 tilt: float = 0.0, reach: float = 0.5) -> list:
    """Points around a body at height z, `gap` outside its surface."""
    graph = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, graph) for o in target_objects]
    radii = []
    for i in range(segments):
        a = math.tau * i / segments
        d = Vector((math.cos(a), math.sin(a), 0.0))
        best = 0.0
        for tree in trees:
            origin = Vector((centre[0], centre[1], z + tilt * math.sin(a))) + d * reach
            hit = tree.ray_cast(origin, -d, reach)[0]
            if hit is not None:
                best = max(best, (hit - Vector((centre[0], centre[1], hit.z))).length)
        radii.append(best)
    known = [r for r in radii if r > 0.0]
    fallback = sum(known) / max(len(known), 1)
    radii = [r if r > 0.0 else fallback for r in radii]
    return [Vector((centre[0] + math.cos(math.tau * i / segments) * (r + gap),
                    centre[1] + math.sin(math.tau * i / segments) * (r + gap),
                    z + tilt * math.sin(math.tau * i / segments))) for i, r in enumerate(radii)]


def band(name: str, targets: list, z: float, width: float, thickness: float, segments: int,
         gap: float = 0.002, centre=(0.0, 0.0), tilt: float = 0.0, reach: float = 0.5) -> bpy.types.Object:
    """A closed strap (belt, cuff) around a body part, with a slightly domed outside."""
    rows = [(-0.5, 0.0), (-0.42, 1.0), (0.42, 1.0), (0.5, 0.0)]
    rings = []
    for offset, out in rows:
        rings.append(ring_profile(targets, z + offset * width, segments, gap + thickness * out, centre, tilt, reach))
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    verts = [[bm.verts.new(p) for p in ring] for ring in rings]
    for r in range(len(rows) - 1):
        for i in range(segments):
            j = (i + 1) % segments
            face = bm.faces.new((verts[r][i], verts[r][j], verts[r + 1][j], verts[r + 1][i]))
            for loop, (u, w) in zip(face.loops, ((i, r), (i + 1, r), (i + 1, r + 1), (i, r + 1))):
                loop[uv].uv = (u / segments, 0.08 * w / 3)
    return link(name, bm)


def wrap(name: str, targets: list, axis, z_from: float, z_to: float, turns: float, width: float,
         thickness: float, segments: int = 18, seed: int = 0, reach: float = 0.22) -> bpy.types.Object:
    """A long strip of cloth wound around a limb. axis(z) -> (x, y) of the limb there."""
    graph = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(o, graph) for o in targets]
    steps = int(turns * segments)
    rows = [(-0.5, 0.0), (-0.4, 1.0), (0.0, 1.15), (0.4, 1.0), (0.5, 0.0)]

    def surface(angle: float, z: float) -> float:
        cx, cy = axis(z)
        d = Vector((math.cos(angle), math.sin(angle), 0.0))
        best = 0.0
        for tree in trees:
            hit = tree.ray_cast(Vector((cx, cy, z)) + d * reach, -d, reach)[0]
            if hit is not None:
                best = max(best, (hit - Vector((cx, cy, z))).length)
        return best

    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    lines = []
    for s in range(steps + 1):
        t = s / steps
        angle = math.tau * turns * t
        wobble = noise.noise(Vector((t * turns * 2.3, seed * 7.1, 0.0)))
        z_mid = z_from + (z_to - z_from) * t + wobble * width * 0.16
        w = width * (1.0 + 0.18 * noise.noise(Vector((t * turns * 3.1, seed * 3.7, 5.0))))
        line = []
        for offset, out in rows:
            z = z_mid + offset * w
            radius = max(surface(angle, z), 0.02)
            # every turn lies a little over the one below it
            lap = 0.0035 * (0.5 - offset)
            radius += 0.002 + thickness * out + lap
            cx, cy = axis(z)
            line.append(bm.verts.new((cx + math.cos(angle) * radius, cy + math.sin(angle) * radius, z)))
        lines.append(line)
    for s in range(steps):
        for r in range(len(rows) - 1):
            face = bm.faces.new((lines[s][r], lines[s + 1][r], lines[s + 1][r + 1], lines[s][r + 1]))
            for loop, (u, v) in zip(face.loops, ((s, r), (s + 1, r), (s + 1, r + 1), (s, r + 1))):
                loop[uv].uv = (u / segments * 0.5, v / 4 * 0.07)
    return link(name, bm)


def copy_weights(obj, source) -> None:
    """Bone weights from the nearest spot on `source`."""
    obj.vertex_groups.clear()
    for group in source.vertex_groups:
        if group.name.startswith("mixamorig:"):
            obj.vertex_groups.new(name=group.name)
    modifier = obj.modifiers.new("Weights", "DATA_TRANSFER")
    modifier.object = source
    modifier.use_vert_data = True
    modifier.data_types_verts = {"VGROUP_WEIGHTS"}
    modifier.vert_mapping = "POLYINTERP_NEAREST"
    modifier.layers_vgroup_select_src = "ALL"
    modifier.layers_vgroup_select_dst = "NAME"
    apply(obj, modifier)


def only_bones(obj, limit: int = 4) -> None:
    """Drops every group that is not a bone and makes each vertex's weights sum to 1."""
    for group in list(obj.vertex_groups):
        if not group.name.startswith(("mixamorig:", "Cape")):
            obj.vertex_groups.remove(group)
    names = {g.index: g for g in obj.vertex_groups}
    for v in obj.data.vertices:
        weights = sorted(((g.weight, g.group) for g in v.groups if g.weight > 0.001), reverse=True)
        total = sum(w for w, _ in weights[:limit])
        for rank, (w, index) in enumerate(weights):
            if rank < limit and total > 0.0:
                names[index].add([v.index], w / total, "REPLACE")
            else:
                names[index].remove([v.index])
