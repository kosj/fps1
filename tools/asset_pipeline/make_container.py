"""칠한 컨테이너 철판의 텍스처(maps/textures/container_paint_{diff,nor,arm}.jpg)를 만든다.

타일 하나가 2.5 m이고, 실제 해상 컨테이너처럼 278 mm마다 깊이 36 mm의 사다리꼴 골이 아홉 줄 선다.
칠은 고르고 매끈하다: 세로 결을 넣으면 골판이 널빤지로 읽힌다. 때는 골 안쪽에 옅게, 녹과 벗겨진 칠은
바깥으로 나온 골의 긁힌 자리에만 있다. 잡음과 선으로 그린 것이라 저작권 문제가 없다.

diff 회색 칠(맵이 색을 곱한다). nor 골의 비탈과 우그러진 자리(OpenGL).
arm  R 골 안쪽의 그늘, G 거칠기, B 칠이 벗겨진 자리(금속 자리지만 셰이더가 녹 가면으로 읽는다).

실행: python3 tools/asset_pipeline/make_container.py maps/textures/container_paint   (numpy, Pillow)
"""
import sys

import numpy as np
from PIL import Image

from make_grunge import even
from make_grunge import noise as tile_noise

SIZE = 1024
METRES = 2.5
RIBS = 9
## 골 하나에서 [바깥 면, 비탈, 안쪽 면, 비탈]이 차지하는 몫(72, 68, 70, 68 mm)과 깊이(m).
OUTER, SLOPE, INNER = 72 / 278, 68 / 278, 70 / 278
DEPTH = 0.036
MEAN = 0.71


def noise(rng, low, high, slope, stretch=(1.0, 1.0)):
    field = tile_noise(rng, low, high, slope, stretch)
    return np.kron(field, np.ones((2, 2)))[:SIZE, :SIZE]


def blur(field, radius):
    freq = np.fft.fftfreq(SIZE)
    fx, fy = np.meshgrid(freq, freq)
    gain = np.exp(-2.0 * (np.pi * radius) ** 2 * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(field) * gain))


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ribs():
    """골의 높이(m, 바깥이 0)와 바깥 면·안쪽 면의 몫."""
    at = (np.arange(SIZE) + 0.5) / SIZE * RIBS % 1.0
    up = np.select(
        [at < OUTER, at < OUTER + SLOPE, at < OUTER + SLOPE + INNER],
        [0.0, (at - OUTER) / SLOPE, 1.0], 1.0 - (at - OUTER - SLOPE - INNER) / SLOPE)
    row = -DEPTH * up
    outer = (up < 0.02) * 1.0
    inner = (up > 0.98) * 1.0
    return [np.tile(line, (SIZE, 1)) for line in (row, outer, inner)]


def strokes(rng, count, length, lean, width):
    """긁힌 자국: 비스듬한 짧은 선들. 1이 자국."""
    field = np.zeros((SIZE, SIZE))
    for _ in range(count):
        x, y = rng.uniform(0, SIZE, 2)
        angle = rng.normal(0, lean)
        for _step in range(int(rng.uniform(0.3, 1.0) * length)):
            x += np.cos(angle)
            y += np.sin(angle)
            for wide in range(width):
                field[int(y + wide) % SIZE, int(x) % SIZE] = 1.0
    return field


