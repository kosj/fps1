"""장갑의 모양과 겉감(numpy만 쓴다). build_arms.py(1인칭 팔)와 dress_soldier.py(병사의 손)가 함께 쓴다.

장갑은 손가락을 벌려 편 자세 하나로만 만든다. 겉감(가죽, 재봉선, 관절 주름, 손등 보호대)도 그 자세의 자리로
칠하므로 텍스처는 한 벌이고, 자세(POSES)는 그 메시를 마디마다 굽혀 만든다(bend). 손가락이 따로 떨어져 있어
주먹을 쥐어도 하나로 뭉치지 않는다.

좌표: 오른손. 원점이 손목, 손끝이 +Y, 손등이 +Z, 엄지가 -X 쪽. 단위 m.
"""
import math

import numpy as np

## 손가락: [뿌리의 x, 마디 길이 셋, 굵기(반지름), 편 자세에서 벌린 각도(도, +가 새끼손가락 쪽)].
FINGERS = {
    "index": (-0.027, (0.044, 0.026, 0.021), 0.0094, -9.0),
    "middle": (-0.008, (0.048, 0.03, 0.023), 0.0098, -2.5),
    "ring": (0.011, (0.045, 0.028, 0.021), 0.0092, 4.5),
    "pinky": (0.028, (0.035, 0.022, 0.018), 0.0084, 12.0),
}
KNUCKLE_Y = 0.094
THUMB_BASE = np.array([-0.030, 0.030, -0.012])
THUMB_LENGTHS = (0.030, 0.025, 0.021)
THUMB_RADIUS = 0.0106
## 편 자세에서 엄지가 뻗은 방향(손바닥에서 떨어뜨려 둔다).
THUMB_WAY = np.array([-0.62, 0.70, -0.36])

## 자세: 손가락마다 [세 마디 굽힘(도), 벌림(도)], 엄지 [뻗는 방향, 굽힘 셋]. wrist는 손목째 [세움, 비틀기, 꺾기](도).
## 손잡이를 쥘 때 엄지는 총몸 옆을 따라 앞으로 곧게 뻗는다.
POSES = {
    # 권총 손잡이를 감아쥔다. 검지는 방아쇠울 위 총몸 옆에 곧게 펴 둔다.
    "grip": {
        "index": ((10, 16, 10), -2), "middle": ((72, 90, 55), 0),
        "ring": ((74, 92, 55), 2), "pinky": ((76, 94, 55), 5),
        "thumb": ((0.02, 0.62, -0.86), (-12, -14, -10)),
    },
    # 권총을 쥔 오른손을 왼손으로 감싼다(멀리서 보는 병사의 손: dress_soldier.py). 검지까지 모두 감아 방아쇠울 앞을 쥔다.
    "wrap": {
        "index": ((55, 70, 45), -2), "middle": ((68, 86, 52), 0),
        "ring": ((70, 88, 52), 2), "pinky": ((72, 90, 52), 5),
        "thumb": ((0.05, 0.9, -0.45), (10, 20, 15)),
    },
    # 두 손 권총 파지의 오른손: 엄지와 검지 사이가 손등받침 바로 아래를 높이 물고, 손바닥 뒤꿈치가 손잡이 뒤를
    # 덮는다. 손목은 뒤로 젖혀지고(첫째 음수) 새끼손가락 쪽으로 꺾인다. 엄지는 총몸 왼쪽을 따라 앞으로 뻗는다.
    "pistol": {
        "index": ((4, 14, 8), -1), "middle": ((66, 92, 58), 0),
        "ring": ((68, 94, 58), 1), "pinky": ((70, 96, 58), 3),
        "thumb": ((0.10, 0.80, -0.62), (-6, -10, -6)), "wrist": (-20, 0, 31),
    },
    # 왼손: 오른손 손가락 위를 겹쳐 감고, 손바닥 뒤꿈치가 손잡이 왼쪽의 빈자리를 메운다. 엄지는 오른손 엄지
    # 아래에서 앞을 가리킨다.
    "cup": {
        "index": ((58, 74, 40), 0), "middle": ((60, 78, 44), 0),
        "ring": ((62, 80, 44), 1), "pinky": ((64, 82, 44), 3),
        "thumb": ((-0.10, 0.95, -0.42), (-4, -6, -4)), "wrist": (-24, 0, 39),
    },
    # 총열 덮개를 아래에서 감싸 쥔다(C자). 손바닥이 밑면에, 손끝이 오른쪽 면에(레일보다 아래), 엄지가 왼쪽 면에
    # 붙는다. 여섯 주무기의 덮개와 손 자리(무기 데이터의 support_*)에서 살갗까지의 거리가 가장 작게 맞춘 각도다.
    "support": {
        "index": ((13, 72, 56), 2), "middle": ((26, 80, 58), 1),
        "ring": ((43, 88, 58), 0), "pinky": ((60, 94, 48), -2),
        "thumb": ((0.15, 0.78, -0.48), (-10, -10, -6)), "wrist": (11, -5, 14),
    },
    # 수류탄을 손바닥에 쥔다.
    "throw": {
        "index": ((38, 50, 30), -6), "middle": ((42, 52, 32), -1),
        "ring": ((46, 54, 32), 4), "pinky": ((50, 56, 32), 9),
        "thumb": ((-0.35, 0.7, -0.6), (15, 25, 20)),
    },
}
NAMES = ["index", "middle", "ring", "pinky", "thumb"]


