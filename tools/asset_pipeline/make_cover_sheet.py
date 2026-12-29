"""엄폐물(나무 궤짝, 드럼통, 컨테이너의 틀과 문 쇠붙이)이 함께 쓰는 시트를 그린다.

python3 tools/asset_pipeline/make_cover_sheet.py maps/textures maps/props/cover   (numpy, scipy, Pillow)

나무는 Poly Haven의 CC0 사진(dark_planks, plywood)에서 결과 옹이만 가져와 널마다 다른 나무색을 입히고, 끝이 갈라진
자리, 톱 자국, 못과 녹물을 높이로 더한다. 쇠는 sheetkit.Coat가 층(쇠, 녹, 밑칠, 겉칠)으로 쌓는다. 모든 요철은 높이(m)
한 장에서 나와 노멀, 가림, 벗겨진 자리가 서로 맞는다. 칸은 cover_layout.py.
"""
import os
import sys

import numpy as np

from cover_layout import BOARD, BOARDS, CELLS, DENSITY
from sheetkit import (Coat, Sheet, blur, bulge, drips, even, grey, mix, normals, occlusion, photo, resize, spectral, step,
                      strokes, warp)

rng = np.random.default_rng(615)
TEXEL = 1.0 / DENSITY
textures, out = sys.argv[1], sys.argv[2]
sheet = Sheet(1024, rng)
W = 1024

# --- 널 ------------------------------------------------------------------------------------------------
planks = photo(f"{textures}/dark_planks_diff.jpg")
ply = photo(os.path.join(os.path.dirname(os.path.abspath(__file__)), "source/plywood_diff.jpg"))
plank_grey = grey(planks)
rows = blur(plank_grey.mean(1), 1.0, "wrap")
# 사진 속 널의 틈(어두운 줄) 여덟 개를 찾는다.
gaps = []
for k in range(8):
    low = int(24 + k * 128 - 28)
    band = np.arange(low, low + 60) % W
    gaps.append(band[np.argmin(rows[band])])
WOODS = [
    (0.655, 0.520, 0.365), (0.560, 0.480, 0.385), (0.615, 0.475, 0.325), (0.500, 0.455, 0.395),
    (0.690, 0.560, 0.405), (0.530, 0.430, 0.320), (0.590, 0.520, 0.430), (0.480, 0.410, 0.330),
]


def grain_of(k):
    """사진의 널 하나에서 밝기의 결(평균 1)과 색의 흔들림."""
    top = gaps[k] + 13
    rows_of = np.arange(top, top + 104) % W
    piece = np.roll(planks[rows_of], int(rng.integers(0, W)), 1)
    fine = np.roll(ply[(np.arange(104) * 2 + int(rng.integers(0, W))) % W], int(rng.integers(0, W)), 1)
    light = grey(piece)
    broad = blur(light, (60, 90), "wrap")
    detail = light / broad
    fibre = grey(fine) / blur(grey(fine), (40, 60), "wrap")
    tint = piece / light[..., None]
    tint /= tint.mean((0, 1))
    return resize(detail * fibre ** 0.8, W, BOARD), np.clip(resize(tint, W, BOARD), 0.5, 2.0)


