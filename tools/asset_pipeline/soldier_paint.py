"""병사의 텍스처를 칠한다(dress_soldier.py가 부른다). 구운 지도를 받아 네 장의 그림을 돌려준다.

friend, foe  아군과 적의 색(sRGB). 아군은 갈색과 풀색의 야전 얼룩무늬와 모래색 장비, 적은 짙은 회색의 도시 차림
orm          R 팀 색: 0.9 이상은 언제나 팀 색인 자리(완장, 어깨와 가슴과 등의 판, 모자와 방탄모의 띠, 두건, 어깨
             갑옷), 그 아래는 멀리서만 물드는 정도. G 거칠기. B 1이면 눈(저거넛의 눈구멍과 감염자의 두 눈이 빛난다),
             0.5면 감염자의 살이 드러나는 얼굴과 손
normal       R, G는 조각에서 구운 접선 공간 노멀에 천의 짜임과 새로 만든 장비의 골을 더한 것(z는 셰이더가 셈한다).
             B는 두 벌이 함께 쓰는 잔 음영(0.5가 1배)이다: 색 그림은 게임에서 512로 줄이고, 솔기와 틈의 또렷함은
             1K인 이 그림에서 온다. 색 그림 두 장을 1K로 두면 받을 것이 1.2 MB 는다.

몸의 색은 조각에 입힌 텍스처와 앞모습 그림에서 온다: 앞에서 보이는 자리는 그림을, 옆과 뒤는 텍스처를 그림의
색조에 맞춰 쓴다. 옆과 뒤의 얼룩무늬는 3D 잡음으로 새로 그려 조각 사이가 끊기지 않는다. 그 위에 때가 끼는
자리(구석), 먼지가 앉는 자리(장화, 무릎), 땀에 젖는 자리(목, 겨드랑이), 닳는 자리(모서리)를 얹는다.
"""
import numba
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import arm_glove
from soldier_gear import MIDDLE, PARTS, Z

SIZE = 1024
## 몸의 부위.
CLOTH, WEB, BOOT, PAD, FACE, LENS, HELMET, HARD, GLOVE = range(9)
## 부위마다 [거칠기, 멀리서 물드는 정도]. 나일론은 천보다 매끈하고, 고무와 플라스틱은 더 매끈하다.
SURFACE = {CLOTH: (0.93, 0.62), WEB: (0.80, 0.40), BOOT: (0.70, 0.10), PAD: (0.55, 0.25), FACE: (0.95, 0.20),
           LENS: (0.16, 0.0), HELMET: (0.72, 0.62), HARD: (0.52, 0.15), GLOVE: (0.82, 0.12)}
## 야전 얼룩무늬(아군): 바탕의 모래색과 풀색, 그 위의 풀색 얼룩, 갈색 얼룩, 짙은 갈색과 밝은 모래색의 잔가지.
MULTICAM = np.array([[0.590, 0.520, 0.405], [0.515, 0.490, 0.370], [0.425, 0.430, 0.310], [0.450, 0.365, 0.280],
                     [0.235, 0.185, 0.145], [0.680, 0.630, 0.510]])
## 도시 얼룩무늬(적): 짙은 회색 넷.
URBAN = np.array([[0.300, 0.305, 0.320], [0.225, 0.230, 0.245], [0.375, 0.380, 0.395], [0.165, 0.168, 0.180]])
DUST = {"friend": np.array([0.55, 0.48, 0.37]), "foe": np.array([0.47, 0.44, 0.39])}
## 팀 색 자리의 밝기(셰이더에서 0.68이 팀 색 그대로다).
ACCENT = 0.63


@numba.njit(cache=True)
def lattice(points, seed):
    """3D 값 잡음(0~1). 정수 격자의 난수를 부드럽게 잇는다."""
    out = np.empty(len(points))
    for index in range(len(points)):
        cell, t = np.empty(3, np.int64), np.empty(3)
        for axis in range(3):
            cell[axis] = int(np.floor(points[index, axis]))
            u = points[index, axis] - cell[axis]
            t[axis] = u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
        total = 0.0
        for corner in range(8):
            weight, key = 1.0, seed * 2654435761
            for axis, prime in ((0, 73856093), (1, 19349663), (2, 83492791)):
                up = corner >> axis & 1
                weight *= t[axis] if up else 1.0 - t[axis]
                key ^= (cell[axis] + up) * prime
            key = (key ^ (key >> 13)) * 1274126177 & 0x7FFFFFFF
            key = (key ^ (key >> 16)) & 0xFFFF
            total += weight * key / 65535.0
        out[index] = total
    return out


