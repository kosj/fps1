"""지평선의 먼 경치(산, 숲, 도시)를 한 장의 띠 그림으로 굽는다: maps/sky/<맵>_far.webp.

게임 영화의 매트 페인팅과 같은 방법이다. 빗방울 수십만 개로 깎은 지형에(1단계) 맵의 해 방향 그대로 빛과 그림자를
주고, 나무와 집을 세우고, 거리만큼 공기를 끼얹어 360도 파노라마로 그린다(2단계). 두 배 크기로 그려 줄인다.
게임은 이것을 원통 하나(삼각형 128개)에 입힌다(maps/dressing.gd의 add_far_view).

    python make_backdrop.py terrain outpost <작업 폴더>                          numba, numpy, scipy
    python make_backdrop.py paint   outpost <작업 폴더> maps/sky/outpost_far.webp   + Pillow

띠는 2048x512: 윗줄이 방위 0~180도(-Z에서 +X 쪽으로), 아랫줄이 180~360도. 높이는 LOW ~ HIGH도.
"""

import sys

import numpy as np

LOW, HIGH = -3.0, 17.0
WIDE, TALL = 4096, 256
SIZE = 2048
SPAN = 18000.0
EYE = 14.0

# sun: [파노라마의 u, 고도(도)] 맵 스크립트의 SKY_SUN과 고도. haze는 맵의 안개 색(sRGB), reach는 공기가 가리는 거리(m).
MAPS = {
    "outpost": {"steep": 1.55, "seed": 5, "tall": 1900.0, "near": 1500.0, "ridge": 1.0, "drops": 900000,
        "look": "snow", "sun": (0.47, 29.0), "sun_color": (1.0, 0.93, 0.84), "sun_power": 4.4,
        "sky": (0.50, 0.60, 0.80), "sky_power": 0.75, "haze": (0.70, 0.73, 0.78), "reach": 10500.0,
        "low_haze": 260.0},
    "harbor": {"steep": 1.2, "seed": 12, "tall": 1100.0, "near": 1500.0, "ridge": 0.8, "drops": 700000,
        "look": "fjord", "sun": (0.469, 30.0), "sun_color": (1.0, 0.95, 0.9), "sun_power": 1.6,
        "sky": (0.72, 0.78, 0.86), "sky_power": 1.0, "haze": (0.62, 0.66, 0.70), "reach": 4200.0,
        "low_haze": 200.0},
    "refinery": {"steep": 1.1, "seed": 21, "tall": 640.0, "near": 2000.0, "ridge": 0.6, "drops": 900000,
        "look": "desert", "sun": (0.5999, 24.0), "sun_color": (1.0, 0.85, 0.66), "sun_power": 3.4,
        "sky": (0.62, 0.72, 0.86), "sky_power": 0.7, "haze": (0.80, 0.75, 0.67), "reach": 5600.0,
        "low_haze": 150.0},
    "compound": {"steep": 0.9, "seed": 33, "tall": 420.0, "near": 1500.0, "ridge": 0.55, "drops": 700000,
        "look": "desert", "sun": (0.6377, 26.0), "sun_color": (1.0, 0.82, 0.62), "sun_power": 3.4,
        "sky": (0.62, 0.70, 0.84), "sky_power": 0.7, "haze": (0.82, 0.78, 0.72), "reach": 4200.0,
        "low_haze": 130.0, "town": "desert"},
    "depot": {"steep": 0.5, "seed": 47, "tall": 260.0, "near": 1300.0, "ridge": 0.35, "drops": 500000,
        "look": "wood", "sun": (0.5947, 48.0), "sun_color": (1.0, 0.95, 0.86), "sun_power": 3.2,
        "sky": (0.55, 0.66, 0.86), "sky_power": 0.8, "haze": (0.70, 0.75, 0.81), "reach": 3800.0,
        "low_haze": 90.0, "town": "works"},
}


# ---------------------------------------------------------------- 1단계: 지형
def noise2(shape, cells, rng):
    """cells개의 칸을 가진 부드러운 값 잡음."""
    from scipy.ndimage import map_coordinates

    grid = rng.random((cells + 5, cells + 5))
    y, x = np.mgrid[0:shape[0], 0:shape[1]] / shape[0] * cells + 1.5
    return map_coordinates(grid, [y, x], order=3, mode="reflect")


