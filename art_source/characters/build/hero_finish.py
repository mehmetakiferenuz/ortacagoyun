"""Hero: colours, bake and export. Usage: hero_finish.py shape.blend out_folder"""
import sys

from finish import *

HAIR = (0.024, 0.016, 0.011)
SKIN = (0.205, 0.103, 0.057)


def materials() -> dict:
    wool = paint.cloth("Wool", (0.092, 0.056, 0.031), (0.145, 0.096, 0.058), 0.86, 1.2,
                       patches=((0.13, 1.33, 0.050, 0.060, True, (0.045, 0.042, 0.032)),
                                (-0.12, 0.86, 0.055, 0.050, True, (0.105, 0.050, 0.028)),
                                (-0.08, 1.38, 0.060, 0.070, False, (0.060, 0.050, 0.036))))
    linen = paint.cloth("Linen", (0.33, 0.27, 0.185), (0.23, 0.175, 0.11), 0.0, 0.8, 1.2)
    rags = paint.cloth("Rags", (0.21, 0.165, 0.110), (0.135, 0.100, 0.064), 0.36, 1.4, 1.4)
    hose = paint.cloth("HoseWool", (0.040, 0.034, 0.030), (0.066, 0.056, 0.046), 0.62, 1.0)
    cape = paint.cloth("CapeWool", (0.030, 0.034, 0.030), (0.058, 0.060, 0.050), 0.78, 1.3, 1.2)
    strap = paint.leather("Strap", (0.050, 0.025, 0.014), (0.120, 0.066, 0.036))
    boot = paint.leather("Boot", (0.052, 0.030, 0.018), (0.105, 0.064, 0.038), 0.13)
    iron = paint.metal("Iron", (0.30, 0.28, 0.26), 0.45)
    return {"TunicTop": wool, "TunicSkirt": wool, "Shirt": linen, "Hose": hose, "Wrapl": rags, "Wrapr": rags,
            "Cordl": strap, "Cordr": strap, "Shoes": boot, "Belt": strap, "StrapEnd": strap, "Pouch": boot,
            "Buckle": iron, "Cape": cape, "Cowl": cape}


def main(shape: str, folder: str) -> None:
    start()
    bpy.ops.wm.open_mainfile(filepath=shape)
    objects = bpy.data.objects
    build(shape, folder, "hero", materials(), SKIN, HAIR,
          dict(count=1150, length=0.030, seed=5), beard=1.0, neck_z=1.60, wrist=0.90,
          source=objects["Form"], detail={"Cape": 0.75, "Hose": 0.8, "Shoes": 0.9, "Belt": 1.3, "Buckle": 1.6})


