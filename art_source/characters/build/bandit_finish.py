"""Bandit: colours, bake and export. Usage: bandit_finish.py shape.blend out_folder"""
import sys

from finish import *
from hero_finish import build

HAIR = (0.030, 0.019, 0.012)
SKIN = (0.300, 0.165, 0.105)


def main(shape: str, folder: str) -> None:
    start()
    bpy.ops.wm.open_mainfile(filepath=shape)
    wool = paint.cloth("Wool", (0.050, 0.047, 0.030), (0.085, 0.076, 0.048), 0.86, 1.2, 1.3,
                       patches=((0.10, 0.80, 0.045, 0.045, True, (0.090, 0.045, 0.026)),))
    shirt = paint.cloth("ShirtWool", (0.105, 0.080, 0.055), (0.070, 0.054, 0.038), 0.0, 1.0, 1.4)
    hose = paint.cloth("HoseWool", (0.036, 0.031, 0.027), (0.060, 0.050, 0.041), 0.55, 1.0)
    hood = paint.cloth("HoodWool", (0.026, 0.024, 0.017), (0.050, 0.045, 0.032), 0.0, 1.3, 1.2)
    jerkin = paint.leather("Jerkin", (0.045, 0.024, 0.014), (0.105, 0.060, 0.034))
    strap = paint.leather("Strap", (0.028, 0.016, 0.010), (0.075, 0.042, 0.024))
    boot = paint.leather("Boot", (0.034, 0.021, 0.014), (0.080, 0.050, 0.031), 0.22)
    iron = paint.metal("Iron", (0.24, 0.21, 0.18), 0.8)
    cord = paint.cloth("Cord", (0.15, 0.12, 0.08), (0.10, 0.08, 0.05), 0.0)
    wardrobe = {"Vest": jerkin, "TunicSkirt": wool, "Shirt": shirt, "Hose": hose, "Shoes": boot, "Hood": hood,
                "Mantle": hood, "Cowl": hood, "Bracers": jerkin, "Belt": strap, "StrapEnd": strap, "Buckle": iron,
                "Laces": cord, "Cordl": strap, "Cordr": strap}
    build(shape, folder, "bandit", wardrobe, SKIN, HAIR,
          dict(count=260, length=0.028, seed=11, beard=950), beard=1.0, neck_z=1.47, wrist=0.93,
          source=bpy.data.objects["Form"], detail={"Hose": 0.8, "Shoes": 0.8, "Buckle": 1.6, "Laces": 0.6, "Hood": 1.1},
          size=2048, skin_size=1024, with_cape=False)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
