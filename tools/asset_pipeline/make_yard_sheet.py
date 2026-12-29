"""야적장 시트(방호벽, 모래주머니, 방수포, 잔해)를 칠한다. build_yard.py가 구운 노멀·가림·가면 위에 재질을 쌓는다.

python3 tools/asset_pipeline/make_yard_sheet.py <구운 폴더> maps/textures maps/props/yard   (numpy, scipy, Pillow)

콘크리트의 살과 얼룩은 Poly Haven의 CC0 사진(concrete_floor, concrete_slab_wall_02)에서 가져온다. 떨어져 나간 자리에는 골재가
드러나고, 타이어가 긁은 자리는 바퀴 높이에만, 물자국은 윗면 모서리에서 아래로 흐른다.
"""
import os
import sys

import numpy as np
from PIL import Image

from sheetkit import (Sheet, blur, drips, even, grey, mix, normals, occlusion, photo, resize, spectral, step, strokes)
from yard_layout import BARRIER_DENSITY, CELLS

rng = np.random.default_rng(77)
baked, textures, out = sys.argv[1:4]
sheet = Sheet(1024, rng)


def load(name):
    return np.asarray(Image.open(os.path.join(baked, name + ".png")).convert("RGB")).astype(np.float64) / 255


def combine(base, detail):
    """구운 노멀 위에 잔 요철의 노멀을 얹는다."""
    return np.clip(base[..., :2] + (detail - 0.5), 0, 1)


slab = photo(f"{textures}/concrete_slab_wall_02_diff.jpg")
floor = photo(f"{textures}/concrete_floor_diff.jpg")[24:488, 24:488]  # 줄눈 없는 한 칸
floor = np.pad(floor, ((0, 464), (0, 720), (0, 0)), mode="reflect")
floor_grey = grey(floor)
floor_grey = floor_grey / blur(floor_grey, 60, "wrap")


def aggregate(shape, texel):
    """부서진 살: 모르타르에 박힌 자갈. 색, 높이(m)."""
    h, w = shape
    count = int(h * w / 34)
    spots = np.stack([rng.uniform(0, w, count), rng.uniform(0, h, count)], -1)
    size = rng.uniform(1.4, 4.6, count) ** 1.0
    from scipy.spatial import cKDTree
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    away, near = cKDTree(spots).query(np.stack([xx.ravel(), yy.ravel()], -1), k=1)
    away, near = away.reshape(shape), near.reshape(shape)
    stone = np.clip(1 - away / size[near], 0, 1)
    tones = np.array([(0.50, 0.47, 0.43), (0.40, 0.385, 0.37), (0.56, 0.50, 0.43), (0.34, 0.33, 0.33), (0.60, 0.575, 0.54)])
    pebble = tones[rng.integers(0, len(tones), count)][near] * rng.uniform(0.85, 1.15, count)[near][..., None]
    grit = even(spectral(rng, shape, 0.6, 20, 400))
    mortar = np.ones(shape + (3,)) * (0.47, 0.455, 0.43) * (0.72 + 0.5 * grit)[..., None]
    mask = step(0.0, 0.25, stone)
    height = np.sqrt(np.clip(stone, 0, 1)) * texel * 2.2 + grit * texel * 0.8
    return mix(mortar, pebble, mask), height


