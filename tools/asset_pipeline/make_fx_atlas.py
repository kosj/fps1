"""효과 그림 한 장(game/fx/fx_atlas.png)을 코드로 그린다: 총구 화염, 연기, 불덩이, 불꽃, 파편, 탄흔, 그을음.

python3 tools/asset_pipeline/make_fx_atlas.py game/fx/fx_atlas.png   (numpy, scipy, Pillow)

1024x1024, 128픽셀 칸 8x8. 칸 번호는 왼쪽 위부터 오른쪽으로 센다(game/fx/fx_hub.gd의 칸 상수와 같은 번호).
채널: R 물체의 밝기(위에서 빛을 받은 그늘. A를 곱해 둔다), G 열(불꽃 색의 정도, 스스로 빛난다),
A 가리는 정도.
"""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

CELL = 128
rng = np.random.default_rng(7)
atlas = np.zeros((CELL * 8, CELL * 8, 4), dtype=np.float32)


def cloud(size, layers, slope, seed):
    """부드럽게 이어지는 3차원 잡음(0~1). layers 방향으로 잘라 움직이는 그림의 장면으로 쓴다."""
    local = np.random.default_rng(seed)
    shape = (layers, size, size)
    freq = np.sqrt(
        (np.fft.fftfreq(layers)[:, None, None] * layers * 1.0) ** 2
        + (np.fft.fftfreq(size)[None, :, None] * size) ** 2
        + (np.fft.rfftfreq(size)[None, None, :] * size) ** 2
    )
    amount = np.where(freq > 0, 1.0 / np.maximum(freq, 1.0) ** slope, 0.0)
    amount[freq < 2.0] *= 0.4
    phase = np.exp(2j * np.pi * local.random(amount.shape))
    field = np.fft.irfftn(amount * phase, s=shape, axes=(0, 1, 2))
    order = field.argsort(axis=None).argsort().reshape(shape)
    return (order / order.size).astype(np.float32)


def grid(size=CELL):
    axis = (np.arange(size) + 0.5) / size * 2 - 1
    return np.meshgrid(axis, axis)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def put(cell, r, g, a, size=1):
    y, x = divmod(cell, 8)
    n = CELL * size
    edge_x, edge_y = grid(n)
    # 칸 가장자리는 비워 둔다: 이웃 칸이 번져 들어오지 않는다.
    keep = smooth(1.0, 0.93, np.maximum(abs(edge_x), abs(edge_y)))
    part = np.stack([np.clip(r, 0, 1) * np.clip(a * keep, 0, 1), g * keep, np.zeros_like(r), a * keep], axis=-1)
    atlas[y * CELL:y * CELL + n, x * CELL:x * CELL + n] = np.clip(part, 0, 1)


def shade(density, strength=2.6):
    """위에서 비춘 것처럼 밝고 어두운 자리."""
    above = np.roll(density, 5, axis=0) + 0.6 * np.roll(np.roll(density, 4, axis=0), -3, axis=1)
    lit = 0.62 + strength * (density * 1.6 - above) * 0.32
    return np.clip(gaussian_filter(lit, 0.8), 0.12, 1.0)


def muzzle_front(cell, seed):
    x, y = grid()
    local = np.random.default_rng(seed)
    r = np.hypot(x, y)
    angle = np.arctan2(y, x)
    # 가스가 새는 갈래 서너 개: 길이와 굵기가 제각각이고 끝으로 갈수록 흐려진다.
    points = local.integers(3, 6)
    rays = np.zeros_like(r)
    bend = (cloud(CELL, 4, 2.6, seed + 40)[1] - 0.5) * 0.9
    for k in range(points):
        at = (k + local.uniform(-0.35, 0.35)) / points * 2 * np.pi
        reach = local.uniform(0.40, 1.0)
        wide = local.uniform(0.16, 0.34)
        away = np.angle(np.exp(1j * (angle + bend * r - at)))
        beam = np.exp(-(away / (wide * (1.2 - r / reach * 0.75).clip(0.10))) ** 2)
        rays = np.maximum(rays, beam * smooth(reach, 0.0, r) ** 1.3)
    rough = cloud(CELL, 4, 1.8, seed + 50)[1]
    puff = smooth(0.62, 0.05, r + (rough - 0.5) * 0.55) * 0.55
    core = np.exp(-(r / 0.20) ** 2)
    heat = np.clip(core * 1.2 + np.maximum(rays * (0.45 + 0.75 * rough), puff * (0.4 + 0.8 * rough)), 0, 1)
    put(cell, heat, heat, heat * 0.35)