def unit(way):
    way = np.asarray(way, float)
    return way / np.linalg.norm(way)


def thumb_axis(way):
    """엄지가 굽는 축(이 축으로 -각도만큼 돌면 손바닥 쪽으로 굽는다)."""
    return unit(np.cross(way, np.array([0.55, 0.0, -1.0])))


def turn(axis, angle):
    """축과 각도(라디안)의 회전 행렬. angle은 배열이면 (N, 3, 3)."""
    x, y, z = unit(axis)
    cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    angle = np.asarray(angle, float)[..., None, None]
    return np.eye(3) + np.sin(angle) * cross + (1.0 - np.cos(angle)) * (cross @ cross)


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Digit:
    """손가락 하나의 축: 뿌리, 뻗은 방향, 손등 쪽, 옆쪽, 마디의 길이."""

    def __init__(self, name):
        self.name = name
        if name == "thumb":
            self.base, self.way = THUMB_BASE, unit(THUMB_WAY)
            self.lengths, self.radius = THUMB_LENGTHS, THUMB_RADIUS
            self.back = np.cross(thumb_axis(self.way), self.way)
        else:
            x, self.lengths, self.radius, spread = FINGERS[name]
            self.base = np.array([x, KNUCKLE_Y - (0.006 if name == "pinky" else 0.0), 0.0])
            angle = math.radians(-spread)
            self.way = np.array([-math.sin(angle), math.cos(angle), 0.0])
            self.back = np.array([0.0, 0.0, 1.0])
        self.side = np.cross(self.way, self.back)
        self.total = sum(self.lengths)

    def local(self, points):
        """점마다 [길이 방향, 손등 쪽, 옆쪽] (m)."""
        offset = points - self.base
        return offset @ self.way, offset @ self.back, offset @ self.side

    def thick(self, along):
        """길이 방향 자리에서의 반지름: 끝으로 가늘어지고 관절이 도톰하다."""
        first, second = self.lengths[0], self.lengths[0] + self.lengths[1]
        size = 1.06 - 0.17 * step(0.0, self.total, along)
        size = size + 0.055 * np.exp(-((along - first) / 0.007) ** 2)
        size = size + 0.05 * np.exp(-((along - second) / 0.006) ** 2)
        # 마디 가운데는 조금 잘록하다.
        size = size - 0.035 * np.exp(-((along - first * 0.55) / 0.009) ** 2)
        return self.radius * size

    def distance(self, points):
        along, up, wide = self.local(points)
        held = np.clip(along, -0.026, self.total - self.radius * 0.42)
        # 손끝은 손톱 쪽이 조금 납작하다.
        flat = 1.0 + 0.22 * step(self.total - 0.016, self.total, along) * (up > 0.0)
        return np.sqrt((up * flat) ** 2 + (wide * 1.02) ** 2 + (along - held) ** 2) - self.thick(held)


DIGITS = [Digit(name) for name in NAMES]


def _ellipsoid(points, center, size):
    offset = (points - np.array(center)) / np.array(size)
    first = np.linalg.norm(offset, axis=-1)
    second = np.linalg.norm(offset / np.array(size), axis=-1)
    return first * (first - 1.0) / np.maximum(second, 1e-9)


