"""병사의 텍스처를 칠한다(dress_soldier.py가 부른다). 구운 지도를 받아 색, ORM, 노멀 그림을 돌려준다.

색(Image_0)  장비는 제 색 그대로, 옷감은 물들이기 전의 회색 무늬(얼룩, 재봉선, 주름, 때, 가림을 곱했다)
ORM(Image_1) R 팀 색으로 물드는 정도(헬멧·소매 1, 짙은 덧감 0.6, 바지 0.5쯤, 장비 0), G 거칠기,
             B 1이면 눈(저거넛의 눈구멍과 감염자의 두 눈이 빛난다), 0.5면 감염자의 살이 드러나는 얼굴과 손
노멀(Image_2) 원본의 노멀에 재봉선과 주름의 골을 조금 더한 것

부위는 점마다 자리(3D)와 원본의 밝기로 정한다. 원본의 밝기는 3D로 가까운 점들과 고르게 한 뒤에 나누므로
UV 조각의 경계에서 끊기지 않고, 천과 장비 사이의 얼룩진 섬이 남지 않는다.
무늬도 3D 잡음이라 조각 사이가 이어진다.
"""
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import arm_glove
import sleeve_folds

MIDDLE = 0.0292
ZONES = ["gear", "helmet", "shirt", "trousers", "pad", "boot", "glove", "face", "lens", "vest",
         "pack", "belt", "panel", "plate", "metal", "strap", "roll", "brim", "scarf", "slab"]
Z = {name: index for index, name in enumerate(ZONES)}
## 부위마다 [색(sRGB), 물드는 정도, 거칠기]. 물드는 만큼은 색의 밝기만 쓴다(0.68이 팀 색 그대로).
LOOK = {
    "gear": ((0.30, 0.285, 0.235), 0.0, 0.80),
    "helmet": ((0.52, 0.52, 0.52), 1.0, 0.74),
    "shirt": ((0.50, 0.50, 0.50), 1.0, 0.92),
    "trousers": ((0.36, 0.35, 0.30), 0.50, 0.94),
    "pad": ((0.165, 0.165, 0.155), 0.0, 0.58),
    "boot": ((0.205, 0.165, 0.130), 0.0, 0.62),
    "glove": ((0.150, 0.150, 0.145), 0.0, 0.78),
    "face": ((0.125, 0.125, 0.130), 0.0, 0.88),
    "lens": ((0.045, 0.055, 0.075), 0.0, 0.16),
    "vest": ((0.395, 0.355, 0.265), 0.0, 0.86),
    "pack": ((0.335, 0.320, 0.245), 0.0, 0.86),
    "belt": ((0.225, 0.215, 0.185), 0.0, 0.80),
    "panel": ((0.50, 0.50, 0.50), 1.0, 0.88),
    "plate": ((0.50, 0.50, 0.50), 1.0, 0.62),
    "metal": ((0.120, 0.120, 0.120), 0.0, 0.46),
    "strap": ((0.185, 0.180, 0.155), 0.0, 0.80),
    "roll": ((0.31, 0.32, 0.24), 0.0, 0.92),
    "brim": ((0.50, 0.50, 0.50), 1.0, 0.86),
    "scarf": ((0.40, 0.40, 0.40), 0.80, 0.94),
    "slab": ((0.215, 0.215, 0.225), 0.26, 0.48),
}
## 팔꿈치의 자리와 짙은 덧감의 색 배율, 물드는 정도.
ELBOW = 0.262
DARK_CLOTH, DARK_DYE = 0.56, 0.62
DUST = np.array([0.44, 0.39, 0.31])


def lattice(points, seed):
    """3D 값 잡음(0~1). 정수 격자의 난수를 부드럽게 잇는다."""
    cell = np.floor(points).astype(np.int64)
    t = points - cell
    t = t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
    out = np.zeros(len(points))
    for corner in range(8):
        step = np.array([corner & 1, corner >> 1 & 1, corner >> 2 & 1])
        at = cell + step
        key = (at[:, 0] * 73856093 ^ at[:, 1] * 19349663 ^ at[:, 2] * 83492791 ^ seed * 2654435761)
        key = (key ^ (key >> 13)) * 1274126177 & 0x7FFFFFFF
        key = (key ^ (key >> 16)) & 0xFFFF
        weight = np.prod(np.where(step == 1, t, 1.0 - t), axis=1)
        out += weight * key / 65535.0
    return out