def muzzle_side(cell, seed):
    """왼쪽 가장자리의 총구에서 오른쪽으로 뻗는 불길."""
    x, y = grid()
    local = np.random.default_rng(seed)
    t = (x + 0.92) / 1.85
    rough = cloud(CELL, 4, 1.5, seed + 80)[1]
    bend = (cloud(CELL, 4, 2.4, seed + 90)[1] - 0.5) * 0.25 * t.clip(0)
    wide = 0.05 + 0.34 * np.sqrt(t.clip(0)) * (1 - t.clip(0, 1)) ** 0.7
    long = local.uniform(0.7, 0.98)
    body = np.exp(-((y + bend) / wide.clip(0.02)) ** 2) * smooth(long, 0.05, t) * (t > 0)
    lobes = np.exp(-(((abs(y) - 0.30) - 0.25 * t) / 0.09) ** 2) * smooth(0.42, 0.02, t) * (t > 0) * 0.7
    heat = np.clip(body * (0.75 + 0.7 * rough) * 1.35 + lobes * rough, 0, 1)
    put(cell, heat, heat, heat * 0.35)


def billow(size, balls, noise, fine, swirl=0.22, soft=0.10):
    """둥근 덩이(x, y, 반지름)를 뭉친 연기의 두께와 밝기. 위 왼쪽에서 빛을 받아 덩이마다 볕과 그늘이 있다."""
    x, y = grid(size)
    x = x + (noise[0] - 0.5) * swirl
    y = y + (noise[1] - 0.5) * swirl
    total = np.zeros((size, size))
    for bx, by, radius in balls:
        d = np.hypot(x - bx, y - by) / radius
        lump = np.sqrt(np.clip(1 - d ** 2, 0, 1)) * radius
        total += np.exp(lump / soft) - 1
    height = np.log1p(total) * soft
    rough = height + (fine - 0.5) * 0.055 * smooth(0.0, 0.25, height)
    rough = gaussian_filter(rough, size / 128 * 1.5)
    down, right = np.gradient(rough, 2.0 / size)
    normal = np.stack([-right, -down, np.full_like(rough, 0.8)])
    normal /= np.linalg.norm(normal, axis=0)
    lit = normal[0] * -0.42 + normal[1] * -0.76 + normal[2] * 0.42
    # 연기는 속에서 빛이 퍼지므로 그늘도 아주 어둡지는 않다.
    return height, np.clip(0.62 + 0.46 * lit - 0.10 * y, 0.26, 1.0)


