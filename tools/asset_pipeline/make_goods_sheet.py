"""장터 시트(maps/props/goods_diff.png, goods_nrm.png)를 칠한다.

python3 tools/asset_pipeline/make_goods_sheet.py <구운 폴더> tools/asset_pipeline/source/varco/sacks.jpg maps/textures maps/props/goods

과일과 양탄자는 build_goods.py가 VARCO 3D 원본에서 구운 것, 자루의 겉은 VARCO 3D에서 만든 자루 그림의 앞자루를 잘라 쓴다. 짜 넣은
천(킬림), 흙그릇, 곡식은 여기서 그린다. (numpy, scipy, Pillow)
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree

from goods_layout import CELLS
from sheetkit import Sheet, blur, drips, even, grey, mix, normals, occlusion, photo, resize, spectral, step

rng = np.random.default_rng(2024)
baked, sacks, textures, out = sys.argv[1:5]
sheet = Sheet(1024, rng)


SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "varco")


def load(name):
    """구운 폴더의 그림. 거기에 없으면(VARCO 3D 원본에서 구운 것) 저장소에 남긴 것을 쓴다."""
    path = os.path.join(baked, name + ".png")
    path = path if os.path.exists(path) else os.path.join(SOURCE, name + ".jpg")
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float64) / 255


# --- 과일 궤짝: 과일만 칠 색을 받는다(귤, 레몬, 사과로 바뀐다) ---------------------------------------------------
for name in ("fruit_top", "fruit_long", "fruit_short"):
    x, y, w, h = CELLS[name]
    color, base, rough, ao = load(name + "_color"), load(name + "_normal"), grey(load(name + "_rough")), grey(load(name + "_ao"))
    high, low = color.max(-1), color.min(-1)
    fruit = step(0.38, 0.52, (high - low) / np.maximum(high, 0.05)) * (color[..., 0] > color[..., 1]) * step(0.28, 0.42, high)
    fruit = np.clip(blur(fruit, 0.7), 0, 1)
    shade = grey(color) / 0.66
    pale = np.ones((h, w, 3)) * np.clip(shade, 0, 1.1)[..., None] * 0.88
    wood = color * 0.95
    final = mix(wood, pale, fruit) * (0.35 + 0.65 * ao ** 1.2)[..., None]
    sheet.put(CELLS[name], final, fruit, base[..., :2], np.where(fruit > 0.5, 0.42 + 0.2 * rough, 0.88), np.zeros((h, w)))

x, y, w, h = CELLS["rugs"]
color, base, ao = load("rugs_color"), load("rugs_normal"), grey(load("rugs_ao"))
sheet.put(CELLS["rugs"], np.clip(color * 1.05, 0, 1) * (0.40 + 0.60 * ao)[..., None], np.zeros((h, w)), base[..., :2], np.full((h, w), 0.96), np.zeros((h, w)))

# --- 자루: 그림 속 앞자루의 몸통(접힌 테 아래)을 편다 -------------------------------------------------------------
picture = photo(sacks)
scale = picture.shape[1] / 1536
for name, box in (("sack", (588, 560, 990, 1010)), ("sack_side", (600, 190, 1000, 330))):
    x, y, w, h = CELLS[name]
    a, b, c, d = [int(v * scale) for v in box]
    piece = resize(picture[b:d, a:c], w, h)
    broad = blur(grey(piece), 26)
    piece = np.clip(piece / broad[..., None] * (0.55 * broad.mean() + 0.45 * broad)[..., None], 0, 1)
    height = (blur(grey(piece), 1.0) - broad) * 0.03 + blur(grey(piece), 5) * 0.03
    sheet.put(CELLS[name], piece * 0.98, np.ones((h, w)), normals(height, 0.5 / w), np.full((h, w), 0.96), np.zeros((h, w)))


# --- 곡식과 향신료: 낟알을 겹쳐 뿌린다 -------------------------------------------------------------------------
def grains(name, tones, size, long, shine):
    x, y, w, h = CELLS[name]
    count = int(w * h / (size * size * 0.9))
    spots = np.stack([rng.uniform(0, w, count), rng.uniform(0, h, count)], -1)
    turn = rng.uniform(0, np.pi, count)
    tone = np.array(tones)[rng.integers(0, len(tones), count)] * rng.uniform(0.8, 1.15, count)[:, None]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    best, color = np.full((h, w), -1.0), np.zeros((h, w, 3))
    lift = rng.uniform(0, 1, count)
    _, near = cKDTree(spots).query(np.stack([xx.ravel(), yy.ravel()], -1), k=6)
    for k in range(6):
        one = near[:, k].reshape(h, w)
        dx, dy = xx - spots[one, 0], yy - spots[one, 1]
        u, v = dx * np.cos(turn[one]) + dy * np.sin(turn[one]), -dx * np.sin(turn[one]) + dy * np.cos(turn[one])
        round_ = 1 - (u / (size * long)) ** 2 - (v / size) ** 2
        top = np.where(round_ > 0, lift[one] + np.sqrt(np.clip(round_, 0, 1)), -1)
        take = top > best
        best = np.where(take, top, best)
        color[take] = (tone[one] * (0.45 + 0.62 * np.sqrt(np.clip(round_, 0, 1)))[..., None])[take]
    color[best < 0] = np.array(tones[0]) * 0.16
    height = np.clip(best, 0, 2) * 0.0016
    sheet.put(CELLS[name], color, np.zeros((h, w)), normals(height, 0.3 / w), np.full((h, w), shine), np.zeros((h, w)))


grains("wheat", [(0.74, 0.58, 0.33), (0.66, 0.50, 0.27)], 1.7, 1.9, 0.75)
grains("beans", [(0.36, 0.13, 0.11), (0.29, 0.10, 0.09), (0.44, 0.18, 0.14)], 2.6, 1.7, 0.45)
grains("spice", [(0.72, 0.42, 0.10), (0.66, 0.36, 0.08)], 1.1, 1.0, 0.95)
grains("dates", [(0.27, 0.14, 0.08), (0.35, 0.18, 0.09), (0.21, 0.11, 0.07)], 3.4, 1.8, 0.38)


# --- 킬림: 가로 띠마다 되풀이되는 마름모와 계단 무늬를 실로 짠다 ----------------------------------------------------
def kilim(name, colors, bands):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    stitch = 2.0
    gx, gy = np.floor(xx / stitch), np.floor(yy / stitch)
    color = np.zeros((h, w, 3))
    color[:] = colors[0]
    tall = h / stitch / len(bands)
    for index, (ground, ink, second, kind, repeat) in enumerate(bands):
        rows = (gy >= index * tall) & (gy < (index + 1) * tall)
        v = np.abs((gy - index * tall) / tall * 2 - 1)
        unit = w / stitch / repeat
        u = np.abs((gx % unit) / unit * 2 - 1)
        u, v2 = np.floor(u * 8) / 8, np.floor(v * 8) / 8
        color[rows] = colors[ground]
        if kind == "diamond":
            color[rows & (u + v2 < 0.88)] = colors[ink]
            color[rows & (u + v2 < 0.52)] = colors[second]
            color[rows & (u + v2 < 0.24)] = colors[ink]
        elif kind == "steps":
            color[rows & (u > v2)] = colors[ink]
            color[rows & (u > v2 + 0.36)] = colors[second]
        elif kind == "comb":
            color[rows & ((np.floor(gx / 3) % 2) < 1) & (v2 > 0.25)] = colors[ink]
        border = rows & (v > 0.90)
        color[border] = colors[second]
    big, mid = even(spectral(rng, (h, w), 1.8, 1, 8)), even(spectral(rng, (h, w), 1.0, 4, 90))
    thread = np.abs(np.sin(yy * np.pi / 2.0 + 0.4)) * 0.7 + 0.3 * np.abs(np.sin(xx * np.pi / 2.0))
    abrash = even(spectral(rng, (h, 8), 1.4, 1, 30))[:, :1]
    color = color * ((0.72 + 0.34 * thread) * (0.80 + 0.30 * big) * (0.88 + 0.22 * abrash))[..., None]
    # 볕에 바래고 밟혀 먼지가 밴 색
    color = mix(color, grey(color)[..., None] * np.array((1.06, 0.98, 0.86)), np.full((h, w), 0.34)) * 0.90
    color = mix(color, (0.46, 0.40, 0.31), step(0.62, 0.98, mid * 0.55 + big * 0.45) * 0.55)
    folds = even(spectral(rng, (h, w), 2.4, 1.0, 5, (1.6, 0.25)))
    height = thread * 0.0010 + folds * 0.02
    color *= (0.62 + 0.44 * folds)[..., None]
    sheet.put(CELLS[name], color, np.ones((h, w)) * 0.35, normals(height, 1.4 / w), np.full((h, w), 0.96), np.zeros((h, w)))


WINE, OCHRE, INDIGO, CREAM, BROWN, TEAL = ((0.43, 0.155, 0.13), (0.64, 0.45, 0.21), (0.175, 0.215, 0.33), (0.74, 0.67, 0.54),
                                           (0.26, 0.17, 0.12), (0.22, 0.36, 0.35))
P = [WINE, OCHRE, INDIGO, CREAM, BROWN, TEAL]
kilim("kilim_a", P, [(0, 4, 1, "comb", 8), (0, 2, 1, "diamond", 6), (3, 0, 4, "steps", 10), (0, 1, 2, "diamond", 4), (3, 0, 4, "steps", 10), (0, 2, 1, "diamond", 6), (0, 4, 1, "comb", 8)])
kilim("kilim_b", P, [(2, 3, 1, "steps", 12), (2, 0, 3, "diamond", 5), (1, 2, 0, "comb", 8), (2, 1, 0, "diamond", 3), (1, 2, 0, "comb", 8), (2, 0, 3, "diamond", 5), (2, 3, 1, "steps", 12)])
kilim("kilim_c", P, [(1, 0, 3, "steps", 10), (3, 4, 0, "diamond", 7), (1, 5, 4, "comb", 9), (1, 0, 4, "diamond", 4), (1, 5, 4, "comb", 9), (3, 4, 0, "diamond", 7), (1, 0, 3, "steps", 10)])

x, y, w, h = CELLS["stripe"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
folds = even(spectral(rng, (h, w), 2.3, 1, 6, (1.4, 0.3)))
mid = even(spectral(rng, (h, w), 1.1, 3, 60))
band = ((xx // 32) % 2)
weave = np.abs(np.sin(xx * np.pi / 2)) * 0.5 + np.abs(np.sin(yy * np.pi / 2)) * 0.5
tone = (0.66 + 0.40 * folds) * (0.86 + 0.18 * weave) * (0.86 + 0.2 * mid)
color = np.where(band[..., None] > 0, np.array([(0.78, 0.72, 0.60)]), np.array([(0.82, 0.82, 0.82)])) * tone[..., None]
sheet.put(CELLS["stripe"], color, 1 - band, normals(folds * 0.015 + weave * 0.0006, 0.9 / w), np.full((h, w), 0.93), np.zeros((h, w)))

# --- 흙그릇, 구리, 마대, 밧줄, 나무 --------------------------------------------------------------------------
x, y, w, h = CELLS["clay"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
big, mid, fine = [even(spectral(rng, (h, w), s, a, b)) for s, a, b in ((1.8, 0.6, 8), (1.2, 3, 60), (0.6, 20, 300))]
turning = even(spectral(rng, (h, w), 1.1, 2, 80, (0.02, 1.0)))
color = np.ones((h, w, 3)) * (0.53, 0.375, 0.275) * ((0.78 + 0.30 * big) * (0.88 + 0.2 * turning) * (0.94 + 0.1 * fine))[..., None]
color = mix(color, (0.74, 0.62, 0.49), step(0.60, 0.95, mid * 0.6 + big * 0.4) * 0.55)       # 하얗게 배어 나온 소금기
color = mix(color, (0.30, 0.20, 0.15), step(0.70, 0.98, 1 - big) * 0.45)
pit = step(0.965, 0.985, fine)
color *= (1 - 0.4 * pit)[..., None]
sheet.put(CELLS["clay"], color, np.ones((h, w)) * 0.8, normals(turning * 0.0012 - pit * 0.0008 + mid * 0.0004, 0.8 / w), 0.80 + 0.12 * mid, np.zeros((h, w)))
x, y, w, h = CELLS["copper"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
dots = np.stack([rng.uniform(0, w, 900), rng.uniform(0, h, 900)], -1)
away, _ = cKDTree(dots).query(np.stack([xx.ravel(), yy.ravel()], -1), k=1)
hammer = np.clip(1 - away.reshape(h, w) / 6, 0, 1)
a, b = even(spectral(rng, (h, w), 1.6, 1, 14)), even(spectral(rng, (h, w), 1.0, 4, 80))
color = np.ones((h, w, 3)) * (0.56, 0.37, 0.25) * (0.66 + 0.4 * a)[..., None]
color = mix(color, (0.20, 0.13, 0.09), step(0.62, 0.95, b * 0.5 + (1 - a) * 0.5) * 0.7)
sheet.put(CELLS["copper"], color, np.zeros((h, w)), normals(-hammer ** 2 * 0.0012, 0.5 / w), 0.30 + 0.35 * b, np.full((h, w), 0.9))
x, y, w, h = CELLS["burlap"]
thread = np.abs(np.sin(np.mgrid[0:h, 0:w][1] * np.pi / 1.7)) * 0.5 + np.abs(np.sin(np.mgrid[0:h, 0:w][0] * np.pi / 1.7)) * 0.5
a = even(spectral(rng, (h, w), 1.8, 1, 10))
color = np.ones((h, w, 3)) * (0.56, 0.46, 0.32) * ((0.6 + 0.45 * thread) * (0.76 + 0.36 * a))[..., None]
sheet.put(CELLS["burlap"], color, np.ones((h, w)), normals(thread * 0.0008 + a * 0.012, 0.6 / w), np.full((h, w), 0.96), np.zeros((h, w)))
for name in ("rope", "fringe"):
    x, y, w, h = CELLS[name]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    across = (yy + 0.5) / h * 2 - 1
    lay = np.abs(np.sin(xx * 0.37 + across * 3.0)) if name == "rope" else np.abs(np.sin(xx * 0.8 + np.sin(yy * 0.5)))
    color = np.ones((h, w, 3)) * (0.66, 0.58, 0.45) * (0.38 + 0.65 * lay ** 0.8)[..., None]
    sheet.put(CELLS[name], color, np.ones((h, w)) * 0.5, normals(lay * 0.004, 1 / 400, strength=0.7), np.full((h, w), 0.95), np.zeros((h, w)))
x, y, w, h = CELLS["wood"]
planks = photo(f"{textures}/dark_planks_diff.jpg")
piece = resize(planks[180:270], w, h)
piece = piece / blur(grey(piece), 40)[..., None] * 0.42 * np.array((1.12, 1.0, 0.84))
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
edge = np.minimum(yy + 0.5, h - 0.5 - yy)
piece *= (0.45 + 0.55 * np.clip(edge / 4, 0, 1))[..., None]
sheet.put(CELLS["wood"], np.clip(piece, 0, 1), np.ones((h, w)), normals(grey(piece) * 0.003, 1.2 / w), np.full((h, w), 0.88), np.zeros((h, w)))
x, y, w, h = CELLS["leaf"]
a = even(spectral(rng, (h, w), 1.2, 2, 40))
sheet.put(CELLS["leaf"], np.ones((h, w, 3)) * (0.20, 0.27, 0.11) * (0.6 + 0.8 * a)[..., None], np.zeros((h, w)), normals(a * 0.004, 0.5 / w), np.full((h, w), 0.6), np.zeros((h, w)))

sheet.save(out)
print("goods sheet", out)