def fbm(points, frequency, seed, octaves=3, gain=0.5):
    total, weight, amount = np.zeros(len(points)), 0.0, 1.0
    for octave in range(octaves):
        total += amount * lattice(np.ascontiguousarray(points * frequency * 2.0 ** octave + octave * 7.3), seed + octave)
        weight += amount
        amount *= gain
    return total / weight


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def multicam(points):
    """아군의 얼룩무늬: 큰 얼룩은 서로 번지고, 짙은 갈색과 밝은 모래색의 잔가지는 가로로 누워 또렷하다."""
    bent = points + (np.stack([fbm(points, 26.0, 11 + axis, 2) for axis in range(3)], axis=1) - 0.5) * 0.014
    wide = bent * [1.0, 1.0, 1.55]
    color = MULTICAM[0] + (MULTICAM[1] - MULTICAM[0]) * step(0.38, 0.62, fbm(wide, 17.0, 21, 2))[:, None]
    for tone, frequency, seed, edge, soft in ((2, 27.0, 31, 0.590, 0.035), (3, 30.0, 41, 0.605, 0.035)):
        amount = step(edge - soft, edge + soft, fbm(wide, frequency, seed, 3))
        color += (MULTICAM[tone] - color) * (amount * 0.92)[:, None]
    twig = bent * [1.0, 1.0, 2.7]
    for tone, seed, edge in ((5, 61, 0.665), (4, 51, 0.655)):
        amount = step(edge, edge + 0.016, fbm(twig, 46.0, seed, 3))
        color += (MULTICAM[tone] - color) * amount[:, None]
    return color


def urban(points):
    """적의 얼룩무늬: 각진 조각(가까운 씨앗의 번호)으로 나눈 회색."""
    rng = np.random.default_rng(8)
    low, high = np.array([-0.5, -0.05, -0.05]), np.array([0.56, 0.36, 1.05])
    seeds = rng.uniform(low, high, (26000, 3))
    bent = points + (np.stack([fbm(points, 34.0, 71 + axis, 2) for axis in range(3)], axis=1) - 0.5) * 0.004
    _away, near = cKDTree(seeds * [1.0, 1.0, 0.72]).query(bent * [1.0, 1.0, 0.72], workers=2)
    tone = rng.choice(4, len(seeds), p=[0.42, 0.27, 0.18, 0.13])
    return URBAN[tone[near]]


def body_zones(maps, mine):
    """몸의 점마다 부위. 조끼와 옷은 조각의 짙은 정도(적 차림에서 조끼가 더 짙다)를 둘레와 고르게 해서 나눈다."""
    place, facing = maps["source"][mine], maps["normal"][mine]
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)
    zone = np.full(len(x), CLOTH)
    # 조끼의 모래색은 옷보다 노랗고(아군), 더 짙다(적). 둘을 더해 3D로 고르게 한 값으로 가른다.
    friend, foe = maps["friend"][mine], maps["foe"][mine]
    yellow = friend[:, 0] - friend[:, 2]
    cool = foe[:, 2] - foe[:, 0]
    score = step(0.19, 0.27, yellow) + step(0.035, 0.0, cool)
    feature = np.concatenate([place, facing * 0.010], axis=1)
    rng = np.random.default_rng(5)
    some = rng.choice(len(x), min(200000, len(x)), replace=False)
    _far, near = cKDTree(feature[some]).query(feature, k=32, workers=2)
    web = score[some][near].mean(axis=1) > 1.0
    torso = (z >= 0.600) & (z < 0.858) & (wide < 0.142)
    zone[torso & web] = WEB
    zone[torso & (wide > 0.100) & (z < 0.706)] = WEB
    zone[torso & (wide < 0.072) & (z < 0.792) & (z > 0.612) & ((y < 0.118) | (y > 0.232))] = WEB
    zone[(z > 0.535) & (z < 0.598) & (wide < 0.150)] = WEB
    zone[(z < 0.1275) & (wide < 0.24)] = BOOT
    pad = np.maximum(np.abs(wide - (0.100 + (0.29 - z) * 0.05)) / 0.043, np.abs(z - 0.284) / 0.064)
    zone[(pad < 1.0) & (y < 0.137) & (wide < 0.2)] = PAD
    head = (z >= 0.852) & (wide < 0.12)
    zone[head & (z > 0.900) | head & (wide > 0.046) & (z > 0.868)] = HARD
    zone[head & (y < 0.118) & (wide < 0.040) & (z < 0.905)] = FACE
    zone[head & (y > 0.195) & (z < 0.936) & (z > 0.870)] = FACE
    lens = head & (friend.max(axis=1) < 0.20) & (y < 0.125) & (z > 0.892) & (z < 0.932) & (wide < 0.047)
    zone[lens] = LENS
    zone[maps["part"][mine] == PARTS["helmet"]] = HELMET
    zone[(wide > 0.343) & (z > 0.70)] = GLOVE
    return zone


