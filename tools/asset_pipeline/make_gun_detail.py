"""모든 총이 함께 쓰는 잔무늬(game/weapons/models/gun_detail.jpg)를 그린다. 사방으로 이어진다.

python3 tools/asset_pipeline/make_gun_detail.py game/weapons/models/gun_detail.jpg     (numpy, scipy, Pillow)

512x512. 셰이더(game/world/shaders/gun.gdshaderinc)가 모델 좌표로 두 번 읽는다: 28 mm마다 되풀이하는 R·G(겉면의
기울기: 유리섬유 폴리머의 오톨도톨한 결, 쇠에는 같은 것을 옅게)와, 30 cm마다 되풀이하는 B(거칠기의 얼룩: 손자국,
문질러 닦은 줄, 가는 긁힘). 총마다 구운 텍스처가 가까이서 흐려 보이지 않게 하는 것이 일이다.
"""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

N = 512
rng = np.random.default_rng(12)


def noise(slope, low=1.0, stretch=1.0, seed=0):
    rng = np.random.default_rng(seed)
    fx = np.fft.fftfreq(N)[:, None] * N * stretch
    fy = np.fft.rfftfreq(N)[None, :] * N
    f = np.hypot(fx, fy)
    amount = np.where(f >= low, 1.0 / np.maximum(f, 1.0) ** slope, 0.0)
    field = np.fft.irfft2(amount * np.exp(2j * np.pi * rng.random(amount.shape)), s=(N, N))
    return field.argsort(axis=None).argsort().reshape(N, N) / N / N


# 폴리머의 결: 금형을 부식시켜 만든 둥근 알갱이. 크기가 고르지 않다.
grains = np.zeros((N, N))
y, x = np.mgrid[0:N, 0:N]
for size, count, tall in ((7.5, 1500, 1.0), (4.6, 3400, 0.7)):
    for px, py, share in zip(rng.random(count) * N, rng.random(count) * N, rng.uniform(0.6, 1.0, count)):
        reach = int(size) + 2
        ys = np.arange(int(py) - reach, int(py) + reach + 1)
        xs = np.arange(int(px) - reach, int(px) + reach + 1)
        away = np.hypot((ys - py)[:, None], (xs - px)[None, :]) / (size * share)
        bump = tall * share * np.clip(1.0 - away ** 2, 0.0, 1.0)
        at = np.ix_(ys % N, xs % N)
        grains[at] = np.maximum(grains[at], bump)
height = gaussian_filter(grains, 0.9, mode="wrap") + 0.25 * noise(1.0, 20, seed=3)
across = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
down = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
scale = 2.8 * np.std(np.stack([across, down]))

# 거칠기의 얼룩: 부드러운 얼룩, 한쪽으로 문지른 줄, 지문의 물결, 가는 긁힘.
smear = 0.55 * noise(1.7, 2, seed=5) + 0.45 * noise(1.1, 3, stretch=0.12, seed=6)
prints = np.zeros((N, N))
for number in range(9):
    px, py = rng.random(2) * N
    turn, size = rng.random() * np.pi, rng.uniform(15.0, 21.0)
    dx, dy = (x - px + N / 2) % N - N / 2, (y - py + N / 2) % N - N / 2
    u, v = dx * np.cos(turn) + dy * np.sin(turn), dy * np.cos(turn) - dx * np.sin(turn)
    body = np.clip(1.4 - np.hypot(u / (size * 0.72), v / size) * 1.4, 0.0, 1.0)
    wave = 0.5 + 0.5 * np.sin(np.hypot(u, v - size * 0.35) * 1.75)
    prints = np.maximum(prints, body * (0.35 + 0.65 * wave))
lines = np.zeros((N, N))
for number in range(150):
    px, py, turn = rng.random() * N, rng.random() * N, rng.normal(0.15, 0.55)
    long, deep = rng.uniform(20, 150), rng.uniform(0.25, 1.0)
    for t in np.arange(0.0, long, 0.5):
        bend = 0.0009 * t * t * rng.choice([1.0])
        lines[int(py + t * np.sin(turn) + bend) % N, int(px + t * np.cos(turn)) % N] = deep * np.sin(np.pi * t / long)
lines = gaussian_filter(lines, 0.55, mode="wrap") * 2.0
blur = np.clip(0.5 + 0.55 * (smear - 0.5) - 0.24 * prints - 0.30 * np.clip(lines, 0.0, 1.0), 0.0, 1.0)

out = np.stack([0.5 + 0.5 * np.clip(across / scale, -1, 1), 0.5 + 0.5 * np.clip(down / scale, -1, 1), blur], axis=-1)
Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(sys.argv[1], quality=90, subsampling=0)
print("detail", blur.min(), blur.mean(), blur.max())