def smoke(first):
    """뭉게뭉게 피었다가 구멍이 나며 옅어지는 연기. 크기는 줄지 않는다(사라질 때 점으로 보이지 않게)."""
    x, y = grid()
    r = np.hypot(x, y)
    noise = cloud(CELL, 64, 3.0, 11)
    fine = cloud(CELL, 64, 2.2, 12)
    local = np.random.default_rng(13)
    around = [(k / 11 * 6.28 + local.uniform(-0.2, 0.2), local.uniform(0.40, 0.54), local.uniform(0.17, 0.30))
              for k in range(11)]
    around += [(k / 5 * 6.28 + local.uniform(-0.4, 0.4), local.uniform(0.16, 0.28), local.uniform(0.18, 0.28))
               for k in range(5)]
    for frame in range(8):
        age = frame / 7
        reach = 0.86 + 0.30 * age
        balls = [(0.0, 0.0, 0.40)] + [
            (np.cos(at) * away * reach, np.sin(at) * away * reach, wide) for at, away, wide in around]
        wisps = noise[frame * 2] * 0.55 + fine[frame * 2] * 0.45
        bend = noise * 0.45 + fine * 0.55
        thick, lit = billow(CELL, balls, (bend[frame * 2], bend[frame * 2 + 24]), fine[frame], 0.20, 0.045)
        body = smooth(0.0, 0.40, thick * (0.45 + 1.1 * wisps))
        eaten = smooth(0.55 * age - 0.12, 0.55 * age + 0.30 + 0.45 * age, wisps + 0.30 * body)
        density = gaussian_filter(body * eaten, 0.8 + 1.6 * age) * smooth(1.0, 0.72, r)
        # 옅어지면 덩이의 그늘도 풀린다.
        put(first + frame, lit * (1 - 0.6 * age) + 0.80 * 0.6 * age, np.zeros_like(r),
            density ** 0.9 * (1.0 - 0.4 * age))


def fire(first):
    x, y = grid()
    r = np.hypot(x, y)
    noise = cloud(CELL, 64, 2.6, 21)
    fine = cloud(CELL, 64, 1.7, 22)
    for frame in range(8):
        age = frame / 7
        n = noise[frame * 2] * 0.7 + fine[frame * 2] * 0.3
        size = 0.55 + 0.38 * np.sqrt(age)
        ball = smooth(size + 0.12, size - 0.42, r + (n - 0.5) * 0.8)
        density = np.clip(ball * 1.25, 0, 1) * smooth(age * 0.55, age * 0.55 + 0.3, n + ball * 0.35)
        heat = np.clip(density * (1.25 - 1.35 * age) + (n - 0.55) * (1.7 - 0.9 * age) * density, 0, 1)
        heat *= smooth(1.0, 0.75, age)
        soot = shade(density, 2.2) * (0.5 + 0.3 * age)
        put(first + frame, soot, heat, np.clip(density * 1.1, 0, 1) * (1 - 0.35 * age))


def small_things():
    x, y = grid()
    r = np.hypot(x, y)
    zero = np.zeros_like(r)
    # 24 불꽃 줄기(가로로 길다), 25 불티 점
    streak = np.exp(-(y / (0.07 + 0.05 * x)) ** 2) * smooth(-0.95, 0.5, x) * smooth(0.95, 0.7, x)
    put(24, streak, streak, streak * 0.4)
    dot = np.clip(np.exp(-(r / 0.22) ** 2) * 1.2, 0, 1)
    put(25, dot, dot, dot * 0.5)
    # 26~28 모난 파편
    for k in range(3):
        local = np.random.default_rng(300 + k)
        inside = np.full_like(r, 9.0)
        lit = np.zeros_like(r)
        for side in range(local.integers(5, 7)):
            at = side * 1.15 + local.uniform(-0.3, 0.3)
            gap = local.uniform(0.35, 0.72) - (x * np.cos(at) + y * np.sin(at))
            lit = np.where(gap < inside, 0.65 - 0.3 * np.sin(at), lit)
            inside = np.minimum(inside, gap)
        put(26 + k, lit * (0.8 + 0.4 * cloud(CELL, 4, 1.3, 310 + k)[0]), zero, smooth(0.0, 0.05, inside))
    # 29 알갱이가 섞인 흩뿌림(눈, 흙)
    n = cloud(CELL, 4, 1.0, 330)[0]
    wide = cloud(CELL, 4, 2.0, 331)[0]
    spray = smooth(0.95, 0.1, r + (wide - 0.5) * 0.7)
    grain = smooth(0.72 - 0.5 * spray, 0.80 - 0.35 * spray, n) * spray
    put(29, 0.6 + 0.4 * n, zero, np.clip(gaussian_filter(grain, 0.7) + spray ** 2 * 0.35, 0, 1))
    # 30 고리, 31 부드러운 빛
    ring = np.exp(-((r - 0.74) / 0.10) ** 2) * (0.6 + 0.8 * wide)
    put(30, np.full_like(r, 0.9), zero, np.clip(ring, 0, 1))
    glow = smooth(1.0, 0.0, r) ** 2
    put(31, glow, glow, glow * 0.35)


