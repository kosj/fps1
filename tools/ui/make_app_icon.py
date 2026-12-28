"""앱 아이콘(브라우저 탭, 홈 화면)을 그린다: 어두운 판 위의 호박색 강철 빔(로고의 첫 글자 I).

치수는 game/ui/wordmark.gd의 BEAM과 같다. 네 배로 그려 줄인다.

    python3 tools/ui/make_app_icon.py game/ui/icons/app_icon.png [한 변의 픽셀]
"""

import sys

from PIL import Image, ImageDraw

BEAM = (0.45, 0.15, 0.19, 0.045)
INK = (14, 16, 20, 255)
ACCENT = (245, 181, 61, 255)
OVERSAMPLE = 4


def beam(tall: float, left: float, top: float) -> list:
    wide, flange, web, fillet = (tall * part for part in BEAM)
    inner = (wide - web) / 2
    outer = inner + web
    points = [
        (0, 0), (wide, 0), (wide, flange), (outer + fillet, flange), (outer, flange + fillet),
        (outer, tall - flange - fillet), (outer + fillet, tall - flange), (wide, tall - flange),
        (wide, tall), (0, tall), (0, tall - flange), (inner - fillet, tall - flange),
        (inner, tall - flange - fillet), (inner, flange + fillet), (inner - fillet, flange), (0, flange),
    ]
    return [(left + x, top + y) for x, y in points]


def main() -> None:
    side = int(sys.argv[2]) if len(sys.argv) > 2 else 256
    big = side * OVERSAMPLE
    cut = big * 0.2
    image = Image.new("RGBA", (big, big), INK)
    draw = ImageDraw.Draw(image)
    # 홈 화면이 모서리를 둥글게 잘라도 남도록 빔은 가운데 62 %에만 둔다.
    draw.polygon([(big, big - cut), (big, big), (big - cut, big)], fill=ACCENT)
    tall = big * 0.62
    draw.polygon(beam(tall, (big - tall * BEAM[0]) / 2, (big - tall) / 2), fill=ACCENT)
    image.resize((side, side), Image.LANCZOS).save(sys.argv[1], optimize=True)


if __name__ == "__main__":
    main()