def fbm(points, frequency, seed, octaves=3, gain=0.5):
    total, weight, amount = np.zeros(len(points)), 0.0, 1.0
    for octave in range(octaves):
        total += amount * lattice(points * frequency * 2.0 ** octave + octave * 7.3, seed + octave)
        weight += amount
        amount *= gain
    return total / weight


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def blurred(values, mask, sigma):
    """마스크 안에서만 고른 값(이웃 조각의 색이 섞이지 않는다)."""
    weight = ndimage.gaussian_filter(mask.astype(np.float32), sigma)
    return ndimage.gaussian_filter(np.where(mask, values, 0.0).astype(np.float32), sigma) \
        / np.maximum(weight, 1e-4)


def clean_cloth(place, facing, luma):
    """점마다 천일 확률(0~1): 같은 쪽을 보는 가까운 점들의 원본 밝기를 고르게 한 값."""
    feature = np.concatenate([place, facing * 0.012], axis=1)
    rng = np.random.default_rng(5)
    some = rng.choice(len(place), min(260000, len(place)), replace=False)
    raw = step(0.42, 0.47, luma[some])
    tree = cKDTree(feature[some])
    _far, near = tree.query(feature, k=48, distance_upper_bound=0.016, workers=2)
    padded = np.append(raw, 0.0)
    counted = np.append(np.ones(len(raw)), 0.0)
    return padded[near].sum(axis=1) / np.maximum(counted[near].sum(axis=1), 1.0)


def zones_of(place, facing, cloth, given):
    """점마다 부위 번호. given은 새로 만든 부품에 미리 적어 둔 부위(0이면 원본의 몸)."""
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)
    light = cloth > 0.5
    zone = np.full(len(x), Z["gear"])
    front, back = facing[:, 1] < -0.15, facing[:, 1] > 0.0

    legs = (z < 0.56) & (wide < 0.24)
    zone[legs] = Z["trousers"]
    # 무릎 보호대: 정강이 앞의 두 판. 그 둘레의 짙은 덧댐은 바지의 짙은 무늬로 남긴다.
    pad = legs & (np.hypot((wide - 0.094) / 0.043, (z - 0.287) / 0.052) < 1.0) & (y < 0.142)
    zone[pad] = Z["pad"]
    zone[(z < 0.150) & ~light & (wide < 0.24)] = Z["boot"]
    zone[(z < 0.132) & (wide < 0.24)] = Z["boot"]
    zone[(z > 0.500) & (z < 0.605) & ~light & (wide < 0.16)] = Z["belt"]

    torso = (z >= 0.560) & (z < 0.905) & (wide < 0.135)
    zone[torso & light] = Z["shirt"]
    dark = torso & ~light & (z > 0.600)
    zone[dark] = Z["vest"]
    zone[dark & (y > 0.235)] = Z["pack"]
    zone[dark & (z > 0.795) & (y < 0.235)] = Z["strap"]
    # 옆구리의 큰 주머니는 밝은 데까지 장비다(원본에서 천과 밝기가 비슷하다).
    zone[torso & (z > 0.600) & (z < 0.738) & (y < 0.235)] = Z["vest"]
    # 가슴과 등의 이름표 자리: 앞뒤에서도 팀 색이 크게 보인다.
    zone[torso & front & (y < 0.115) & (wide < 0.050) & (z > 0.742) & (z < 0.803)] = Z["panel"]
    zone[torso & back & (y > 0.262) & (wide < 0.056) & (z > 0.770) & (z < 0.812)] = Z["panel"]
    zone[torso & back & (y > 0.262) & (wide < 0.057) & (z > 0.650) & (z < 0.712)] = Z["panel"]

    # 옆구리의 주머니 위쪽(z 0.72)은 팔이 아니다.
    arms = (wide >= 0.120) & (z > 0.731)
    zone[arms] = Z["shirt"]
    zone[arms & (wide > 0.335) & ~light] = Z["strap"]
    # 소매 끝을 막은 면(장갑이 나오는 어두운 속).
    zone[arms & (wide > 0.372) & (np.abs(facing[:, 0]) > 0.8)] = Z["strap"]

    head = (z >= 0.862) & (wide < 0.12) & ((y < 0.245) | (z > 0.89))
    zone[head & ~light] = Z["metal"]
    zone[head & light] = Z["helmet"]
    zone[head & light & (z < 0.900)] = Z["shirt"]
    ear = head & (wide > 0.052) & (z < 0.945)
    zone[ear & ~light] = Z["gear"]
    zone[head & ~light & (z < 0.925) & (wide < 0.050)] = Z["face"]
    lens = head & ~light & (y < 0.112) & (wide < 0.044) & (z > 0.9195) & (z < 0.947)
    zone[lens] = Z["lens"]
    own = given > 0
    zone[own] = given[own]
    return zone