def holes():
    x, y = grid()
    r = np.hypot(x, y)
    angle = np.arctan2(y, x)
    zero = np.zeros_like(r)

    def wobble(seed, amount, count):
        local = np.random.default_rng(seed)
        total = np.zeros_like(r)
        for k in range(2, 2 + count):
            total += np.sin(angle * k + local.uniform(0, 6.28)) * local.uniform(0.4, 1.0) / k ** 0.6
        return total * amount

    # 32, 33 콘크리트: 넓게 떨어져 나간 밝은 자리와 어두운 구멍, 실금.
    for k in range(2):
        n = cloud(CELL, 4, 1.4, 400 + k)[0]
        chip = smooth(0.66, 0.38, r + wobble(410 + k, 0.08, 6) + (n - 0.5) * 0.35)
        pit = smooth(0.30, 0.19, r + wobble(420 + k, 0.03, 4))
        cracks = np.zeros_like(r)
        local = np.random.default_rng(430 + k)
        for _ in range(4):
            at = local.uniform(0, 6.28)
            away = np.angle(np.exp(1j * (angle - at - 0.4 * (r - 0.4))))
            cracks = np.maximum(cracks, np.exp(-(away * r / 0.018) ** 2) * smooth(0.95, 0.4, r))
        # 옴폭 패인 자리: 아래쪽 비탈이 빛을 받고 위쪽 비탈은 그늘진다.
        bowl = 0.62 + 0.34 * (y * 0.7 + x * 0.25) / 0.7 + (n - 0.5) * 0.4
        lit = bowl * (1 - pit) * (1 - cracks * 0.8)
        put(32 + k, lit, zero, np.clip(np.maximum(np.maximum(chip * 0.8, pit), cracks * 0.55), 0, 1))
    # 34, 35 철판: 또렷한 구멍, 말려 올라간 밝은 테, 벗겨진 칠.
    for k in range(2):
        n = cloud(CELL, 4, 1.3, 440 + k)[0]
        edge = r + wobble(450 + k, 0.025, 5)
        pit = smooth(0.25, 0.20, edge)
        rim = np.exp(-((edge - 0.31) / 0.055) ** 2)
        bare = smooth(0.60, 0.42, edge + (n - 0.5) * 0.3)
        lit = np.clip(0.42 + rim * (0.55 - 0.65 * y) + (n - 0.5) * 0.2, 0, 1) * (1 - pit)
        put(34 + k, lit, zero, np.clip(np.maximum(np.maximum(bare * 0.75, rim), pit), 0, 1))
    # 36, 37 나무: 결을 따라 길게 뜯긴 자리.
    for k in range(2):
        grainy = cloud(CELL, 4, 1.2, 460 + k)[0]
        long = np.hypot(x * 1.9 + (grainy - 0.5) * 0.35, y * 0.95)
        chip = smooth(0.68, 0.36, long)
        pit = smooth(0.22, 0.13, np.hypot(x * 1.15, y * 0.9))
        lit = (0.75 + 0.4 * np.sin(x * 60 + grainy * 5) * 0.5 + (grainy - 0.5) * 0.4) * (1 - pit)
        put(36 + k, lit, zero, np.clip(np.maximum(chip * 0.9, pit), 0, 1))
    # 38 무른 땅과 눈의 자국
    n = cloud(CELL, 4, 1.5, 480)[0]
    dent = smooth(0.60, 0.15, r + (n - 0.5) * 0.35)
    lip = np.exp(-((r + (n - 0.5) * 0.3 - 0.55) / 0.12) ** 2)
    put(38, np.clip(0.35 + lip * 0.65 + 0.3 * y, 0, 1), zero, np.clip(dent * 0.85 + lip * 0.5, 0, 1))
    # 39 벽돌·회벽: 크게 떨어져 나간 자리
    n = cloud(CELL, 4, 1.5, 481)[0]
    chip = smooth(0.84, 0.62, r + wobble(482, 0.12, 7) + (n - 0.5) * 0.45)
    pit = smooth(0.26, 0.15, r)
    lit = (0.72 + 0.35 * y + (n - 0.5) * 0.4) * (1 - pit)
    put(39, lit, zero, np.clip(np.maximum(chip * 0.92, pit), 0, 1))


