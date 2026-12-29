"""총의 표면에 찍는 작은 모양(numpy만 쓴다): 나사, 핀, 판 이음선, 파낸 자리, 미끄럼 홈, 점각.

삼각형을 쓰지 않고, 구운 자리와 법선으로 면을 골라 높이·때·맨쇠를 적는다(서브스턴스의 투사 스탬프와 같다).
gunkit.Gun의 stamp()가 목록을 만들고 gun_paint.paint()가 apply()를 부른다.

side: "l"(-X) "r"(+X) "t"(위) "b"(아래) "f"(총구 쪽) "k"(눈 쪽), "s"는 양옆. 면 위의 좌표는
l·r·s가 (y, z), t·b가 (y, x), f·k가 (x, z)다. plane을 주면 그 면에서 TOLERANCE 안의 화소에만 찍는다.
"""
import numpy as np

TOLERANCE = 0.0022
## 면마다: [법선의 축, 부호, 가로 축, 세로 축].
SIDES = {"l": (0, -1.0, 1, 2), "r": (0, 1.0, 1, 2), "t": (2, 1.0, 1, 0), "b": (2, -1.0, 1, 0),
         "f": (1, 1.0, 0, 2), "k": (1, -1.0, 0, 2)}


def step(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def plate(u, v, half_u, half_v, corner):
    """둥근 네모까지의 거리(안이 음수)."""
    corner = min(corner, half_u, half_v)
    du, dv = np.abs(u) - half_u + corner, np.abs(v) - half_v + corner
    return np.hypot(np.maximum(du, 0.0), np.maximum(dv, 0.0)) \
        + np.minimum(np.maximum(du, dv), 0.0) - corner


class Sheet:
    """찍은 것을 모으는 판: 높이(m), 때(0~1), 맨쇠(0~1), 재질 바꾸기(이름 번호, 아니면 -1)."""

    def __init__(self, count):
        self.height = np.zeros(count, np.float32)
        self.dirt = np.zeros(count, np.float32)
        self.bare = np.zeros(count, np.float32)
        self.kind = np.full(count, -1, np.int32)


def _screw(sheet, mine, u, v, spec):
    """접시머리 나사: 둘레의 틈, 살짝 솟은 머리, 육각(또는 별, 일자) 구멍."""
    r = spec["r"]
    away = np.hypot(u, v)
    gap = np.exp(-((away - r) / 0.00028) ** 2)
    head = step(r, r - 0.0004, away)
    drive = spec.get("drive", "hex")
    turn = spec.get("turn", 0.35)
    angle = np.arctan2(v, u) + turn
    if drive == "slot":
        across = np.abs(-np.sin(turn) * u + np.cos(turn) * v)
        socket = np.maximum(across - r * 0.16, away - r * 0.86)
    elif drive == "torx":
        socket = away - r * (0.44 + 0.085 * np.cos(angle * 6.0))
    else:
        wedge = np.abs((angle % (np.pi / 3)) - np.pi / 6)
        socket = away * np.cos(wedge) - r * 0.44
    hollow = step(0.00012, -0.00012, socket)
    sheet.height[mine] += -0.00030 * gap + head * (0.00012 - 0.00006 * (away / r) ** 2) - 0.00065 * hollow
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], np.maximum(0.9 * gap, 0.95 * hollow))
    rim = np.exp(-(socket / 0.00016) ** 2) * (socket > 0.0) + np.exp(-((away - r + 0.0005) / 0.0002) ** 2)
    sheet.bare[mine] = np.maximum(sheet.bare[mine], np.clip(rim, 0.0, 1.0) * spec.get("worn", 0.4))
    _become(sheet, mine, away < r, spec.get("mat"))