def camo(points):
    """얼룩무늬 네 톤의 번호(0 바탕, 1 짙음, 2 옅음, 3 가장 짙은 점)."""
    warp = np.stack([fbm(points, 17.0, 11 + axis, 2) for axis in range(3)], axis=1) - 0.5
    bent = points + warp * 0.045
    first = fbm(bent * [1.0, 1.0, 1.35], 13.0, 21, 3)
    second = fbm(bent * [1.0, 1.0, 1.5], 19.0, 31, 3)
    third = fbm(bent, 30.0, 41, 2)
    tone = np.zeros(len(points), int)
    tone[first > 0.545] = 1
    tone[second > 0.575] = 2
    tone[(third > 0.66) & (tone != 2)] = 3
    return tone


def tailoring(place, zone):
    """윗옷과 헬멧 덮개의 재단: [짙은 덧감인지, 솔기의 골 0~1, 실땀의 밝기 0~1]. 한 가지 색으로 칠한 인형처럼 보이지
    않게, 덧감은 정면의 가슴과 헬멧을 비켜 팔꿈치, 팔 아래쪽, 옆구리, 소매 끝에만 댄다."""
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)
    shirt = zone == Z["shirt"]
    arm = shirt & (wide > 0.12) & (z > 0.73)
    # 팔을 도는 각(0 뒤, 90도 위, -90도 아래).
    around = np.arctan2(z - 0.788, y - 0.200)
    under = np.abs(np.arctan2(np.sin(around + 1.75), np.cos(around + 1.75)))
    elbow = np.abs(np.arctan2(np.sin(around + 0.15), np.cos(around + 0.15)))
    # 모서리가 둥근 네모: 1보다 작으면 안이다.
    patch = ((np.abs(wide - ELBOW) / 0.038) ** 4 + (elbow / 1.15) ** 4) ** 0.25
    strip = np.where((wide > 0.13) & (wide < 0.345), under / 0.62, 9.0)
    cuff = np.abs(wide - 0.372) / 0.024
    pocket = ((np.abs(wide - 0.196) / 0.024) ** 6 + (np.abs(around - 1.60) / 0.62) ** 6) ** (1.0 / 6.0)
    flank = np.where(shirt & (z < 0.73), np.abs(wide - 0.135) / 0.040, 9.0)
    edges = np.minimum.reduce([np.where(arm, value, 9.0) for value in (patch, strip, cuff)] + [flank])
    dark = edges < 1.0

    seam, thread = np.zeros(len(x)), np.zeros(len(x))

    def sew(distance, mine, along):
        """distance는 솔기까지의 거리(m). 골 하나와 그 옆의 실땀 한 줄."""
        nonlocal seam, thread
        seam = np.maximum(seam, mine * (1.0 - step(0.0006, 0.0020, np.abs(distance))))
        dash = np.sin(along * 2.0 * np.pi / 0.0052) > -0.2
        thread = np.maximum(thread, mine * dash * (1.0 - step(0.0004, 0.0011, np.abs(distance - 0.0030))))

    radius = 0.040
    sew((patch - 1.0) * 0.036, arm, wide + around * radius)
    sew((strip - 1.0) * 0.62 * radius, arm & (strip < 5.0), wide)
    sew((pocket - 1.0) * 0.024, arm, wide + around * radius)
    sew(around * radius - 1.60 * radius + 0.012, arm & (pocket < 0.98), wide)
    # 어깨와 소매를 잇는 솔기, 소매 끝.
    sew(wide - 0.147, arm, around * radius)
    sew(0.348 - wide, arm, around * radius)
    helmet = zone == Z["helmet"]
    back = np.hypot(wide, y - 0.146)
    sew(wide - 0.0305 - 0.05 * np.clip(0.96 - z, 0.0, 1.0), helmet & (back < 0.12), y)
    sew(y - 0.146, helmet & (wide > 0.031), z)
    brim = zone == Z["brim"]
    for ring in (0.094, 0.103, 0.112):
        sew(np.hypot(wide * 1.14, y - 0.146) - ring, brim, np.arctan2(x, y - 0.146) * ring)
    return dark, seam, thread


