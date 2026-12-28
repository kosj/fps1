"""바닥과 벽의 자국(기름, 바퀴 자국, 금, 배수구, 칠한 글자)을 코드로 그린다.

python3 tools/asset_pipeline/make_decals.py maps/props/decals.png game/ui/fonts/Anton-Regular.ttf   (numpy, scipy, Pillow)

1024x1024 RGBA, 256픽셀 칸이 가로세로 넷씩(CELLS의 순서, game/world/props.gd의 MARKS와 같다).
RGB는 자국의 색(배치할 때 색을 곱한다), A는 가리는 정도. 손실 없이 넣으므로 단수를 줄여 크기를 아낀다.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

C = 256
CELLS = ["oil", "spill", "skid", "track", "crack", "drain", "manhole", "arrow",
         "number", "hatch", "gravel", "dirt", "streak", "posters", "leak", "letter"]
rng = np.random.default_rng(77)
yy, xx = np.mgrid[0:C, 0:C] / C
cx, cy = xx - 0.5, yy - 0.5
radius = np.hypot(cx, cy)
edge = np.clip(np.minimum(np.minimum(xx, 1 - xx), np.minimum(yy, 1 - yy)) / 0.06, 0, 1)
atlas = np.zeros((C * 4, C * 4, 4))


def noise(slope, low=1.0, wide=1.0):
    fx = np.fft.fftfreq(C)[:, None] * C
    fy = np.fft.rfftfreq(C)[None, :] * C * wide
    f = np.hypot(fx, fy)
    amount = np.where(f >= low, 1.0 / np.maximum(f, 1.0) ** slope, 0.0)
    field = np.fft.irfft2(amount * np.exp(2j * np.pi * rng.random(amount.shape)), s=(C, C))
    return field.argsort(axis=None).argsort().reshape(C, C) / C / C


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def put(name, color, alpha):
    row, col = divmod(CELLS.index(name), 4)
    cell = np.zeros((C, C, 4))
    cell[..., :3] = color
    cell[..., 3] = np.clip(alpha, 0, 1) * edge
    atlas[row * C:(row + 1) * C, col * C:(col + 1) * C] = cell


def grey(value):
    return np.repeat(np.clip(value, 0, 1)[..., None], 3, -1)


def blot(reach, rough, slope=1.9):
    return step(0.0, 0.10, reach - radius - (noise(slope, 1) - 0.5) * rough)


def worn(amount=0.55):
    return 1 - step(amount, amount + 0.18, noise(1.1, 4)) * 0.85


def stencil(words, size, font_path):
    image = Image.new("L", (C * 4, C * 4), 0)
    draw = ImageDraw.Draw(image)
    draw.text((C * 2, C * 2), words, font=ImageFont.truetype(font_path, size * 4), fill=255, anchor="mm")
    return np.asarray(image.resize((C, C), Image.LANCZOS)) / 255.0


font = sys.argv[2]
# 기름 얼룩: 진한 가운데와 옅은 번짐, 튄 방울.
drops = np.zeros((C, C))
for _ in range(26):
    angle, away = rng.random() * 6.28, 0.18 + rng.random() * 0.25
    size = 0.004 + rng.random() * 0.014
    drops = np.maximum(drops, step(0, 0.006, size - np.hypot(cx - np.cos(angle) * away, cy - np.sin(angle) * away)))
put("oil", grey(0.10 + 0.05 * noise(2, 1)), np.maximum(blot(0.24, 0.26) * 0.85, np.maximum(blot(0.36, 0.3) * 0.42, drops * 0.8)))
put("spill", grey(0.20 + 0.1 * noise(1.6, 2)), blot(0.36, 0.42, 1.6) * (0.35 + 0.35 * noise(1.5, 2)))
# 미끄러진 바퀴 자국 두 줄(세로).
marks = np.zeros((C, C))
for at in (0.27, 0.73):
    bend = at + 0.03 * np.sin(yy * 3 + at * 9)
    marks = np.maximum(marks, step(0.0, 0.02, 0.065 - np.abs(xx - bend)) * (0.55 + 0.45 * step(0.3, 0.7, noise(0.9, 3, 0.05))))
put("skid", grey(np.full((C, C), 0.09)), marks * step(0, 0.25, yy) * step(0, 0.4, 1 - yy) * 0.8)
tread = (np.sin((yy * 34 + np.abs(((xx * 2) % 1) - 0.5) * 5) * 2 * np.pi) > -0.1) * 1.0
lanes = np.maximum(step(0, 0.02, 0.085 - np.abs(xx - 0.25)), step(0, 0.02, 0.085 - np.abs(xx - 0.75)))
put("track", grey(0.16 + 0.05 * noise(1.5, 2)), gaussian_filter(tread * lanes, 0.8) * step(0.25, 0.6, noise(1.4, 2)) * 0.6
    * step(0, 0.2, yy) * step(0, 0.2, 1 - yy))
# 금: 가지 치는 꺾은선.
crack = Image.new("L", (C * 3, C * 3), 0)
draw = ImageDraw.Draw(crack)


def branch(x, y, angle, length, width):
    for _ in range(int(length)):
        nx, ny = x + np.cos(angle) * 20, y + np.sin(angle) * 20
        draw.line((x, y, nx, ny), fill=255, width=max(int(width), 1))
        x, y = nx, ny
        angle += rng.normal(0, 0.26) + (0.75 - angle) * 0.06
        width *= 0.965
        if rng.random() < 0.16 and width > 1.6:
            branch(x, y, angle + rng.choice([-1, 1]) * (0.6 + rng.random() * 0.6), length * 0.5, width * 0.6)


branch(70, 60, 0.75, 44, 6.5)
lines = np.asarray(crack.resize((C, C), Image.LANCZOS)) / 255.0
put("crack", grey(np.full((C, C), 0.10)), np.maximum(lines * 0.9, gaussian_filter(lines, 3) * 0.5))
# 배수구 뚜껑(세로로 긴 홈)과 둥근 맨홀.
frame = step(0, 0.01, 0.42 - np.maximum(np.abs(cx), np.abs(cy)))
inner = step(0, 0.01, 0.36 - np.maximum(np.abs(cx), np.abs(cy)))
slots = (np.abs(((xx * 11) % 1) - 0.5) < 0.24) * (np.abs(((yy * 3) % 1) - 0.5) < 0.42)
put("drain", grey((0.42 - 0.12 * inner + 0.12 * noise(1.4, 3)) * (1 - 0.88 * slots * inner)), np.maximum(frame, 0.0))
lid = step(0, 0.01, 0.42 - radius)
rim = step(0, 0.008, 0.018 - np.abs(radius - 0.37))
studs = (((xx * 16) % 1 - 0.5) ** 2 + ((yy * 16) % 1 - 0.5) ** 2 < 0.10) * (radius < 0.33)
put("manhole", grey(0.36 + 0.10 * studs - 0.24 * rim + 0.12 * noise(1.4, 3)), lid)
# 바닥에 칠한 표시.
head = step(0, 0.01, 0.30 - np.abs(cx) - (yy - 0.10) * -1.0 - 0.30) * (yy > 0.10) * (yy < 0.42)
arrow = np.maximum((np.abs(cx) < (yy - 0.10) * 0.85) * (yy > 0.10) * (yy < 0.44), (np.abs(cx) < 0.085) * (yy >= 0.44) * (yy < 0.90))
put("arrow", grey(0.86 + 0.1 * noise(1.5, 2)), gaussian_filter(arrow * 1.0, 0.7) * worn())
put("number", grey(0.86 + 0.1 * noise(1.5, 2)), stencil("07", 190, font) * worn())
bars = (((xx + yy) * 5) % 1 < 0.42) * 1.0
border = 1 - step(0, 0.01, 0.42 - np.maximum(np.abs(cx), np.abs(cy)))
box = step(0, 0.01, 0.46 - np.maximum(np.abs(cx), np.abs(cy)))
put("hatch", grey(0.86 + 0.1 * noise(1.5, 2)), gaussian_filter(np.maximum(bars, border) * box, 0.7) * worn(0.5))
# 흩어진 자갈과 흙.
stones = np.zeros((C, C))
shade = np.zeros((C, C))
for _ in range(420):
    angle, away = rng.random() * 6.28, abs(rng.normal(0, 0.19))
    size = 0.003 + rng.random() ** 2 * 0.012
    dx, dy = cx - np.cos(angle) * away, cy - np.sin(angle) * away
    spot = step(0, 0.004, size - np.hypot(dx, dy * 1.3))
    light = 0.5 + rng.random() * 0.3 + np.clip(-(dx + dy) / size, -1, 1) * 0.18
    shade = np.where(spot > 0.3, light, shade)
    stones = np.maximum(stones, spot)
soil = blot(0.34, 0.5) * 0.4 * noise(1.2, 3)
put("gravel", grey(np.where(stones > 0.3, shade, 0.42)), np.maximum(stones * 0.95, soil))
put("dirt", grey(0.45 + 0.25 * noise(1.4, 2)), step(0.0, 0.32, 0.42 - radius - (noise(1.8, 1) - 0.5) * 0.4) * (0.45 + 0.5 * noise(1.3, 2)))
# 벽: 녹물, 물 샌 자국, 붙여 둔 종이.
fall = noise(1.0, 2, 1.0)
runs = np.repeat(gaussian_filter(rng.random(C), 2.2)[None, :], C, 0)
runs = step(0.50, 0.60, runs) * step(-0.05, 0.4, runs * 1.5 - yy * (0.75 + 0.4 * noise(2, 1)))
put("streak", np.stack([np.full((C, C), 0.44), np.full((C, C), 0.27), np.full((C, C), 0.17)], -1), runs * (0.5 + 0.4 * fall) * step(0, 0.2, 1 - yy))
put("leak", grey(np.full((C, C), 0.16)), step(0.0, 0.35, 0.34 - np.abs(cx + (noise(2.2, 1) - 0.5) * 0.2) * (0.8 + yy * 0.5)) * step(0, 0.6, 1.05 - yy) * 0.55)
paper = np.zeros((C, C))
tone = np.full((C, C), 0.8)
for x0, y0, w, h, turn in ((0.10, 0.08, 0.34, 0.44, 0.03), (0.50, 0.14, 0.36, 0.30, -0.05), (0.18, 0.58, 0.30, 0.34, -0.03), (0.56, 0.52, 0.30, 0.40, 0.04)):
    px = (xx - x0) + (yy - y0) * turn
    py = (yy - y0) - (xx - x0) * turn
    sheet = (px > 0) * (px < w) * (py > 0) * (py < h) * 1.0
    tear = step(0.12, 0.2, np.hypot(px - w, py - h) + (noise(1.4, 3) - 0.5) * 0.12)
    sheet *= tear
    text = (np.abs(((py / h) * 11) % 1 - 0.5) < 0.2) * (px > w * 0.12) * (px < w * (0.6 + 0.28 * np.sin(np.floor(py / h * 11) * 7.7))) * (py > h * 0.3) * (py < h * 0.9)
    title = (px > w * 0.12) * (px < w * 0.88) * (py > h * 0.10) * (py < h * 0.22)
    tone = np.where(sheet > 0, 0.80 - 0.5 * text - 0.55 * title, tone)
    paper = np.maximum(paper, sheet)
put("posters", np.stack([tone, tone * 0.96, tone * 0.86], -1) * (0.85 + 0.15 * noise(1.5, 2))[..., None], paper)
put("letter", grey(0.86 + 0.1 * noise(1.5, 2)), stencil("B", 210, font) * worn())

levels = 31
image = np.round(np.clip(atlas, 0, 1) * levels) / levels
image[image[..., 3] == 0] = 0
Image.fromarray((image * 255).astype(np.uint8), "RGBA").save(sys.argv[1], optimize=True)