def accents(place, facing, part):
    """몸에서 언제나 팀 색인 자리(0~1): 위팔의 완장, 어깨와 가슴과 등의 찍찍이 판, 방탄모의 띠."""
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)

    def plate(across, up, half_across, half_up):
        edge = np.maximum(np.abs(across) / half_across, np.abs(up) / half_up)
        return 1.0 - step(0.965, 1.0, edge)

    band = (z > 0.70) * (1.0 - step(0.0265, 0.0275, np.abs(wide - 0.197)))
    # 허벅지의 띠: 아랫도리만 보일 때에도 편이 보인다.
    slant = z - 0.4180 + 0.16 * (wide - 0.085)
    thigh = (z < 0.47) * (wide > 0.012) * (1.0 - step(0.0125, 0.0135, np.abs(slant)))
    shoulder = (z > 0.795) * (facing[:, 2] > 0.05) * plate(wide - 0.127, y - 0.168, 0.0255, 0.040)
    chest = (y < 0.120) * (facing[:, 1] < -0.3) * plate(x, z - 0.7665, 0.050, 0.0215)
    back = (y > 0.225) * (facing[:, 1] > 0.3) * plate(x, z - 0.7560, 0.066, 0.0400)
    helmet = (part == PARTS["helmet"]) * (1.0 - step(0.9545, 0.9560, z))
    stripe = (part == PARTS["helmet"]) * (1.0 - step(0.0125, 0.0135, wide)) * (z > 0.955) * (y > 0.105)
    return np.maximum.reduce([band, thigh, shoulder, chest, back, helmet, stripe])


def graded(sheet, front, seen, zone):
    """옆과 뒤의 텍스처를 앞모습 그림의 색조에 맞춘 뒤, 앞에서 보이는 만큼 그림으로 덮는다. 부위마다 평균과 폭을 맞춘다."""
    made = sheet.copy()
    for index in np.unique(zone):
        mine = zone == index
        both = mine & (seen > 0.7)
        if both.sum() < 400:
            both = seen > 0.7
        for channel in range(3):
            have, want = sheet[both, channel], front[both, channel]
            gain = np.clip(want.std() / max(have.std(), 1e-4), 0.8, 1.7)
            made[mine, channel] = (sheet[mine, channel] - have.mean()) * gain + want.mean()
    return np.clip(made, 0.0, 1.0)


def smooth_map(values, mask, sigma):
    """마스크 안에서만 고른 값(이웃 조각의 색이 섞이지 않는다)."""
    weight = ndimage.gaussian_filter(mask.astype(np.float32), sigma)
    return ndimage.gaussian_filter(np.where(mask, values, 0.0).astype(np.float32), sigma) / np.maximum(weight, 1e-4)


def paint_body(maps, mine, team, zone, notes):
    """한 벌의 몸 색. notes는 두 벌이 함께 쓰는 잡음과 자리."""
    inside = maps["inside"]
    sheet = maps[team][mine]
    front, seen = maps[team + "_front"][mine], maps[team + "_seen"][mine]
    color = graded(sheet, front, seen, zone)
    place = maps["source"][mine]
    cloth = zone == CLOTH
    # 텍스처의 잔 음영(솔기, 주름, 때)만 남기고, 옆과 뒤의 얼룩무늬는 새로 그린다.
    tone = np.zeros(inside.shape, np.float32)
    field = np.zeros(inside.shape, bool)
    rows, cols = notes["at"]
    tone[rows, cols], field[rows, cols] = sheet.mean(axis=1), cloth
    fine = tone / np.maximum(smooth_map(tone, field, 14.0), 0.05)
    fine = np.clip(fine[rows, cols], 0.72, 1.22)
    if team == "friend":
        pattern = multicam(place[cloth])
        # 무릎 위와 엉덩이의 덧댐, 몸통의 속옷은 얼룩무늬가 없는 풀색과 모래색이다.
        z, wide = place[cloth][:, 2], np.abs(place[cloth][:, 0] - MIDDLE)
        plain = ((z > 0.60) & (wide < 0.115) & (z < 0.84))[:, None]
        pattern = np.where(plain, np.array([0.490, 0.430, 0.345]) * (0.92 + 0.16 * notes["large"][cloth])[:, None],
                           pattern)
    else:
        pattern = urban(place[cloth])
        plain = (place[cloth][:, 2] > 0.60)[:, None]
        pattern = np.where(plain, np.array([0.262, 0.266, 0.280]) * (0.88 + 0.24 * notes["large"][cloth])[:, None],
                           pattern)
    pattern *= (fine[cloth] ** 0.9)[:, None]
    color[cloth] = pattern
    # 소매 끝은 장갑의 손목 밴드다. 그림의 가장자리에서 흰 배경이 묻어 오지 않게 단색으로 둔다.
    cuff = zone == GLOVE
    color[cuff] = np.array([0.330, 0.285, 0.215] if team == "friend" else [0.165, 0.166, 0.172])
    keep = seen[:, None] ** 0.8 * ~cuff[:, None]
    color = color * (1.0 - keep) + front * keep
    if team == "foe":
        # 그림의 검은 장비는 게임의 그늘에서 뭉개진다: 가장 짙은 곳을 조금 들어 올린다.
        color[cloth] = color[cloth] * (1.0 - 0.20 * keep[cloth]) + 0.018 * (1.0 - keep[cloth])
        color = 0.045 + color * 0.95
        lens = zone == LENS
        color[lens] = np.minimum(color[lens], 0.11)
    return wear(color, zone, team, notes)


