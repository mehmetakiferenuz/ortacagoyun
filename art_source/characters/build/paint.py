"""Procedural materials and the bake that turns them into game textures."""
import os

import bpy
import numpy as np


class Nodes:
    """Small helper to write node trees as expressions."""

    def __init__(self, name: str) -> None:
        self.mat = bpy.data.materials.new(name)
        self.mat.use_nodes = True
        self.mat.use_fake_user = True  # MPFB throws away unused materials
        self.tree = self.mat.node_tree
        self.bsdf = self.tree.nodes["Principled BSDF"]
        self.output = self.tree.nodes["Material Output"]
        self.position = self.add("ShaderNodeTexCoord").outputs["Object"]
        self.x, self.y, self.z = self.add("ShaderNodeSeparateXYZ", {0: self.position}).outputs

    def add(self, kind: str, inputs=None, **settings):
        node = self.tree.nodes.new(kind)
        for key, value in settings.items():
            setattr(node, key, value)
        for key, value in (inputs or {}).items():
            self.plug(node.inputs[key], value)
        return node

    def plug(self, socket, value) -> None:
        if isinstance(value, bpy.types.NodeSocket):
            self.tree.links.new(value, socket)
        elif isinstance(value, tuple) and len(value) == 3 and socket.type == "RGBA":
            socket.default_value = (*value, 1.0)
        else:
            socket.default_value = value

    def math(self, operation: str, a, b=0.0, c=0.0, clamp: bool = False):
        return self.add("ShaderNodeMath", {0: a, 1: b, 2: c}, operation=operation, use_clamp=clamp).outputs[0]

    def noise(self, scale: float, detail: float = 4.0, rough: float = 0.55, stretch=(1.0, 1.0, 1.0), warp: float = 0.0):
        at = self.add("ShaderNodeMapping", {0: self.position, 3: stretch}).outputs[0]
        return self.add("ShaderNodeTexNoise", {"Vector": at, "Scale": scale, "Detail": detail,
                                               "Roughness": rough, "Distortion": warp}).outputs[0]

    def cells(self, scale: float, feature: str = "F1"):
        return self.add("ShaderNodeTexVoronoi", {"Vector": self.position, "Scale": scale}, feature=feature).outputs[0]

    def ramp(self, value, low: float, high: float):
        """0 below `low`, 1 above `high`, smooth between (low may be the larger one)."""
        flip = low > high
        a, b = (high, low) if flip else (low, high)
        out = self.add("ShaderNodeMapRange", {0: value, 1: a, 2: b, 3: 1.0 if flip else 0.0, 4: 0.0 if flip else 1.0},
                       interpolation_type="SMOOTHSTEP").outputs[0]
        return out

    def mix(self, amount, a, b, blend: str = "MIX"):
        node = self.add("ShaderNodeMix", data_type="RGBA", blend_type=blend, clamp_factor=True)
        self.plug(node.inputs[0], amount)
        self.plug(node.inputs[6], a)
        self.plug(node.inputs[7], b)
        return node.outputs[2]

    def attribute(self, name: str):
        return self.add("ShaderNodeAttribute", attribute_name=name).outputs["Fac"]

    def finish(self, color, rough, height, strength: float, distance: float = 0.004, metal=0.0):
        bump = self.add("ShaderNodeBump", {"Strength": strength, "Distance": distance, "Height": height}).outputs[0]
        self.plug(self.bsdf.inputs["Base Color"], color)
        self.plug(self.bsdf.inputs["Roughness"], rough)
        self.plug(self.bsdf.inputs["Metallic"], metal)
        self.plug(self.bsdf.inputs["Normal"], bump)
        # what the bake of colour and of roughness/metal reads
        packed = self.add("ShaderNodeCombineColor", {0: 1.0, 1: rough, 2: metal}).outputs[0]
        self.color_glow = self.add("ShaderNodeEmission", {0: color}, name="ColorGlow")
        self.packed_glow = self.add("ShaderNodeEmission", {0: packed}, name="PackedGlow")
        return self.mat