def _blend(a, b, width):
    """부드럽게 잇는 최솟값."""
    share = np.clip(0.5 + 0.5 * (b - a) / width, 0.0, 1.0)
    return b + (a - b) * share - width * share * (1.0 - share)


def _plate(u, v, half_u, half_v, corner):
    """둥근 네모까지의 거리(안이 음수)."""
    du, dv = np.abs(u) - half_u + corner, np.abs(v) - half_v + corner
    return np.hypot(np.maximum(du, 0.0), np.maximum(dv, 0.0)) \
        + np.minimum(np.maximum(du, dv), 0.0) - corner


def guard_distance(points):
    """손등 관절 보호대의 테두리까지 거리(안이 음수): 관절마다 하나씩인 판 넷과 그것을 잇는 띠."""
    best = np.full(len(points), 1.0)
    for digit in DIGITS[:4]:
        along, _up, wide = digit.local(points)
        best = np.minimum(best, _plate(wide, along + 0.0015, digit.radius * 0.84, 0.0125, 0.0042))
    bar = _plate(points[:, 0], points[:, 1] - (KNUCKLE_Y - 0.0185), 0.0335, 0.0052, 0.004)
    return np.minimum(best, bar)


def patch_distance(points):
    """손등의 고무 표찰."""
    return _plate(points[:, 0] - 0.001, points[:, 1] - 0.0455, 0.0155, 0.0085, 0.003)


def strip_distance(digit, along, wide):
    """손가락 등에 붙인 보호 띠 둘(첫 마디와 가운데 마디)."""
    first, second = digit.lengths[0], digit.lengths[0] + digit.lengths[1]
    low = 0.0145
    near = _plate(wide, along - (low + first - 0.0075) / 2, digit.radius * 0.62,
                  (first - 0.0075 - low) / 2, 0.0028)
    far = _plate(wide, along - (first + second) / 2, digit.radius * 0.56,
                 (second - first) / 2 - 0.0062, 0.0024)
    return np.minimum(near, far)


def distance(points):
    """장갑 겉면까지의 거리(안이 음수). points는 (N, 3)."""
    x, y, z = points[:, 0], points[:, 1], points[:, 2]
    # 손바닥: 손목 쪽이 좁고 가로로 조금 휜 둥근 판.
    wide = 0.0275 + (0.0385 - 0.0275) * step(-0.005, 0.075, y)
    arch = z + 0.0025 + 2.4 * x * x
    box = np.stack([np.abs(x) - (wide - 0.0118), np.abs(y - 0.044) - (0.052 - 0.0118),
                    np.abs(arch) - 0.0012], axis=1)
    palm = np.linalg.norm(np.maximum(box, 0.0), axis=1) + np.minimum(box.max(axis=1), 0.0) - 0.0118
    palm = _blend(palm, _ellipsoid(points, (-0.022, 0.033, -0.012), (0.0165, 0.028, 0.0125)), 0.008)
    palm = _blend(palm, _ellipsoid(points, (0.023, 0.036, -0.0105), (0.0115, 0.031, 0.0105)), 0.008)
    # 손목 밴드(소매 안으로 들어간다).
    held = np.clip(y, -0.055, 0.006)
    wrist = np.hypot(x / 0.0258, (z + 0.003) / 0.0212)
    wrist = np.sqrt(((wrist - 1.0) * 0.0212) ** 2 * (wrist > 1.0) + (y - held) ** 2) \
        + np.minimum(wrist - 1.0, 0.0) * 0.0212
    palm = _blend(palm, wrist, 0.012)
    fingers = np.full(len(points), 1.0)
    for digit in DIGITS[:4]:
        # 손가락 사이에는 얕은 물갈퀴만 있다. 거의 그대로 만나 골이 선명하다.
        fingers = _blend(fingers, digit.distance(points), 0.0022)
    whole = _blend(palm, fingers, 0.0055)
    whole = _blend(whole, DIGITS[4].distance(points), 0.010)
    # 덧댄 것의 두께: 보호대 1.7 mm, 손가락 띠 0.9 mm, 표찰 0.7 mm. 손등 쪽에만.
    out = step(0.002, 0.007, z + 2.4 * x * x)
    whole = whole - 0.0017 * step(0.0010, -0.0012, guard_distance(points)) * out
    whole = whole - 0.0007 * step(0.0008, -0.0008, patch_distance(points)) * out
    for digit in DIGITS:
        along, up, side = digit.local(points)
        near = (up > digit.radius * 0.3) & (np.abs(side) < digit.radius)
        whole = whole - 0.0009 * step(0.0008, -0.0008, strip_distance(digit, along, side)) * near
    return whole


