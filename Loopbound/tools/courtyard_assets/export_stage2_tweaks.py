import os
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from courtyard_lib import clear_scene, export_glb
from build_group2_west_shelter import build_iron_brazier
from build_group5_ground_wall_rocks import build_cliff_rock_kit


def main():
    # 1. 仅重新导出微调后的高细分悬崖峭壁巨岩
    clear_scene()
    rocks = build_cliff_rock_kit()
    export_glb(rocks, "env_cliff_rock_kit.glb")

    # 2. 仅重新导出微调后的焦黑炭块火盆
    clear_scene()
    brazier = build_iron_brazier()
    export_glb(brazier, "prop_iron_brazier.glb")


if __name__ == "__main__":
    main()