def cloth(name: str, color, faded, mud_height: float = 0.0, coarse: float = 1.0, wear: float = 1.0,
          patches=(), mud=(0.050, 0.036, 0.024)):
    n = Nodes(name)
    blotch = n.noise(5.0, 5.0, 0.6)
    fibre = n.noise(170.0, 3.0, 0.7, (1.0, 1.0, 0.35))
    across = n.noise(170.0, 2.0, 0.7, (0.35, 0.35, 1.0))
    weave = n.math("MULTIPLY", n.math("ADD", fibre, across), 0.5)
    col = n.mix(n.ramp(blotch, 0.40, 0.68), color, faded)
    col = n.mix(n.math("MULTIPLY", n.ramp(n.noise(14.0, 6.0, 0.7), 0.56, 0.72), 0.55 * wear), col,
                tuple(c * 0.45 for c in color))
    height = weave
    for cx, cz, half_w, half_h, front, patch_color in patches:
        wob = n.math("MULTIPLY", n.math("SUBTRACT", n.noise(18.0, 2.0), 0.5), 0.03)
        dx = n.math("SUBTRACT", n.math("ABSOLUTE", n.math("ADD", n.math("SUBTRACT", n.x, cx), wob)), half_w)
        dz = n.math("SUBTRACT", n.math("ABSOLUTE", n.math("ADD", n.math("SUBTRACT", n.z, cz), wob)), half_h)
        edge = n.math("MAXIMUM", dx, dz)
        side = n.ramp(n.y, 0.02, 0.0) if front else n.ramp(n.y, 0.0, 0.02)
        inside = n.math("MULTIPLY", n.ramp(edge, 0.002, -0.002), side)
        dash = n.ramp(n.math("SINE", n.math("MULTIPLY", n.math("ADD", n.x, n.z), 420.0)), -0.1, 0.3)
        seam = n.math("MULTIPLY", n.math("MULTIPLY", n.ramp(n.math("ABSOLUTE", n.math("ADD", edge, 0.007)), 0.0035, 0.0015), dash), side)
        shade = n.mix(n.ramp(blotch, 0.4, 0.7), patch_color, tuple(c * 1.5 for c in patch_color))
        col = n.mix(inside, col, shade)
        col = n.mix(seam, col, (0.20, 0.16, 0.10))
        height = n.math("ADD", height, n.math("MULTIPLY", inside, 0.5))
        height = n.math("ADD", height, n.math("MULTIPLY", seam, 0.5))
    if mud_height > 0.0:
        splash = n.math("ADD", n.z, n.math("MULTIPLY", n.math("SUBTRACT", n.noise(16.0, 6.0, 0.65), 0.5), 0.55))
        dirt = n.math("MULTIPLY", n.ramp(splash, mud_height, mud_height - 0.28), 0.85)
        col = n.mix(dirt, col, mud)
    col = n.mix(0.5, col, n.mix(weave, (0.55, 0.55, 0.55), (1.35, 1.35, 1.35)), "MULTIPLY")
    rough = n.math("ADD", 0.86, n.math("MULTIPLY", weave, 0.12))
    return n.finish(col, rough, height, 0.55 * coarse, 0.0035)


def leather(name: str, color, worn, mud_height: float = 0.0):
    n = Nodes(name)
    grain = n.cells(210.0, "DISTANCE_TO_EDGE")
    crease = n.noise(26.0, 6.0, 0.7, warp=1.2)
    scuff = n.ramp(n.noise(11.0, 7.0, 0.7), 0.52, 0.72)
    col = n.mix(scuff, color, worn)
    col = n.mix(n.ramp(crease, 0.48, 0.40), col, tuple(c * 0.35 for c in color))
    if mud_height > 0.0:
        splash = n.math("ADD", n.z, n.math("MULTIPLY", n.math("SUBTRACT", n.noise(20.0, 6.0), 0.5), 0.25))
        col = n.mix(n.math("MULTIPLY", n.ramp(splash, mud_height, mud_height - 0.12), 0.9), col, (0.050, 0.036, 0.024))
    height = n.math("ADD", n.math("MULTIPLY", n.ramp(grain, 0.0, 0.12), 0.35), crease)
    rough = n.math("ADD", 0.52, n.math("MULTIPLY", scuff, 0.25))
    return n.finish(col, rough, height, 0.5, 0.003)


