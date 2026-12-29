"""효과 그림 한 장(game/fx/fx_atlas.png)을 코드로 그린다: 굴뚝의 연기와 불, 불꽃, 파편, 탄흔, 그을음.
총구 화염과 폭발, 먼지는 유체로 풀어 따로 묶는다(fx_sims.py, make_fx_sheets.py).

python3 tools/asset_pipeline/make_fx_atlas.py game/fx/fx_atlas.png   (numpy, scipy, Pillow)

1024x1024, 128픽셀 칸 8x8. 칸 번호는 왼쪽 위부터 오른쪽으로 센다(game/fx/fx_hub.gd의 칸 상수와 같은 번호).
채널: R 물체의 밝기(위에서 빛을 받은 그늘. A를 곱해 둔다), G 열(불꽃 색의 정도, 스스로 빛난다),
A 가리는 정도. 탄흔 칸(0~7, 32~39)은 열이 없으므로 G, B에 파인 모양의 기울기(오른쪽, 위)를 담는다.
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
    streak = np.exp(-(y / (0.34 + 0.24 * x)) ** 2) * smooth(-0.95, 0.6, x) * smooth(0.95, 0.72, x)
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


def wobble(seed, amount, count):
    x, y = grid()
    angle = np.arctan2(y, x)
    local = np.random.default_rng(seed)
    total = np.zeros_like(x)
    for k in range(2, 2 + count):
        total += np.sin(angle * k + local.uniform(0, 6.28)) * local.uniform(0.4, 1.0) / k ** 0.6
    return total * amount


def relief(cell, height, bright, a, steep=1.0):
    """파인 모양(height, 표면이 0, 칸 폭의 절반이 1)에서 기울기와 그늘을 셈해 넣는다."""
    height = gaussian_filter(height, 0.6)
    down, right = np.gradient(height, 2.0 / CELL)
    slope = np.sqrt(1 + (steep * right) ** 2 + (steep * down) ** 2)
    nx, ny = -right * steep / slope, down * steep / slope
    # 옴폭한 곳은 둘레보다 낮은 만큼 하늘이 덜 보인다.
    hollow = sum(np.clip(gaussian_filter(height, w) - height, 0, 1) * k for w, k in ((2, 3.0), (6, 2.2), (14, 1.4)))
    r = np.clip(bright * np.exp(-hollow), 0, 1)
    x, y = grid()
    keep = smooth(1.0, 0.93, np.maximum(abs(x), abs(y)))
    a = np.clip(a, 0, 1) * keep
    row, column = divmod(cell, 8)
    # 기울기는 거친 단으로도 충분하다(파일이 작아진다). 보이지 않는 곳은 편평하게 둔다.
    nx, ny = (np.round(n * (a > 0.02) * 14) / 14 for n in (nx, ny))
    part = np.stack([r * a, 0.5 + 0.5 * nx, 0.5 + 0.5 * ny, a], axis=-1)
    atlas[row * CELL:(row + 1) * CELL, column * CELL:(column + 1) * CELL] = np.clip(part, 0, 1)


def chipped(seed, reach, planes, steep):
    """돌처럼 모나게 떨어져 나간 자리: 저마다 다른 기울기로 깎인 면이 만나 가운데로 깊어진다."""
    x, y = grid()
    local = np.random.default_rng(seed)
    warp = cloud(CELL, 4, 1.9, seed + 1)
    x, y = x + (warp[0] - 0.5) * 0.16, y + (warp[2] - 0.5) * 0.16
    top = np.full_like(x, -9.0)
    for k in range(planes):
        at = (k + local.uniform(-0.4, 0.4)) / planes * 2 * np.pi
        edge = reach * local.uniform(0.62, 1.12)
        top = np.maximum(top, local.uniform(0.6, 1.5) * steep * (x * np.cos(at) + y * np.sin(at) - edge))
    # 층이 지며 떨어진다.
    step = np.minimum(top, 0)
    return step + 0.02 * np.sin(step * 70) * (step < -0.01)


def cracks_of(seed, count, reach, thin=0.014):
    x, y = grid()
    r, angle = np.hypot(x, y), np.arctan2(y, x)
    local = np.random.default_rng(seed)
    bend = (cloud(CELL, 4, 2.0, seed + 3)[0] - 0.5) * 0.9
    out = np.zeros_like(r)
    for _ in range(count):
        at, far = local.uniform(0, 6.28), reach * local.uniform(0.6, 1.0)
        away = np.angle(np.exp(1j * (angle - at - bend * r)))
        out = np.maximum(out, np.exp(-(away * r / thin) ** 2) * smooth(far, far * 0.35, r))
    return out


def holes():
    x, y = grid()
    r = np.hypot(x, y)
    fine = cloud(CELL, 8, 1.1, 700)
    middle = cloud(CELL, 8, 1.7, 701)
    # 콘크리트(32, 33, 4): 모나게 떨어진 옅은 분화구, 가운데의 깊은 구멍, 실금, 둘레에 앉은 가루.
    for k, cell in enumerate((32, 33, 4)):
        crater = chipped(410 + k * 9, 0.52, 8, 0.55)
        inside = smooth(-0.004, -0.05, crater)
        pit = smooth(0.27, 0.13, r + wobble(420 + k, 0.03, 5) + (fine[k] - 0.5) * 0.08)
        cracks = cracks_of(430 + k, 5, 0.92)
        powder = smooth(0.92, 0.42, r + (middle[k] - 0.5) * 0.6) * (0.25 + 0.35 * fine[k])
        height = crater + (fine[k] - 0.5) * 0.05 * inside - 0.42 * pit - 0.05 * cracks
        bright = 0.80 + (fine[k] - 0.5) * 0.30 + 0.16 * np.exp(-((crater + 0.03) / 0.03) ** 2)
        bright = bright * (1 - 0.72 * pit) * (1 - 0.45 * cracks)
        relief(cell, height, bright, np.maximum.reduce([inside * 0.97, pit, cracks * 0.75, powder]))
    # 철판(34, 35, 5): 매끈한 구멍, 말려 올라온 테, 둘레의 칠이 비늘처럼 벗겨져 쇠가 드러난다.
    for k, cell in enumerate((34, 35, 5)):
        edge = r + wobble(450 + k, 0.010, 8) + (fine[k + 2] - 0.5) * 0.035
        pit = smooth(0.225, 0.185, edge)
        lip = np.exp(-((edge - 0.265) / 0.050) ** 2) * (0.75 + 0.5 * middle[k + 1])
        bare = smooth(0.02, -0.04, edge - 0.50 - wobble(455 + k, 0.09, 8) + (fine[k] - 0.5) * 0.10)
        soot = smooth(0.80, 0.25, r + (middle[k + 3] - 0.5) * 0.5)
        height = 0.13 * lip - 0.60 * pit - 0.10 * smooth(0.85, 0.2, r) + 0.018 * bare * (fine[k + 3] - 0.5)
        bright = 0.66 + 0.40 * lip + (fine[k] - 0.5) * 0.34
        bright = bright * (1 - 0.94 * pit)
        relief(cell, height, np.where(bare > 0.4, bright, 0.22), np.maximum.reduce([bare * 0.94, lip, pit, soot * 0.35]), 0.9)
    # 나무(36, 37): 결을 따라 뜯긴 섬유, 옅은 속살, 작고 검은 구멍.
    for k in range(2):
        strand = cloud(CELL, 4, 0.7, 460 + k)[0]
        strand = gaussian_filter(strand, (9, 0.7))
        strand = (strand - strand.min()) / (strand.max() - strand.min())
        torn = np.hypot(x * 2.3 + wobble(465 + k, 0.05, 6), y * (0.98 + 0.25 * k)) + (strand - 0.5) * 0.75
        open_ = smooth(0.62, 0.40, torn)
        pit = smooth(0.20, 0.12, np.hypot(x * 1.2, y * 0.85) + (strand - 0.5) * 0.12)
        height = -0.12 * open_ + (strand - 0.5) * 0.22 * open_ - 0.45 * pit + 0.05 * np.exp(-((torn - 0.62) / 0.06) ** 2)
        bright = (0.82 + (strand - 0.5) * 0.65) * (1 - 0.88 * pit)
        relief(36 + k, height, bright, np.maximum(open_ * 0.96, pit), 0.8)
    # 흙과 모래(38), 눈(2): 옴폭 꺼지고 둘레로 밀려난 턱. 눈은 더 깊고 매끈하다.
    for cell, k, rough in ((38, 0, 1.0), (2, 1, 0.45)):
        edge = r + (middle[k + 5] - 0.5) * 0.35 * rough + wobble(480 + k, 0.03, 5)
        bowl = smooth(0.50, 0.10, edge)
        lip = np.exp(-((edge - 0.56) / 0.13) ** 2)
        height = -0.42 * bowl + 0.12 * lip * (0.5 + middle[k]) + (fine[k + 5] - 0.5) * 0.09 * rough * smooth(0.9, 0.5, r)
        bright = 0.72 + 0.12 * lip - 0.22 * bowl * (1.6 - rough) + (fine[k + 5] - 0.5) * 0.35 * rough
        cover = smooth(0.92, 0.55, edge) * (0.5 + 0.7 * fine[k + 5] * rough + 0.4 * (1 - rough))
        relief(cell, height, bright, np.maximum(cover * 0.92, bowl))
    # 벽돌과 회벽(39, 3): 겉이 넓게 떨어져 속이 드러나고, 가장자리는 층이 진 두께가 보인다.
    for k, cell in enumerate((39, 3)):
        flake = chipped(490 + k * 7, 0.74, 9, 1.6)
        gone = smooth(-0.005, -0.06, flake)
        core = chipped(495 + k * 7, 0.36, 7, 0.7)
        pit = smooth(0.24, 0.12, r + (fine[k + 1] - 0.5) * 0.08)
        height = np.maximum(flake, -0.10) + core * 0.6 - 0.40 * pit + (fine[k + 1] - 0.5) * 0.06 * gone
        bright = 0.74 + (fine[k + 1] - 0.5) * 0.32 + 0.22 * np.exp(-((flake + 0.05) / 0.04) ** 2)
        relief(cell, height, bright * (1 - 0.75 * pit), np.maximum(gone * 0.96, cracks_of(498 + k, 4, 0.95) * 0.6))
    # 유리(0, 1): 하얗게 부서진 속, 방사선과 동심원의 금, 뚫린 구멍.
    for k in range(2):
        rays = cracks_of(500 + k, 13, 1.05, 0.011)
        rings = np.zeros_like(r)
        for at in (0.34, 0.55, 0.78):
            rings = np.maximum(rings, np.exp(-((r + wobble(510 + k + int(at * 100), 0.035, 7) - at) / 0.012) ** 2))
        rings *= smooth(0.45, 0.7, cloud(CELL, 4, 2.2, 515 + k)[1] + 0.2)
        frost = smooth(0.36, 0.16, r + (fine[k + 3] - 0.5) * 0.25)
        pit = smooth(0.13, 0.09, r + wobble(520 + k, 0.02, 5))
        height = -0.3 * pit + 0.05 * rays + 0.04 * rings + (fine[k + 3] - 0.5) * 0.12 * frost
        bright = (0.88 + 0.12 * fine[k]) * (1 - 0.95 * pit)
        relief(k, height, bright, np.maximum.reduce([rays * 0.8, rings * 0.55, frost * 0.8, pit]))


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


smoke(8)
fire(16)
small_things()
holes()
sprays()
big_things()
# 손실 없이 넣는다(R/A 나눗셈이 압축 얼룩을 키운다). 64단이면 손실 압축보다도 작다.
image = np.round(np.round(np.clip(atlas, 0, 1) * 63) / 63 * 255).astype(np.uint8)
blank = (image[..., 3] == 0) & ((image[..., 1] == 0) | (abs(image[..., 1].astype(int) - 128) < 4))
image[blank] = 0
Image.fromarray(image, "RGBA").save(sys.argv[1], optimize=True)
