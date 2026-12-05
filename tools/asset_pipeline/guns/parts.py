"""여러 총이 같이 쓰는 부품: 손잡이, 방아쇠와 방아쇠울, 레일 조준기, M-LOK 덮개, 소염기, 폴리머 탄창.

좌표는 gunkit과 같다(총구 +Y, 위 +Z, 폭 X). 자리와 크기를 인자로 받는다.
"""
## 손잡이 옆모습(앞 위 모서리 기준 상대 좌표, 길이 0.117 기준). 손가락 홈과 손등 받침이 있다.
GRIP_SHAPE = [(-0.027, 0.0), (0.024, 0.0), (0.019, -0.022), (0.021, -0.031), (0.011, -0.043),
              (-0.003, -0.078), (-0.017, -0.108), (-0.024, -0.117), (-0.071, -0.112),
              (-0.069, -0.082), (-0.057, -0.045), (-0.044, -0.014), (-0.035, -0.004)]


def ergo_grip(g, y, z, scale=1.0, width=0.03, mat="grip"):
    """점각 손잡이와 바닥 마개. (y, z)는 리시버 아래 손잡이가 붙는 앞 위 자리 근처."""
    pts = [(y + dy * scale, z + dz * scale) for dy, dz in GRIP_SHAPE]
    g.profile(pts, width, mat, bevel=0.005, segments=3)
    bottom = z - 0.117 * scale
    g.profile([(y - 0.027 * scale, bottom), (y - 0.022 * scale, bottom),
               (y - 0.018 * scale, bottom - 0.006), (y - 0.073 * scale, bottom - 0.001),
               (y - 0.072 * scale, bottom + 0.005)], width + 0.001, "polymer", bevel=0.002)


def trigger_and_guard(g, y, z, length=0.082, depth=0.022, guard_mat="metal"):
    """방아쇠울(아래 막대와 앞뒤 기둥, 안쪽은 비었다)과 휘어진 방아쇠. (y, z)는 울 뒤 위."""
    bottom = z - depth
    guard = g.profile([(y, z), (y + length, z), (y + length + 0.008, z - 0.007),
                       (y + length + 0.004, bottom), (y + 0.008, bottom),
                       (y - 0.002, bottom + 0.008)], 0.012, guard_mat, bevel=0.0015)
    g.cut(guard, [g.cutter_box(y + 0.007, y + length - 0.002, bottom + 0.0045, z + 0.001,
                               -0.01, 0.01)])
    t = y + 0.031
    g.profile([(t - 0.005, z), (t + 0.003, z), (t + 0.0058, z - 0.007), (t + 0.0048, z - 0.0135),
               (t + 0.0005, z - 0.0172), (t - 0.0025, z - 0.0145), (t - 0.0005, z - 0.0085),
               (t - 0.003, z - 0.0035)], 0.0055, "steel", bevel=0.0008, segments=1)


def sight_base(g, y0, y1, rail_top):
    """레일에 물리는 조준기 받침과 옆 나사 손잡이."""
    z = rail_top
    g.prism(y0, y1, [(-0.0125, z), (0.0125, z), (0.0125, z + 0.008), (0.009, z + 0.012),
                     (-0.009, z + 0.012), (-0.0125, z + 0.008)], "metal", bevel=0.0012)
    g.lathe([(0.0125, 0.0), (0.0125, 0.0042), (0.017, 0.0042), (0.0175, 0.0)], "knurl", seg=14,
            axis="x", center=(0.0, (y0 + y1) / 2, z + 0.0045))


def buis(g, y_rear, y_front, rail_top, tip):
    """레일 위 가늠자(두 귀 사이 홈)와 가늠쇠(보호 날개 사이 기둥). 홈 바닥과 기둥 끝이 tip 높이."""
    base = rail_top + 0.012
    sight_base(g, y_rear - 0.004, y_rear + 0.02, rail_top)
    for side in (-1, 1):
        g.profile([(y_rear - 0.001, base), (y_rear + 0.015, base), (y_rear + 0.013, tip),
                   (y_rear + 0.01, tip + 0.003), (y_rear + 0.004, tip + 0.003),
                   (y_rear + 0.001, tip)], 0.005, "metal", x=side * 0.0058, bevel=0.0012)
    g.profile([(y_rear - 0.001, base), (y_rear + 0.015, base), (y_rear + 0.014, base + 0.0065),
               (y_rear, base + 0.0065)], 0.0166, "metal", bevel=0.001)
    sight_base(g, y_front - 0.011, y_front + 0.015, rail_top)
    g.profile([(y_front - 0.002, base), (y_front + 0.006, base), (y_front + 0.0035, tip),
               (y_front + 0.0005, tip)], 0.003, "metal", bevel=0.0005, segments=1)
    for side in (-1, 1):
        g.profile([(y_front - 0.008, base), (y_front + 0.012, base),
                   (y_front + 0.009, tip + 0.0015), (y_front + 0.005, tip + 0.0045),
                   (y_front - 0.001, tip + 0.0045),
                   (y_front - 0.005, tip + 0.0015)], 0.0028, "metal", x=side * 0.0085,
                  bevel=0.0009)