def sprays():
    x, y = grid()
    r = np.hypot(x, y)
    zero = np.zeros_like(r)
    # 40~43 피안개: 방울이 섞인 흩뿌림. 뒤로 갈수록 성기다.
    wide = cloud(CELL, 16, 1.9, 500)
    fine = cloud(CELL, 16, 0.9, 501)
    for k in range(4):
        body = smooth(0.92, 0.05, r + (wide[k * 2] - 0.5) * 0.9)
        drops = smooth(0.78 - 0.35 * body, 0.86 - 0.35 * body, gaussian_filter(fine[k * 2], 0.9))
        drops = smooth(0.2, 0.6, gaussian_filter(drops, 0.8))
        mist = body ** 1.6 * (0.75 - 0.17 * k)
        put(40 + k, 0.55 + 0.45 * wide[k * 2], zero, np.clip(mist + drops * body, 0, 1))
    # 44, 45 표면에서 부채꼴로 솟는 먼지: 아래 가운데에서 위로 퍼진다.
    for k in range(2):
        n = cloud(CELL, 4, 2.3, 520 + k)[0] * 0.65 + cloud(CELL, 4, 1.7, 530 + k)[0] * 0.35
        t = (0.95 - y) / 1.8
        fan = np.exp(-(x / (0.12 + 0.62 * t.clip(0))) ** 2) * smooth(0.0, 0.06, t) * smooth(1.0, 0.25, t)
        density = fan * smooth(0.30, 0.75, n * 0.75 + fan * 0.45)
        put(44 + k, shade(density), zero, np.clip(density * 1.1, 0, 1))
    # 46, 47 나무 가시
    for k in range(2):
        tilt = -0.12 + 0.2 * k
        wide_at = 0.10 * smooth(-0.9, -0.2, x) * smooth(0.95, 0.1, x) + 0.012
        inside = wide_at - abs(y - tilt * x)
        lit = 0.72 + 0.3 * np.sin(y * 70)
        put(46 + k, lit, zero, smooth(0.0, 0.03, inside) * (abs(x) < 0.9))