def armour(place, zone, color, dye, rough):
    """갑옷에 그려 넣는 것: 어깨 판의 고무 띠, 중화기병 판의 홈과 볼트, 가슴·등·허벅지의 팀 색 표지."""
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)
    shoulder = (zone == Z["plate"]) & (z > 0.74) & (wide > 0.066) & (wide < 0.24)
    pad = shoulder & (wide < 0.168) & (z > 0.794)
    rubber = pad & (z < np.interp(wide, [0.074, 0.100, 0.130, 0.160], [0.828, 0.812, 0.801, 0.798]) + 0.0085)
    rubber |= shoulder & ~pad & (z < np.interp(wide, [0.15, 0.19, 0.224], [0.782, 0.776, 0.779]) + 0.0075)
    color[rubber], dye[rubber], rough[rubber] = (0.115, 0.115, 0.115), 0.0, 0.66

    slab = zone == Z["slab"]
    front, back = slab & (y < 0.07), slab & (y > 0.29)
    chest = slab & (z > 0.66)
    mark = front & (wide < 0.044) & (np.abs(z - 0.752) < 0.022)
    mark |= back & (wide < 0.052) & (np.abs(z - 0.768) < 0.018)
    mark |= slab & (z > 0.36) & (z < 0.52) & (np.abs(z - 0.474) < 0.0065)
    color[mark], dye[mark], rough[mark] = (0.50, 0.50, 0.50), 1.0, 0.60
    groove = np.zeros(len(x), bool)
    for at in (0.7955, 0.7025):
        groove |= chest & (np.abs(z - at) < 0.0016)
    groove |= chest & (np.abs(wide - 0.058) < 0.0016)
    groove |= slab & (z < 0.52) & (z > 0.10) & (np.abs(np.abs(z - np.where(z > 0.3, 0.430, 0.180)) - 0.050) < 0.0014)
    color[groove] *= 0.45
    for row in (0.785, 0.713):
        gap = np.hypot(wide - 0.070, z - row)
        bolt, socket = chest & (gap < 0.0046), chest & (gap >= 0.0046) & (gap < 0.0064)
        color[bolt], dye[bolt], rough[bolt] = (0.34, 0.33, 0.32), 0.0, 0.36
        color[socket] *= 0.45


