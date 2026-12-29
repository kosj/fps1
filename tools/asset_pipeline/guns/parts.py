"""여러 총이 같이 쓰는 부품: 손잡이, 방아쇠와 방아쇠울, 레일 조준기, M-LOK 덮개, 소염기, 폴리머 탄창.

좌표는 gunkit과 같다(총구 +Y, 위 +Z, 폭 X). 자리와 크기를 인자로 받는다.
"""
import math

## 손잡이(길이 0.117 기준, 앞 위 모서리에서): 칸마다 [앞 (y, z), 뒤 (y, z), 폭의 절반, 네모진 정도].
## 가운뎃손가락 자리가 들어가고 아래로 갈수록 도톰하다. 뒤쪽이 손바닥에 맞게 넓다.
GRIP = [
    ((0.024, 0.004), (-0.040, 0.004), 0.0135, 4.0), ((0.0235, -0.008), (-0.0425, -0.006), 0.0138, 3.6),
    ((0.0185, -0.020), (-0.0465, -0.018), 0.0142, 3.0), ((0.0195, -0.030), (-0.0510, -0.031), 0.0150, 2.7),
    ((0.0125, -0.043), (-0.0560, -0.046), 0.0160, 2.6), ((0.0050, -0.060), (-0.0615, -0.064), 0.0163, 2.6),
    ((-0.0040, -0.080), (-0.0672, -0.084), 0.0158, 2.6), ((-0.0125, -0.099), (-0.0705, -0.102), 0.0156, 2.7),
    ((-0.0195, -0.113), (-0.0715, -0.112), 0.0162, 3.0), ((-0.0210, -0.1165), (-0.0705, -0.1165), 0.0155, 3.0),
]


def ergo_grip(g, y, z, scale=1.0, width=0.03, mat="polymer", panel="grip"):
    """둥근 손잡이: 옆은 달군 인두로 찍은 점각 판, 앞뒤는 가로 홈, 바닥 마개. (y, z)는 리시버 아래 앞 위 자리."""
    wide = width / 0.030
    g.loft([((y + a[0] * scale, z + a[1] * scale), (y + b[0] * scale, z + b[1] * scale), half * wide, power, -0.07)
            for a, b, half, power in GRIP], mat, seg=22)
    if panel is None:
        g.stamp("checker", "s", (y - 0.0255 * scale, z - 0.060 * scale), size=[0.078 * scale, 0.036 * scale],
                corner=0.009, lean=68.0)
    else:
        g.stamp("finish", "s", (y - 0.0255 * scale, z - 0.060 * scale), size=[0.082 * scale, 0.041 * scale],
                corner=0.010, lean=68.0, mat=panel)
    for side, away in (("f", 0.0), ("k", -0.060)):
        g.stamp("ribs", side, (0.0, z - 0.066 * scale), size=[0.074 * scale, 0.017], pitch=0.0042, share=0.34,
                deep=0.0005, lean=90.0, worn=0.0, plane=y + away * scale, tolerance=0.030)
    bottom = z - 0.1165 * scale
    g.profile([(y - 0.022 * scale, bottom + 0.0008), (y - 0.0195 * scale, bottom - 0.0045),
               (y - 0.069 * scale, bottom - 0.0035), (y - 0.0695 * scale, bottom + 0.0008)], width * 0.92, mat,
              bevel=0.0018)
    # 손바닥이 닿는 자리는 매끈하게 닳는다.
    g.zone("rub", (None, y - 0.052 * scale, z - 0.045 * scale), 0.034, 0.75)