def wear(color, zone, team, notes):
    """때, 먼지, 땀, 닳은 자리. 원인이 있는 자리에만 얹는다."""
    shade, z, y, wide = notes["shade"], notes["z"], notes["y"], notes["wide"]
    grime, fine = notes["grime"], notes["fine"]
    color = color * (0.94 + 0.12 * grime)[:, None] * (0.97 + 0.06 * fine)[:, None]
    # 땀: 목둘레, 겨드랑이, 등과 조끼의 가장자리에서 옷이 짙게 젖는다.
    sweat = np.maximum(np.exp(-((z - 0.845) / 0.018) ** 2) * (wide < 0.075),
                       np.exp(-((wide - 0.118) / 0.030) ** 2) * step(0.775, 0.745, z) * (z > 0.70))
    sweat = np.maximum(sweat, 0.8 * np.exp(-((z - 0.605) / 0.012) ** 2)) * (zone == CLOTH) * step(0.35, 0.60, grime)
    color = color * (1.0 - 0.26 * sweat)[:, None]
    # 닳은 모서리: 나일론과 고무의 튀어나온 데가 바랜다.
    worn = np.isin(zone, [WEB, PAD, HARD, HELMET, BOOT]) * step(0.545, 0.62, notes["edge"]) * step(0.40, 0.65, fine)
    color = color + (np.array([0.62, 0.58, 0.50]) - color) * (0.24 * worn)[:, None]
    # 먼지: 장화와 바짓단, 무릎, 위를 보는 어깨.
    dust = np.clip(1.0 - (z - 0.005) / 0.19, 0.0, 1.0) ** 1.5 * 0.50
    dust = np.maximum(dust, 0.34 * np.exp(-((z - 0.255) / 0.045) ** 2) * (y < 0.145) * (wide < 0.2))
    dust = np.maximum(dust, 0.12 * np.clip(notes["up"], 0.0, 1.0) * (z > 0.55))
    dust *= step(0.28, 0.66, grime + 0.20 * fine) * (0.55 + 0.45 * shade) * (zone != LENS)
    color = color * (1.0 - dust[:, None]) + DUST[team] * (0.82 + 0.3 * fine)[:, None] * dust[:, None]
    notes["dust"] = dust
    # 가림: 틈과 주머니 사이가 어둡다. 그림에 이미 든 음영과 겹치지 않게 옅게.
    return color * (0.52 + 0.48 * np.clip(shade * 1.12, 0.0, 1.0) ** 0.9)[:, None]


# ---------------------------------------------------------------- 새로 만든 장비


def rows_of_webbing(across, up, pitch=0.0142):
    """몰리 띠: [높이(0~1), 띠인지, 박음질]. 띠는 pitch마다 한 줄, 박음질은 0.021마다 한 번 세로로 눌린다."""
    phase = np.abs((up / pitch) % 1.0 - 0.5)
    strap = 1.0 - step(0.30, 0.34, phase)
    stitch = np.abs((across / 0.0210) % 1.0 - 0.5)
    pressed = strap * (1.0 - step(0.035, 0.075, stitch))
    return strap * (1.0 - 0.8 * pressed), strap, pressed


