"""바위 텍스처(색, 노멀, AO/러프니스/메탈릭)를 계산으로 만든다. 외부 소재를 쓰지 않는다.

python3 make_rock.py <maps/textures 폴더>

네 변이 이어지는 1024 px 타일이고, 한 타일이 약 3 m다. 결이 진 층(비스듬한 지층), 보로노이로 만든 갈라진 금,
여러 크기의 울퉁불퉁함을 높이로 쌓고, 색과 노멀과 AO를 모두 그 높이에서 얻는다.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 1024
RNG = np.random.default_rng(71)


def noise(cells, power=1.0):
    """cells x cells 격자의 부드러운 잡음. 가장자리가 이어진다."""
    grid = RNG.random((cells, cells))
    at = np.arange(SIZE) * cells / SIZE
    low = at.astype(int)
    part = at - low
    part = part * part * (3 - 2 * part)
    high = (low + 1) % cells
    rows = grid[low][:, :] * (1 - part)[:, None] + grid[high][:, :] * part[:, None]
    out = rows[:, low] * (1 - part)[None, :] + rows[:, high] * part[None, :]
    return out ** power


def fractal(cells, octaves, fall=0.5):
    total, weight = np.zeros((SIZE, SIZE)), 0.0
    for step in range(octaves):
        share = fall ** step
        total += noise(cells * 2 ** step) * share
        weight += share
    return total / weight


def sample(image, x, y):
    return image[np.mod(y, SIZE).astype(int), np.mod(x, SIZE).astype(int)]


def cracks(count, warp, x, y):
    """보로노이: 가장 가까운 두 점까지의 거리 차가 작은 곳이 금이다. 면마다 높이도 다르다."""
    px, py = RNG.random(count) * SIZE, RNG.random(count) * SIZE
    tone = RNG.random(count)
    qx, qy = x + warp[0], y + warp[1]
    near = np.full((SIZE, SIZE), 1e9)
    second = np.full((SIZE, SIZE), 1e9)
    level = np.zeros((SIZE, SIZE))
    for index in range(count):
        dx = np.abs(np.mod(qx - px[index] + SIZE / 2, SIZE) - SIZE / 2)
        dy = np.abs(np.mod(qy - py[index] + SIZE / 2, SIZE) - SIZE / 2) * 1.7
        gap = np.hypot(dx, dy)
        closer = gap < near
        second = np.where(closer, near, np.minimum(second, gap))
        level = np.where(closer, tone[index], level)
        near = np.where(closer, gap, near)
    return second - near, level


def main():
    out = Path(sys.argv[1])
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    warp = [(fractal(4, 4) - 0.5) * 190, (fractal(4, 4) - 0.5) * 190]
    broad = fractal(3, 6, 0.55)
    # 지층: 세로로 7겹, 휘어진 결
    layers = np.sin((y + warp[1] * 0.9 + x * 0.0) / SIZE * np.pi * 2 * 7) * 0.5 + 0.5
    fine_layers = np.sin((y + warp[0] * 0.7) / SIZE * np.pi * 2 * 23) * 0.5 + 0.5
    edge, slab = cracks(26, warp, x, y)
    small_edge, chip = cracks(150, [w * 0.6 for w in warp], x, y)
    # 금은 군데군데만 깊다: 잡음으로 지워서 돌을 하나하나 두른 테두리처럼 보이지 않게 한다.
    open_part = np.clip((fractal(5, 3) - 0.42) * 5, 0, 1)
    crack = 1 - (1 - np.clip(edge / 13.0, 0, 1) ** 0.6) * open_part
    small = 1 - (1 - np.clip(small_edge / 6.0, 0, 1) ** 0.7) * (1 - open_part) * 0.8
    grain = fractal(64, 4, 0.7)
    ridged = 1 - np.abs(fractal(7, 5, 0.6) * 2 - 1) * 1.6
    height = (broad * 0.8 + slab * 0.36 + chip * 0.26 + layers * 0.13 + fine_layers * 0.05
              + ridged * 0.4 + grain * 0.22) * (0.66 + 0.34 * crack) * (0.88 + 0.12 * small)
    height = (height - height.min()) / (height.max() - height.min())

    strength = 9.0
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength * SIZE / 256
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength * SIZE / 256
    normal = np.dstack([-dx, dy, np.ones_like(dx)])
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)

    tone = 0.24 + 0.36 * height + 0.08 * (slab - 0.5) + 0.26 * (grain - 0.5)
    tone += 0.03 * (fine_layers - 0.5) + 0.03 * (layers - 0.5)
    tone *= 0.74 + 0.26 * crack
    warm = fractal(5, 4)[..., None]
    color = tone[..., None] * ((1 - warm) * np.array([0.96, 1.0, 1.05])
                               + warm * np.array([1.08, 1.0, 0.90]))
    lichen = np.clip((fractal(9, 5) - 0.60) * 6, 0, 1)[..., None] * 0.35
    color = color * (1 - lichen) + np.array([0.52, 0.53, 0.44]) * lichen

    blurred = height
    for step in (4, 9, 17):
        blurred = sum(np.roll(blurred, s, a) for a in (0, 1) for s in (-step, step)) / 4
    hollow = np.clip(1.0 - (blurred - height) * 3.2, 0.35, 1.0) * (0.7 + 0.3 * crack)
    arm = np.dstack([hollow, np.clip(0.80 + 0.14 * (1 - height), 0, 1), np.zeros_like(height)])
    for name, data in {"diff": color, "nor": normal * 0.5 + 0.5, "arm": arm}.items():
        image = Image.fromarray((np.clip(data, 0, 1) * 255).astype(np.uint8))
        image.save(out / f"rock_face_{name}.jpg", quality=84)
        print(name, image.size, (out / f"rock_face_{name}.jpg").stat().st_size)


main()