yy, xx = np.mgrid[0:BOARD, 0:W].astype(np.float64)
for k in range(BOARDS):
    detail, tint = grain_of(k)
    broad = even(spectral(rng, (BOARD, W), 1.8, 0.3, 4, (1.0, 1.0)))
    ragged = blur(rng.normal(0, 1, W), 14, "wrap") * 14
    # 옆면: 널의 위아래 모서리가 조금 둥글고 물결친다.
    wane = 1.6 + 0.8 * np.clip(ragged, -1, 1.5)
    edge = np.minimum(yy + 0.5 - np.clip(wane, 0, 3), BOARD - 0.5 - yy - np.clip(np.roll(wane, 311), 0, 3))
    ends = np.minimum(xx + 0.5, W - 0.5 - xx)
    tip = 1.5 + 2.0 * np.abs(blur(rng.normal(0, 1, BOARD), 1.2))[:, None] * 2.4
    round_off = 1.0 - np.sqrt(np.clip(1.0 - np.clip(1.0 - np.minimum(edge, ends - tip) / 3.2, 0, 1) ** 2, 0, 1))
    height = -0.0045 * round_off
    # 결은 옅은 나이테 사이가 삭아 패인 것이다.
    worn = np.clip((detail - 1.0) * 3.2, -1.2, 1.0)
    height += worn * 0.00055
    # 끝에서 결을 따라 갈라진 틈
    split = np.zeros((BOARD, W))
    for side in (0, 1):
        for _ in range(int(rng.integers(2, 5))):
            row = rng.uniform(6, BOARD - 6)
            long = rng.uniform(26, 118)
            drift = np.cumsum(rng.normal(0, 0.055, W))
            reach = xx if side == 0 else W - 1 - xx
            path = row + drift[np.clip(reach.astype(int), 0, W - 1)]
            open_by = np.clip(1.0 - reach / long, 0, 1) ** 0.8 * rng.uniform(0.7, 1.5)
            split = np.maximum(split, np.clip(open_by - np.abs(yy - path) + 0.35, 0, 1) * (reach < long))
    for _ in range(int(rng.integers(1, 4))):  # 가운데의 마른 금
        cx, row, long = rng.uniform(200, 820), rng.uniform(8, BOARD - 8), rng.uniform(30, 110)
        path = row + np.interp(xx[0], np.linspace(0, W, 60), np.cumsum(rng.normal(0, 0.5, 60)))
        open_by = np.clip(1.0 - np.abs(xx - cx) / long, 0, 1) ** 0.6 * 0.8
        split = np.maximum(split, np.clip(open_by - np.abs(yy - path[None, :]) + 0.2, 0, 1) * (open_by > 0))
    height -= split * 0.0040
    # 톱 자국: 비스듬한 잔 물결. 널 절반에만.
    if k % 2:
        height += np.sin((xx + yy * 0.25) * 0.72 + 2.0 * broad) * 0.00006 * step(0.4, 0.7, broad)
    color = np.ones((BOARD, W, 3)) * np.array(WOODS[k])
    color *= tint ** 1.2
    color *= (np.clip(detail, 0.35, 1.5) ** 1.35)[..., None]
    color *= (0.84 + 0.30 * broad)[..., None]
    # 닳은 모서리는 밝고 거칠다. 틈과 끝은 때가 낀다.
    lip = np.clip(1.0 - np.abs(np.minimum(edge, ends - tip) - 3.0) / 2.6, 0, 1)
    color = mix(color, np.array(WOODS[k]) * 1.22, lip * 0.40 * step(0.3, 0.8, even(spectral(rng, (BOARD, W), 1.0, 1, 30))))
    color *= (1.0 - 0.86 * split)[..., None]
    outside = np.clip(-np.minimum(edge, ends - tip) / 1.2 + 0.6, 0, 1)
    color = mix(color, (0.055, 0.045, 0.038), outside)
    height -= outside * 0.004
    soot = step(0.55, 0.95, 1.0 - np.minimum(ends, 160) / 160 + 0.35 * (broad - 0.5)) * 0.28
    color *= (1.0 - soot)[..., None]
    metal = np.zeros((BOARD, W))
    rough = 0.86 - 0.10 * lip + 0.08 * (broad - 0.5)
    tinted = np.ones((BOARD, W))
    # 못: 양 끝에 둘씩. 머리는 조금 박혀 있고 아래로 녹물이 번진다.
    for cx in (17 + rng.uniform(-2, 3), W - 17 + rng.uniform(-3, 2)):
        for cy in (BOARD * 0.28, BOARD * 0.72):
            away = np.hypot(xx - cx + rng.uniform(-1, 1), yy - cy - rng.uniform(-2, 2))
            bleed = np.exp(-(np.hypot((xx - cx) * 0.55, yy - cy) / 5.5) ** 2) * 0.7
            color = mix(color, (0.17, 0.095, 0.06), bleed)
            dent = np.exp(-(away / 3.6) ** 2)
            height -= dent * 0.0012
            head = np.clip(2.5 - away, 0, 1)
            color = mix(color, (0.31, 0.27, 0.245), head)
            height += head * 0.0011
            rough += (0.62 - rough) * head
            metal = np.maximum(metal, head * 0.6)
            tinted = np.minimum(tinted, 1.0 - np.maximum(head, bleed * 0.8))
    shade = occlusion(height, TEXEL, reach=(2, 4, 8), depth=1.3)
    sheet.put(CELLS[f"board_{k}"], color * (0.3 + 0.7 * shade)[..., None], tinted,
              normals(height, TEXEL, strength=1.0), rough, metal)