def main(prefix):
    rng = np.random.default_rng(41)
    height, outer, inner = ribs()
    slope = 1.0 - outer - inner
    broad = even(noise(rng, 2, 24, 2.0)) - 0.5
    cloudy = even(noise(rng, 12, 160, 1.4)) - 0.5
    grain = blur(rng.normal(0, 1, (SIZE, SIZE)), 0.8)
    grain /= grain.std()

    # 우그러진 자리: 넓고 얕은 것 몇, 바깥 골만 눌린 것 몇.
    dents = np.zeros((SIZE, SIZE))
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    for index in range(9):
        cx, cy = rng.uniform(0, SIZE, 2)
        wide = rng.uniform(26, 90)
        dx = (xx - cx + SIZE / 2) % SIZE - SIZE / 2
        dy = (yy - cy + SIZE / 2) % SIZE - SIZE / 2
        dents -= np.exp(-((dx / wide) ** 2 + (dy / (wide * rng.uniform(0.5, 1.4))) ** 2)) * rng.uniform(0.004, 0.011)

    # 벗겨진 칠: 바깥 골을 가로로 긁고 간 자국과, 그 둘레에 번진 작은 점.
    scraped = strokes(rng, 70, 130, 0.10, 1) + strokes(rng, 14, 200, 0.05, 3)
    scraped = np.clip(scraped, 0, 1) * outer
    spots = even(blur(noise(rng, 6, 200, 1.0), 1.6))
    near = np.clip(blur(scraped, 9) * 5, 0, 1)
    edge = np.clip(blur(outer * (np.roll(outer, 3, 1) < 0.5) + outer * (np.roll(outer, -3, 1) < 0.5), 1.0) * 1.6, 0, 1)
    chips = smooth(0.985, 0.995, spots + near * 0.10 * outer + edge * 0.020 + broad * 0.012)
    bare = np.clip(np.maximum(blur(scraped, 0.6) * 1.3 * smooth(0.3, 0.5, spots), chips), 0, 1)
    halo = np.clip(blur(bare, 5) * 2.2, 0, 1)

    # 골 안쪽에 앉은 먼지와 빗물 때. 세기는 옅고, 줄이 아니라 얼룩이다.
    soot = inner * (0.5 + cloudy) + slope * 0.25
    paint = 1.0 + 0.05 * broad + 0.035 * cloudy + 0.004 * grain
    paint *= 1.0 - 0.10 * inner - 0.05 * slope - 0.07 * soot
    paint *= 1.0 + 0.10 * edge
    paint *= 1.0 - 0.10 * halo
    # 모서리에 고인 가는 그늘: 골의 옆선이 또렷해진다.
    groove = np.clip(blur(inner * (np.roll(inner, 2, 1) < 0.5) + inner * (np.roll(inner, -2, 1) < 0.5), 0.9) * 1.6, 0, 1)
    paint *= 1.0 - 0.16 * groove
    # 판을 이어 붙인 용접선 하나.
    seam = np.exp(-(((xx / SIZE * RIBS) - 4.0 - OUTER * 0.5) / 0.03) ** 2)
    paint *= 1.0 - 0.10 * seam
    paint *= 1.0 + 0.16 * bare
    linear = np.clip(paint, 0, None)
    colour = np.clip(linear * MEAN / linear.mean(), 0, 1)

    surface = blur(height, 0.9) + dents * (0.4 + 0.6 * outer) + seam * 0.0015 - bare * 0.0004
    surface += blur(cloudy, 3.0) * 0.0006
    step = METRES / SIZE
    right = (np.roll(surface, -1, 1) - np.roll(surface, 1, 1)) / (2 * step)
    down = (np.roll(surface, -1, 0) - np.roll(surface, 1, 0)) / (2 * step)
    normal = np.stack([-right, down, np.ones_like(right)], -1)
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)

    shade = 1.0 - 0.30 * inner - 0.14 * slope - 0.10 * groove
    rough = 0.50 + 0.10 * cloudy + 0.12 * soot + 0.25 * bare
    arm = np.clip(np.stack([shade, rough, bare], -1), 0, 1)

    def save(name, image, quality):
        Image.fromarray((np.clip(image, 0, 1) * 255 + 0.5).astype(np.uint8)).save(
            f"{prefix}_{name}.jpg", quality=quality, subsampling=0, optimize=True)

    save("diff", np.repeat(colour[..., None], 3, -1), 92)
    save("nor", normal * 0.5 + 0.5, 92)
    save("arm", arm, 88)
    print("mean", colour.mean(), "bare", bare.mean())


main(sys.argv[1])