def big_things():
    n = CELL * 2
    x, y = grid(n)
    r = np.hypot(x, y)
    zero = np.zeros_like(r)
    angle = np.arctan2(y, x)
    # 48 그을음: 가운데가 짙고 바깥으로 살을 뻗는다.
    noise = cloud(n, 4, 1.7, 600)[0]
    rays = np.zeros_like(r)
    local = np.random.default_rng(601)
    for _ in range(26):
        at = local.uniform(0, 6.28)
        reach = local.uniform(0.55, 0.98)
        away = np.angle(np.exp(1j * (angle - at)))
        rays = np.maximum(rays, np.exp(-(away / local.uniform(0.03, 0.10)) ** 2) * smooth(reach, 0.2, r))
    body = smooth(0.62, 0.05, r + (noise - 0.5) * 0.5)
    put(48, 0.12 + 0.25 * noise, zero, np.clip(body * 0.85 + rays * 0.5 * (0.5 + noise), 0, 1) * 0.92, 2)
    # 50 흙먼지 기둥(아래에서 위로): 큰 폭발용. 밑동은 넓게 퍼지며 옅어져 땅에 녹아든다.
    noise = cloud(n, 4, 2.8, 610)
    fine = cloud(n, 4, 2.0, 611)
    local = np.random.default_rng(612)
    balls = []
    for k in range(90):
        t = (k + local.uniform(0, 1)) / 90
        half = 0.13 + 0.30 * smooth(0.20, 0.75, t) + 0.26 * smooth(0.16, 0.0, t)
        balls.append((local.uniform(-1, 1) * half, 0.86 - 1.45 * t, local.uniform(0.07, 0.15) + 0.06 * t))
    bend = noise * 0.4 + fine * 0.6
    thick, lit = billow(n, balls, (bend[0], bend[2]), fine[1], 0.17, 0.03)
    t = (0.98 - y) / 1.9
    wisps = noise[1] * 0.5 + fine[2] * 0.5
    density = smooth(0.0, 0.24, thick * (0.35 + 1.3 * wisps)) * smooth(0.10, 0.55, wisps + 0.55 * smooth(0.0, 0.22, thick))
    density *= smooth(0.0, 0.20, t) * smooth(1.0, 0.80, t + (noise[3] - 0.5) * 0.2) * smooth(0.95, 0.75, abs(x))
    put(50, lit * (0.86 + 0.14 * smooth(0.0, 0.5, t)), zero, np.clip(gaussian_filter(density, 1.2), 0, 1), 2)
    # 52 섬광탄의 빛: 작은 속, 부드러운 둘레, 길고 가는 살. 살마다 길이와 굵기가 다르다.
    local = np.random.default_rng(620)
    rays = np.zeros_like(r)
    for index in range(30):
        at = local.uniform(0, 6.28)
        reach = local.uniform(0.35, 0.65) if index % 3 else local.uniform(0.80, 0.99)
        thin = local.uniform(0.006, 0.013)
        off = np.angle(np.exp(1j * (angle - at)))
        # 화면에서의 굵기가 끝으로 갈수록 가늘어진다(각도가 아니라 거리로 잰다).
        side = np.abs(np.sin(off)) * r + (np.abs(off) > 1.5)
        rays = np.maximum(rays, np.exp(-(side / (thin * (1.15 - r / reach).clip(0.12))) ** 2)
                          * smooth(reach, 0.05, r) ** 1.2)
    core = np.exp(-(r / 0.11) ** 2) * 1.25
    halo = 0.55 * np.exp(-r / 0.13) + 0.16 * smooth(0.85, 0.0, r) ** 2
    heat = np.clip(core + halo + rays * 0.85, 0, 1)
    put(52, heat, heat, np.clip(core, 0, 1) * 0.6, 2)
    # 54 폭발 섬광: 크고 뾰족한 별
    rays = np.zeros_like(r)
    local = np.random.default_rng(630)
    for _ in range(15):
        at = local.uniform(0, 6.28)
        reach = local.uniform(0.45, 1.0)
        away = np.angle(np.exp(1j * (angle - at)))
        rays = np.maximum(rays, np.exp(-(away / local.uniform(0.04, 0.12)) ** 2) * smooth(reach, 0.0, r))
    heat = np.clip(np.exp(-(r / 0.36) ** 2) * 1.4 + rays * 0.8, 0, 1)
    put(54, heat, heat, heat * 0.5, 2)


for index in range(4):
    muzzle_front(index, 100 + index)
    muzzle_side(4 + index, 200 + index)
smoke(8)
fire(16)
small_things()
holes()
sprays()
big_things()
# 손실 없이 넣는다(R/A 나눗셈이 압축 얼룩을 키운다). 64단이면 손실 압축보다도 작다.
image = np.round(np.round(np.clip(atlas, 0, 1) * 63) / 63 * 255).astype(np.uint8)
image[image[..., 3] + image[..., 1] == 0] = 0
Image.fromarray(image, "RGBA").save(sys.argv[1], optimize=True)