def paint(maps, size):
    place_map = maps["place"]
    inside = maps["place"][:, :, 3] > 0.5
    shape = inside.shape
    place, facing = place_map[inside][:, :3], maps["facing"][inside][:, :3]
    given = np.rint(maps["zone"][inside][:, 0]).astype(int)
    linear = maps["color"][inside][:, :3].mean(axis=1)
    luma = np.where(given > 0, 0.5, np.maximum(linear, 0.0) ** (1.0 / 2.2))
    cloth = clean_cloth(place[given == 0], facing[given == 0], luma[given == 0])
    fabric = np.ones(len(place))
    fabric[given == 0] = cloth
    zone = zones_of(place, facing, fabric, given)
    x, y, z = place[:, 0] - MIDDLE, place[:, 1], place[:, 2]
    wide = np.abs(x)

    # 원본 그림의 잔 음영(재봉선, 주름, 주머니의 끈)만 뽑는다: 같은 부위 안의 평균으로 나눈다.
    luma_map = np.zeros(shape, np.float32)
    luma_map[inside] = luma
    detail_map = np.ones(shape, np.float32)
    zone_map = np.full(shape, -1)
    zone_map[inside] = zone
    light_map = np.zeros(shape, bool)
    light_map[inside] = fabric > 0.5
    for index in range(len(ZONES)):
        for lit in (False, True):
            mine = (zone_map == index) & (light_map == lit)
            if mine.sum() > 40:
                mean = blurred(luma_map, mine, shape[0] / 150.0)
                detail_map[mine] = (luma_map / np.maximum(mean, 0.05))[mine]
    detail = np.clip(detail_map[inside], 0.45, 1.5)

    color = np.zeros((len(place), 3))
    dye, rough = np.zeros(len(place)), np.zeros(len(place))
    for name, (base, amount, roughness) in LOOK.items():
        mine = zone == Z[name]
        color[mine], dye[mine], rough[mine] = base, amount, roughness

    shade = maps["shade"][inside][:, 0]
    edge = maps["edge"][inside][:, 0]
    grime = fbm(place, 22.0, 51, 4)
    fine = fbm(place, 120.0, 61, 2)
    tone = camo(place)

    # 바지: 네 톤의 얼룩무늬. 무릎과 정강이의 덧댐은 짙은 천이다.
    legs = zone == Z["trousers"]
    tones = np.array([[0.345, 0.335, 0.285], [0.225, 0.230, 0.205], [0.470, 0.445, 0.365],
                      [0.150, 0.155, 0.150]])
    color[legs] = tones[tone[legs]]
    patch = legs & (fabric < 0.5) & (z < 0.44)
    color[patch] *= 0.72
    dye[patch] = 0.42
    # 윗옷과 헬멧 덮개: 같은 무늬를 톤만 달리해 은은하게.
    tops = np.isin(zone, [Z["shirt"], Z["helmet"], Z["brim"]])
    color[tops] *= np.array([1.0, 0.92, 1.05, 0.85])[tone[tops]][:, None]
    # 아래팔과 목은 조금 짙다. 위팔과 어깨가 가장 선명하다.
    sleeve = (zone == Z["shirt"]) & (wide > 0.24)
    dye[sleeve] = 0.86
    color[sleeve] *= 0.90
    collar = (zone == Z["shirt"]) & (z > 0.842) & (wide < 0.09)
    dye[collar] = 0.75
    color[collar] *= 0.80
    dark, seam, thread = tailoring(place, zone)
    color[dark] *= DARK_CLOTH
    dye[dark] = DARK_DYE
    # 덧감은 두 번 누빈 천이라 잔 마름모 무늬가 있다.
    quilt = np.minimum(np.abs(np.sin((x + z + y) * 2.0 * np.pi / 0.017)),
                       np.abs(np.sin((x - z - y) * 2.0 * np.pi / 0.017)))
    color[dark & (quilt < 0.17)] *= 0.86
    # 목에 두른 두건: 격자무늬.
    scarf = zone == Z["scarf"]
    turn = np.arctan2(x, y - 0.158) * 0.075
    check = (np.abs(np.sin(turn * 2.0 * np.pi / 0.020)) < 0.42) ^ (np.abs(np.sin(z * 2.0 * np.pi / 0.020)) < 0.42)
    color[scarf & check] *= 0.62
    drape = 0.5 + 0.5 * np.sin(z * 520.0 + turn * 90.0 + 5.0 * grime)
    color[scarf] *= (0.74 + 0.36 * drape[scarf])[:, None]

    webbing = np.isin(zone, [Z["vest"], Z["pack"]])
    # 주머니마다 톤이 조금씩 다르다(빛바랜 정도).
    color[webbing] *= (0.90 + 0.22 * fbm(place[webbing], 12.0, 71, 2))[:, None]
    ribs = webbing & (np.abs(np.sin(z * 2.0 * np.pi / 0.0165)) < 0.16) & (shade > 0.55)
    color[ribs] *= 0.86
    # 물들인 판의 테두리와 글자 자리.
    panel = zone == Z["panel"]
    color[panel] *= (0.94 + 0.10 * fine[panel])[:, None]
    # 갑옷 판: 가장자리의 칠이 벗겨져 쇠가 드러나고, 가운데에 밝은 띠.
    plate = zone == Z["plate"]
    plate |= zone == Z["slab"]
    armour(place, zone, color, dye, rough)
    chipped = plate & (edge + (grime - 0.5) * 0.16 > 0.66)
    color[chipped], dye[chipped], rough[chipped] = (0.30, 0.29, 0.28), 0.15, 0.42
    scratch = plate & (fbm(place * [1.0, 5.0, 1.0], 60.0, 81, 2) > 0.765)
    color[scratch] *= 0.85

    # 원본 그림의 솔기와 주름. 윗옷과 헬멧은 붓자국처럼 번져 보이므로 옅게 하고, 소매에는 새 주름을 넣는다.
    power = np.where(tops, 0.55, np.where(dye > 0.0, 1.7, 1.5))
    folds, fold_shade = sleeve_height(place, tops & (wide > 0.12))
    color *= fold_shade[:, None]
    power = np.where((wide > 0.15) & tops, 0.35, power)
    color *= (detail ** power)[:, None]
    # 재단선: 골은 어둡고, 옆의 실땀은 천보다 조금 밝다.
    color *= (1.0 - 0.50 * seam)[:, None] * (1.0 + 0.26 * thread)[:, None]
    # 뾰족한 데는 닳아 밝고, 패인 데는 때가 껴 어둡다.
    worn = np.clip((edge - 0.5) * 5.0, -0.5, 0.5)
    color *= (1.0 + worn * np.where(dye > 0.0, 0.16, 0.42))[:, None]
    color *= (0.90 + 0.20 * grime)[:, None] * (0.95 + 0.10 * fine)[:, None]

    # 흙먼지: 장화와 바짓단, 무릎, 팔꿈치.
    dust = np.clip(1.0 - (z - 0.01) / 0.20, 0.0, 1.0) ** 1.6 * 0.62
    dust = np.maximum(dust, 0.40 * np.exp(-(((z - 0.27) / 0.05) ** 2)) * (y < 0.15) * (wide < 0.2))
    dust = np.maximum(dust, 0.22 * step(0.50, 0.70, grime) * (zone != Z["lens"]))
    dust *= step(0.30, 0.62, grime + 0.12 * fine) * (given == 0)
    color = color * (1.0 - dust[:, None]) + DUST * (0.80 + 0.3 * fine)[:, None] * dust[:, None]
    dye *= 1.0 - dust * 0.75
    rough = np.maximum(rough, dust)

    # 가림.
    color *= (0.40 + 0.60 * shade ** 0.9)[:, None]

    # 장갑: 1인칭과 같은 겉감. "crease"에는 편 자세의 자리(m)가 들어 있다.
    glove = zone == Z["glove"]
    rest = maps["crease"][inside][glove][:, :3].astype(np.float64)
    skin, matte, bumps, _kind = arm_glove.paint(rest, glove_facing(rest))
    color[glove] = np.maximum(skin, 0.0) ** (1.0 / 2.2) * (0.35 + 0.65 * shade[glove])[:, None]
    rough[glove] = matte

    height = detail_map - 1.0
    height[inside] *= np.where(tops, 0.35, 1.0)
    normal = maps["normal"][:, :, :3] * 2.0 - 1.0
    relief = np.zeros(shape)
    relief[inside] = folds - 0.0011 * seam + 0.0003 * thread
    # 장갑의 골은 1.8 m 키로 재므로 모델의 크기로 줄인다.
    relief[zone_map == Z["glove"]] = bumps * 1.06 / 1.8
    across, down = slopes(relief, place_map[:, :, :3], inside)
    normal[:, :, 0] += across
    normal[:, :, 1] += down
    push = ndimage.gaussian_filter(height, 1.2) * inside
    normal[:, :, 0] -= ndimage.sobel(push, axis=1) * 0.55
    normal[:, :, 1] += ndimage.sobel(push, axis=0) * 0.55
    normal[:, :, :2] *= 1.15
    normal /= np.maximum(np.linalg.norm(normal, axis=2, keepdims=True), 1e-6)

    # 감염자의 두 눈은 고글 자리에 둥글게 그린다. 새로 만든 눈구멍(저거넛)은 통째로 빛난다.
    glow = ((zone == Z["lens"]) & (given > 0)).astype(float)
    glow[np.isin(zone, [Z["face"], Z["glove"]])] = 0.5
    socket = (given == 0) & (y < 0.116) & (np.hypot((wide - 0.0185) / 0.0110, (z - 0.9320) / 0.0066) < 1.0)
    glow[socket] = 1.0
    orm = np.stack([dye, rough, glow], axis=1)
    return {
        "Image_0": finish(color, inside, size),
        "Image_1": finish(orm, inside, size),
        "Image_2": finish((normal * 0.5 + 0.5)[inside], inside, size),
    }


