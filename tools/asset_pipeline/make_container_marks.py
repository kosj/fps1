"""컨테이너에 스텐실로 찍은 글자와 표시(maps/props/container_marks.png)를 그린다.

python3 tools/asset_pipeline/make_container_marks.py maps/props/container_marks.png game/ui/fonts   (numpy, Pillow)

1024x768 RGBA. 칸의 자리는 CELLS이고 game/world/container_marks.gd의 CELLS와 같다. RGB는 밝기(배치할 때 색을
곱한다. 경고 표지와 무게 표는 제 색이 있다), A는 칠이 남은 정도. 회사 이름과 번호는 지어낸 것이다.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from make_grunge import even
from make_grunge import noise as tile_noise

W, H = 1024, 768
CELLS = {
    "logo_0": (0, 0, 512, 128), "logo_1": (512, 0, 448, 128),
    "logo_2": (0, 128, 512, 128), "logo_3": (512, 128, 512, 128),
    # 번호는 회사의 네 글자와 두 자리 숫자 셋을 이어 찍는다. 그래서 컨테이너마다 다른 번호가 나온다.
    **{f"pair_{i}": (i * 64, 256, 64, 64) for i in range(16)},
    **{f"type_{i}": (i * 128, 320, 128, 64) for i in range(8)},
    **{f"owner_{i}": (i * 102, 384, 102, 64) for i in range(5)},
    "logo_4": (0, 448, 512, 64),
    **{f"num_{i}": (512 + i % 5 * 102, 384 + i // 5 * 192, 102, 192) for i in range(10)},
    "plate": (0, 512, 192, 256), "caution": (192, 512, 192, 192),
    "hole": (384, 512, 128, 96), "stripes": (384, 608, 128, 64), "vent": (384, 672, 128, 96),
    "paint": (964, 4, 56, 120), "volt": (192, 704, 64, 64), "gauge": (256, 704, 64, 64), "label": (320, 704, 64, 64),
}
LOGOS = ["EASTLINE", "KORVANT", "TAVRO LINE", "SUNDRA"]
WORDMARK = "NORDHAVN BULK"
OWNERS = ["EASU", "KVTU", "TVLU", "SDRU", "NHBU"]
PAIRS = ["20", "48", "17", "77", "13", "04", "31", "60", "59", "82", "29", "95", "63", "06", "71", "38"]
TYPES = ["22G1", "45G1", "42G1", "22U1", "45R1", "22G1", "42G1", "45G1"]
CHECKS = "30857261"
OVER = 3
rng = np.random.default_rng(91)
fonts = sys.argv[2]


def face(name, size):
    return ImageFont.truetype(f"{fonts}/{name}.ttf", size * OVER)


def sheet(w, h):
    image = Image.new("RGBA", (w * OVER, h * OVER), (255, 255, 255, 0))
    return image, ImageDraw.Draw(image)


def words(draw, at, text, font, fill=(235, 235, 235, 255), anchor="mm"):
    draw.text((at[0] * OVER, at[1] * OVER), text, font=font, fill=fill, anchor=anchor)


def block(draw, x, y, w, h, fill):
    draw.rectangle([x * OVER, y * OVER, (x + w) * OVER - 1, (y + h) * OVER - 1], fill=fill)


WHITE = (235, 235, 235, 255)
page = Image.new("RGBA", (W, H), (255, 255, 255, 0))


def put(name, image):
    x, y, w, h = CELLS[name]
    page.paste(image.resize((w, h), Image.LANCZOS), (x, y))


for index, name in enumerate(LOGOS):
    image, draw = sheet(512, 128)
    mark = 118
    if index == 0:      # 물결 두 줄
        for row in range(3):
            block(draw, 14, 26 + row * 28, 84 - row * 18, 16, WHITE)
    elif index == 1:    # 마름모
        draw.polygon([(56 * OVER, 14 * OVER), (104 * OVER, 64 * OVER), (56 * OVER, 114 * OVER), (8 * OVER, 64 * OVER)], fill=WHITE)
        draw.polygon([(56 * OVER, 42 * OVER), (78 * OVER, 64 * OVER), (56 * OVER, 86 * OVER), (34 * OVER, 64 * OVER)], fill=(0, 0, 0, 0))
    elif index == 2:    # 화살촉
        draw.polygon([(10 * OVER, 20 * OVER), (62 * OVER, 20 * OVER), (104 * OVER, 64 * OVER), (62 * OVER, 108 * OVER), (10 * OVER, 108 * OVER), (52 * OVER, 64 * OVER)], fill=WHITE)
    else:               # 해
        draw.ellipse([16 * OVER, 24 * OVER, 96 * OVER, 104 * OVER], fill=WHITE)
        for row in range(3):
            block(draw, 10, 70 + row * 13, 92, 5, (0, 0, 0, 0))
    size = 100
    font = face("Anton-Regular", size)
    while draw.textlength(name, font=font) > (512 - mark - 10) * OVER:
        size -= 2
        font = face("Anton-Regular", size)
    words(draw, (mark, 62), name, font, WHITE, "lm")
    # 이름이 짧은 회사의 칸은 좁다. 남은 자리에 다른 칸(paint)이 있다.
    put(f"logo_{index}", image.crop((0, 0, CELLS[f"logo_{index}"][2] * OVER, 128 * OVER)))

# 그림이 없는 이름만의 회사. 칸이 낮고 길다.
image, draw = sheet(512, 64)
size = 62
while draw.textlength(WORDMARK, font=face("Anton-Regular", size)) > 496 * OVER:
    size -= 1
words(draw, (256, 31), WORDMARK, face("Anton-Regular", size))
put("logo_4", image)

for index, pair in enumerate(PAIRS):
    image, draw = sheet(64, 64)
    words(draw, (32, 32), pair, face("RobotoCondensed-Bold", 56))
    put(f"pair_{index}", image)

for index, kind in enumerate(TYPES):
    image, draw = sheet(128, 64)
    words(draw, (78, 32), kind, face("RobotoCondensed-Bold", 35), WHITE, "rm")
    # 확인 숫자는 네모 안에 적는다.
    draw.rectangle([87 * OVER, 8 * OVER, 124 * OVER, 56 * OVER], outline=WHITE, width=3 * OVER)
    words(draw, (105, 32), CHECKS[index], face("RobotoCondensed-Bold", 38))
    put(f"type_{index}", image)

for index, owner in enumerate(OWNERS):
    image, draw = sheet(102, 64)
    words(draw, (97, 32), owner, face("RobotoCondensed-Bold", 42), WHITE, "rm")
    put(f"owner_{index}", image)

for index in range(10):
    image, draw = sheet(102, 192)
    words(draw, (51, 92), str(index), face("Anton-Regular", 160), WHITE)
    # 스텐실의 다리: 글자를 가로지르는 가는 틈.
    block(draw, 0, 92, 102, 5, (0, 0, 0, 0))
    put(f"num_{index}", image)

image, draw = sheet(192, 256)
rows = [("MAX. GR.", "30,480 KG"), ("", "67,200 LB"), ("TARE", "2,230 KG"), ("", "4,920 LB"), ("NET", "28,250 KG"),
        ("", "62,280 LB"), ("CU. CAP.", "33.2 CU.M"), ("", "1,172 CU.FT")]
for index, (left, right) in enumerate(rows):
    y = 20 + index * 30
    words(draw, (6, y), left, face("RobotoCondensed-Bold", 21), WHITE, "lm")
    words(draw, (186, y), right, face("RobotoCondensed-Bold", 21), WHITE, "rm")
put("plate", image)

image, draw = sheet(192, 192)
YELLOW, BLACK = (226, 178, 40, 255), (24, 22, 20, 255)
block(draw, 6, 6, 180, 180, BLACK)
block(draw, 10, 10, 172, 172, YELLOW)
draw.polygon([(96 * OVER, 22 * OVER), (150 * OVER, 112 * OVER), (42 * OVER, 112 * OVER)], fill=BLACK)
draw.polygon([(96 * OVER, 40 * OVER), (135 * OVER, 104 * OVER), (57 * OVER, 104 * OVER)], fill=YELLOW)
words(draw, (96, 82), "!", face("Anton-Regular", 50), BLACK)
words(draw, (96, 132), "CAUTION", face("RobotoCondensed-Bold", 32), BLACK)
words(draw, (96, 162), "2.6 M HIGH", face("RobotoCondensed-Bold", 26), BLACK)
put("caution", image)

image, draw = sheet(128, 96)
draw.rounded_rectangle([14 * OVER, 18 * OVER, 114 * OVER, 78 * OVER], radius=30 * OVER, fill=(120, 116, 110, 255))
draw.rounded_rectangle([20 * OVER, 24 * OVER, 110 * OVER, 76 * OVER], radius=26 * OVER, fill=(16, 15, 14, 255))
put("hole", image)

image, draw = sheet(128, 64)
block(draw, 0, 4, 128, 56, YELLOW)
for step in range(-1, 6):
    x = step * 28
    draw.polygon([((x + 18) * OVER, 4 * OVER), ((x + 32) * OVER, 4 * OVER), ((x + 14) * OVER, 60 * OVER), (x * OVER, 60 * OVER)], fill=BLACK)
put("stripes", image)

image, draw = sheet(128, 96)
draw.rounded_rectangle([8 * OVER, 10 * OVER, 120 * OVER, 86 * OVER], radius=6 * OVER, fill=(150, 150, 146, 255))
for row in range(5):
    block(draw, 18, 20 + row * 13, 92, 6, (28, 27, 26, 255))
put("vent", image)

# 바닥의 통로 선에 쓰는 민무늬 칠
image, draw = sheet(56, 120)
block(draw, 0, 0, 56, 120, WHITE)
put("paint", image)

# 배전반의 표지: 고압 경고, 계기, 명판
image, draw = sheet(64, 64)
draw.polygon([(32 * OVER, 3 * OVER), (62 * OVER, 58 * OVER), (2 * OVER, 58 * OVER)], fill=BLACK)
draw.polygon([(32 * OVER, 11 * OVER), (55 * OVER, 54 * OVER), (9 * OVER, 54 * OVER)], fill=YELLOW)
draw.polygon([(35 * OVER, 20 * OVER), (24 * OVER, 38 * OVER), (31 * OVER, 38 * OVER), (27 * OVER, 51 * OVER),
              (41 * OVER, 33 * OVER), (33 * OVER, 33 * OVER), (39 * OVER, 20 * OVER)], fill=BLACK)
put("volt", image)

image, draw = sheet(64, 64)
draw.ellipse([2 * OVER, 2 * OVER, 62 * OVER, 62 * OVER], fill=(58, 60, 60, 255))
draw.ellipse([6 * OVER, 6 * OVER, 58 * OVER, 58 * OVER], fill=(196, 194, 182, 255))
for index in range(11):
    angle = np.radians(220 - index * 26)
    long = 9 if index % 5 == 0 else 5
    ends = [(32 + r * np.cos(angle), 32 - r * np.sin(angle)) for r in (23, 23 - long)]
    draw.line([(x * OVER, y * OVER) for x, y in ends], fill=(180, 40, 30, 255) if index > 8 else BLACK, width=2 * OVER)
draw.line([(28 * OVER, 38 * OVER), (45 * OVER, 17 * OVER)], fill=BLACK, width=2 * OVER)
draw.ellipse([28 * OVER, 28 * OVER, 36 * OVER, 36 * OVER], fill=BLACK)
put("gauge", image)

image, draw = sheet(64, 64)
block(draw, 2, 10, 60, 44, (150, 152, 150, 255))
block(draw, 5, 13, 54, 9, (40, 44, 48, 255))
for row in range(4):
    block(draw, 7, 27 + row * 6, [44, 50, 32, 46][row], 2, (52, 54, 56, 255))
put("label", image)

atlas = np.asarray(page).astype(np.float32) / 255
# 닳은 칠: 넓게 바랜 자리와, 띄엄띄엄 떨어져 나간 조각. 구멍과 통풍구는 물건이라 닳지 않는다.
def wide(field):
    big = Image.fromarray((field * 65535).astype(np.uint16).astype(np.int32), "I")
    return np.asarray(big.resize((W, W), Image.BICUBIC)).astype(np.float32)[:H] / 65535


field = wide(even(tile_noise(rng, 5, 130, 1.15)))
broad = wide(even(tile_noise(rng, 2, 14, 2.0)))


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


wear = step(0.06, 0.14, field + 0.18 * (broad - 0.35)) * (0.80 + 0.20 * broad)
for name in ("hole", "vent", "volt", "gauge", "label"):
    x, y, w, h = CELLS[name]
    wear[y:y + h, x:x + w] = 1.0
out = atlas.copy()
out[..., 3] *= wear
levels = 25
out = np.round(np.clip(out, 0, 1) * levels) / levels
out[out[..., 3] == 0] = (1, 1, 1, 0)
Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(sys.argv[1], optimize=True)