def concrete(shape, texel, fresh, ao, long):
    """거푸집에서 나온 콘크리트. v는 단면을 아래(1)에서 위(0)로 편 자리."""
    h, w = shape
    big = even(spectral(rng, shape, 1.9, 1.0, 10))
    mid = even(spectral(rng, shape, 1.3, 5, 70))
    fine = even(spectral(rng, shape, 0.7, 30, 400))
    skin = resize(floor_grey[60:60 + h, 40:40 + w], w, h)
    color = np.ones(shape + (3,)) * (0.440, 0.428, 0.402)
    color *= (np.clip(skin, 0.6, 1.4) ** 0.9 * (0.86 + 0.22 * big) * (0.95 + 0.1 * mid))[..., None]
    height = (fine - 0.5) * texel * 0.16 + (skin - 1.0) * texel * 0.8
    # 기포 자국: 거푸집에 붙어 있던 공기 방울. 위쪽에 많고 크기가 여러 가지다.
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    pores = np.zeros(shape)
    count = int(520 * (h * w) / (414 * 1024))
    for _ in range(count):
        cx, cy = rng.uniform(0, w), rng.beta(1.2, 1.8) * h
        r = 0.35 + rng.exponential(0.42)
        x0, x1, y0, y1 = int(max(cx - 8, 0)), int(min(cx + 9, w)), int(max(cy - 8, 0)), int(min(cy + 9, h))
        away = np.hypot(xx[y0:y1, x0:x1] - cx, (yy[y0:y1, x0:x1] - cy) * rng.uniform(0.8, 1.3))
        pores[y0:y1, x0:x1] = np.maximum(pores[y0:y1, x0:x1], np.clip(r + 0.6 - away, 0, 1))
    height -= pores * texel * 1.3
    color *= (1 - 0.42 * pores)[..., None]
    rock, bumps = aggregate(shape, texel)
    raw = step(0.12, 0.45, fresh)
    color = mix(color, rock, raw)
    height = height * (1 - raw) + bumps * raw
    # 떨어진 자리의 둘레는 밝게 부서졌고, 오래된 자리는 때가 앉았다.
    rim = np.clip(blur(raw, 2.0) * 2 - raw * 2, 0, 1)
    color = mix(color, (0.53, 0.515, 0.48), rim * 0.55)
    return color, height, (big, mid, fine), raw


# --- 방호벽 ----------------------------------------------------------------------------------------------
x, y, w, h = CELLS["barrier"]
texel = 1.0 / BARRIER_DENSITY
base, ao, fresh = load("barrier_normal"), grey(load("barrier_ao")), grey(load("barrier_mask"))
color, height, (big, mid, fine), raw = concrete((h, w), texel, fresh, ao, True)
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
up = (h - yy) / h  # 바닥 0, 윗면 가운데 1
rough = 0.86 + 0.08 * (mid - 0.5)
# 윗면 모서리에서 흘러내린 물때와 이끼 낀 검은 때
edge = 1 - 0.156 / (0.156 + 1.06)
starts = np.where(np.abs(up - edge) < 0.02, step(0.35, 0.9, big), 0.0) + 1e-6
runs = drips(rng, (h, w), 46, 330, 9.0, starts=starts ** 2)
runs = np.clip(blur(runs, 3.0) * 1.3, 0, 1) * (0.5 + 0.7 * mid) * (0.75 + 0.35 * fine)
color = mix(color, (0.17, 0.165, 0.150), runs * 0.52)
crown = step(edge - 0.02, edge + 0.05, up) * step(0.35, 0.75, mid * 0.5 + big * 0.5)
color = mix(color, (0.235, 0.228, 0.205), crown * 0.55)
# 타이어가 비비고 간 검은 자국: 아래 턱과 비탈
skid = strokes(rng, (h, w), 60, 420, 0.035, width=5.0) * step(0.03, 0.10, up) * step(0.40, 0.28, up)
skid *= 0.55 + 0.45 * step(0.3, 0.7, fine)
color = mix(color, (0.085, 0.083, 0.082), np.clip(skid, 0, 1) * 0.72)
rough -= skid * 0.12
# 칠이 스친 자국(노랑)과 바랜 노란 띠의 흔적
scuff = strokes(rng, (h, w), 14, 200, 0.05, width=3.0) * step(0.25, 0.5, up) * step(0.75, 0.55, up)
color = mix(color, (0.60, 0.47, 0.17), np.clip(scuff, 0, 1) * step(0.45, 0.7, fine) * 0.7)
mud = step(0.13, 0.0, up + 0.05 * (mid - 0.5))
color = mix(color, (0.27, 0.235, 0.19), mud * 0.65)
color = color * (0.42 + 0.58 * ao ** 1.3)[..., None] * (0.55 + 0.45 * occlusion(height, texel))[..., None]
sheet.put(CELLS["barrier"], color, np.ones((h, w)) * 0.35, combine(base, normals(height, texel, strength=0.9)), rough, np.zeros((h, w)))