def metal(name: str, color, rust: float = 0.3, rough: float = 0.42):
    n = Nodes(name)
    spots = n.ramp(n.noise(22.0, 8.0, 0.7), 0.70 - 0.25 * rust, 0.82 - 0.2 * rust)
    scratch = n.noise(60.0, 4.0, 0.7, (1.0, 1.0, 0.06))
    col = n.mix(spots, n.mix(scratch, tuple(c * 0.7 for c in color), tuple(min(c * 1.25, 1.0) for c in color)), (0.10, 0.045, 0.02))
    rg = n.math("ADD", n.math("MULTIPLY", spots, 0.4), n.math("ADD", rough - 0.1, n.math("MULTIPLY", scratch, 0.22)))
    return n.finish(col, rg, n.math("ADD", n.noise(35.0, 5.0, 0.65), n.math("MULTIPLY", scratch, 0.25)), 0.25, 0.003,
                    n.math("SUBTRACT", 1.0, n.math("MULTIPLY", spots, 0.85)))


def skin(name: str, color, blood=(0.32, 0.085, 0.055), hair=(0.020, 0.014, 0.010), dirt: float = 0.5):
    """Uses the vertex masks written by finish.py."""
    n = Nodes(name)
    pores = n.cells(620.0)
    fine = n.noise(260.0, 3.0, 0.6)
    broad = n.noise(20.0, 5.0, 0.6)
    col = n.mix(n.ramp(broad, 0.35, 0.7), tuple(c * 0.82 for c in color), tuple(c * 1.14 for c in color))
    col = n.mix(n.math("MULTIPLY", n.attribute("flush"), 0.34), col, blood)
    col = n.mix(n.math("MULTIPLY", n.attribute("lips"), 0.45), col, (0.20, 0.060, 0.045))
    freckle = n.ramp(n.noise(120.0, 2.0, 0.5), 0.66, 0.74)
    col = n.mix(n.math("MULTIPLY", freckle, 0.22), col, tuple(c * 0.5 for c in color))
    # stubble: a grey shadow plus single short hairs
    beard = n.attribute("stubble")
    dots = n.ramp(n.cells(760.0), 0.42, 0.22)
    col = n.mix(n.math("MULTIPLY", beard, 0.74), col, tuple(h * 1.9 for h in hair))
    col = n.mix(n.math("MULTIPLY", n.math("MULTIPLY", beard, dots), 0.75), col, hair)
    grown = n.math("MULTIPLY", n.attribute("hair"), n.math("ADD", 0.80, n.math("MULTIPLY", fine, 0.35)), clamp=True)
    col = n.mix(grown, col, hair)
    col = n.mix(n.attribute("brow"), col, hair)
    col = n.mix(n.math("MULTIPLY", n.attribute("lid"), 0.85), col, (0.020, 0.010, 0.008))
    col = n.mix(n.math("MULTIPLY", n.attribute("socket"), 0.45), col, (0.085, 0.040, 0.030))
    grime = n.math("MULTIPLY", n.ramp(n.noise(9.0, 7.0, 0.7), 0.50, 0.70), dirt * 0.55)
    col = n.mix(grime, col, (0.060, 0.038, 0.026))
    col = n.mix(n.math("MULTIPLY", n.attribute("nail"), 0.5), col, (0.24, 0.14, 0.10))
    height = n.math("ADD", n.math("MULTIPLY", pores, 0.5), fine)
    rough = n.math("ADD", 0.46, n.math("MULTIPLY", broad, 0.22))
    rough = n.math("ADD", rough, n.math("MULTIPLY", n.attribute("hair"), 0.4))
    return n.finish(col, rough, height, 0.22, 0.0016)


# --- Baking --------------------------------------------------------------------

def new_image(name: str, size: int, color: bool, fill=(0.0, 0.0, 0.0, 1.0)):
    image = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
    image.colorspace_settings.name = "sRGB" if color else "Non-Color"
    image.generated_color = fill
    return image