def owner(points):
    """점마다 가장 가까운 손가락 번호(-1은 손바닥)와 그 손가락의 [길이, 손등 쪽, 옆쪽]."""
    count = len(points)
    who, best = np.full(count, -1), np.full(count, 1.0)
    place = np.zeros((count, 3))
    for index, digit in enumerate(DIGITS):
        away = digit.distance(points)
        along, up, side = digit.local(points)
        mine = away < best
        who[mine], best[mine] = index, away[mine]
        place[mine] = np.stack([along, up, side], axis=1)[mine]
    # 뿌리보다 안쪽은 손바닥이다.
    inner = np.where(who == 4, place[:, 0] < -0.004, place[:, 0] < -0.002)
    who[inner | (best > 0.004)] = -1
    return who, place


def bend(points, pose):
    """편 자세의 점을 자세(POSES의 이름)대로 굽힌다. 마디마다 관절을 축으로 돌리고, 관절 둘레에서는 돌리는 양을
    조금씩 바꿔 살이 매끈하게 이어진다."""
    spec = POSES[pose]
    out = points.copy()
    who = np.full(len(points), -1)
    best = np.full(len(points), 1.0)
    for index, digit in enumerate(DIGITS):
        away = digit.distance(points)
        mine = away < best
        who[mine], best[mine] = index, away[mine]
    for index, digit in enumerate(DIGITS):
        mine = who == index
        if not mine.any():
            continue
        at = points[mine]
        along = digit.local(at)[0]
        if digit.name == "thumb":
            way, curls = unit(spec["thumb"][0]), spec["thumb"][1]
            axis = thumb_axis(way)
            lean_axis = np.cross(digit.way, way)
            lean = math.atan2(np.linalg.norm(lean_axis), digit.way @ way)
            share = step(-0.017, 0.012, along)
        else:
            curls, spread = spec[digit.name]
            way = np.array([math.sin(math.radians(spread)), math.cos(math.radians(spread)), 0.0])
            axis = np.array([1.0, 0.0, 0.0])
            lean_axis = np.cross(digit.way, way)
            lean = math.atan2(lean_axis[2], digit.way @ way)
            lean_axis = np.array([0.0, 0.0, 1.0])
            share = step(-0.012, 0.012, along)
        if abs(lean) > 1e-6:
            at = np.einsum("nij,nj->ni", turn(lean_axis, lean * share), at - digit.base) + digit.base
        joints = [0.0, digit.lengths[0], digit.lengths[0] + digit.lengths[1]]
        soft = digit.radius * np.array([1.15, 0.85, 0.75])
        for joint in (2, 1, 0):
            pivot = digit.base + way * joints[joint]
            share = step(joints[joint] - soft[joint], joints[joint] + soft[joint], along)
            angle = -math.radians(curls[joint]) * share
            at = np.einsum("nij,nj->ni", turn(axis, angle), at - pivot) + pivot
        out[mine] = at
    if "wrist" in spec:
        # 손목째 손바닥 쪽으로 세우고(첫째) 비틀고(둘째) 새끼손가락 쪽으로 꺾는다(셋째). 손목 밴드는 그대로다.
        share = step(-0.020, 0.012, points[:, 1])
        for axis, angle in zip(np.eye(3), spec["wrist"]):
            out = np.einsum("nij,nj->ni", turn(axis, -math.radians(angle) * share), out)
    return out


# ---------------------------------------------------------------- 겉감

## 겉감의 번호와 [색(선형), 거칠기].
CLOTH, LEATHER, GUSSET, RUBBER, WEB, THREAD = range(6)
SKIN = [
    ((0.046, 0.047, 0.049), 0.86),  # 손등의 뜨개 천
    ((0.105, 0.073, 0.046), 0.62),  # 손바닥과 손끝의 가죽
    ((0.024, 0.024, 0.026), 0.90),  # 손가락 옆의 얇은 천
    ((0.066, 0.068, 0.071), 0.44),  # 보호대와 띠, 표찰의 고무
    ((0.044, 0.045, 0.047), 0.80),  # 손목의 조임끈
    ((0.230, 0.190, 0.135), 0.80),  # 실
]