def trigger_and_guard(g, y, z, length=0.082, depth=0.022, guard_mat="metal"):
    """방아쇠울(앞이 둥글고 아래가 살짝 휜 고리)과 휘어진 방아쇠. (y, z)는 울 뒤 위."""
    bottom = z - depth
    outer = [(y - 0.001, z), (y - 0.002, bottom + 0.010), (y + 0.003, bottom + 0.0025), (y + 0.012, bottom - 0.0004),
             (y + length * 0.55, bottom - 0.0024), (y + length - 0.006, bottom - 0.0008),
             (y + length + 0.003, bottom + 0.0048), (y + length + 0.0065, z - 0.007), (y + length + 0.004, z)]
    inner = [(y + length - 0.0015, z), (y + length + 0.0008, z - 0.0075), (y + length - 0.0015, bottom + 0.0068),
             (y + length - 0.009, bottom + 0.0030), (y + length * 0.55, bottom + 0.0012), (y + 0.013, bottom + 0.0030),
             (y + 0.0065, bottom + 0.0056), (y + 0.0035, bottom + 0.0105), (y + 0.0045, z)]
    g.profile(outer + inner, 0.0125, guard_mat, bevel=0.0013, segments=2)
    t = y + 0.031
    g.profile([(t - 0.005, z + 0.001), (t + 0.0035, z + 0.001), (t + 0.0060, z - 0.0055), (t + 0.0056, z - 0.0115),
               (t + 0.0030, z - 0.0165), (t + 0.0000, z - 0.0178), (t - 0.0016, z - 0.0160), (t + 0.0008, z - 0.0112),
               (t + 0.0008, z - 0.0065), (t - 0.0025, z - 0.0030)], 0.0068, "steel", bevel=0.0011, segments=2)
    g.zone("rub", (0.0, t + 0.004, z - 0.011), 0.012, 0.95)


# --- 접이식 조준기. 총마다 모양이 다르다: 조준했을 때 어느 총인지 알 수 있다. 받침은 body에 남고, 젖혀지는 판은
# sight_rear/sight_front 그룹이 되어 경첩에서 접힌다(조준경을 달면 게임이 눕힌다:
# game/weapons/attachment_parts.gd). 조준점(기둥 끝, 고리의 가운데)이 tip 높이다. 조준점 아래의 표적을 가리지 않게
# 고리는 가늘고, 다리 사이가 트였다.

RISE = 0.0072


def _leaf(g, group, y, rail_top, half=0.0112):
    """레일을 옆에서 무는 낮은 받침(뒤가 비스듬하다)과 경첩, 조임 나사. 판이 설 바닥 높이를 돌려준다."""
    z = rail_top
    g.prism(y - 0.0085, y + 0.0145, [(-half - 0.0012, z - 0.0052), (-half + 0.0012, z - 0.0052),
                                     (-half + 0.0012, z - 0.0002), (half - 0.0012, z - 0.0002),
                                     (half - 0.0012, z - 0.0052), (half + 0.0012, z - 0.0052),
                                     (half + 0.0016, z - 0.0010), (half - 0.0010, z + 0.0040),
                                     (half - 0.0050, z + RISE), (-half + 0.0050, z + RISE),
                                     (-half + 0.0010, z + 0.0040), (-half - 0.0016, z - 0.0010)],
            "metal", bevel=0.0009, segments=2)
    hinge = z + RISE + 0.0008
    g.hinges[group] = (0.0, y + 0.002, hinge)
    g.lathe([(-0.0074, 0.0), (-0.0074, 0.0024), (0.0074, 0.0024), (0.0074, 0.0)], "steel", group, seg=16, axis="x",
            center=(0.0, y + 0.002, hinge))
    # 옆의 조임 나사(오른쪽)와 멈치 핀(왼쪽).
    g.lathe([(half - 0.001, 0.0), (half - 0.001, 0.0030), (half + 0.0036, 0.0030), (half + 0.0040, 0.0024),
             (half + 0.0040, 0.0)], "knurl", seg=16, axis="x", center=(0.0, y + 0.004, z + 0.0002))
    g.stamp("screw", "r", (y + 0.004, z + 0.0002), r=0.0017, plane=half + 0.0040, drive="slot", tolerance=0.0008)
    g.stamp("ribs", "k", (0.0, z + 0.0036), size=[0.0125, 0.0030], pitch=0.0016, deep=0.0003, worn=0.3,
            plane=y - 0.0085)
    return hinge


def _ring(g, group, y, tip, inner, thick, deep, mat="steel", seg=40):
    """눈을 대는 고리: 안쪽 모서리를 비스듬히 깎아 테가 가늘게 보인다. deep은 총열 방향 길이."""
    out, half = inner + thick, deep / 2
    g.lathe([(-half, inner + thick * 0.55), (-half * 0.4, inner), (half, inner), (half, out - 0.0003),
             (half - 0.0004, out), (-half + 0.0004, out), (-half, out - 0.0003)], mat, group, seg=seg,
            center=(0.0, y + 0.002, tip), closed=True)