def paint_gear(maps, team, notes):
    """새로 만든 장비의 [색, 팀 색 정도, 거칠기, 골의 높이(모델 단위)]."""
    place, facing, zone = maps["place"], maps["normal"], maps["zone"]
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)
    count = len(x)
    color = np.full((count, 3), 0.3)
    dye, rough, height = np.zeros(count), np.full(count, 0.8), np.zeros(count)
    large, grime, fine = notes["large"], notes["grime"], notes["fine"]
    tan = team == "friend"
    nylon = np.array([0.475, 0.400, 0.290]) if tan else np.array([0.225, 0.225, 0.232])

    def put(mask, tone, amount, matte):
        color[mask], dye[mask], rough[mask] = tone, amount, matte

    put(zone == Z["gear"], (0.235, 0.235, 0.220), 0.0, 0.55)
    put(zone == Z["belt"], nylon * 0.85, 0.0, 0.80)
    put(zone == Z["metal"], (0.150, 0.150, 0.152), 0.0, 0.42)
    put(zone == Z["strap"], nylon * 0.72, 0.0, 0.80)
    put(zone == Z["lens"], (0.055, 0.060, 0.072), 0.0, 0.16)
    # 말이: 얼룩무늬 천에 끈 두 줄의 눌린 자국.
    roll = zone == Z["roll"]
    if roll.any():
        color[roll] = (multicam if tan else urban)(place[roll])
        rough[roll], dye[roll] = 0.92, 0.30
        height[roll] = 0.0016 * fbm(place[roll] * [3.0, 1.0, 1.0], 34.0, 91, 2)

    # 챙 모자: 얼룩무늬 천, 챙을 따라 누빈 줄, 구겨진 결.
    hat = zone == Z["hat"]
    if hat.any():
        way = np.arctan2(x[hat], 0.150 - y[hat])
        out = np.hypot(x[hat] * 1.10, y[hat] - 0.150)
        color[hat] = multicam(place[hat]) * (0.90 + 0.2 * fine[hat])[:, None]
        rough[hat], dye[hat] = 0.94, 0.45
        brim = z[hat] < 0.9465
        quilt = np.abs(((out / 0.0062) % 1.0) - 0.5)
        lines = brim * (1.0 - step(0.0, 0.16, quilt)) * (out > 0.075)
        rim = brim * step(0.1085, 0.1105, out)
        vents = np.minimum.reduce([np.hypot((way - at) * 0.066, z[hat] - 0.973) for at in (1.15, 1.75, -1.15, -1.75)])
        hole, ringed = vents < 0.0021, (vents >= 0.0021) & (vents < 0.0040)
        height[hat] = 0.0022 * fbm(place[hat] * [1.0, 1.0, 1.7], 38.0, 93, 3) - 0.0007 * lines + 0.0010 * rim \
            - 0.0012 * hole + 0.0008 * ringed
        tone = (1.0 - 0.30 * lines) * (1.0 - 0.65 * hole)
        color[hat] *= tone[:, None]
        color[np.nonzero(hat)[0][ringed]] = (0.30, 0.28, 0.23)
    # 두건: 성긴 격자무늬 천. 팀 색에 옅은 바둑무늬가 섞인다.
    scarf = zone == Z["scarf"]
    if scarf.any():
        way = np.arctan2(x[scarf], 0.152 - y[scarf]) * 0.078
        run = np.hypot(x[scarf], y[scarf] - 0.152) - z[scarf]
        cell = 0.0088
        check = (np.sin(way * np.pi / cell) > 0.0) ^ (np.sin(run * np.pi / cell) > 0.0)
        thread = 0.5 + 0.5 * np.sin(way * 2.0 * np.pi / 0.0022) * np.sin(run * 2.0 * np.pi / 0.0022)
        color[scarf] = np.array([ACCENT] * 3) * (np.where(check, 0.74, 1.06) * (0.92 + 0.12 * thread))[:, None]
        rough[scarf], dye[scarf] = 0.95, 1.0
        height[scarf] = 0.0005 * thread
    # 모자의 띠: 고리마다 박음질한 넓은 띠.
    band = zone == Z["band"]
    if band.any():
        way = np.arctan2(x[band], 0.150 - y[band]) * 0.073
        loop = np.abs((way / 0.0185) % 1.0 - 0.5)
        sewn = 1.0 - step(0.03, 0.07, loop)
        edge = step(0.0052, 0.0066, np.abs(z[band] - 0.95325))
        color[band] = np.array([ACCENT] * 3) * ((1.0 - 0.35 * sewn) * (1.0 - 0.25 * edge))[:, None]
        rough[band], dye[band] = 0.80, 1.0
        height[band] = 0.0014 * (1.0 - sewn) * (1.0 - edge)

    armour(place, facing, zone, color, dye, rough, height, notes)
    # 가슴의 두꺼운 판: 검은 나일론에 몰리 띠, 가운데는 물들인 찍찍이 판.
    placard = zone == Z["placard"]
    if placard.any():
        lift, strap, pressed = rows_of_webbing(x[placard], z[placard] - 0.7660)
        color[placard] = nylon * (0.86 + 0.22 * strap - 0.20 * pressed)[:, None]
        rough[placard], dye[placard] = 0.80, 0.20
        height[placard] = 0.0015 * lift
        patch = np.maximum(wide[placard] / 0.0430, np.abs(z[placard] - 0.7690) / 0.0230) * (y[placard] < 0.075) \
            + 9.0 * (y[placard] >= 0.075)
        at = np.nonzero(placard)[0]
        inner, hem = at[patch < 0.93], at[(patch >= 0.93) & (patch < 1.0)]
        color[inner], dye[inner], rough[inner] = ACCENT * (0.95 + 0.1 * fine[inner])[:, None], 1.0, 0.90
        height[inner] = 0.0018 + 0.0002 * np.sin(x[inner] * 2.0 * np.pi / 0.0026) * np.sin(z[inner] * 2.0 * np.pi / 0.0026)
        color[hem], dye[hem], height[hem] = nylon * 0.55, 0.0, 0.0010
    # 얼굴 가리개: 무광 검정 복합재. 모서리의 칠이 까지고, 입 앞에 숨구멍 세 줄이 있다.
    mask = zone == Z["mask"]
    if mask.any():
        color[mask] = np.array([0.215, 0.218, 0.226]) * (0.86 + 0.28 * large[mask])[:, None]
        rough[mask], dye[mask] = 0.50 + 0.16 * grime[mask], 0.30
        front = (y[mask] < 0.085) & (wide[mask] < 0.026)
        vent = front & (np.abs(z[mask] - 0.8735) < 0.0125) \
            & (np.abs(((z[mask] - 0.8735) / 0.0078 + 0.5) % 1.0 - 0.5) < 0.22)
        crease = np.minimum(np.abs(wide[mask] - 0.0295), 9.0) < 0.0009
        bolt = np.hypot(wide[mask] - 0.0465, z[mask] - 0.8990)
        height[mask] = -0.0022 * vent - 0.0010 * crease + 0.0014 * (bolt < 0.0030) - 0.0008 * ((bolt >= 0.0030) & (bolt < 0.0042))
        color[mask] *= np.where(vent, 0.35, 1.0)[:, None]
        color[np.nonzero(mask)[0][bolt < 0.0030]] = (0.36, 0.35, 0.33)
        worn = mask & (maps["bevel"] * 0.5 + grime * 0.6 + fine * 0.25 > 0.97)
        color[worn] += (np.array([0.42, 0.41, 0.39]) - color[worn]) * 0.55
        scratch = mask & (fbm(place * [1.0, 5.0, 1.0], 62.0, 81, 2) > 0.755)
        color[scratch] += 0.09
        rough[scratch] = 0.40
    return color, dye, rough, height