def erode(height, drops, rng_seed):
    from numba import njit

    @njit(cache=False)
    def run(h, count, seed):
        np.random.seed(seed)
        n = h.shape[0]
        for _ in range(count):
            x = np.random.random() * (n - 3) + 1
            y = np.random.random() * (n - 3) + 1
            dx = dy = 0.0
            water, speed, load = 1.0, 1.0, 0.0
            for _step in range(64):
                ix, iy = int(x), int(y)
                fx, fy = x - ix, y - iy
                a, b = h[iy, ix], h[iy, ix + 1]
                c, d = h[iy + 1, ix], h[iy + 1, ix + 1]
                gx = (b - a) * (1 - fy) + (d - c) * fy
                gy = (c - a) * (1 - fx) + (d - b) * fx
                here = a * (1 - fx) * (1 - fy) + b * fx * (1 - fy) + c * (1 - fx) * fy + d * fx * fy
                dx = dx * 0.12 - gx * 0.88
                dy = dy * 0.12 - gy * 0.88
                size = (dx * dx + dy * dy) ** 0.5
                if size < 1e-9:
                    break
                dx /= size
                dy /= size
                nx, ny = x + dx, y + dy
                if nx < 1 or ny < 1 or nx > n - 3 or ny > n - 3:
                    break
                jx, jy = int(nx), int(ny)
                ux, uy = nx - jx, ny - jy
                there = (h[jy, jx] * (1 - ux) * (1 - uy) + h[jy, jx + 1] * ux * (1 - uy)
                         + h[jy + 1, jx] * (1 - ux) * uy + h[jy + 1, jx + 1] * ux * uy)
                fall = there - here
                room = max(-fall, 0.0006) * speed * water * 5.0
                if load > room or fall > 0:
                    drop = min(fall, load) if fall > 0 else (load - room) * 0.3
                    load -= drop
                    h[iy, ix] += drop * (1 - fx) * (1 - fy)
                    h[iy, ix + 1] += drop * fx * (1 - fy)
                    h[iy + 1, ix] += drop * (1 - fx) * fy
                    h[iy + 1, ix + 1] += drop * fx * fy
                else:
                    take = min((room - load) * 0.3, -fall)
                    load += take
                    for oy in range(-1, 3):
                        for ox in range(-1, 3):
                            w = max(0.0, 1.9 - ((ox - fx) ** 2 + (oy - fy) ** 2) ** 0.5)
                            h[iy + oy if iy + oy > 0 else 0, ix + ox if ix + ox > 0 else 0] -= take * w / 9.6
                speed = (max(speed * speed - fall * 6.0, 0.0)) ** 0.5
                water *= 0.985
                x, y = nx, ny
        return h

    return run(height, drops, rng_seed)


def settle(height, steep, rounds):
    """바위가 버티는 기울기(steep)보다 가파른 데는 무너져 쌓인다."""
    for _ in range(rounds):
        moved = np.zeros_like(height)
        for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):
            gap = height - np.roll(height, way, axis)
            spill = np.clip(gap - steep, 0, None) * 0.22
            moved -= spill
            moved += np.roll(spill, -way, axis)
        height = height + moved
    return height