def _legs(g, group, y, z, foot, tops, thick=0.0020, deep=0.0034, mat="metal"):
    """벌어진 두 다리(A자). foot은 바닥에서 가운데까지의 폭, tops는 위쪽 (x, z)."""
    x1, z1 = tops
    for side in (-1, 1):
        g.prism(y + 0.0003, y + 0.0003 + deep, [(side * x, h) for x, h in (
            (foot - thick * 0.9, z - 0.0012), (foot + thick * 0.4, z - 0.0012), (foot + thick * 0.4, z + 0.0012),
            (x1 + thick * 0.55, z1), (x1 - thick * 0.45, z1), (foot - thick * 0.9, z + 0.0016))], mat, group,
                bevel=0.0004, segments=1)


def aperture_rear(g, y, rail_top, tip):
    """둥근 고리 가늠자(VK-7): 얇은 고리를 벌어진 두 다리가 받치고, 그 사이로 표적이 보인다."""
    group = "sight_rear"
    z = _leaf(g, group, y, rail_top)
    _ring(g, group, y, tip, 0.0047, 0.0013, 0.0052)
    _legs(g, group, y, z, 0.0060, (0.0045, tip - 0.0036))
    g.prism(y + 0.0002, y + 0.0040, [(-0.0068, z - 0.0012), (0.0068, z - 0.0012), (0.0060, z + 0.0032),
                                     (0.0036, z + 0.0046), (-0.0036, z + 0.0046), (-0.0060, z + 0.0032)], "metal",
            group, bevel=0.0005, segments=1)


def ring_rear(g, y, rail_top, tip):
    """고리 가늠자(Kestrel): 가는 고리 하나와 가는 다리. 고리 안으로 넓게 보인다."""
    group = "sight_rear"
    z = _leaf(g, group, y, rail_top)
    _ring(g, group, y, tip, 0.0056, 0.0012, 0.0036)
    g.prism(y + 0.0004, y + 0.0036, [(-0.0062, z - 0.001), (0.0062, z - 0.001), (0.0024, z + 0.0052),
                                     (0.0015, tip - 0.0062), (-0.0015, tip - 0.0062), (-0.0024, z + 0.0052)], "metal",
            group, bevel=0.0005, segments=1)


def diopter_rear(g, y, rail_top, tip):
    """긴 통 가늠자(DR-8): 앞뒤로 긴 얇은 통과 너링 테, 가는 기둥, 오른쪽의 좌우 조절 바퀴."""
    group = "sight_rear"
    z = _leaf(g, group, y, rail_top)
    _ring(g, group, y, tip, 0.0056, 0.0010, 0.0100, "metal", 44)
    _ring(g, group, y - 0.0040, tip, 0.0056, 0.0017, 0.0018, "knurl", 44)
    g.prism(y - 0.0004, y + 0.0044, [(-0.0070, z - 0.0012), (0.0070, z - 0.0012), (0.0064, z + 0.0050),
                                     (0.0030, tip - 0.0100), (0.0022, tip - 0.0061), (-0.0022, tip - 0.0061),
                                     (-0.0030, tip - 0.0100), (-0.0064, z + 0.0050)], "metal", group, bevel=0.0006,
            segments=1)
    g.lathe([(0.0060, 0.0), (0.0060, 0.0036), (0.0098, 0.0036), (0.0104, 0.0030), (0.0104, 0.0)], "knurl", group,
            seg=20, axis="x", center=(0.0, y + 0.002, z + 0.0038))


