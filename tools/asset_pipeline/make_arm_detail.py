"""1인칭 팔의 잔무늬(game/weapons/models/arm_detail.jpg)를 코드로 그린다.

python3 tools/asset_pipeline/make_arm_detail.py game/weapons/models/arm_detail.jpg   (numpy, scipy, Pillow)

512x512, 사방으로 이어진다. 한 장이 겉면 6 cm다(game/world/shaders/arm.gdshaderinc).
채널: R 능직 천의 올 높이, G 가죽 결 높이, B 위장 무늬(1 cm~5 cm 얼룩, 값이 세 단으로 나뉜다).
"""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

N = 512
rng = np.random.default_rng(3)
y, x = np.mgrid[0:N, 0:N] / N


def noise(slope, low=1.0):
    fx = np.fft.fftfreq(N)[:, None] * N
    fy = np.fft.rfftfreq(N)[None, :] * N
    f = np.hypot(fx, fy)
    amount = np.where(f >= low, 1.0 / np.maximum(f, 1.0) ** slope, 0.0)
    field = np.fft.irfft2(amount * np.exp(2j * np.pi * rng.random(amount.shape)), s=(N, N))
    return field.argsort(axis=None).argsort().reshape(N, N) / N / N


# 능직: 비스듬한 골과 그 위의 가는 올. 올 간격 약 0.7 mm.
threads = 84
bend = (noise(2.0, 2) - 0.5) * 0.004
diagonal = 0.5 + 0.5 * np.sin(2 * np.pi * threads / 2 * (x + y + bend))
fine = 0.5 + 0.5 * np.sin(2 * np.pi * threads * (x - y * 0.0 + bend))
weave = 0.65 * diagonal + 0.35 * fine * (0.6 + 0.4 * noise(0.6, 20))
weave = weave * 0.85 + 0.15 * noise(1.0, 8)

# 가죽: 잔주름이 갈라놓은 비늘(보로노이의 경계가 골).
points = rng.random((900, 2)) * N
best = np.full((N, N), 1e9)
second = np.full((N, N), 1e9)
for px, py in points:
    dx = np.abs(np.arange(N) - px)
    dx = np.minimum(dx, N - dx)
    dy = np.abs(np.arange(N) - py)
    dy = np.minimum(dy, N - dy)
    d = np.hypot(dx[None, :], dy[:, None])
    second = np.where(d < best, best, np.minimum(second, d))
    best = np.minimum(best, d)
leather = np.clip((second - best) / 5.0, 0, 1) ** 0.6
leather = gaussian_filter(leather, 0.8, mode="wrap") * 0.8 + noise(1.2, 6) * 0.2

# 위장 무늬: 두 겹의 얼룩을 세 단으로.
a = noise(2.6, 1)
b = noise(2.4, 2)
camo = np.where(a > 0.62, 1.0, np.where(b > 0.60, 0.0, 0.5))
camo = gaussian_filter(camo, 1.2, mode="wrap")

out = np.stack([weave, leather, camo], axis=-1)
Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(sys.argv[1], quality=88, subsampling=0)