# --- 드럼통 옆면: 말아 접은 위아래 테, 굴림 띠 둘, 잔 주름, 용접선, 우그러진 자리 ----------------------------------
x, y, w, h = CELLS["drum"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
v = (yy + 0.5) / h * 0.88  # 위에서 잰 거리(m)
height = np.zeros((h, w))
for at, wide, tall in ((0.30, 0.020, 0.011), (0.58, 0.020, 0.011)):
    height += tall * np.exp(-((v - at) / wide) ** 2) - 0.0035 * np.exp(-((np.abs(v - at) - 0.034) / 0.010) ** 2)
for band in (0.055, 0.085, 0.115, 0.765, 0.795, 0.825):
    height += 0.0030 * np.exp(-((v - band) / 0.008) ** 2)
for at in (0.006, 0.874):
    height += 0.008 * np.exp(-((v - at) / 0.0075) ** 2)
    height -= 0.003 * np.exp(-((v - (0.020 if at < 0.4 else 0.860)) / 0.005) ** 2)
weld = np.exp(-((xx - 402) / 2.2) ** 2) * (1 + 0.35 * np.sin(yy * 1.7))
height += weld * 0.0008 * (np.abs(v - 0.44) < 0.41)
for _ in range(9):
    cx, cy, wide = rng.uniform(0, w), rng.uniform(0.1, 0.8), rng.uniform(0.018, 0.07)
    dx = (np.abs(xx - cx + w / 2) % w - w / 2) * TEXEL
    dent = np.exp(-((dx / wide) ** 2 + ((v - cy) / (wide * rng.uniform(0.6, 1.8))) ** 2))
    height -= dent * rng.uniform(0.003, 0.010)
height += spectral(rng, (h, w), 1.8, 1, 10) * 0.0004
coat = Coat(rng, height, TEXEL, wear=0.30, rust=0.75, wrap="wrap", edge=4.0, scratches=60)
big, mid, fine = coat.fields
rust = step(0.80, 1.02, step(0.74, 0.90, v) * 0.55 + step(0.07, 0.0, v) * 0.40 + 0.55 * mid)
coat.cover(mix(np.ones((h, w, 3)) * Coat.RUST_DARK, Coat.RUST_PALE, step(0.3, 0.8, fine)), rust * 0.92, 0.92)
runs = drips(rng, (h, w), 34, 190, 2.4, starts=np.where((v < 0.03) | (np.abs(v - 0.31) < 0.012) | (np.abs(v - 0.59) < 0.012), 1.0, 0.0))
coat.cover((0.36, 0.23, 0.15), np.clip(runs * 0.5, 0, 1), 0.85)
oil = drips(rng, (h, w), 5, 300, 7.0, starts=np.where(v < 0.02, 1.0, 0.0))
coat.cover((0.055, 0.050, 0.045), np.clip(oil * 1.3, 0, 0.9), 0.30)
# 위험물 딱지와 스텐실 자리, 긁혀 해진 종이
for cx, cy, size, face, ink in ((190, 170, 40, (0.72, 0.70, 0.66), (0.50, 0.16, 0.11)), (560, 172, 34, (0.74, 0.60, 0.22), (0.09, 0.09, 0.09))):
    dx, dy = np.abs(xx - cx), np.abs(yy - cy)
    paper = np.clip(size - (dx + dy), 0, 1) * step(0.10, 0.22, mid * 0.6 + fine * 0.4)
    coat.cover(face, paper, 0.75)
    ring = np.clip(1.6 - np.abs(size - 5 - (dx + dy)), 0, 1) * paper
    flame = np.clip(size * 0.42 - np.hypot(xx - cx, (yy - cy) * 0.75), 0, 1) * paper
    coat.cover(ink, np.maximum(ring, flame), 0.75)
wash = even(spectral(rng, (h, w), 1.5, 1, 40, (0.10, 1.0)))
coat.shade(1.0 - 0.22 * step(0.55, 0.95, wash) - 0.35 * step(0.80, 0.88, v))
sheet.coat(CELLS["drum"], coat)

# --- 드럼통 뚜껑: 말린 테, 눌린 동심원, 마개 둘, 고인 자국 ------------------------------------------------------
for name, seed in (("lid_a", 1), ("lid_b", 2)):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    texel = 0.60 / w
    r = np.hypot(xx - w / 2 + 0.5, yy - h / 2 + 0.5) / (w / 2)
    height = 0.012 * np.exp(-((r - 0.965) / 0.028) ** 2) - 0.004 * step(0.90, 0.86, r) + 0.0025 * np.exp(-((r - 0.62) / 0.03) ** 2)
    angle = 0.7 + seed
    for off, size in ((0.62, 0.105), (-0.58, 0.075)):
        away = np.hypot(xx - w / 2 * (1 + off * np.cos(angle)), yy - h / 2 * (1 + off * np.sin(angle))) / (w / 2)
        height += 0.012 * step(size + 0.02, size, away) - 0.006 * step(size * 0.55, size * 0.45, away)
        height += 0.002 * np.exp(-((away - size - 0.05) / 0.015) ** 2)
    height -= 0.004 * np.exp(-(((xx - w * 0.3) / 26) ** 2 + ((yy - h * 0.62) / 18) ** 2))
    coat = Coat(rng, height, texel, wear=0.42, rust=0.85, edge=3.0, scratches=16)
    big, mid, fine = coat.fields
    pool = step(0.50, 0.68, big * 0.7 + mid * 0.3) * step(0.93, 0.86, r)
    coat.cover((0.30, 0.165, 0.10), pool * 0.75, 0.90)
    ring = np.exp(-((big * 0.7 + mid * 0.3 - 0.52) / 0.018) ** 2) * step(0.93, 0.86, r)
    coat.cover((0.56, 0.36, 0.20), ring * 0.5, 0.9)
    coat.cover((0.05, 0.045, 0.04), step(1.0, 1.015, r), 0.9)
    sheet.coat(CELLS[name], coat)


# --- 칠한 쇠 띠 ------------------------------------------------------------------------------------------
def strip(name, build, **look):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    coat = Coat(rng, build(xx, yy, w, h), TEXEL, **look)
    return coat, xx, yy


def lipped(xx, yy, w, h):
    """위아래 끝이 둥글게 꺾인 형강."""
    edge = np.minimum(yy + 0.5, h - 0.5 - yy)
    return -0.0035 * np.clip(1.0 - edge / 5.0, 0, 1) ** 2 + spectral(rng, (h, w), 1.8, 0.4, 5) * 0.00018


coat, xx, yy = strip("frame", lipped, wear=0.40, rust=0.85, edge=4.0, scratches=40)
runs = drips(rng, coat.shape, 26, 60, 2.0)
coat.cover((0.38, 0.24, 0.155), runs * 0.45, 0.88)
sheet.coat(CELLS["frame"], coat)

coat, xx, yy = strip("plate", lambda xx, yy, w, h: spectral(rng, (h, w), 1.9, 0.5, 6) * 0.0005, wear=0.36, rust=0.7, edge=5.0,
                     scratches=40, spots=0.6)
wash = even(spectral(rng, coat.shape, 1.4, 0.2, 12))
coat.cover((0.36, 0.23, 0.15), step(0.80, 0.99, wash) * 0.45, 0.85)
sheet.coat(CELLS["plate"], coat)

for name, wear, tone in (("zinc", 1, (0.52, 0.53, 0.535)), ("rust", 0, None)):
    x, y, w, h = CELLS[name]
    big, mid, fine = [even(spectral(rng, (h, w), s, lo, hi)) for s, lo, hi in ((1.8, 0.4, 8), (1.2, 2, 40), (0.6, 10, 200))]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    if tone:
        color = np.ones((h, w, 3)) * tone * (0.78 + 0.30 * big + 0.14 * fine)[..., None]
        spot = step(0.80, 0.90, mid * 0.6 + big * 0.4)
        color = mix(color, Coat.RUST_PALE * (0.8 + 0.4 * fine[..., None]), spot * 0.85)
        height = fine * 0.0001 + spot * 0.0002
        rough, metal = 0.42 + 0.22 * big + 0.35 * spot, 0.85 * (1 - spot)
    else:
        color = mix(np.ones((h, w, 3)) * Coat.RUST_DARK, Coat.RUST_PALE, step(0.25, 0.95, mid * 0.6 + fine * 0.4))
        color *= (0.80 + 0.40 * big)[..., None]
        height = mid * 0.0010 + fine * 0.0006
        rough, metal = 0.86 + 0.1 * fine, np.zeros((h, w)) + 0.1
    sheet.put(CELLS[name], color, np.zeros((h, w)), normals(height, TEXEL, "wrap"), rough, metal)

# 포장용 쇠 띠(물림쇠가 군데군데)와 꼬은 밧줄
x, y, w, h = CELLS["strap"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
height = -0.0012 * np.clip(1 - np.minimum(yy + 0.5, h - 0.5 - yy) / 2.0, 0, 1)
seal = step(0.0, 1.0, 13 - np.abs((xx - 96) % 256 - 0))
height += seal * 0.0010
height += seal * 0.0006 * np.sign(np.sin(xx * 0.9))
coat = Coat(rng, height, TEXEL, wear=0.35, rust=0.8, edge=2.0, scratches=30)
coat.color *= 0.42
coat.tint[:] = 0.0
coat.metal = np.maximum(coat.metal, 0.6 * (1 - coat.rusted))
coat.rough[:] = 0.42 + 0.3 * coat.rusted
sheet.coat(CELLS["strap"], coat)

x, y, w, h = CELLS["rope"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
across = (yy + 0.5) / h * 2 - 1
lay = np.abs(np.sin((xx * 0.36 + across * 3.2)))
yarn = np.abs(np.sin((xx * 1.9 - across * 9.0)))
height = np.sqrt(np.clip(1 - across ** 2, 0, 1)) * 0.012 + lay ** 0.6 * 0.004 + yarn * 0.0006
color = np.ones((h, w, 3)) * (0.56, 0.47, 0.34) * (0.45 + 0.55 * lay ** 0.7 + 0.12 * (yarn - 0.5))[..., None]
color *= (0.8 + 0.4 * even(spectral(rng, (h, w), 1.2, 1, 40)))[..., None]
sheet.put(CELLS["rope"], color, np.ones((h, w)) * 0.5, normals(height, TEXEL, strength=0.7), np.full((h, w), 0.95), np.zeros((h, w)))

# 널의 마구리: 나이테의 활과 방사상 금
x, y, w, h = CELLS["ends"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
color = np.zeros((h, w, 3))
height = np.zeros((h, w))
for k in range(4):
    cell = np.s_[:, k * 128:(k + 1) * 128]
    cx, cy = rng.uniform(20, 108), rng.uniform(60, 120) * (1 if k % 2 else -1) + 24
    r = np.hypot(xx[cell] - k * 128 - cx, yy[cell] - cy)
    r += spectral(rng, (h, 128), 1.6, 0.5, 8) * 1.6
    ring = 0.5 + 0.5 * np.sin(r * 0.95)
    ray = even(spectral(rng, (h, 128), 0.8, 4, 80))
    tone = np.array(WOODS[(k * 3 + 1) % 8]) * 0.74
    color[cell] = tone * (0.62 + 0.40 * ring + 0.24 * (ray - 0.5))[..., None]
    crack = np.clip(1.0 - np.abs(xx[cell] - k * 128 - cx - (yy[cell] - 24) * 0.3) / 1.6, 0, 1) * (k % 2)
    color[cell] = color[cell] * (1 - 0.8 * crack)[..., None]
    height[cell] = ring * 0.0004 + ray * 0.0003 - crack * 0.003
edge = np.minimum(np.minimum(yy + 0.5, h - 0.5 - yy), np.minimum(xx % 128 + 0.5, 127.5 - xx % 128))
color *= (0.55 + 0.45 * np.clip(edge / 5, 0, 1))[..., None]
sheet.put(CELLS["ends"], color, np.ones((h, w)), normals(height, TEXEL), np.full((h, w), 0.93), np.zeros((h, w)))


# --- 쇠붙이: 모서리 주물, 꺾쇠, 경첩, 볼트 ----------------------------------------------------------------------
def fitting(name, height, **look):
    options = {"wear": 0.72, "rust": 0.7, "edge": 3.0, "scratches": 14, **look}
    coat = Coat(rng, height, TEXEL, **options)
    return coat


x, y, w, h = CELLS["casting"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
edge = np.minimum(np.minimum(yy + 0.5, h - 0.5 - yy), np.minimum(xx + 0.5, w - 0.5 - xx))
away = np.hypot(np.clip(np.abs(xx - w / 2 + 0.5) - 13, 0, None), yy - h / 2 + 0.5)
hole = step(12.5, 11.0, away)
height = -0.003 * np.clip(1 - edge / 4, 0, 1) - 0.020 * hole + spectral(rng, (h, w), 0.9, 2, 40) * 0.00025
coat = fitting("casting", height, wear=0.8)
coat.cover((0.035, 0.032, 0.030), step(0.45, 0.8, hole), 0.95)
coat.shade(1.0 - 0.3 * step(17, 12, away) * (1 - hole))
sheet.coat(CELLS["casting"], coat, 0.8)

for name, bolts in (("bracket", ((11, 11), (37, 11), (11, 37), (37, 37))), ("hinge", ((9, 10), (9, 24), (9, 38), (39, 16), (39, 32)))):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    edge = np.minimum(np.minimum(yy + 0.5, h - 0.5 - yy), np.minimum(xx + 0.5, w - 0.5 - xx))
    height = -0.002 * np.clip(1 - edge / 3, 0, 1)
    if name == "hinge":
        height += 0.010 * np.sqrt(np.clip(1 - ((xx - 24) / 6.5) ** 2, 0, 1)) - 0.003 * (np.abs(yy % 16 - 8) > 7.2) * (np.abs(xx - 24) < 7)
    for bx, by in bolts:
        away = np.hypot(xx - bx, yy - by)
        height += 0.004 * np.sqrt(np.clip(1 - (away / 4.0) ** 2, 0, 1))
    coat = fitting(name, height, wear=0.75)
    sheet.coat(CELLS[name], coat, 0.8)

for name, size, rusty in (("bolt", 8.5, 0.5), ("nail", 7.0, 0.95)):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    away = np.hypot(xx - 11.5, yy - 11.5)
    height = 0.006 * np.sqrt(np.clip(1 - (away / size) ** 2, 0, 1))
    coat = fitting(name, height, wear=0.6, rust=rusty)
    coat.tint *= 0.2
    coat.shade(1.0 - 0.45 * step(size + 4, size, away) * step(size - 1, size + 0.5, away))
    sheet.coat(CELLS[name], coat)

x, y, w, h = CELLS["dark"]
sheet.put(CELLS["dark"], np.ones((h, w, 3)) * (0.050, 0.043, 0.038), np.zeros((h, w)), np.full((h, w, 2), 0.5), np.full((h, w), 0.95), np.zeros((h, w)))
for name, tone in (("gasket", (0.075, 0.075, 0.078)),):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    ridge = np.sqrt(np.clip(1 - ((yy - h / 2 + 0.5) / (h / 2)) ** 2, 0, 1)) * 0.012
    field = even(spectral(rng, (h, w), 1.3, 1, 60))
    sheet.put(CELLS[name], np.ones((h, w, 3)) * tone * (0.7 + 0.6 * field)[..., None], np.zeros((h, w)),
              normals(ridge, TEXEL, strength=0.7), np.full((h, w), 0.78), np.zeros((h, w)))

# 유리: 하늘을 비추도록 금속으로 적고, 와이퍼가 닦지 않은 둘레에는 먼지가 앉았다.
x, y, w, h = CELLS["glass"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
edge = np.minimum(np.minimum(yy + 0.5, h - 0.5 - yy), np.minimum(xx + 0.5, w - 0.5 - xx) * 0.5)
film = even(spectral(rng, (h, w), 1.4, 0.5, 20))
dust = np.clip(step(5.0, 0.0, edge) * 0.55 + step(0.72, 1.0, film) * 0.22, 0, 0.7)
color = mix(np.ones((h, w, 3)) * (0.155, 0.185, 0.195), (0.42, 0.38, 0.31), dust)
sheet.put(CELLS["glass"], color, np.zeros((h, w)), np.full((h, w, 2), 0.5), 0.12 + 0.6 * dust, 0.75 * (1 - dust))
for name, tone, dark in (("lamp", (0.80, 0.79, 0.73), (0.42, 0.42, 0.40)), ("tail", (0.42, 0.075, 0.055), (0.20, 0.035, 0.03)), ("amber", (0.66, 0.31, 0.075), (0.34, 0.14, 0.04))):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    rib = np.abs(np.sin(xx * 0.9)) * 0.7 + 0.3 * np.abs(np.sin(yy * 0.9))
    color = mix(np.ones((h, w, 3)) * dark, tone, 0.25 + 0.75 * rib)
    sheet.put(CELLS[name], color, np.zeros((h, w)), normals(rib * 0.0012, TEXEL), np.full((h, w), 0.16), np.full((h, w), 0.25 if name == "lamp" else 0.0))

sheet.save(out)
print("cover sheet", out)