def post_front(g, y, rail_top, tip, width=0.0028, kind="ears", dot="mark"):
    """가늠쇠 기둥(끝에 스스로 보이는 점. dot은 그 색)과 보호대: ears는 기둥보다 낮고 바깥으로 굽은 두 귀, hood는
    둥근 덮개."""
    z = _leaf(g, "sight_front", y, rail_top)
    group = "sight_front"
    g.profile([(y - 0.001, z - 0.001), (y + 0.0055, z - 0.001), (y + 0.0040, tip - 0.0055), (y + 0.0036, tip),
               (y + 0.0008, tip), (y + 0.0004, tip - 0.0055)], width, "steel", group, bevel=0.0003, segments=1)
    front_mark(g, y + 0.0008, tip, width, group, dot)
    if kind == "hood":
        g.lathe([(-0.004, 0.0083), (0.006, 0.0083), (0.0065, 0.0088), (0.006, 0.0095), (-0.004, 0.0095),
                 (-0.0045, 0.0088)], "metal", group, seg=36, center=(0.0, y + 0.002, tip - 0.0012), closed=True)
        g.box(y - 0.002, y + 0.007, z - 0.001, tip - 0.0096, 0.0072, "metal", group, bevel=0.0008)
        return
    lean, top = 0.0010, tip - 0.0022
    for side in (-1, 1):
        g.prism(y - 0.0030, y + 0.0075, [(side * x, h) for x, h in (
            (0.0060, z - 0.001), (0.0082, z - 0.001), (0.0086 + lean * 0.6, (z + top) / 2),
            (0.0084 + lean, top - 0.0010), (0.0077 + lean, top), (0.0070 + lean, top - 0.0010),
            (0.0068 + lean * 0.6, (z + top) / 2))], "metal", group, bevel=0.0004, segments=1)
    g.box(y - 0.0026, y + 0.0070, z - 0.001, z + 0.0016, 0.0164, "metal", group, bevel=0.0005)


def front_mark(g, y, tip, width, group, dot="mark"):
    """기둥 끝의 눈 쪽 면에 박은 점(형광 섬유나 흰 칠). 기둥의 테가 양옆에 남아 하늘 앞에서도 끝이 보인다."""
    g.box(y - 0.0012, y + 0.0006, tip - 0.0052, tip - 0.0004, width * 0.78, dot, group, bevel=0.0)


def shrouded_rear(g, y, rail_top, tip):
    """날개 사이의 고리(L75): 얇은 철판 날개 둘과 고리, 양옆의 높낮이 바퀴. 받침은 덮개와 함께 들린다."""
    group = "sight_rear"
    base = rail_top + 0.0095
    g.prism(y - 0.006, y + 0.022, [(-0.0122, rail_top - 0.0052), (-0.0098, rail_top - 0.0052),
                                   (-0.0098, rail_top - 0.0002), (0.0098, rail_top - 0.0002),
                                   (0.0098, rail_top - 0.0052), (0.0122, rail_top - 0.0052),
                                   (0.0128, rail_top), (0.0128, rail_top + 0.0050), (0.0092, base),
                                   (-0.0092, base), (-0.0128, rail_top + 0.0050), (-0.0128, rail_top)], "park", "cover",
            bevel=0.0010, segments=2)
    g.hinges[group] = (0.0, y + 0.007, base)
    _ring(g, group, y + 0.004, tip, 0.0052, 0.0013, 0.0046)
    _legs(g, group, y + 0.004, base, 0.0062, (0.0050, tip - 0.0040), thick=0.0022, deep=0.0040)
    for side in (-1, 1):
        # 날개: 고리의 가운데보다 조금 높은 얇은 판. 앞뒤가 둥글게 깎였다.
        g.profile([(y - 0.002, base - 0.001), (y + 0.017, base - 0.001), (y + 0.0165, base + 0.010),
                   (y + 0.0135, tip + 0.0002), (y + 0.0100, tip + 0.0024), (y + 0.0052, tip + 0.0024),
                   (y + 0.0015, tip + 0.0002), (y - 0.0015, base + 0.010)], 0.0019, "park", group,
                  x=side * 0.0106, bevel=0.0005, segments=1)
        g.lathe([(side * 0.0110, 0.0), (side * 0.0110, 0.0046), (side * 0.0146, 0.0046), (side * 0.0152, 0.0038),
                 (side * 0.0152, 0.0)], "knurl", "cover", seg=20, axis="x", center=(0.0, y + 0.007, base - 0.0022))
        g.stamp("screw", "r" if side > 0 else "l", (y + 0.007, base - 0.0022), r=0.0021, plane=side * 0.0152,
                drive="slot", tolerance=0.0008)
    g.stamp("ribs", "k", (0.0, rail_top + 0.0042), size=[0.0150, 0.0040], pitch=0.0019, deep=0.0003, worn=0.4,
            plane=y - 0.006)