def terrain(name, folder):
    from scipy.ndimage import gaussian_filter

    spec = MAPS[name]
    rng = np.random.default_rng(spec["seed"])
    shape = (SIZE, SIZE)
    warp_x = (noise2(shape, 9, rng) - 0.5) * 0.09
    warp_y = (noise2(shape, 9, rng) - 0.5) * 0.09
    from scipy.ndimage import map_coordinates

    total = np.zeros(shape)
    weight, cells, keep = 1.0, 9, 1.0
    for octave in range(8):
        layer = noise2(shape, cells, rng)
        sharp = 1.0 - np.abs(layer * 2.0 - 1.0)
        layer = sharp ** 2 * spec["ridge"] + layer * (1.0 - spec["ridge"])
        total += layer * weight * (0.35 + 0.65 * keep)
        keep = np.clip(layer * 1.4, 0.0, 1.0)
        weight *= 0.47
        cells *= 2
    # 산맥은 띠로 이어진다: 넓은 잡음으로 높은 데와 낮은 데를 가른다.
    broad = noise2(shape, 6, rng)
    total = total * (0.55 + 0.75 * broad)
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(float)
    total = map_coordinates(total, [yy + warp_y * SIZE, xx + warp_x * SIZE], order=1, mode="reflect")
    total = (total - total.min()) / (total.max() - total.min())
    # 경기장 둘레는 평평하고, near부터 산이 솟는다.
    away = np.hypot(xx - SIZE / 2, yy - SIZE / 2) * SPAN / SIZE
    rise = np.clip((away - spec["near"] * 0.55) / (spec["near"] * 2.4), 0.0, 1.0)
    rise = rise * rise * (3 - 2 * rise)
    height = (np.clip(total - 0.22, 0, 1) ** 1.25) * rise
    if spec["look"] == "desert":
        # 단단한 층이 버틴 탁자 모양의 산.
        steps = 5.0
        level = height * steps
        part = level - np.floor(level)
        cut = (np.floor(level) + np.clip((part - 0.35) / 0.4, 0, 1)) / steps
        mask = np.clip((noise2(shape, 14, rng) - 0.35) * 3.0, 0, 1)
        height = height * (1 - 0.75 * mask) + cut * 0.75 * mask
    unit = spec["tall"] / (SPAN / SIZE)
    height = settle((height * unit).astype(np.float64), spec["steep"], 60)
    height = erode(height, spec["drops"], spec["seed"])
    # 바위의 갈비와 턱: 높고 가파른 데일수록 거칠다.
    lift = height / height.max()
    for cells, tall in ((70, 0.060), (150, 0.026), (330, 0.010)):
        layer = 1.0 - np.abs(noise2(shape, cells, rng) * 2.0 - 1.0)
        height = height + (layer ** 2 - 0.35) * tall * unit * np.clip(lift * 2.2, 0, 1) * spec["ridge"]
    height = settle(height, spec["steep"] * 1.35, 10) / unit
    np.save("%s/%s_height.npy" % (folder, name), (height * spec["tall"]).astype(np.float32))
    print("terrain", name, float(height.max() * spec["tall"]))