x, y, w, h = CELLS["barrier_end"]
base, ao, fresh = load("barrier_end_normal"), grey(load("barrier_end_ao")), grey(load("barrier_end_mask"))
color, height, (big, mid, fine), raw = concrete((h, w), texel, fresh, ao, False)
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
rust = np.exp(-((xx - w / 2) / 9) ** 2) * step(60, 130, yy) * (0.5 + 0.5 * mid)
color = mix(color, (0.33, 0.20, 0.13), rust * 0.55)
color = color * (0.35 + 0.65 * ao ** 1.3)[..., None] * (0.55 + 0.45 * occlusion(height, texel))[..., None]
sheet.put(CELLS["barrier_end"], color, np.ones((h, w)) * 0.35, combine(base, normals(height, texel, strength=0.9)), np.full((h, w), 0.88), np.zeros((h, w)))


# --- 천: 마대와 방수포 -----------------------------------------------------------------------------------
def weave(shape, pitch, wobble=0.5):
    """날실과 씨실이 번갈아 오르는 평직. 높이 0~1."""
    h, w = shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    drift = spectral(rng, shape, 1.6, 1, 14) * wobble
    a = np.sin((xx + drift) * np.pi / pitch)
    b = np.sin((yy + np.roll(drift, 31, 1)) * np.pi / pitch)
    thread = np.where(a * b > 0, np.abs(a), np.abs(b))
    return thread * (0.8 + 0.4 * even(spectral(rng, shape, 0.6, 10, 200)))


for index, tone in enumerate(((0.545, 0.475, 0.360), (0.590, 0.535, 0.425), (0.490, 0.415, 0.300))):
    name = f"bag_{index}"
    x, y, w, h = CELLS[name]
    texel = 0.60 / w
    base, ao = load(name + "_normal"), grey(load(name + "_ao"))
    thread = weave((h, w), 1.55, 0.7)
    big, mid = even(spectral(rng, (h, w), 1.8, 0.6, 6)), even(spectral(rng, (h, w), 1.2, 3, 50))
    color = np.ones((h, w, 3)) * tone * ((0.60 + 0.46 * thread) * (0.80 + 0.36 * big))[..., None]
    color = mix(color, (0.26, 0.215, 0.155), step(0.72, 0.98, mid * 0.6 + (1 - big) * 0.4) * 0.6)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    seam_at = h * 0.40 + 6 * np.sin(xx / w * 5 + index)
    stitch = np.clip(1.8 - np.abs(yy - seam_at), 0, 1) * ((xx % 9) < 6)
    color = mix(color, (0.76, 0.71, 0.60), stitch * 0.75)
    color *= (1 - 0.45 * np.clip(1.6 - np.abs(yy - seam_at - 2.4), 0, 1))[..., None]
    ties = step(0.86, 0.98, np.abs(xx / w * 2 - 1))
    color *= (1 - 0.3 * ties * mid)[..., None]
    color *= (0.18 + 0.82 * ao ** 1.5)[..., None]
    height = thread * texel * 0.5 + stitch * texel * 0.8
    sheet.put(CELLS[name], color, np.ones((h, w)) * 0.9, combine(base, normals(height, texel, strength=0.55)), np.full((h, w), 0.95), np.zeros((h, w)))