def mlok_guard(g, y0, y1, bottom, top, half, mat="metal", side_slots=4, bottom_slots=3,
               slot_z=None):
    """모서리를 깎은 팔각 덮개와 옆·아래의 M-LOK 홈(안쪽 어두운 판이 보인다)."""
    c = min(0.007, half * 0.3)
    guard = g.prism(y0, y1, [(-half + c, bottom), (half - c, bottom), (half, bottom + c),
                             (half, top - c), (half - c * 0.95, top), (-half + c * 0.95, top),
                             (-half, top - c), (-half, bottom + c)], mat, bevel=0.0014)
    slot_z = (bottom + top) / 2 - 0.004 if slot_z is None else slot_z
    pitch = 0.048
    length = 0.032
    span = (side_slots - 1) * pitch + length
    start = y0 + (y1 - y0 - span) / 2
    cutters = []
    for i in range(side_slots):
        y = start + i * pitch
        for side in (-1, 1):
            cutters.append(g.cutter_slot(y, y + length, slot_z, 0.0039, side * (half - 0.0065),
                                         side * (half + 0.01)))
        if i < bottom_slots:
            cutters.append(g.cutter_slot(y, y + length, 0.0, 0.0039, bottom - 0.01,
                                         bottom + 0.0075, axis="z"))
    g.cut(guard, cutters)
    inner = half - 0.006
    g.prism(y0 + 0.008, y1 - 0.008, [(-inner, bottom + 0.0068), (inner, bottom + 0.0068),
                                     (inner, top - 0.012), (-inner, top - 0.012)], "rubber",
            bevel=0.0)
    return guard


def birdcage(g, y, bore_z, radius=0.0114, length=0.052):
    """새장형 소염기: 위와 양옆에 홈, 렌치 평면, 검은 총구 구멍. 끝 y + length를 돌려준다."""
    end = y + length
    hider = g.lathe([(y, 0.0), (y, radius - 0.0012), (y + 0.005, radius), (end - 0.008, radius),
                     (end - 0.002, radius - 0.0012), (end, radius - 0.0022), (end, 0.0)], "metal",
                    seg=28, center=(0.0, 0.0, bore_z))
    a, b = y + length * 0.35, end - 0.006
    slots = [g.cutter_box(a, b, bore_z + radius * 0.5, bore_z + radius * 1.8, -0.0017, 0.0017)]
    for side in (-1, 1):
        slots.append(g.cutter_box(a, b, bore_z - 0.0017, bore_z + 0.0017, side * radius * 0.5,
                                  side * radius * 1.8))
    g.cut(hider, slots)
    g.lathe([(end + 0.0005, 0.0), (end + 0.0005, radius * 0.4), (end + 0.0012, radius * 0.4),
             (end + 0.0012, 0.0)], "rubber", seg=16, center=(0.0, 0.0, bore_z))
    for side in (-1, 1):
        g.box(y + 0.005, y + 0.014, bore_z - 0.006, bore_z + 0.006, 0.002, "metal",
              x=side * (radius - 0.0006), bevel=0.0)
    return end


def polymer_mag(g, y_top, z_top, length, depth, width, curve, ribs=(0.18, 0.34, 0.5),
                group="mag"):
    """폴리머 탄창: 앞으로 휜 몸통(curve=0이면 곧다), 옆 리브, 아래 점각 띠, 바닥판.
    group="mag_ext"로 더 길게 만들면 확장 탄창이 된다(곡률은 길이의 제곱에 비례해야 같은 휨)."""
    steps = 8

    def at(t):
        z = z_top - length * t
        shift = curve * t * t
        return y_top - depth / 2 + shift, y_top + depth / 2 + shift, z

    front, back = [], []
    for i in range(steps + 1):
        t = i / steps
        y0, y1, z = at(t)
        front.append((y1, z + depth * 0.25 * t * (1 if curve else 0)))
        back.append((y0, z))
    g.profile(back + list(reversed(front)), width, "polymer", group, bevel=0.0025)
    for k in ribs:
        y0, y1, z = at(k)
        lift = 0.004 * k if curve else 0.0
        g.profile([(y0 + depth * 0.08, z - 0.0035), (y1 - depth * 0.08, z - 0.0035 + lift),
                   (y1 - depth * 0.08, z + 0.0035 + lift), (y0 + depth * 0.08, z + 0.0035)],
                  width + 0.0025, "polymer", group, bevel=0.0012)
    pts = []
    for k in (0.64, 0.86):
        y0, y1, z = at(k)
        pts.append((y0 + depth * 0.06, z))
        pts.append((y1 - depth * 0.1, z + (depth * 0.25 * k if curve else 0.0)))
    g.profile([pts[0], pts[1], pts[3], pts[2]], width + 0.0018, "grip", group, bevel=0.001)
    y0, y1, zb = at(1.0)
    drop = depth * 0.25 if curve else 0.0
    g.profile([(y0 - 0.004, zb + 0.002), (y1 + 0.004, zb + drop + 0.002),
               (y1 + 0.002, zb + drop - 0.01), (y0 - 0.005, zb - 0.009)], width + 0.006,
              "polymer", group, bevel=0.003)