# ---------------------------------------------------------------- 2단계: 그리기
def polar(name, folder):
    """카메라 둘레의 둥근 격자: 멀수록 성기어, 화면에서 고른 크기가 된다."""
    from scipy.ndimage import gaussian_filter, map_coordinates

    spec = MAPS[name]
    height = np.load("%s/%s_height.npy" % (folder, name)).astype(np.float64)
    rng = np.random.default_rng(spec["seed"] + 100)
    turns, rings = WIDE * 2, 560
    angle = (np.arange(turns) + 0.5) / turns * 2 * np.pi
    reach = 420.0 * (SPAN * 0.49 / 420.0) ** (np.arange(rings) / (rings - 1))
    a, r = np.meshgrid(angle, reach)
    x, y = np.sin(a) * r, np.cos(a) * r
    spot = [(-y / SPAN + 0.5) * SIZE, (x / SPAN + 0.5) * SIZE]
    z = map_coordinates(height, spot, order=3, mode="nearest")
    grit = noise2((SIZE, SIZE), 600, rng)
    fine = noise2((SIZE, SIZE), 900, rng)
    g = map_coordinates(grit, spot, order=1, mode="wrap")
    f = map_coordinates(fine, spot, order=1, mode="wrap")
    cell = SPAN / SIZE
    dy, dx = np.gradient(height, cell)
    slope = map_coordinates(np.hypot(dx, dy), spot, order=1)
    bowl = map_coordinates(height - gaussian_filter(height, 7), spot, order=1)
    broad = map_coordinates(noise2((SIZE, SIZE), 40, rng), spot, order=1, mode="wrap")
    look = spec["look"]
    top = spec["tall"]

    def blend(base, other, share):
        return base * (1 - share[..., None]) + np.asarray(other) * share[..., None]

    def ramp(value, low, high):
        t = np.clip((value - low) / (high - low), 0, 1)
        return t * t * (3 - 2 * t)

    rock = np.array([0.17, 0.165, 0.165]) if look != "desert" else np.array([0.40, 0.30, 0.21])
    color = np.broadcast_to(rock, x.shape + (3,)) * (0.72 + 0.56 * g[..., None])
    if look == "snow":
        lies = ramp(1.62 - slope + (g - 0.5) * 0.9 + bowl / 70.0, 0.05, 0.75)
        color = blend(color, (0.86, 0.89, 0.94), lies)
        wood = ramp(top * 0.20 - z + (g - 0.5) * 160 + (broad - 0.5) * 220, 0, 60) * ramp(1.0 - slope, 0, 0.3)
        wood *= ramp(f, 0.30, 0.5)
        color = blend(color, (0.055, 0.075, 0.075), wood * 0.92)
        z = z + (1 - lies) * (g - 0.5) * 4.0
    elif look == "fjord":
        wood = ramp(top * 0.55 - z + (broad - 0.5) * 260 + (g - 0.5) * 120, 0, 90) * ramp(1.35 - slope, 0, 0.35)
        heath = ramp(1.25 - slope, 0.1, 0.5)
        color = blend(color, (0.17, 0.165, 0.10), heath * 0.85)
        color = blend(color, np.array([0.035, 0.052, 0.036]), wood * (0.75 + 0.25 * f))
        cap = ramp(z + (g - 0.5) * 90, top * 0.60, top * 0.74) * ramp(1.2 - slope, 0, 0.4)
        color = blend(color, (0.74, 0.77, 0.80), cap)
    elif look == "wood":
        wood = ramp(broad + (g - 0.5) * 0.35 + z / top * 0.5, 0.42, 0.52)
        field = np.stack([0.23 + 0.10 * broad, 0.24 + 0.05 * broad, 0.115 + 0.03 * broad], axis=-1)
        color = field * (0.85 + 0.3 * g[..., None])
        color = blend(color, np.array([0.055, 0.082, 0.036]), wood * (0.7 + 0.3 * f))
    else:
        band = 0.5 + 0.5 * np.sin(z / top * 60.0 + (broad - 0.5) * 5.0)
        color = color * (0.80 + 0.32 * band[..., None])
        sand = ramp(0.62 - slope + (g - 0.5) * 0.3, 0.05, 0.4)
        color = blend(color, (0.56, 0.45, 0.32), sand * 0.9)
        bush = ramp(f, 0.66, 0.8) * sand * ramp(top * 0.4 - z, 0, 60)
        color = blend(color, (0.16, 0.15, 0.085), bush * 0.7)
        z = z + (1 - sand) * (g - 0.5) * 9.0
    # 물에 씻긴 골은 어둡다.
    color = color * (1.0 + np.clip(bowl / 160.0, -0.22, 0.12))[..., None]
    z = z - np.clip((950 - r) / 50, 0, 10)
    return x, y, z, np.clip(color, 0.0, 1.0)


def shadows(height, sun):
    """해 쪽으로 걸어가며 가로막는 산이 있는지 본다(0 그늘 ~ 1 볕)."""
    from numba import njit

    turn, lift = sun[0] * 2 * np.pi, np.radians(sun[1])
    cell = SPAN / SIZE

    @njit(cache=False)
    def run(h, sx, sy, rise):
        n = h.shape[0]
        out = np.ones_like(h)
        for y in range(n):
            for x in range(n):
                worst = 1.0
                for k in range(1, 150):
                    step = k * (1.0 + k * 0.02)
                    px, py = x + sx * step, y + sy * step
                    if px < 0 or py < 0 or px > n - 1 or py > n - 1:
                        break
                    gap = h[y, x] + rise * step - h[int(py), int(px)]
                    if gap < 0:
                        worst = 0.0
                        break
                    worst = min(worst, gap / (step * 0.6 + 4.0))
                out[y, x] = worst
        return out

    return run(height.astype(np.float32), np.sin(turn), -np.cos(turn), np.tan(lift) * cell)