def _groove(away, width, deep):
    return -deep * np.exp(-(away / width) ** 2)


def _stitch(away, travelled, offset=0.0021, pitch=0.0029):
    """재봉선 옆의 실땀(0~1). away는 솔기까지의 거리(부호 있음), travelled는 솔기를 따라 간 거리."""
    dash = np.abs((travelled / pitch) % 1.0 - 0.5)
    return step(0.00055, 0.00030, np.abs(away - offset)) * step(0.40, 0.32, dash)


def paint(points, facing, given=None):
    """장갑 겉의 [색 (N, 3), 거칠기, 높이(m)]. points와 facing은 편 자세에서의 자리와 법선.
    given은 따로 만든 부품(1 조임끈, 2 조임끈의 끝)."""
    count = len(points)
    x, y, z = points[:, 0], points[:, 1], points[:, 2]
    who, place = owner(points)
    skin = np.full(count, CLOTH)
    height = np.zeros(count)
    thread = np.zeros(count)
    shade = np.ones(count)

    palm = who < 0
    # 손을 가로로 자른 단면에서의 각도(0 손등, 180 손바닥).
    around = np.degrees(np.arctan2(np.abs(x) / 0.038, (z + 0.003 + 2.0 * x * x) / 0.013))
    skin[palm & (around > 72.0)] = GUSSET
    skin[palm & (around > 100.0)] = LEATHER
    rim = 0.026 * np.radians(around - 100.0)
    height += palm * (_groove(rim, 0.0007, 0.0005) + 0.0004 * step(0.0002, 0.0012, rim))
    thread = np.maximum(thread, palm * _stitch(rim, y))
    back = palm & (around < 72.0)
    seam = 0.026 * np.radians(72.0 - around)
    height += palm * _groove(seam, 0.0007, 0.0005)
    thread = np.maximum(thread, back * _stitch(seam, y))
    # 손등: 표찰 양옆의 가로 골(늘어나는 주름 천).
    ribs = back * step(0.0225, 0.0245, y) * step(0.0705, 0.0685, y) * step(0.0008, 0.0022,
                                                                         patch_distance(points))
    height += ribs * 0.0007 * np.abs(np.sin(np.pi * y / 0.0046)) ** 0.7
    shade -= ribs * 0.35 * step(0.35, 0.0, np.abs(np.sin(np.pi * y / 0.0046)))
    # 손바닥: 엄지 뿌리를 도는 주름과 덧댄 판 둘.
    front = palm & (around > 110.0)
    crease = np.hypot(x + 0.034, y - 0.026) - 0.034
    height += front * _groove(crease, 0.0009, 0.0007)
    pad = np.minimum(_plate(x - 0.019, y - 0.034, 0.0125, 0.021, 0.006),
                     _plate(x - 0.002, y - 0.080, 0.030, 0.0085, 0.005))
    height += front * (0.0007 * step(0.0006, -0.0010, pad) + _groove(pad, 0.0006, 0.0004))
    thread = np.maximum(thread, front * _stitch(-pad, x + y, 0.0022))
    # 손목: 골이 진 네오프렌.
    cuff = palm & (y < 0.012)
    skin[cuff] = GUSSET
    height += cuff * 0.0005 * np.abs(np.sin(np.pi * y / 0.0052))

    for index, digit in enumerate(DIGITS):
        mine = who == index
        if not mine.any():
            continue
        along, up, side = place[:, 0], place[:, 1], place[:, 2]
        angle = np.degrees(np.arctan2(np.abs(side), up))
        first, second = digit.lengths[0], digit.lengths[0] + digit.lengths[1]
        cap = along - (second + 0.0025)
        skin[mine] = CLOTH
        skin[mine & (angle > 66.0)] = GUSSET
        skin[mine & (angle > 116.0)] = LEATHER
        skin[mine & (cap > 0.0)] = LEATHER
        body = mine & (cap < 0.0)
        for edge, way in ((66.0, -1.0), (116.0, 1.0)):
            away = way * digit.radius * np.radians(angle - edge)
            height += body * (_groove(away, 0.0006, 0.0005) + 0.0003 * step(0.0002, 0.0010, away))
            thread = np.maximum(thread, body * _stitch(away, along, 0.0018, 0.0027))
        # 손끝: 덮어씌운 가죽의 솔기와, 등 쪽 가운데를 지나는 솔기.
        height += mine * (_groove(cap, 0.0006, 0.0006) + 0.0004 * step(0.0002, 0.0012, cap))
        thread = np.maximum(thread, mine * _stitch(cap, digit.radius * np.radians(angle), 0.0020))
        # 관절: 등 쪽에는 잔주름 여러 줄, 안쪽에는 깊은 주름 하나.
        outer, inner = step(80.0, 50.0, angle), step(95.0, 125.0, angle)
        for joint in (first, second):
            for shift, deep in ((-0.0042, 0.35), (-0.0021, 0.75), (0.0, 1.0), (0.0021, 0.75),
                                (0.0042, 0.35)):
                wave = shift + 0.0004 * np.sin(side * 900.0 + shift * 4000.0)
                fold = np.exp(-((along - joint - wave) / 0.00062) ** 2)
                height -= mine * outer * 0.0006 * deep * fold
                shade -= mine * outer * 0.38 * deep * fold
            fold = np.exp(-((along - joint) / 0.0011) ** 2)
            height -= mine * inner * 0.0011 * fold
            shade -= mine * inner * 0.5 * fold
        # 등의 보호 띠: 가로 홈이 두셋 있다.
        strip = strip_distance(digit, along, side)
        on = mine & (angle < 66.0) & (cap < -0.001)
        flat = on * step(0.0003, -0.0003, strip)
        skin[on & (strip < 0.0)] = RUBBER
        height += flat * 0.0006
        shade -= on * 0.45 * np.exp(-((strip - 0.0005) / 0.0006) ** 2)
        for cut in (0.38, 0.62):
            line = np.exp(-((along - first * cut - 0.004) / 0.0007) ** 2)
            height -= flat * 0.0006 * line
            shade -= flat * 0.35 * line

    # 관절 보호대: 가장자리가 비스듬한 판에 얇은 테를 두른다.
    guard = guard_distance(points)
    top = facing[:, 2] > 0.15
    solid = top & (guard < 0.0)
    skin[solid] = RUBBER
    height += top * (0.0010 * step(0.0002, -0.0016, guard) - 0.0004 * np.exp(
        -((guard + 0.0032) / 0.0005) ** 2))
    shade -= top * 0.5 * np.exp(-((guard - 0.0007) / 0.0009) ** 2)
    shade -= solid * 0.25 * np.exp(-((guard + 0.0032) / 0.0005) ** 2)
    label = patch_distance(points)
    tagged = top & palm & (label < 0.0)
    skin[tagged] = RUBBER
    height += top * palm * 0.0007 * step(0.0003, -0.0005, label)
    shade -= top * palm * 0.45 * np.exp(-((label - 0.0006) / 0.0008) ** 2)
    thread[solid | tagged] = 0.0

    if given is not None:
        strap = given > 0
        skin[strap] = WEB
        thread[strap], shade[strap], height[strap] = 0.0, 1.0, 0.0
        ring = given == 1
        # 조임끈: 가로 올이 보이는 띠, 양 가장자리의 실땀.
        height += ring * 0.0003 * np.abs(np.sin(np.pi * y / 0.0017))
        arc = np.arctan2(x, z + 0.003) * 0.027
        for edge in (-0.0012, 0.0097):
            thread = np.maximum(thread, ring * _stitch(y - edge, arc, 0.0, 0.0030))
        tab = given == 2
        skin[tab] = RUBBER
        frame = _plate(x - 0.006, y - 0.0042, 0.0104, 0.0060, 0.0015)
        height += tab * _groove(frame, 0.0005, 0.0005)
        shade -= tab * 0.4 * np.exp(-(frame / 0.0006) ** 2)

    color = np.array([look[0] for look in SKIN])[skin]
    rough = np.array([look[1] for look in SKIN])[skin]
    color = color * np.clip(shade, 0.2, 1.0)[:, None]
    color += (np.array(SKIN[THREAD][0]) - color) * thread[:, None]
    rough = rough + (SKIN[THREAD][1] - rough) * thread
    height += 0.00032 * thread
    return color, rough, height, skin