def _aim(obj, image) -> None:
    for slot in obj.material_slots:
        tree = slot.material.node_tree
        node = tree.nodes.get("BakeTarget") or tree.nodes.new("ShaderNodeTexImage")
        node.name = "BakeTarget"
        node.image = image
        tree.nodes.active = node


def _glow(obj, which) -> None:
    """Shows colour or roughness/metal as plain light, or the normal material."""
    for slot in obj.material_slots:
        tree = slot.material.node_tree
        source = tree.nodes[which] if which else tree.nodes["Principled BSDF"]
        tree.links.new(source.outputs[0], tree.nodes["Material Output"].inputs[0])


def bake_pair(low, high, images: dict, samples: int = 2, reach: float = 0.02, margin: int = 12) -> None:
    """Bakes colour, normal and roughness/metal of `high` (or of `low` itself) onto `low`."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    source = high or low
    for obj in scene.objects:
        obj.select_set(False)
        obj.hide_render = obj not in (low, source)
    low.select_set(True)
    source.select_set(True)
    bpy.context.view_layer.objects.active = low
    options = dict(use_clear=False, margin=margin, margin_type="ADJACENT_FACES")
    if high is not None:
        options.update(use_selected_to_active=True, cage_extrusion=reach, max_ray_distance=reach * 2.2)
    for key, which, kind in (("color", "ColorGlow", "EMIT"), ("packed", "PackedGlow", "EMIT"), ("normal", None, "NORMAL")):
        _aim(low, images[key])
        _glow(source, which)
        bpy.ops.object.bake(type=kind, **options)
    _glow(source, None)


def bake_shade(low, others: list, image, samples: int = 24, distance: float = 0.25) -> None:
    """Ambient occlusion of the dressed character onto one mesh."""
    scene = bpy.context.scene
    scene.cycles.samples = samples
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.light_settings.distance = distance
    for obj in scene.objects:
        obj.select_set(False)
        obj.hide_render = obj is not low and obj not in others
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    _aim(low, image)
    bpy.ops.object.bake(type="AO", use_clear=False, margin=12, margin_type="ADJACENT_FACES")


def pixels(image) -> np.ndarray:
    data = np.empty(image.size[0] * image.size[1] * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    return data.reshape(image.size[1], image.size[0], 4)


def save_maps(images: dict, folder: str, prefix: str, shade_in_color: float = 0.45) -> dict:
    """Writes JPGs: colour (slightly darkened in the creases), normal and
    occlusion/roughness/metallic packed as glTF wants them."""
    from PIL import Image
    shade = pixels(images["shade"])[..., 0] if "shade" in images else None
    paths = {}
    for key in ("color", "normal", "packed"):
        data = pixels(images[key])[::-1, :, :3].copy()
        if shade is not None:
            s = shade[::-1]
            if key == "color":
                data *= (1.0 - shade_in_color + shade_in_color * s)[..., None]
            elif key == "packed":
                data[..., 0] = s
        paths[key] = os.path.join(folder, "%s_%s.jpg" % (prefix, key))
        Image.fromarray((np.clip(data, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(paths[key], quality=94, subsampling=0)
    return paths


def game_material(name: str, paths: dict, double_sided: bool = False) -> bpy.types.Material:
    """Plain textured material the glTF exporter understands."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = not double_sided
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]

    def texture(path: str, color: bool):
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(path)
        node.image.colorspace_settings.name = "sRGB" if color else "Non-Color"
        return node
    tree.links.new(texture(paths["color"], True).outputs[0], bsdf.inputs["Base Color"])
    split = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(texture(paths["packed"], False).outputs[0], split.inputs[0])
    tree.links.new(split.outputs[1], bsdf.inputs["Roughness"])
    tree.links.new(split.outputs[2], bsdf.inputs["Metallic"])
    normal = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(texture(paths["normal"], False).outputs[0], normal.inputs["Color"])
    tree.links.new(normal.outputs[0], bsdf.inputs["Normal"])
    return mat