def armour(place, facing, zone, color, dye, rough, height, notes):
    """어깨 갑옷: 물들인 천을 씌운 판. 검은 고무 테두리, 박음질 두 줄, 바깥 면의 몰리 띠. 중화기병의 판은 무광 회색
    쇠에 홈과 볼트, 팀 색 표지."""
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)
    grime, fine, edge = notes["grime"], notes["fine"], notes["edge_all"]
    plate = zone == Z["plate"]
    color[plate] = ACCENT * (0.74 + 0.16 * fine[plate] + 0.32 * grime[plate])[:, None]
    dye[plate], rough[plate] = 1.0, 0.82
    # 목 뒤의 판은 검은 나일론이다. 위 가장자리의 단만 팀 색이다.
    nape = plate & (z > 0.837) & (y > 0.178) & (wide < 0.092) & (np.hypot(x, (y - 0.158) / 1.06) > 0.070)
    nape &= notes["part"] == PARTS["armor"]
    nape &= ~((wide > 0.066) & (y < 0.262))
    color[nape], dye[nape] = np.array([0.205, 0.206, 0.212]) * (0.85 + 0.3 * grime[nape])[:, None], 0.25
    pad = plate & (z > 0.74) & (wide > 0.066) & (wide < 0.24)
    inner = pad & (wide < 0.168) & (z > 0.794)
    hem_at = np.where(inner, np.interp(wide, [0.074, 0.100, 0.130, 0.160], [0.828, 0.812, 0.801, 0.798]),
                      np.interp(wide, [0.15, 0.19, 0.224], [0.782, 0.776, 0.779]))
    above = z - hem_at
    rubber = pad & (above < 0.0085)
    color[rubber], dye[rubber], rough[rubber] = (0.135, 0.135, 0.138), 0.0, 0.62
    sew = pad & (np.abs(above - 0.0115) < 0.0007)
    height[sew] -= 0.0008
    color[sew] *= 0.72
    dash = pad & (np.abs(above - 0.0128) < 0.0005) & (np.sin(y * 2.0 * np.pi / 0.0042) > -0.1)
    color[dash] *= 1.22
    # 앞뒤 면에 두 줄의 띠, 윗면에 이음선.
    side = pad & (np.abs(facing[:, 1]) > 0.55) & (above > 0.013)
    lift, strap, pressed = rows_of_webbing(wide, z - 0.8260, 0.0135)
    height[side] += 0.0013 * lift[side]
    color[side] *= (1.0 - 0.34 * pressed[side] - 0.10 * (1.0 - strap[side]))[:, None]
    seam = pad & (facing[:, 2] > 0.5) & (np.minimum(np.abs(y - 0.172), np.abs(y - 0.224)) < 0.0009)
    height[seam] -= 0.0010
    color[seam] *= 0.62

    slab = zone == Z["slab"]
    color[slab] = np.array([0.265, 0.268, 0.275]) * (0.86 + 0.28 * notes["large"][slab])[:, None]
    dye[slab], rough[slab] = 0.40, 0.46 + 0.20 * grime[slab]
    front, back = slab & (y < 0.10), slab & (y > 0.27)
    chest = slab & (z > 0.66)
    mark = front & (wide < 0.044) & (np.abs(z - 0.752) < 0.022)
    mark |= back & (wide < 0.052) & (np.abs(z - 0.768) < 0.018)
    mark |= slab & (z > 0.36) & (z < 0.52) & (np.abs(z - 0.474) < 0.0065)
    color[mark], dye[mark], rough[mark] = (ACCENT,) * 3, 1.0, 0.60
    groove = np.zeros(len(x), bool)
    for at in (0.7955, 0.7025):
        groove |= chest & (np.abs(z - at) < 0.0014)
    groove |= chest & (np.abs(wide - 0.058) < 0.0014)
    groove |= slab & (z < 0.52) & (z > 0.10) \
        & (np.abs(np.abs(z - np.where(z > 0.3, 0.430, 0.180)) - 0.050) < 0.0013)
    height[groove] -= 0.0016
    color[groove] *= 0.55
    for row in (0.785, 0.713):
        gap = np.hypot(wide - 0.070, z - row)
        bolt, socket = chest & (gap < 0.0046), chest & (gap >= 0.0046) & (gap < 0.0062)
        color[bolt], dye[bolt], rough[bolt] = (0.38, 0.37, 0.35), 0.0, 0.36
        height[bolt] += 0.0016
        height[socket] -= 0.0010
        color[socket] *= 0.6
    both = plate | slab
    chipped = both & (edge * 0.5 + grime * 0.6 + fine * 0.25 > 0.99)
    color[chipped] = color[chipped] * 0.45 + np.array([0.50, 0.48, 0.45]) * 0.55
    dye[chipped] *= 0.45
    scratch = slab & (fbm(place * [1.0, 5.0, 1.0], 60.0, 83, 2) > 0.75)
    color[scratch] += 0.10
    rough[scratch] = 0.36
    # 먼지와 빗물 자국: 윗면은 부옇고 아래로 때가 흐른다.
    settle = both * np.clip(facing[:, 2], 0.0, 1.0) * step(0.35, 0.7, grime) * 0.16
    color += (np.array([0.50, 0.47, 0.41]) - color) * settle[:, None]
    streak = both * step(0.55, 0.75, fbm(place * [1.0, 1.0, 0.12], 95.0, 85, 2)) * (np.abs(facing[:, 2]) < 0.6)
    color *= (1.0 - 0.16 * streak)[:, None]


