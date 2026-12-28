"""맵 재질이 함께 쓰는 얼룩 텍스처(maps/textures/grunge.jpg)를 만든다.

R 큰 얼룩, G 잔 얼룩과 이 빠진 자국, B 세로로 흘러내린 빗물 자국. 이음매 없이 반복되도록
주파수 영역에서 만든 잡음만 쓴다. 분포를 고르게 펴 두어 셰이더의 문턱값이 곧 덮이는 넓이다.

실행: python3 tools/asset_pipeline/make_grunge.py maps/textures/grunge.jpg   (numpy, Pillow)
"""
import sys

import numpy as np
from PIL import Image

SIZE = 512


def noise(rng, low, high, slope=1.0, stretch=(1.0, 1.0)):
    """low~high 주기(타일당)의 잡음. stretch로 가로·세로 주기를 다르게 늘인다."""
    freq = np.fft.fftfreq(SIZE) * SIZE
    fx, fy = np.meshgrid(freq * stretch[0], freq * stretch[1])
    radius = np.hypot(fx, fy)
    gain = np.where((radius >= low) & (radius <= high), 1.0 / np.maximum(radius, 1.0) ** slope, 0.0)
    phase = np.exp(1j * rng.uniform(0, 2 * np.pi, (SIZE, SIZE)))
    field = np.real(np.fft.ifft2(gain * phase))
    return field / field.std()


def even(field):
    """값의 분포를 0~1로 고르게 편다."""
    order = np.argsort(np.argsort(field, axis=None)).reshape(field.shape)
    return order / (field.size - 1)


def main(path):
    rng = np.random.default_rng(41)
    broad = even(noise(rng, 2, 64, 2.1) + 0.25 * noise(rng, 16, 90, 1.6))
    fine = even(noise(rng, 6, 200, 1.7) + 0.5 * np.maximum(noise(rng, 12, 160, 1.4), 0.0))
    streaks = even(noise(rng, 4, 200, 1.5, (1.0, 14.0)) + 0.5 * noise(rng, 2, 40, 2.0, (1.0, 2.0)))
    image = np.stack([broad, fine, streaks], axis=-1)
    Image.fromarray((image * 255 + 0.5).astype(np.uint8)).save(path, quality=88)


if __name__ == "__main__":
    main(sys.argv[1])
