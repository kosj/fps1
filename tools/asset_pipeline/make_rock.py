"""절벽 바위의 타일 텍스처를 만든다: maps/textures/rock_face_{diff,nor,arm}.jpg (1K, 한 장이 4.2 m).

갈라진 바위는 평평한 조각이 저마다 다른 쪽으로 기운 것이라, 크기가 다른 세 겹의 조각(보로노이 칸)에 칸마다
기울기와 깊이를 주어 높이를 짓고, 칸 사이는 틈으로 판다. 색은 높이에서 얻은 틈의 때, 닳은 모서리, 칸마다 다른
돌빛, 물이 흐른 자국으로 칠한다.

    python make_rock.py maps/textures      numpy, scipy, Pillow
"""

import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

SIZE = 1024
METRES = 4.2


def noise(cells_y, cells_x, rng):
    """가로세로로 이어지는 부드러운 잡음(0 ~ 1)."""
    grid = rng.random((cells_y, cells_x))
    grid = np.pad(grid, 3, mode="wrap")
    y = np.arange(SIZE) / SIZE * cells_y + 3
    x = np.arange(SIZE) / SIZE * cells_x + 3
    return map_coordinates(grid, np.meshgrid(y, x, indexing="ij"), order=3)


def clouds(cells_y, cells_x, octaves, rng):
    total, weight, summed = np.zeros((SIZE, SIZE)), 1.0, 0.0
    for _ in range(octaves):
        total += noise(cells_y, cells_x, rng) * weight
        summed += weight
        weight *= 0.55
        cells_y, cells_x = cells_y * 2, cells_x * 2
    return total / summed


def shards(cells_y, cells_x, tilt, rng, warp):
    """조각마다 다른 깊이와 기울기. 돌려주는 값은 [높이, 틈까지의 거리, 칸마다의 난수]."""
    cell = np.array([1 / cells_y, 1 / cells_x])
    grid = np.stack(np.meshgrid(np.arange(cells_y), np.arange(cells_x), indexing="ij"), -1).reshape(-1, 2)
    seeds = (grid + rng.uniform(0.1, 0.9, grid.shape)) * cell
    level = rng.random(len(seeds))
    lean = rng.normal(0, tilt, (len(seeds), 2))
    around = [(a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)]
    tiled = np.concatenate([seeds + np.array(o) for o in around])
    y, x = np.meshgrid((np.arange(SIZE) + 0.5) / SIZE, (np.arange(SIZE) + 0.5) / SIZE, indexing="ij")
    at = np.stack([y + warp[0], x + warp[1]], -1).reshape(-1, 2)
    away, who = cKDTree(tiled / cell).query(at / cell, k=2, workers=2)
    owner = who[:, 0] % len(seeds)
    offset = (at - tiled[who[:, 0]]) / cell
    height = level[owner] + (offset * lean[owner]).sum(1)
    gap = (away[:, 1] - away[:, 0]).reshape(SIZE, SIZE)
    return height.reshape(SIZE, SIZE), gap, level[owner].reshape(SIZE, SIZE)


def soft(value, low, high):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def main():
    folder = sys.argv[1]
    rng = np.random.default_rng(17)
    warp = [(clouds(6, 6, 4, rng) - 0.5) * 0.10, (clouds(6, 6, 4, rng) - 0.5) * 0.10]
    small_warp = [w * 0.6 + (clouds(24, 24, 3, rng) - 0.5) * 0.02 for w in warp]
    big, big_gap, big_id = shards(8, 4, 0.55, rng, warp)
    mid, mid_gap, mid_id = shards(22, 11, 0.6, rng, small_warp)
    low, low_gap, _ = shards(64, 38, 0.7, rng, small_warp)
    grain = clouds(48, 48, 5, rng)
    height = big * 0.120 + mid * 0.056 + low * 0.015 + grain * 0.034
    # 틈은 큰 조각 사이만 깊고, 군데군데 막혀 있다.
    open_ = soft(clouds(7, 7, 3, rng), 0.48, 0.66)
    height -= 0.045 * (1 - soft(big_gap, 0.0, 0.06)) * open_
    height -= 0.010 * (1 - soft(mid_gap, 0.0, 0.10)) * open_
    height = gaussian_filter(height, 0.7, mode="wrap")
    texel = METRES / SIZE
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * texel)
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * texel)
    normal = np.dstack([-dx, dy, np.ones_like(dx)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    cavity = sum(np.clip((gaussian_filter(height, r, mode="wrap") - height) / d, 0, 1)
                 for r, d in ((3, 0.012), (10, 0.03), (28, 0.06))) / 3
    bulge = np.clip((height - gaussian_filter(height, 5, mode="wrap")) / 0.012, 0, 1)
    ao = np.clip(1 - 1.1 * cavity, 0.2, 1)

    tone = 0.40 + 0.10 * (big_id - 0.5) + 0.07 * (mid_id - 0.5) + 0.30 * (grain - 0.5)
    tone += 0.07 * (clouds(5, 5, 3, rng) - 0.5)
    warm = soft(clouds(4, 4, 3, rng) + 0.25 * (big_id - 0.5), 0.40, 0.66)[..., None]
    color = tone[..., None] * (np.array([0.98, 1.0, 1.02]) * (1 - warm) + np.array([1.05, 1.0, 0.93]) * warm)
    color *= (1 + 0.16 * bulge - 0.42 * cavity)[..., None]
    # 물이 흘러 짙어진 자국과, 볕이 드는 데 앉은 이끼.
    stream = soft(noise(3, 46, rng) * 0.6 + clouds(3, 20, 3, rng) * 0.4, 0.55, 0.72) * soft(clouds(4, 4, 2, rng), 0.42, 0.62)
    color *= (1 - 0.32 * stream)[..., None]
    moss = soft(clouds(14, 14, 4, rng) + 0.3 * (ao - 0.8), 0.60, 0.67) * 0.4
    color = color * (1 - moss[..., None]) + np.array([0.42, 0.42, 0.33]) * (0.7 + 0.6 * grain[..., None]) * moss[..., None]
    # 한 점 한 점 튀는 색은 압축을 망친다. 잔 결은 셰이더가 가까이에서 더한다.
    color = gaussian_filter(color, (0.9, 0.9, 0), mode="wrap")
    rough = np.clip(0.86 - 0.12 * bulge - 0.22 * stream + 0.08 * (grain - 0.5), 0.4, 1)
    arm = np.dstack([ao, rough, np.zeros_like(ao)])
    for name, data, quality in (("diff", color, 86), ("nor", normal * 0.5 + 0.5, 88), ("arm", arm, 84)):
        picture = Image.fromarray((np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8))
        picture.save("%s/rock_face_%s.jpg" % (folder, name), quality=quality)
    print("mean", (color.reshape(-1, 3).mean(0)).round(3), "slope", float(np.hypot(dx, dy).mean()))


if __name__ == "__main__":
    main()