def standing(name, height):
    """땅에 선 것들(나무, 집, 굴뚝): [방위의 칸, 거리, 밑 높이, 반폭, 키, 색 3, 생김새(0 뿔, 1 둥근 나무, 2 상자)]."""
    from scipy.ndimage import map_coordinates

    spec = MAPS[name]
    rng = np.random.default_rng(spec["seed"] + 300)
    rows = []

    def ground(turn, away):
        x, y = np.sin(turn) * away, np.cos(turn) * away
        spot = [np.atleast_1d(-y / SPAN + 0.5) * SIZE, np.atleast_1d(x / SPAN + 0.5) * SIZE]
        return map_coordinates(height, spot, order=1), spot

    if spec["look"] != "desert":
        count = 260000
        turn = rng.random(count) * 2 * np.pi
        away = 900.0 * (6000.0 / 900.0) ** rng.random(count)
        z, spot = ground(turn, away)
        dy, dx = np.gradient(height, SPAN / SIZE)
        slope = map_coordinates(np.hypot(dx, dy), spot, order=1)
        patch = map_coordinates(noise2((SIZE, SIZE), 60, rng), spot, order=1)
        line = {"snow": 0.22, "fjord": 0.55, "wood": 2.0}[spec["look"]] * spec["tall"]
        room = {"snow": 0.44, "fjord": 0.36, "wood": 0.48}[spec["look"]]
        keep = (z < line * (0.7 + 0.6 * patch)) & (slope < 1.1) & (patch > room)
        turn, away, z = turn[keep], away[keep], z[keep]
        size = rng.uniform(0.7, 1.25, len(turn))
        dark = {"snow": (0.16, 0.19, 0.20), "fjord": (0.050, 0.070, 0.050), "wood": (0.075, 0.105, 0.045)}
        tint = np.array(dark[spec["look"]]) * rng.uniform(0.55, 1.6, (len(turn), 1))
        wide, tall = ((3.0, 15.0) if spec["look"] != "wood" else (4.8, 10.5))
        shape = np.full(len(turn), 0.0 if spec["look"] != "wood" else 1.0)
        rows.append(np.column_stack([turn, away, z, wide * size, tall * size, tint, shape]))
    if "town" in spec:
        built = []
        if spec["town"] == "desert":
            for center in (0.07, 0.30, 0.52, 0.80):
                for _ in range(150):
                    turn, away = (center + rng.normal(0, 0.05)) * 2 * np.pi, rng.uniform(900, 1900)
                    tall = rng.choice([5, 8, 10, 13, 17], p=[.2, .3, .25, .17, .08])
                    tone = np.array([0.50, 0.41, 0.31]) * rng.uniform(0.8, 1.15)
                    built.append([turn, away, rng.uniform(5, 13), tall, *tone, 2.0])
                turn = (center + rng.normal(0, 0.02)) * 2 * np.pi
                built.append([turn, 1100, 2.6, 44, 0.60, 0.53, 0.42, 3.0])
                built.append([turn, 1099, 4.0, 31, 0.56, 0.49, 0.38, 3.0])
        else:
            for center, kind in ((0.05, 0), (0.22, 1), (0.40, 0), (0.55, 1), (0.70, 0), (0.86, 1)):
                for _ in range(70 if kind == 0 else 60):
                    turn, away = (center + rng.normal(0, 0.034)) * 2 * np.pi, rng.uniform(950, 2100)
                    tone = np.array([(0.40, 0.42, 0.44), (0.50, 0.49, 0.46), (0.34, 0.37, 0.41), (0.42, 0.31, 0.25)][
                        rng.integers(4)]) * rng.uniform(0.7, 1.1)
                    if kind == 0:
                        built.append([turn, away, rng.uniform(14, 52), rng.uniform(10, 22), *tone, 3.0])
                    else:
                        tall = rng.uniform(26, 78) if rng.random() < 0.5 else rng.uniform(12, 24)
                        built.append([turn, away, rng.uniform(8, 17), tall, *tone, 2.0])
                if kind == 0:
                    for step in range(3):
                        turn = (center + (step - 1) * 0.013) * 2 * np.pi
                        built.append([turn, 1250, 3.4, 96 - step * 15, 0.52, 0.50, 0.48, 3.0])
                        built.append([turn, 1249, 4.0, 12, 0.40, 0.38, 0.36, 3.0])
        built = np.array(built)
        z, _ = ground(built[:, 0], built[:, 1])
        rows.append(np.column_stack([built[:, 0], built[:, 1], z - 1.0, built[:, 2:]]))
    if not rows:
        return np.zeros((0, 9))
    rows = np.concatenate(rows)
    return rows[np.argsort(rows[:, 1])]