x, y, w, h = CELLS["tarp"]
texel = 0.8 / w
crease = 1 - np.abs(even(spectral(rng, (h, w), 2.1, 1, 14)) * 2 - 1)
folds = even(spectral(rng, (h, w), 2.4, 1, 6, (1.0, 0.6)))
mid, fine = even(spectral(rng, (h, w), 1.2, 3, 60)), even(spectral(rng, (h, w), 0.6, 20, 300))
thread = weave((h, w), 1.5, 0.3)
height = folds * 0.010 + crease ** 7 * 0.0022 + thread * texel * 0.10
color = np.ones((h, w, 3)) * 0.76 * ((0.84 + 0.18 * folds) * (0.93 + 0.10 * thread) * (0.92 + 0.14 * mid))[..., None]
color = mix(color, (0.86, 0.85, 0.82), crease ** 9 * 0.45 * step(0.3, 0.8, fine))
color *= (0.6 + 0.4 * occlusion(height, texel, "wrap", reach=(3, 8, 16)))[..., None]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
sheet.put(CELLS["tarp"], color, np.ones((h, w)), normals(height, texel, "wrap"), 0.62 + 0.18 * mid + 0.1 * crease ** 4, np.zeros((h, w)))

for name in ("rubble", "crumbs"):
    x, y, w, h = CELLS[name]
    texel = 1 / 330
    rock, bumps = aggregate((h, w), texel)
    big = even(spectral(rng, (h, w), 1.7, 1, 12))
    face = even(spectral(rng, (h, w), 1.9, 1, 9))
    skin = np.ones((h, w, 3)) * (0.54, 0.525, 0.495) * np.clip(resize(floor_grey[:h * 2, 100:100 + w * 2], w, h), 0.6, 1.4)[..., None]
    raw = step(0.42, 0.52, face)
    color = mix(skin, rock, raw) * (0.80 + 0.35 * big)[..., None]
    height = bumps * raw + (1 - raw) * texel * 1.5 + spectral(rng, (h, w), 1.5, 2, 40) * texel * 0.5
    if name == "crumbs":
        color = rock * (0.65 + 0.4 * big)[..., None]
        height = bumps * 2
    color *= (0.55 + 0.45 * occlusion(height, texel, "wrap"))[..., None]
    sheet.put(CELLS[name], color, np.ones((h, w)) * 0.4, normals(height, texel, "wrap"), np.full((h, w), 0.92), np.zeros((h, w)))

x, y, w, h = CELLS["rebar"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
rib = (np.sin((xx + yy * 0.8) * 1.25) > 0.35) * 1.0
rust = even(spectral(rng, (h, w), 1.0, 1, 40))
color = mix(np.ones((h, w, 3)) * (0.21, 0.135, 0.098), (0.42, 0.265, 0.17), rust * 0.8) * (0.7 + 0.4 * rib)[..., None]
sheet.put(CELLS["rebar"], color, np.zeros((h, w)), normals(rib * 0.0008, 1 / 400), np.full((h, w), 0.9), np.full((h, w), 0.1))
for name, tone, metal in (("iron", (0.20, 0.195, 0.19), 0.4), ("steel", (0.50, 0.505, 0.51), 0.85), ("olive", (0.72, 0.72, 0.70), 0.0)):
    x, y, w, h = CELLS[name]
    a, b = even(spectral(rng, (h, w), 1.6, 1, 12)), even(spectral(rng, (h, w), 0.9, 4, 80))
    chip = step(0.86, 0.90, b * 0.6 + a * 0.4)
    color = np.ones((h, w, 3)) * tone * (0.82 + 0.3 * a)[..., None]
    color = mix(color, (0.30, 0.19, 0.13), chip * 0.85)
    sheet.put(CELLS[name], color, (1 - chip) * (name == "olive"), normals(-chip * 0.0003 + b * 0.00015, 1 / 400), 0.55 + 0.2 * a + 0.3 * chip, metal * (1 - chip))
x, y, w, h = CELLS["rope"]
yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
across = (yy + 0.5) / h * 2 - 1
lay = np.abs(np.sin(xx * 0.37 + across * 3.0))
color = np.ones((h, w, 3)) * (0.60, 0.53, 0.40) * (0.42 + 0.6 * lay ** 0.7)[..., None]
sheet.put(CELLS["rope"], color, np.ones((h, w)) * 0.5, normals(np.sqrt(1 - across ** 2) * 0.010 + lay * 0.004, 1 / 400, strength=0.7), np.full((h, w), 0.95), np.zeros((h, w)))

sheet.save(out)
print("yard sheet", out)