def _pin(sheet, mine, u, v, spec):
    """눌러 박은 핀: 둘레의 틈과 조금 솟은 둥근 끝, 가운데의 송곳 자국."""
    r = spec["r"]
    away = np.hypot(u, v)
    gap = np.exp(-((away - r) / 0.00022) ** 2)
    head = step(r, r - 0.0004, away)
    dimple = np.exp(-(away / (r * 0.28)) ** 2) * spec.get("dimple", 1.0)
    sheet.height[mine] += -0.00026 * gap + 0.00020 * head * (1.0 - (away / r) ** 2) - 0.00016 * dimple
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], np.maximum(0.85 * gap, 0.5 * dimple))
    sheet.bare[mine] = np.maximum(sheet.bare[mine], head * (1.0 - dimple) * spec.get("worn", 0.35)
                                  * step(0.35, 0.85, away / r))
    _become(sheet, mine, away < r, spec.get("mat"))


def _hole(sheet, mine, u, v, spec):
    """막힌 구멍(또는 어두운 관통 구멍)."""
    away = np.hypot(u, v) - spec["r"]
    inner = step(0.00015, -0.00025, away)
    sheet.height[mine] -= 0.0010 * inner
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], inner)
    rim = np.exp(-((away - 0.0003) / 0.00022) ** 2)
    sheet.bare[mine] = np.maximum(sheet.bare[mine], rim * spec.get("worn", 0.35))


def _line(sheet, mine, u, v, spec):
    """두 점을 잇는 홈(판 이음선, 접합선). size는 (길이, 폭)."""
    long, wide = spec["size"]
    deep = spec.get("deep", 0.00035)
    away = np.hypot(np.maximum(np.abs(u) - long / 2, 0.0), v) - wide / 2
    inner = step(0.00015, -0.00015, away)
    sheet.height[mine] -= deep * inner
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], 0.9 * inner)
    rim = np.exp(-((away - 0.0003) / 0.0002) ** 2)
    sheet.bare[mine] = np.maximum(sheet.bare[mine], rim * spec.get("worn", 0.12))


def _pocket(sheet, mine, u, v, spec):
    """공구로 파낸 얕은 자리(deep이 음수면 솟은 판). 모서리가 둥글고 벽이 비스듬하다."""
    long, high = spec["size"]
    deep = spec.get("deep", 0.0006)
    away = plate(u, v, long / 2, high / 2, spec.get("corner", 0.002))
    wall = spec.get("wall", 0.0008)
    inner = step(0.0, -wall, away)
    sheet.height[mine] -= deep * inner
    foot = np.exp(-((away + wall) / (wall * 0.9)) ** 2) * (deep > 0.0) \
        + np.exp(-((away - 0.0002) / (wall * 0.8)) ** 2) * (deep < 0.0)
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], 0.55 * foot)
    lip = away if deep > 0.0 else away + wall
    rim = np.exp(-((lip - 0.0002) / 0.00025) ** 2)
    sheet.bare[mine] = np.maximum(sheet.bare[mine], rim * spec.get("worn", 0.22))
    _become(sheet, mine, away < 0.0, spec.get("mat"))


def _ribs(sheet, mine, u, v, spec):
    """미끄럼 막이 홈: 나란한 골. pitch는 간격, share는 골의 몫."""
    long, high = spec["size"]
    pitch, deep = spec.get("pitch", 0.0022), spec.get("deep", 0.0005)
    away = plate(u, v, long / 2, high / 2, 0.0006)
    inner = step(0.0002, -0.0002, away)
    wave = np.abs((u / pitch) % 1.0 - 0.5) * 2.0
    share = spec.get("share", 0.5)
    groove = step(1.0 - share - 0.14, 1.0 - share + 0.14, wave) * inner
    sheet.height[mine] -= deep * groove
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], 0.75 * groove)
    crest = np.exp(-((wave - (1.0 - share) + 0.2) / 0.12) ** 2) * inner
    sheet.bare[mine] = np.maximum(sheet.bare[mine], crest * spec.get("worn", 0.35))