def raster(z, reach, color, things, sun_side):
    """가까운 고리부터 멀리: 앞의 것이 가리지 않은 화소만 칠한다. 거리와 높이도 함께 남긴다."""
    from numba import njit

    @njit(cache=False)
    def run(z, reach, color, things, sun_side, wide, tall, low, high):
        rings, turns = z.shape
        out = np.zeros((tall, wide, 3), np.float32)
        away = np.zeros((tall, wide), np.float32)
        level = np.zeros((tall, wide), np.float32)
        edge = np.full(wide, -1, np.int64)
        scale = tall / (high - low)
        next_ = 0

        def put(row, col, r, g, b, d, y):
            if 0 <= row < tall and away[row, col] == 0.0:
                out[row, col, 0], out[row, col, 1], out[row, col, 2] = r, g, b
                away[row, col], level[row, col] = d, y

        for ring in range(rings):
            d = reach[ring]
            while next_ < len(things) and things[next_, 1] <= d:
                t = things[next_]
                next_ += 1
                half = t[3] / t[1] * wide / 6.2831853
                mid = t[0] / 6.2831853 * wide
                first, last = int(np.floor(mid - half)), int(np.ceil(mid + half))
                for c in range(first, last + 1):
                    off = (c + 0.5 - mid) / max(half, 0.5)
                    if abs(off) > 1.0:
                        continue
                    shape = t[8]
                    if shape == 0.0:
                        top, foot = t[4] * (1.0 - abs(off)), 0.0
                    elif shape == 1.0:
                        bulge = (1.0 - off * off) ** 0.5
                        top, foot = t[4] * (0.55 + 0.45 * bulge), t[4] * (0.40 - 0.32 * bulge)
                    else:
                        top, foot = t[4], 0.0
                    a = np.arctan((t[2] + foot - 14.0) / t[1]) * 57.29578
                    b = np.arctan((t[2] + top - 14.0) / t[1]) * 57.29578
                    side = 1.0 + 0.42 * off * sun_side[c % turns]
                    if shape >= 2.0:
                        side = 1.35 if off * sun_side[c % turns] > -0.25 else 0.62
                    for row in range(int((a - low) * scale), int((b - low) * scale) + 1):
                        y = t[2] + foot + (top - foot) * ((row + 0.5) / scale + low - a) / max(b - a, 1e-4)
                        lift = min(max((y - t[2]) / t[4], 0.0), 1.0)
                        lit = side * (0.62 + 0.55 * lift) if shape < 2.0 else side
                        if shape == 2.0:
                            floor_ = (y - t[2]) / 3.3
                            window = (off * t[3] / 3.0) % 1.0
                            if 0.35 < floor_ % 1.0 < 0.8 and abs(window) > 0.45 and lift < 0.94:
                                lit *= 0.42
                        put(row, c % wide, t[5] * lit, t[6] * lit, t[7] * lit, t[1], y)
            for c in range(wide):
                b = np.arctan((z[ring, c] - 14.0) / d) * 57.29578
                row_b = int((b - low) * scale)
                if row_b > edge[c]:
                    for row in range(max(edge[c] + 1, 0), min(row_b, tall - 1) + 1):
                        put(row, c, color[ring, c, 0], color[ring, c, 1], color[ring, c, 2], d, z[ring, c])
                    edge[c] = row_b
        return out, away, level

    return run(z.astype(np.float32), reach.astype(np.float64), color.astype(np.float32), things,
               sun_side.astype(np.float32), WIDE * 2, TALL * 2, LOW, HIGH)


def linear(value):
    value = np.array(value)
    return np.where(value < 0.04045, value / 12.92, ((value + 0.055) / 1.055) ** 2.4)


def encoded(value):
    value = np.clip(value, 0, 1)
    return np.where(value < 0.0031308, value * 12.92, 1.055 * value ** (1 / 2.4) - 0.055)