def sleeve_height(place, mine):
    """소매의 새 주름: 점마다 [높이(모델 단위), 색에 곱할 명암]. 1인칭 소매와 같은 주름(sleeve_folds.py)을 팔에
    두른다. 팔을 벌린 자세라 팔의 길이는 x고, 가운데 줄은 점들의 평균으로 잰다."""
    folds = sleeve_folds.folds()
    valley = folds - ndimage.gaussian_filter(folds, 14.0, mode=("wrap", "nearest"))
    height, shade = np.zeros(len(place)), np.ones(len(place))
    for side in (-1.0, 1.0):
        arm = np.nonzero(mine & ((place[:, 0] - MIDDLE) * side > 0.0))[0]
        wide = np.abs(place[arm, 0] - MIDDLE)
        bins = np.linspace(0.12, 0.40, 15)
        slot = np.clip(np.digitize(wide, bins) - 1, 0, len(bins) - 2)
        count = np.maximum(np.bincount(slot, minlength=len(bins) - 1), 1)
        middle = [ndimage.gaussian_filter1d(np.bincount(
            slot, place[arm, axis], len(bins) - 1) / count, 1.0) for axis in (1, 2)]
        spots = (bins[1:] + bins[:-1]) * 0.5
        y = place[arm, 1] - np.interp(wide, spots, middle[0])
        z = place[arm, 2] - np.interp(wide, spots, middle[1])
        around = (np.arctan2(z, y) / (2.0 * np.pi) + 0.25 * side) % 1.0
        along = np.clip((0.3797 - wide) * 1.8 / sleeve_folds.LENGTH, 0.0, 1.0)
        at = [around * folds.shape[0], along * (folds.shape[1] - 1)]
        fade = step(0.13, 0.17, wide)
        height[arm] = ndimage.map_coordinates(folds, at, order=1, mode="grid-wrap") * fade / 1.8
        deep = ndimage.map_coordinates(valley, at, order=1, mode="grid-wrap")
        shade[arm] = 1.0 + fade * np.clip(deep / 0.0022, -1.0, 0.7) * 0.27
    return height, shade