# ---------------------------------------------------------------- 모으기


def slopes(height, place, inside):
    """높이 그림(모델 단위)의 접선 공간 기울기. 화소 하나의 크기는 자리 그림에서 잰다."""
    solid = ndimage.binary_erosion(inside, iterations=2)
    out = []
    for axis, sign in ((1, -1.0), (0, -1.0)):
        size = np.sqrt(sum((ndimage.sobel(place[:, :, part], axis=axis) / 8.0) ** 2 for part in range(3)))
        rise = ndimage.sobel(height, axis=axis) / 8.0
        out.append(np.where(solid, sign * np.clip(rise / np.maximum(size, 1e-6), -0.9, 0.9), 0.0))
    return out


def finish(values, inside, size):
    """빈 곳을 가장 가까운 점으로 채우고(밉맵에 검은 테가 생기지 않는다) size로 줄인다. 그림은 위에서 아래로 적는다."""
    full = np.zeros((*inside.shape, 3), np.float32)
    full[inside] = values
    nearest = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    full = full[nearest[0], nearest[1]]
    ratio = inside.shape[0] // size
    small = full.reshape(size, ratio, size, ratio, 3).mean(axis=(1, 3))[::-1]
    return (np.clip(small, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def paint(maps):
    inside = maps["inside"]
    place = maps["place"]
    zone_all, count = maps["zone"], len(maps["zone"])
    mine = zone_all == Z["body"]
    rows, cols = np.nonzero(inside)
    large, grime, fine = fbm(place, 14.0, 101, 3), fbm(place, 24.0, 51, 4), fbm(place, 130.0, 61, 2)
    everywhere = {"large": large, "grime": grime, "fine": fine, "edge_all": maps["bevel"], "part": maps["part"]}
    source = maps["source"][mine]
    notes = {"at": (rows[mine], cols[mine]), "large": large[mine], "grime": grime[mine], "fine": fine[mine],
             "edge": maps["edge"][mine], "shade": maps["shade"][mine], "z": source[:, 2], "y": source[:, 1],
             "wide": np.abs(source[:, 0] - MIDDLE), "up": maps["normal"][mine][:, 2]}
    zone = body_zones(maps, mine)
    accent = accents(source, maps["normal"][mine], maps["part"][mine])
    pictures = {}
    glove = zone_all == Z["glove"]
    rest = maps["data"][glove].astype(np.float64)
    skin, matte, bumps, _kind = arm_glove.paint(rest, glove_facing(rest))
    leather = np.maximum(skin, 0.0) ** (1.0 / 2.2) * (0.45 + 0.55 * maps["shade"][glove])[:, None]
    for team in ("friend", "foe"):
        color, dye, rough, height = paint_gear(maps, team, everywhere)
        color *= (0.90 + 0.20 * grime)[:, None] * (0.42 + 0.58 * maps["shade"] ** 0.9)[:, None]
        own = paint_body(maps, mine, team, zone, notes)
        # 팀 색 자리는 회색 천이다: 주름과 때는 그대로 두고 밝기만 맞춘다.
        tone = own.mean(axis=1)
        flat = np.zeros(inside.shape, np.float32)
        spot = np.zeros(inside.shape, bool)
        flat[notes["at"]], spot[notes["at"]] = tone, accent > 0.05
        even = np.clip(tone / np.maximum(smooth_map(flat, spot, 9.0)[notes["at"]], 0.05), 0.7, 1.25)
        patch = ACCENT * even * (0.66 + 0.34 * notes["shade"]) * (1.0 - 0.35 * notes["dust"]) \
            * (0.84 + 0.30 * notes["grime"])
        inner = step(0.45, 0.85, accent)[:, None]
        color[mine] = own * (1.0 - inner) + patch[:, None] * inner
        # 장갑은 두 편이 같은 모양이고 바탕만 다르다(모래색과 검정).
        color[glove] = leather * (np.array([1.35, 1.18, 0.92]) if team == "friend" else 1.0)
        worn = dye.copy()
        worn[mine] = np.maximum(worn[mine] * 0.0, step(0.05, 0.30, accent))
        pictures[team] = finish(expose(color, team, worn), inside, SIZE)
        if team == "friend":
            shared = (dye, rough, height)
        else:
            # 아군의 것과 적의 것은 자리가 겹치지 않으므로 마스크는 하나면 된다.
            dye, rough, height = (np.maximum(one, two) if index == 0 else (one + two) * 0.5
                                  for index, (one, two) in enumerate(zip(shared, (dye, rough, height))))
    for index, (matte_body, tint) in SURFACE.items():
        some = np.nonzero(mine)[0][zone == index]
        rough[some], dye[some] = matte_body, tint
    rough[mine] += 0.10 * (grime[mine] - 0.5) + 0.25 * notes["dust"]
    # 물드는 자리는 회색 천보다 조금 넓다: 그 테두리는 제 옷의 밝기로 물들어 박음질한 단처럼 보인다.
    dye[mine] = np.maximum(dye[mine], step(0.05, 0.30, accent))
    rough[glove], dye[glove] = matte, 0.10
    glow = (zone_all == Z["lens"]).astype(float)
    glow[glove] = 0.5
    body_glow = np.where(zone == FACE, 0.5, 0.0)
    eye = (source[:, 1] < 0.112) & (np.hypot((notes["wide"] - 0.0185) / 0.0110, (source[:, 2] - 0.9130) / 0.0066) < 1.0)
    body_glow[eye & (zone == LENS)] = 1.0
    glow[mine] = body_glow
    pictures["orm"] = finish(np.stack([dye, rough, glow], axis=1), inside, SIZE)
    pictures["normal"] = relief(maps, zone, mine, glove, bumps, height, fine)
    share_detail(pictures)
    print("PAINT coverage %.2f, accent share of body %.3f" % (inside.mean(), (accent > 0.5).mean()), count)
    return pictures


def relief(maps, zone, mine, glove, bumps, height, fine):
    """조각의 노멀에 천의 짜임과 장비의 골을 얹는다."""
    inside, place = maps["inside"], maps["place"]
    weave = np.zeros(len(place))
    body = np.nonzero(mine)[0]
    at = maps["source"][mine]
    turned = np.where(np.abs(maps["normal"][mine][:, 0]) > 0.6, at[:, 1], at[:, 0])
    grid = np.sin(turned * 2.0 * np.pi / 0.0036) * np.sin(at[:, 2] * 2.0 * np.pi / 0.0036)
    weave[body] = 0.00010 * grid * (zone == CLOTH) + 0.00016 * grid * (zone == WEB)
    weave += 0.00018 * (fine - 0.5)
    raised = height + weave
    # 장갑의 골은 1.8 m 키로 재므로 모델의 크기로 줄인다.
    raised[glove] = bumps * 1.06 / 1.8
    picture = np.zeros(inside.shape)
    picture[inside] = raised
    spots = np.zeros((*inside.shape, 3))
    spots[inside] = place
    across, down = slopes(picture, spots, inside)
    normal = maps["bump"].copy()
    normal[:, 0] += across[inside]
    normal[:, 1] += down[inside]
    normal[:, :2] *= 1.12
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-6)
    return finish(normal * 0.5 + 0.5, inside, SIZE)


def expose(color, team, dye):
    """옷의 밝기를 게임의 햇빛에 맞춘다: 그림대로 두면 해 아래에서 하얗게 뜬다. 아군은 마른 흙, 적은 젖은 아스팔트만큼
    어둡다(sRGB 40보다 어두워지지는 않는다). 그래서 색을 못 가려도 밝기로 편이 갈린다. 팀 색 자리는 그대로 둔다."""
    gain, floor = (0.86, 0.015) if team == "friend" else (0.50, 0.060)
    share = step(0.80, 0.90, dye)[:, None]
    return (color * gain + floor) * (1.0 - share) + color * share


def share_detail(pictures):
    """두 벌의 색에서 512로 줄이면 사라지는 밝기의 결을 뽑아 노멀의 B에 넣고, 색 그림은 그만큼 나눠 둔다."""
    detail = np.ones((SIZE, SIZE))
    for team in ("friend", "foe"):
        tone = pictures[team].astype(np.float64).mean(axis=2) / 255.0 + 0.02
        coarse = tone.reshape(SIZE // 2, 2, SIZE // 2, 2).mean(axis=(1, 3))
        detail *= tone / ndimage.zoom(coarse, 2, order=1, mode="nearest", grid_mode=True)
    detail = np.clip(np.sqrt(detail), 0.5, 1.6)
    pictures["normal"][:, :, 2] = (detail * 127.5 + 0.5).astype(np.uint8)
    for team in ("friend", "foe"):
        flat = pictures[team] / detail[:, :, None]
        pictures[team] = np.clip(flat + 0.5, 0.0, 255.0).astype(np.uint8)


def glove_facing(points):
    """편 자세의 장갑 겉면이 보는 쪽(거리장의 기울기)."""
    way = np.zeros_like(points)
    for corner in np.array([[1, 1, 1], [1, -1, -1], [-1, 1, -1], [-1, -1, 1]], float):
        way += corner * arm_glove.distance(points + corner * 0.001)[:, None]
    return way / np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)
