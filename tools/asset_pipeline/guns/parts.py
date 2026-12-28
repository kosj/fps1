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


def sight_base(g, y0, y1, rail_top, rise=0.012, group="body"):
    """레일에 물리는 조준기 받침(윗면이 레일에서 rise만큼 위)과 옆 나사 손잡이."""
    z = rail_top
    g.prism(y0, y1, [(-0.0125, z), (0.0125, z), (0.0125, z + rise - 0.004), (0.009, z + rise),
                     (-0.009, z + rise), (-0.0125, z + rise - 0.004)], "metal", group,
            bevel=0.0012)
    g.lathe([(0.0125, 0.0), (0.0125, 0.0042), (0.017, 0.0042), (0.0175, 0.0)], "knurl", group,
            seg=14, axis="x", center=(0.0, (y0 + y1) / 2, z + 0.0045))


# --- 접이식 조준기. 총마다 모양이 다르다: 조준했을 때 어느 총인지 알 수 있고, 조준점 아래로 표적이 보이게
# 가늠자를 가늘게 했다. 받침은 body에 남고, 젖혀지는 판은 sight_rear/sight_front 그룹이 되어 경첩에서
# 접힌다(조준경을 달면 게임이 눕힌다: game/weapons/attachment_parts.gd). 기둥 끝이 tip 높이다.

RISE = 0.0085


def _leaf(g, group, y, rail_top):
    """받침과 경첩. 판이 설 바닥 높이를 돌려준다."""
    sight_base(g, y - 0.007, y + 0.013, rail_top, RISE)
    hinge = rail_top + RISE + 0.0012
    g.hinges[group] = (0.0, y + 0.002, hinge)
    g.lathe([(-0.0078, 0.0), (-0.0078, 0.0023), (0.0078, 0.0023), (0.0078, 0.0)], "steel", group,
            seg=14, axis="x", center=(0.0, y + 0.002, hinge))
    return hinge


def fork_rear(g, y, rail_top, tip):
    """U자 가늠자(VK-7): 얇은 두 팔 사이가 받침까지 트였다."""
    z = _leaf(g, "sight_rear", y, rail_top)
    top = tip + 0.0022
    inner = [(0.0043, top), (0.0043, z + 0.0085), (0.0032, z + 0.0058), (0.0012, z + 0.0046)]
    outer = [(0.0058, top), (0.0067, top - 0.0016), (0.0078, z + 0.003), (0.0078, z - 0.0012)]
    section = ([(x, h) for x, h in outer] + [(-x, h) for x, h in reversed(outer)]
               + [(-x, h) for x, h in inner] + [(x, h) for x, h in reversed(inner)])
    g.prism(y, y + 0.004, section, "metal", "sight_rear", bevel=0.0005, segments=1)


def ring_rear(g, y, rail_top, tip):
    """고리 가늠자(Kestrel): 가는 고리 하나와 가는 다리. 고리 안으로 넓게 보인다."""
    z = _leaf(g, "sight_rear", y, rail_top)
    g.lathe([(-0.0016, 0.0056), (0.0016, 0.0056), (0.0022, 0.0062), (0.0016, 0.0069),
             (-0.0016, 0.0069), (-0.0022, 0.0062)], "steel", "sight_rear", seg=36,
            center=(0.0, y + 0.002, tip), closed=True)
    g.prism(y + 0.0004, y + 0.0036, [(-0.0058, z - 0.001), (0.0058, z - 0.001),
                                     (0.0021, z + 0.0055), (0.0017, tip - 0.0061),
                                     (-0.0017, tip - 0.0061), (-0.0021, z + 0.0055)], "metal",
            "sight_rear", bevel=0.0005, segments=1)