def paint(name, folder, target):
    from PIL import Image
    from scipy.ndimage import map_coordinates

    spec = MAPS[name]
    height = np.load("%s/%s_height.npy" % (folder, name)).astype(np.float64)
    x, y, z, color = polar(name, folder)
    # 격자의 이웃으로 면의 방향을 잰다.
    ax, ay, az = (np.roll(v, -1, 1) - np.roll(v, 1, 1) for v in (x, y, z))
    rx, ry, rz = (np.gradient(v, axis=0) for v in (x, y, z))
    nx, ny, nz = ay * rz - az * ry, az * rx - ax * rz, ax * ry - ay * rx
    flip = np.sign(nz) / np.maximum(np.sqrt(nx ** 2 + ny ** 2 + nz ** 2), 1e-9)
    nx, ny, nz = nx * flip, ny * flip, nz * flip
    turn, lift = spec["sun"][0] * 2 * np.pi, np.radians(spec["sun"][1])
    back = (np.sin(turn) * np.cos(lift), np.cos(turn) * np.cos(lift), np.sin(lift))
    facing = np.clip(nx * back[0] + ny * back[1] + nz * back[2], 0, 1)
    spot = [(-y / SPAN + 0.5) * SIZE, (x / SPAN + 0.5) * SIZE]
    lit = map_coordinates(shadows(height, spec["sun"]), spot, order=1)
    sun = np.array(spec["sun_color"]) * spec["sun_power"] / np.pi
    sky = np.array(spec["sky"]) * spec["sky_power"]
    open_ = 0.55 + 0.45 * nz
    color = color * (facing[..., None] * lit[..., None] * sun + open_[..., None] * sky)
    angle = (np.arange(WIDE * 2) + 0.5) / (WIDE * 2) * 2 * np.pi
    things = standing(name, height)
    # 서 있는 것은 옆면이 받는 빛으로: 해를 등진 쪽을 볼수록 어둡다.
    away_sun = np.cos(angle - turn)
    side_light = np.clip(0.55 - 0.55 * away_sun, 0.08, 1) * np.cos(lift)
    if len(things):
        column = (things[:, 0] % (2 * np.pi)) / (2 * np.pi) * WIDE * 2
        glow = np.interp(column, np.arange(WIDE * 2), side_light)
        things[:, 5:8] *= glow[:, None] * sun + sky * 0.62
        things[:, 0] %= 2 * np.pi
    reach = np.hypot(x[:, 0], y[:, 0])
    seen, away, level = raster(z, reach, color, things, np.sin(turn - angle))
    haze = linear(spec["haze"])
    clear = np.exp(-(away / spec["reach"]) ** 1.15)
    # 낮은 데 깔린 안개: 산자락이 땅에서 떠오른다.
    low = np.exp(-np.maximum(level, 0) / spec["low_haze"])
    clear = clear * (1.0 - 0.80 * low * np.clip((away - 500) / 2400, 0, 1))
    seen = seen * clear[..., None] + haze * (1.0 - clear[..., None])
    solid = (away > 0).astype(np.float64)
    seen = np.where(solid[..., None] > 0, seen, 0.0)
    # 두 배로 그린 것을 줄인다.
    small = lambda v: v.reshape(TALL, 2, WIDE, 2, -1).mean((1, 3))[::-1]
    cover = small(solid)
    shade = small(seen) / np.maximum(cover, 1e-3)
    shade = np.where(cover > 0.004, shade, haze)
    # 게임의 톤 커브를 거꾸로 풀어 둔다: 하늘 사진(grade_sky.py)과 같은 밝기로 화면에 나온다.
    from grade_sky import SKIES, untoned

    out = np.dstack([encoded(untoned(shade, SKIES[name]["exposure"])), cover])
    out = np.concatenate([out[:, : WIDE // 2], out[:, WIDE // 2:]], axis=0)
    picture = Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    picture.save(target, quality=90, method=6)
    print("painted", target, picture.size)


if __name__ == "__main__":
    stage, who, work = sys.argv[1:4]
    if stage == "terrain":
        terrain(who, work)
    else:
        paint(who, work, sys.argv[4])
