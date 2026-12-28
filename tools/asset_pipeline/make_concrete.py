"""공장 바닥 콘크리트 텍스처(maps/textures/concrete_floor_{diff,nor,arm}.jpg)를 만든다.

타일 하나가 6 m이고 3 m마다 줄눈이 있는 미장 콘크리트: 넓은 얼룩, 흙손 자국, 잔 골재, 가는 금,
줄눈 둘레의 때. 사진이 아니라 잡음과 선으로 그린 것이라 저작권 문제가 없다.

실행: python3 tools/asset_pipeline/make_concrete.py maps/textures/concrete_floor   (numpy, Pillow)
"""
import sys

import numpy as np
from PIL import Image

from make_grunge import even
from make_grunge import noise as tile_noise

SIZE = 1024
SLABS = 2


def noise(rng, low, high, slope, stretch=(1.0, 1.0)):
    field = tile_noise(rng, low, high, slope, stretch)
    return np.kron(field, np.ones((2, 2)))[:SIZE, :SIZE]


def blur(field, radius):
    freq = np.fft.fftfreq(SIZE)
    fx, fy = np.meshgrid(freq, freq)
    gain = np.exp(-2.0 * (np.pi * radius) ** 2 * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(field) * gain))


def cracks(rng, count):
    """이리저리 꺾이는 가는 금. 1이 금."""
    field = np.zeros((SIZE, SIZE))
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        heading = rng.uniform(0, 2 * np.pi)
        angle = heading
        for step in range(rng.integers(160, 460)):
            # 큰 방향은 지키면서 몇 픽셀마다 꺾인다.
            if rng.random() < 0.16:
                angle = heading + rng.normal(0, 0.6)
            x += np.cos(angle)
            y += np.sin(angle)
            field[int(y) % SIZE, int(x) % SIZE] = 1.0
    return field


def main(prefix):
    rng = np.random.default_rng(12)
    broad = even(noise(rng, 2, 30, 2.0)) - 0.5
    mottled = even(noise(rng, 10, 120, 1.5)) - 0.5
    trowel = noise(rng, 8, 160, 1.6, (1.0, 5.0)) * 0.5 + noise(rng, 8, 160, 1.6, (5.0, 1.0)) * 0.5
    grain = rng.normal(0, 1, (SIZE, SIZE))
    grain = blur(grain, 0.7)
    grain /= grain.std()
    line = cracks(rng, 5)
    crack = np.clip(blur(line, 0.7) * 1.8, 0, 1)
    crack_soft = np.clip(blur(line, 5.0) * 9.0, 0, 1)
    # 줄눈: 슬래브마다 가장자리에서의 거리(픽셀).
    cell = SIZE // SLABS
    ramp = np.abs(np.arange(SIZE) % cell - cell / 2)
    ramp = cell / 2 - ramp
    dx, dy = np.meshgrid(ramp, ramp)
    joint_distance = np.minimum(dx, dy) + mottled * 1.2
    joint = np.clip(1.0 - (joint_distance - 1.0) / 1.6, 0, 1)
    joint_soft = np.exp(-np.maximum(joint_distance, 0) / 14.0)
    slab = np.kron(rng.uniform(-1, 1, (SLABS, SLABS)), np.ones((cell, cell)))
    pits = np.clip((even(noise(rng, 60, 250, 0.6)) - 0.965) * 40, 0, 1)

    value = 0.60 + broad * 0.13 + mottled * 0.09 + trowel * 0.012 + grain * 0.016 + slab * 0.025
    value -= crack * 0.2 + crack_soft * 0.06 + joint * 0.32 + joint_soft * 0.07 + pits * 0.12
    warm = 0.03 + broad * 0.03 + joint_soft * 0.02 + crack_soft * 0.03
    color = np.stack([value * (1 + warm), value, value * (1 - warm * 1.4)], axis=-1)

    height = trowel * 0.10 + mottled * 0.5 + grain * 0.10 - joint * 5.0 - crack * 2.2 - pits * 1.8
    height = blur(height, 0.6)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    normal = np.stack([-gx, gy, np.ones_like(gx) * 1.6], axis=-1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)

    occlusion = 1.0 - joint * 0.55 - crack * 0.35 - pits * 0.3
    rough = 0.74 - broad * 0.18 + mottled * 0.1 + joint * 0.15 + crack * 0.1
    arm = np.stack([occlusion, rough, np.zeros_like(rough)], axis=-1)
    for name, data in [("diff", color), ("nor", normal * 0.5 + 0.5), ("arm", arm)]:
        pixels = (np.clip(data, 0, 1) * 255 + 0.5).astype(np.uint8)
        Image.fromarray(pixels).save(f"{prefix}_{name}.jpg", quality=86)


if __name__ == "__main__":
    main(sys.argv[1])
