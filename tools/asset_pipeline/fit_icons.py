"""build_weapons.py --icons가 그린 무기 옆모습에서 투명 여백을 잘라 384x168 안에 맞춘다.

python3 fit_icons.py <렌더 폴더> <내보낼 폴더(game/ui/icons)>
"""
import os
import sys

from PIL import Image

MAX_SIZE = (384, 168)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    for name in sorted(os.listdir(src)):
        if not name.endswith(".png"):
            continue
        image = Image.open(os.path.join(src, name)).convert("RGBA")
        image = image.crop(image.getchannel("A").getbbox())
        image.thumbnail(MAX_SIZE, Image.LANCZOS)
        image.save(os.path.join(dst, name))
        print(name, image.size)


main()