def _finish(sheet, mine, u, v, spec):
    """테를 두른 자리의 재질을 바꾼다(점각 판, 고무 판)."""
    long, high = spec["size"]
    away = plate(u, v, long / 2, high / 2, spec.get("corner", 0.004))
    edge = np.exp(-(away / 0.0005) ** 2)
    sheet.height[mine] -= 0.0004 * edge
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], 0.6 * edge)
    _become(sheet, mine, away < 0.0, spec["mat"])


def _checker(sheet, mine, u, v, spec):
    """나무에 손으로 새긴 마름모 체크무늬와 둘레의 테."""
    long, high = spec["size"]
    away = plate(u, v, long / 2, high / 2, spec.get("corner", 0.006))
    inner = step(0.0, -0.0004, away)
    pitch = spec.get("pitch", 0.0017)
    a = np.abs(((u + v * 1.9) / pitch) % 1.0 - 0.5) * 2.0
    b = np.abs(((u - v * 1.9) / pitch) % 1.0 - 0.5) * 2.0
    peak = np.minimum(a, b)
    border = np.exp(-(away / 0.00045) ** 2)
    sheet.height[mine] += inner * (0.00036 * peak - 0.00036) - 0.00030 * border
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], np.maximum(0.60 * inner * step(0.45, 0.05, peak), 0.7 * border))


def _weld(sheet, mine, u, v, spec):
    """비드 용접: 물고기 비늘처럼 겹친 물결."""
    long, wide = spec["size"]
    away = np.hypot(np.maximum(np.abs(u) - long / 2, 0.0), v)
    body = step(wide / 2, wide * 0.3, away)
    scale = np.abs((u / 0.0011 + (v / wide) ** 2 * 1.4) % 1.0 - 0.5) * 2.0
    sheet.height[mine] += body * (0.0005 - 0.00018 * scale)
    sheet.dirt[mine] = np.maximum(sheet.dirt[mine], 0.45 * body * scale)


KINDS = {"screw": _screw, "pin": _pin, "hole": _hole, "line": _line, "pocket": _pocket, "ribs": _ribs,
         "finish": _finish, "checker": _checker, "weld": _weld}


def _become(sheet, mine, where, mat):
    if mat is not None:
        chosen = mine[where]
        sheet.kind[chosen] = mat


def _reach(spec):
    if "r" in spec:
        return spec["r"] + 0.002, spec["r"] + 0.002
    long, wide = spec["size"]
    return long / 2 + 0.003, wide / 2 + 0.003


def apply(stamps, place, facing, names):
    """목록을 차례로 찍은 Sheet. names는 재질 이름의 차례(gun_paint.NAMES)."""
    sheet = Sheet(len(place))
    near = {}
    for name, (axis, sign, _a, _b) in SIDES.items():
        near[name] = np.nonzero(facing[:, axis] * sign > 0.6)[0]
    for spec in stamps:
        spec = dict(spec)
        if spec.get("mat") is not None:
            spec["mat"] = names.index(spec["mat"])
        for name in ("l", "r") if spec["side"] == "s" else (spec["side"],):
            axis, sign, first, second = SIDES[name]
            pool = near[name]
            if len(pool) == 0:
                continue
            at = place[pool]
            u, v = at[:, first] - spec["at"][0], at[:, second] - spec["at"][1]
            turn = np.radians(spec.get("lean", 0.0))
            u, v = u * np.cos(turn) + v * np.sin(turn), v * np.cos(turn) - u * np.sin(turn)
            wide, high = _reach(spec)
            hit = (np.abs(u) < wide) & (np.abs(v) < high)
            if spec.get("plane") is not None:
                level = abs(spec["plane"]) * sign if spec["side"] == "s" else spec["plane"]
                hit &= np.abs(at[:, axis] - level) < spec.get("tolerance", TOLERANCE)
            if hit.any():
                KINDS[spec["kind"]](sheet, pool[hit], u[hit], v[hit], spec)
    return sheet