def build(shape, folder, name, wardrobe, skin_color, hair_color, hair_options, beard, neck_z, wrist, source,
          detail, size: int = 2048, skin_size: int = 2048, with_cape: bool = True) -> None:
    objects = bpy.data.objects
    human, skin, rig = objects["Human"], objects["Skin"], objects["Armature"]
    os.makedirs(folder, exist_ok=True)

    # --- head and hands
    eyes = add_eyes(human)
    face = Face(human, skin, eyes)
    paint_face(skin, face, beard)
    shoulder, hand = landmark(human, "l-shoulder"), landmark(human, "l-hand")
    wrist_x = shoulder.x + (hand.x - shoulder.x) * wrist
    keep_visible_skin(skin, face, neck_z, wrist_x)
    hair = grow_hair(skin, face, **hair_options)
    dress(skin, paint.skin("SkinPaint", skin_color, hair=hair_color))
    # the head gets most of the skin texture
    for item, poly_center in ((skin, None),):
        island_scale(item, 1.0)
    enlarge_head(skin, face, 1.7)
    pack([skin])

    # --- clothes
    worn = [objects[k] for k in wardrobe]
    for obj in worn:
        dress(obj, wardrobe[obj.name])
        high = objects.get(obj.name + "High")
        if high is not None:
            dress(high, wardrobe[obj.name])
            high.data.shade_smooth()
        if obj.name not in ("Hose", "TunicTop", "TunicSkirt", "Shirt", "Shoes", "Vest", "Bracers"):
            g.copy_weights(obj, source)
        island_scale(obj, detail.get(obj.name, 1.0))
    pack(worn)

    images = {k: paint.new_image("Cloth" + k, size, k == "color", (0.5, 0.5, 1, 1) if k == "normal" else (0, 0, 0, 1))
              for k in ("color", "normal", "packed", "shade")}
    for obj in worn:
        paint.bake_pair(obj, objects.get(obj.name + "High"), images)
    for obj in worn:
        paint.bake_shade(obj, [o for o in worn if with_cape is False or o.name != "Cape" or obj.name == "Cape"] + [skin], images["shade"])
    cloth_mat = paint.game_material(name + "_cloth", paint.save_maps(images, folder, name + "_cloth"), True)

    images = {k: paint.new_image("Skin" + k, skin_size, k == "color", (0.5, 0.5, 1, 1) if k == "normal" else (0, 0, 0, 1))
              for k in ("color", "normal", "packed", "shade")}
    paint.bake_pair(skin, None, images)
    paint.bake_shade(skin, [o for o in worn if o.name != "Cape"], images["shade"], 32, 0.10)
    skin_mat = paint.game_material(name + "_skin", paint.save_maps(images, folder, name + "_skin", 0.6))

    # --- put together
    for obj in worn:
        dress(obj, cloth_mat)
    dress(skin, skin_mat)
    dress(hair, hair_material(name, folder, hair_color))
    dress(eyes, eye_material(name, folder))
    parts = [o for o in worn if not (with_cape and o.name == "Cape")]
    for obj in parts + [skin]:
        g.only_bones(obj)
        clear_layers(obj)
    for obj in (hair, eyes):
        clear_layers(obj)
    body = join(parts + [skin, eyes, hair], name.capitalize())
    meshes = [body]
    if with_cape:
        cape = objects["Cape"]
        clear_layers(cape)
        add_cape_bones(rig, cape)
        g.only_bones(cape)
        meshes.append(cape)
    for obj in meshes:
        bind(obj, rig)
    for obj in list(objects):
        if obj not in meshes and obj is not rig:
            bpy.data.objects.remove(obj)
    bpy.ops.outliner.orphans_purge(do_recursive=True)
    for obj in meshes:
        print(obj.name, "triangles", sum(len(p.vertices) - 2 for p in obj.data.polygons), [m.name for m in obj.data.materials])
    export(rig, meshes, os.path.join(folder, name + ".glb"))
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, name + ".blend"), compress=True)


def enlarge_head(skin, face, factor: float) -> None:
    layer = skin.data.uv_layers["UVMap"].data
    for p in skin.data.polygons:
        if p.center.z > face.chin - 0.30 * face.unit and abs(p.center.x) < 0.3:
            for i in p.loop_indices:
                layer[i].uv = layer[i].uv * factor + Vector((50.0, 0.0))


def hair_material(name: str, folder: str, color) -> bpy.types.Material:
    mat = bpy.data.materials.new(name + "_hair")
    mat.use_nodes = True
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(hair_texture(os.path.join(folder, name + "_hair.png"), color))
    clip = tree.nodes.new("ShaderNodeMath")
    clip.operation = "ROUND"
    tree.links.new(node.outputs[0], bsdf.inputs["Base Color"])
    tree.links.new(node.outputs[1], clip.inputs[0])
    tree.links.new(clip.outputs[0], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.8
    bsdf.inputs["Specular IOR Level"].default_value = 0.2
    mat.use_backface_culling = False
    return mat


def eye_material(name: str, folder: str) -> bpy.types.Material:
    from PIL import Image, ImageEnhance
    path = os.path.join(folder, name + "_eyes.png")
    picture = Image.open(os.path.join(EYE_FOLDER, "materials", "brown_eye.png")).convert("RGB").resize((256, 256), Image.LANCZOS)
    picture = ImageEnhance.Color(ImageEnhance.Brightness(picture).enhance(0.80)).enhance(0.75)
    picture.save(path)
    mat = bpy.data.materials.new(name + "_eyes")
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(path)
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(node.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.12
    mat.use_backface_culling = True
    return mat


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
