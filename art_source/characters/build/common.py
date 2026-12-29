"""Shared helpers for building the characters with Blender (bpy) and MPFB."""
import math
import os

import bpy
import addon_utils  # comes with bpy, so it has to follow it
from mathutils import Vector

HERE: str = os.path.dirname(os.path.abspath(__file__))
OUT: str = os.path.dirname(HERE)


def start() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("bl_ext.user_default.mpfb", default_set=True)


def make_human(macro: dict, targets: dict, height: float) -> bpy.types.Object:
    """A MakeHuman body with the given macro values and face/body targets,
    scaled so that the skin (not the helper geometry) is `height` metres tall."""
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    human = HumanService.create_human(macro_detail_dict=macro)
    root = LocationService.get_mpfb_data("targets")
    for name, weight in targets.items():
        folder, target = name.split("/")
        sides = [target] if not target.startswith("*") else ["l" + target[1:], "r" + target[1:]]
        for side in sides:
            path = os.path.join(root, folder, side + ".target.gz")
            if not os.path.exists(path):
                raise FileNotFoundError(path)
            TargetService.load_target(human, path, weight=weight)
    TargetService.bake_targets(human)
    body = human.vertex_groups["body"].index
    zs = [v.co.z for v in human.data.vertices if any(g.group == body for g in v.groups)]
    scale = height / (max(zs) - min(zs))
    low = min(zs)
    for v in human.data.vertices:
        v.co.z -= low
        v.co *= scale
    human.data.update()
    return human


def material(name: str, color, roughness: float = 0.9, metallic: float = 0.0) -> bpy.types.Material:
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def setup_studio(samples: int = 24) -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("Studio")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.30, 0.32, 0.36, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    for name, loc, energy, size, color in (
        ("Key", (-2.2, -3.2, 3.4), 260, 1.6, (1, 0.93, 0.82)),
        ("Rim", (2.6, 2.6, 3.0), 320, 1.2, (0.75, 0.85, 1)),
        ("Fill", (3.0, -2.6, 1.4), 60, 2.5, (0.85, 0.9, 1)),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy, data.size, data.color = energy, size, color
        light = bpy.data.objects.new(name, data)
        scene.collection.objects.link(light)
        light.location = loc
        light.rotation_euler = (Vector((0, 0, 1.1)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def shoot(path: str, target, distance: float, yaw: float, pitch: float = 5.0,
          size=(500, 900), lens: float = 70.0) -> None:
    """Renders one still. yaw 0 = from the front (the model looks along -Y)."""
    scene = bpy.context.scene
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        scene.collection.objects.link(cam)
    cam.data.lens = lens
    scene.camera = cam
    y, p = math.radians(yaw), math.radians(pitch)
    offset = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p))) * distance
    cam.location = Vector(target) + offset
    cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