def charging_handle(g, y, z, half=0.031, group="action"):
    """T자 장전 손잡이: 뒤로 굽은 두 날개(끝에 홈), 가운데 등뼈, 왼쪽 걸쇠. (y, z)는 날개 앞면과 가운데 높이."""
    wing = [(0.0088, y), (half - 0.004, y - 0.0030), (half, y - 0.0060), (half - 0.0004, y - 0.0128),
            (half - 0.0050, y - 0.0150), (0.0150, y - 0.0140), (0.0088, y - 0.0128)]
    g.plan(wing + [(-px, py) for px, py in reversed(wing)], z - 0.0044, z + 0.0044, "metal", group, bevel=0.0014,
           segments=2)
    g.plan([(-0.0072, y + 0.004), (0.0072, y + 0.004), (0.0064, y - 0.0135), (-0.0064, y - 0.0135)], z + 0.002,
           z + 0.0068, "metal", group, bevel=0.0012)
    # 걸쇠(왼쪽 날개 앞).
    g.plan([(-0.0140, y + 0.0004), (-half + 0.0015, y - 0.0018), (-half - 0.0022, y - 0.0062),
            (-half + 0.0004, y - 0.0086), (-0.0140, y - 0.0066)], z - 0.0030, z + 0.0030, "steel", group, bevel=0.0008)
    for side in (-1, 1):
        g.stamp("ribs", "k", (side * (half - 0.0085), z), size=[0.0125, 0.0068], pitch=0.0017, deep=0.0004, worn=0.8,
                plane=y - 0.014, tolerance=0.004)
        g.stamp("ribs", "t", (y - 0.0072, side * (half - 0.0075)), size=[0.0110, 0.0100], pitch=0.0018, deep=0.0004,
                worn=0.8, lean=90.0, plane=z + 0.0044)
        g.zone("rub", (side * half, y - 0.009, z), 0.016, 0.95)
    g.stamp("pin", "t", (y - 0.0050, -0.0165), r=0.0016, plane=z + 0.0044)


def mlok_guard(g, y0, y1, bottom, top, half, mat="metal", side_slots=4, bottom_slots=3,
               slot_z=None):
    """모서리를 크게 깎은 팔각 덮개와 옆·아래의 M-LOK 홈(안쪽 어두운 판이 보인다), 위 모서리의 냉각 구멍,
    뒤쪽 총열 너트의 나사."""
    c = min(0.0085, half * 0.38)
    guard = g.prism(y0, y1, [(-half + c, bottom), (half - c, bottom), (half, bottom + c),
                             (half, top - c), (half - c * 0.95, top), (-half + c * 0.95, top),
                             (-half, top - c), (-half, bottom + c)], mat, bevel=0.0016, segments=2)
    slot_z = (bottom + top) / 2 - 0.004 if slot_z is None else slot_z
    pitch = 0.048
    length = 0.032
    span = (side_slots - 1) * pitch + length
    start = y0 + (y1 - y0 - span) / 2
    cutters = []
    for i in range(side_slots):
        y = start + i * pitch
        for side in (-1, 1):
            cutters.append(g.cutter_slot(y, y + length, slot_z, 0.0036, side * (half - 0.0065),
                                         side * (half + 0.01)))
            # 위 모서리의 비스듬한 냉각 홈(노멀에 찍는다).
            g.stamp("pocket", "r" if side > 0 else "l", (y + length / 2, top - c * 0.35), size=[length * 0.62, 0.0036],
                    deep=0.0009, wall=0.0005, corner=0.0018, worn=0.3)
        if i < bottom_slots:
            cutters.append(g.cutter_slot(y, y + length, 0.0, 0.0036, bottom - 0.01,
                                         bottom + 0.0075, axis="z"))
    g.cut(guard, cutters)
    inner = half - 0.006
    g.prism(y0 + 0.008, y1 - 0.008, [(-inner, bottom + 0.0068), (inner, bottom + 0.0068),
                                     (inner, top - 0.012), (-inner, top - 0.012)], "rubber",
            bevel=0.0)
    for z in (slot_z - 0.012, slot_z + 0.010):
        g.stamp("screw", "s", (y0 + 0.010, z), r=0.0024, plane=half, drive="torx", mat="steel")
    return guard


def bore(end, radius, deep=0.022):
    """총구의 구멍: 회전체의 앞 끝에 이어 붙일 점들(모서리를 깎은 입, 안쪽 벽, 막힌 바닥)."""
    return [(end, radius + 0.0010), (end - 0.0010, radius), (end - deep, radius), (end - deep, 0.0)]