def glove_facing(points):
    """편 자세의 장갑 겉면이 보는 쪽(거리장의 기울기)."""
    way = np.zeros_like(points)
    for corner in np.array([[1, 1, 1], [1, -1, -1], [-1, 1, -1], [-1, -1, 1]], float):
        way += corner * arm_glove.distance(points + corner * 0.001)[:, None]
    return way / np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)


def slopes(height, place, inside):
    """높이 그림(모델 단위)의 접선 공간 기울기. 화소 하나의 크기는 자리 그림에서 잰다."""
    solid = ndimage.binary_erosion(inside, iterations=2)
    out = []
    for axis, sign in ((1, -1.0), (0, 1.0)):
        size = np.sqrt(sum((ndimage.sobel(place[:, :, part], axis=axis) / 8.0) ** 2
                           for part in range(3)))
        rise = ndimage.sobel(height, axis=axis) / 8.0
        out.append(np.where(solid, sign * np.clip(rise / np.maximum(size, 1e-6), -0.9, 0.9), 0.0))
    return out


def finish(values, inside, size):
    """빈 곳을 가장 가까운 점으로 채우고(밉맵에 검은 테가 생기지 않는다) 넷을 하나로 줄인다."""
    full = np.zeros((*inside.shape, 3), np.float32)
    full[inside] = values
    nearest = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    full = full[nearest[0], nearest[1]]
    ratio = inside.shape[0] // size
    small = full.reshape(size, ratio, size, ratio, 3).mean(axis=(1, 3))
    return (np.clip(small, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