def chevron_rear(g, y, rail_top, tip):
    """V자 가늠자(DR-8): 바깥으로 벌어진 얇은 두 날. 리시버 앞쪽에 있어 눈앞을 덜 가린다."""
    z = _leaf(g, "sight_rear", y, rail_top)
    top = tip + 0.003
    for side in (-1, 1):
        section = [(side * x, h) for x, h in (
            (0.0135, top), (0.0118, top + 0.0004), (0.0022, z + 0.0046), (0.0008, z + 0.0034),
            (0.0008, z - 0.001), (0.0066, z - 0.001), (0.0058, z + 0.0032))]
        g.prism(y, y + 0.0045, section, "metal", "sight_rear", bevel=0.0005, segments=1)
        # 눈 쪽 면의 흰 줄.
        g.prism(y - 0.0003, y + 0.0004, [(side * x, h) for x, h in (
            (0.0122, top - 0.0008), (0.0114, top - 0.0006), (0.0088, top - 0.0048),
            (0.0096, top - 0.0052))], "mark", "sight_rear", bevel=0.0)


def post_front(g, y, rail_top, tip, width=0.0028, kind="ears", dot="mark"):
    """가늠쇠 기둥(끝에 스스로 보이는 점. dot은 그 색)과 보호대: ears는 기둥보다 낮은 두 귀, hood는 둥근 덮개,
    wings는 바깥으로 벌어진 두 날개."""
    z = _leaf(g, "sight_front", y, rail_top)
    group = "sight_front"
    g.profile([(y - 0.001, z - 0.001), (y + 0.0055, z - 0.001), (y + 0.0034, tip),
               (y + 0.0008, tip)], width, "steel", group, bevel=0.0003, segments=1)
    front_mark(g, y + 0.0008, tip, width, group, dot)
    if kind == "hood":
        g.lathe([(-0.004, 0.0082), (0.006, 0.0082), (0.006, 0.0094), (-0.004, 0.0094)], "metal",
                group, seg=32, center=(0.0, y + 0.002, tip - 0.0012), closed=True)
        g.box(y - 0.002, y + 0.007, z - 0.001, tip - 0.0096, 0.0072, "metal", group,
              bevel=0.0008)
        return
    lean, top = (0.0, tip - 0.0035) if kind == "ears" else (0.0052, tip + 0.0036)
    for side in (-1, 1):
        g.prism(y - 0.003, y + 0.0075, [(side * x, h) for x, h in (
            (0.0062, z - 0.001), (0.0082, z - 0.001), (0.0088 + lean, top - 0.0008),
            (0.0082 + lean, top), (0.007 + lean, top - 0.0004))], "metal", group, bevel=0.0005,
                segments=1)
    g.box(y - 0.002, y + 0.0065, z - 0.001, z + 0.0014, 0.0164, "metal", group, bevel=0.0005)


def front_mark(g, y, tip, width, group, dot="mark"):
    """기둥 끝의 눈 쪽 면에 박은 점(형광 섬유나 흰 칠). 기둥의 테가 양옆에 남아 하늘 앞에서도 끝이 보인다."""
    g.box(y - 0.0012, y + 0.0006, tip - 0.0046, tip - 0.0003, width * 0.8, dot, group, bevel=0.0)


def block_rear(g, y, rail_top, tip):
    """높은 두 기둥과 홈(L75): 두껍고 튼튼한 옛 가늠자. 젖히면 홈까지 한꺼번에 눕는다."""
    group = "sight_rear"
    base = rail_top + 0.012
    sight_base(g, y - 0.004, y + 0.02, rail_top, group="cover")
    g.hinges[group] = (0.0, y + 0.007, base)
    for side in (-1, 1):
        g.profile([(y - 0.001, base), (y + 0.015, base), (y + 0.013, tip), (y + 0.01, tip + 0.003),
                   (y + 0.004, tip + 0.003), (y + 0.001, tip)], 0.0046, "metal", group,
                  x=side * 0.0062, bevel=0.0012)
        g.lathe([(side * 0.0085, 0.0), (side * 0.0085, 0.005), (side * 0.0125, 0.005),
                 (side * 0.0132, 0.004), (side * 0.0132, 0.0)], "knurl", "cover", seg=16,
                axis="x", center=(0.0, y + 0.007, base + 0.003))
    g.profile([(y - 0.001, base - 0.001), (y + 0.015, base - 0.001), (y + 0.014, base + 0.0065),
               (y, base + 0.0065)], 0.017, "metal", group, bevel=0.001)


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
