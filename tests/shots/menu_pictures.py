#!/usr/bin/env python3
"""메뉴와 불러오는 화면에 쓰는 맵 사진을 만든다: views.tscn --menu로 찍은 1280x720 렌더를 줄여
game/ui/maps/<맵>.jpg(480x270)로 저장하고, --backdrop으로 고른 맵은 backdrop.jpg(1280x720)로도 저장한다.

    for map in depot compound outpost harbor refinery; do
      godot --rendering-driver opengl3 --resolution 1280x720 res://tests/shots/views.tscn -- \\
        --map=$map --menu --out=/tmp/menu
    done
    python3 tests/shots/menu_pictures.py /tmp/menu game/ui/maps --backdrop refinery
"""

import argparse
import pathlib

from PIL import Image

MAPS = ["depot", "compound", "outpost", "harbor", "refinery"]
THUMB = (480, 270)
BACKDROP = (1280, 720)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("shots", type=pathlib.Path)
    parser.add_argument("out", type=pathlib.Path)
    parser.add_argument("--backdrop", choices=MAPS, default="refinery")
    args = parser.parse_args()
    for name in MAPS:
        shot = Image.open(args.shots / f"{name}_0.png").convert("RGB")
        shot.resize(THUMB, Image.LANCZOS).save(args.out / f"{name}.jpg", quality=82, optimize=True)
        if name == args.backdrop:
            shot.resize(BACKDROP, Image.LANCZOS).save(
                args.out / "backdrop.jpg", quality=78, optimize=True, progressive=False
            )


if __name__ == "__main__":
    main()