def birdcage(g, y, bore_z, radius=0.0114, length=0.052):
    """새장형 소염기: 위와 양옆에 홈, 렌치 평면, 속이 빈 총구. 끝 y + length를 돌려준다."""
    end = y + length
    hider = g.lathe([(y, 0.0), (y, radius - 0.0012), (y + 0.0012, radius), (y + 0.0155, radius),
                     (y + 0.0165, radius - 0.0010), (y + 0.0180, radius - 0.0010), (y + 0.0190, radius),
                     (end - 0.004, radius), (end - 0.0012, radius - 0.0010), (end, radius - 0.0026)]
                    + bore(end, 0.0052, length * 0.66), "park", seg=28, center=(0.0, 0.0, bore_z))
    a, b = y + length * 0.40, end - 0.0065
    slots = []
    for turn in (0, -72, 72, 144, -144):
        slot = g.cutter_slot(a, b, 0.0, 0.0017, radius * 0.40, radius * 1.8, axis="z")
        slot.rotation_euler = (0.0, math.radians(turn), 0.0)
        slot.location = (0.0, 0.0, bore_z)
        slots.append(slot)
    g.cut(hider, slots)
    for side in ("l", "r"):
        g.stamp("pocket", side, (y + 0.0085, bore_z), size=[0.0100, 0.0130], deep=0.0005,
                wall=0.0003, corner=0.0003, worn=0.7)
    muzzle_wear(g, end, bore_z, length)
    return end


def muzzle_wear(g, end, bore_z, length, heat=0.11):
    """총구 둘레의 그을음과, 그 뒤 총열의 담금질 색."""
    g.zone("soot", (0.0, end + 0.004, bore_z), length * 0.95, 0.95)
    g.zone("rub", (0.0, end, bore_z), 0.020, 0.8)
    g.zone("heat", (None, end - length - 0.006, None), heat, 0.9)


def polymer_mag(g, y_top, z_top, length, depth, width, curve, ribs=(0.18, 0.34, 0.5),
                group="mag"):
    """폴리머 탄창: 앞으로 휜 둥근 몸통(curve=0이면 곧다), 옆 리브, 점각 판, 바닥판.
    group="mag_ext"로 더 길게 만들면 확장 탄창이 된다(곡률은 길이의 제곱에 비례해야 같은 휨)."""
    steps = 9

    def at(t):
        z = z_top - length * t
        shift = curve * t * t
        return y_top - depth / 2 + shift, y_top + depth / 2 + shift, z

    stations = []
    for i in range(steps + 1):
        t = i / steps
        y0, y1, z = at(t)
        stations.append(((y1, z + depth * 0.25 * t * (1 if curve else 0)), (y0, z), width / 2, 9.0))
    g.loft(stations, "polymer", group, seg=24)
    for k in ribs:
        y0, y1, z = at(k)
        lift = 0.004 * k if curve else 0.0
        g.profile([(y0 + depth * 0.10, z - 0.0032), (y1 - depth * 0.10, z - 0.0032 + lift),
                   (y1 - depth * 0.10, z + 0.0032 + lift), (y0 + depth * 0.10, z + 0.0032)],
                  width + 0.0024, "polymer", group, bevel=0.0011)
    y0, y1, z = at(0.76)
    tilt = math.degrees(math.atan2(depth * 0.19 if curve else 0.0, depth))
    g.stamp("finish", "s", ((y0 + y1) / 2, z + (depth * 0.10 if curve else 0.0)),
            size=[depth * 0.84, length * 0.24], corner=0.004, lean=tilt, mat="grip")
    y0, y1, zb = at(1.0)
    drop = depth * 0.25 if curve else 0.0
    g.profile([(y0 - 0.004, zb + 0.002), (y1 + 0.004, zb + drop + 0.002),
               (y1 + 0.0035, zb + drop - 0.007), (y1 + 0.001, zb + drop - 0.0105), (y0 - 0.002, zb - 0.0095),
               (y0 - 0.005, zb - 0.006)], width + 0.006, "polymer", group, bevel=0.0026, segments=3)
    g.zone("rub", (None, (y0 + y1) / 2, zb + drop * 0.5 - 0.006), 0.030, 0.55)
