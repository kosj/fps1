"""L75 Bastion 경기관총: 두꺼운 상자 리시버와 여닫이 급탄 덮개, 왼쪽에 매단 탄통과 탄띠, 방열 덮개를
씌운 무거운 총열, 옆으로 눕힌 운반 손잡이, 접은 양각대, 통짜 개머리판.

부품 그룹: body, mag(탄통과 탄띠), mag_ext(더 큰 탄통), action(오른쪽 장전 손잡이),
cover(급탄 덮개와 레일. 게임이 재장전 때 앞쪽 경첩 둘레로 연다: game/weapons/reload_track.gd).
게임에 묶인 자리: 레일 윗면 z 0.0645와 가늠자 끝 z 0.0945(부착물 조준경은 VK-7과 같은 높이 차를 쓴다),
총열 축 z 0.012, 덮개 경첩 y 0.196, z 0.044, 손잡이와 덮개 자리(무기 데이터의 grip/support).
"""
import math

from mathutils import Vector

from gunkit import Gun
from guns.parts import ergo_grip, sight_base, trigger_and_guard

BORE_Z = 0.012
RAIL_TOP = 0.0645
TIP = 0.0945


def build():
    g = Gun("lmg_l75")
    _receiver(g)
    _cover(g)
    ergo_grip(g, -0.055, -0.042)
    trigger_and_guard(g, -0.034, -0.042, length=0.078)
    _barrel(g)
    _handguard(g)
    _carry_handle(g)
    _bipod(g)
    _ammo_box(g)
    _ammo_box(g, extra=0.036, group="mag_ext")
    _stock(g)
    g.muzzle = Vector((0, 0.812, BORE_Z))
    return g.build()


def _receiver(g):
    """눌러 만든 철판 상자 리시버: 옆면 보강 돌기, 리벳, 급탄구, 아래 배출구 둘레, 장전 손잡이 홈."""
    body = g.prism(-0.125, 0.21, [(-0.027, -0.04), (0.027, -0.04), (0.029, -0.034),
                                  (0.029, 0.036), (0.026, 0.042), (-0.026, 0.042),
                                  (-0.029, 0.036), (-0.029, -0.034)], "metal", bevel=0.0014)
    # 왼쪽 급탄구, 오른쪽 링크 배출구, 오른쪽 장전 손잡이가 지나는 긴 홈.
    g.cut(body, [g.cutter_box(0.058, 0.152, 0.021, 0.05, -0.04, -0.012),
                 g.cutter_box(0.07, 0.14, 0.022, 0.04, 0.02, 0.04),
                 g.cutter_box(-0.07, 0.125, 0.0045, 0.0105, 0.0245, 0.04)])
    # 옆면을 따라가는 보강 돌기(위아래 두 줄)와 앞쪽 총열 받침 블록.
    for side in (-1, 1):
        g.box(-0.112, 0.196, -0.0262, -0.0202, 0.004, "metal", x=side * 0.0298, bevel=0.0014)
        g.box(-0.112, 0.045, 0.0195, 0.0245, 0.004, "metal", x=side * 0.0298, bevel=0.0014)
        for y in (-0.104, -0.06, 0.028, 0.168, 0.196):
            g.screw(y, -0.012, side * 0.029, radius=0.0028, slot=False)
    g.box(0.196, 0.236, -0.034, 0.041, 0.05, "metal", bevel=0.003)
    # 급탄 쟁반(탄띠가 놓이는 바닥)과 왼쪽 입구 턱.
    g.box(0.058, 0.152, 0.0185, 0.0225, 0.05, "steel", bevel=0.0006)
    g.profile([(0.054, 0.012), (0.156, 0.012), (0.156, 0.0225), (0.054, 0.0225)], 0.012, "steel",
              x=-0.033, bevel=0.0015)
    # 조정간(가로 단추)과 핀.
    g.lathe([(-0.031, 0.0), (-0.031, 0.0048), (0.031, 0.0048), (0.031, 0.0)], "steel", seg=16,
            axis="x", center=(0.0, -0.05, -0.031))
    # 장전 손잡이(오른쪽, 움직이는 부품): 홈을 지나는 판과 뒤로 굽은 손잡이.
    g.box(0.062, 0.1, 0.0052, 0.0098, 0.012, "steel", "action", x=0.031, bevel=0.0008)
    g.profile([(0.07, -0.004), (0.092, -0.004), (0.096, 0.004), (0.094, 0.016), (0.074, 0.016),
               (0.066, 0.008)], 0.02, "grip", "action", x=0.045, bevel=0.0035)


def _cover(g):
    """급탄 덮개: 어깨가 둥근 뚜껑, 뒤 걸쇠, 옆 보강 띠, 위 레일과 가늠자."""
    g.prism(-0.112, 0.196, [(-0.0275, 0.0425), (0.0275, 0.0425), (0.0275, 0.0475),
                            (0.0215, 0.0535), (0.0165, 0.0562), (-0.0165, 0.0562),
                            (-0.0215, 0.0535), (-0.0275, 0.0475)], "metal", "cover",
            bevel=0.0014)
    for side in (-1, 1):
        g.box(-0.07, 0.15, 0.043, 0.0475, 0.003, "metal", "cover", x=side * 0.0282,
              bevel=0.0008)
        g.profile([(-0.114, 0.036), (-0.1, 0.036), (-0.092, 0.047), (-0.1, 0.0515),
                   (-0.114, 0.047)], 0.006, "steel", "cover", x=side * 0.03, bevel=0.001)
    # 경첩(앞).
    g.lathe([(-0.027, 0.0), (-0.027, 0.0065), (0.027, 0.0065), (0.027, 0.0)], "steel", seg=18,
            axis="x", center=(0.0, 0.2, 0.044))
    g.rail(-0.104, 0.186, 0.056, group="cover")
    _rear_sight(g)


def _rear_sight(g):
    """가늠자: 레일에 물린 받침, 두 귀 사이 홈(parts.buis의 뒤쪽과 같은 치수). 덮개와 함께 움직인다."""
    before = {key: len(value) for key, value in g.parts.items()}
    y = -0.085
    base = RAIL_TOP + 0.012
    sight_base(g, y - 0.004, y + 0.02, RAIL_TOP)
    for side in (-1, 1):
        g.profile([(y - 0.001, base), (y + 0.015, base), (y + 0.013, TIP), (y + 0.01, TIP + 0.003),
                   (y + 0.004, TIP + 0.003), (y + 0.001, TIP)], 0.005, "metal", x=side * 0.0058,
                  bevel=0.0012)
        g.lathe([(side * 0.0085, 0.0), (side * 0.0085, 0.005), (side * 0.0125, 0.005),
                 (side * 0.0132, 0.004), (side * 0.0132, 0.0)], "knurl", seg=16, axis="x",
                center=(0.0, y + 0.007, base + 0.006))
    g.profile([(y - 0.001, base), (y + 0.015, base), (y + 0.014, base + 0.0065),
               (y, base + 0.0065)], 0.0166, "metal", bevel=0.001)
    moved = g.parts["body"][before["body"]:]
    del g.parts["body"][before["body"]:]
    g.parts["cover"].extend(moved)


def _barrel(g):
    """무거운 총열, 구멍 뚫린 방열 덮개, 가스통과 블록(가늠쇠 탑), 나팔꼴 소염기."""
    g.lathe([(0.23, 0.0), (0.23, 0.0135), (0.52, 0.0128), (0.528, 0.0112), (0.752, 0.0106),
             (0.752, 0.0)], "steel", seg=30, center=(0.0, 0.0, BORE_Z))
    shroud = g.lathe([(0.238, 0.0185), (0.238, 0.0205), (0.24, 0.0212), (0.498, 0.0212),
                      (0.5, 0.0205), (0.5, 0.0185)], "metal", seg=36, center=(0.0, 0.0, BORE_Z),
                     closed=True)
    vents = []
    for i in range(5):
        for k in range(5):
            turn = math.radians(-20 + k * 55)
            cutter = g.cutter_slot(0.252 + i * 0.05, 0.284 + i * 0.05, 0.0, 0.0042, 0.012, 0.03,
                                   axis="z")
            cutter.rotation_euler = (0.0, turn - math.radians(90), 0.0)
            cutter.location = (0.0, 0.0, BORE_Z)
            vents.append(cutter)
    g.cut(shroud, vents)
    # 가스통(총열 아래)과 가스 블록.
    g.lathe([(0.225, 0.0), (0.225, 0.0088), (0.575, 0.0088), (0.575, 0.0)], "steel", seg=22,
            center=(0.0, 0.0, -0.021))
    g.lathe([(0.575, 0.0), (0.575, 0.0108), (0.6, 0.0108), (0.606, 0.0085), (0.606, 0.0)],
            "knurl", seg=22, center=(0.0, 0.0, -0.021))
    g.profile([(0.538, -0.03), (0.572, -0.03), (0.576, -0.022), (0.574, 0.026), (0.566, 0.032),
               (0.544, 0.032), (0.538, 0.024)], 0.028, "metal", bevel=0.0028)
    # 가늠쇠 탑: 넓은 다리, 보호 귀 둘, 가운데 기둥. 기둥 끝이 TIP 높이.
    g.profile([(0.54, 0.028), (0.572, 0.028), (0.566, 0.066), (0.548, 0.066)], 0.014, "metal",
              bevel=0.002)
    y = 0.554
    g.profile([(y - 0.002, 0.064), (y + 0.007, 0.064), (y + 0.0042, TIP), (y + 0.0008, TIP)],
              0.003, "steel", bevel=0.0005, segments=1)
    for side in (-1, 1):
        g.profile([(y - 0.009, 0.062), (y + 0.014, 0.062), (y + 0.011, TIP + 0.0015),
                   (y + 0.006, TIP + 0.0045), (y - 0.001, TIP + 0.0045), (y - 0.006, TIP + 0.0015)],
                  0.003, "metal", x=side * 0.0088, bevel=0.0009)
    g.box(0.543, 0.569, 0.06, 0.066, 0.0206, "metal", bevel=0.0012)
    hider = g.lathe([(0.744, 0.0), (0.744, 0.0125), (0.748, 0.0135), (0.766, 0.0135),
                     (0.77, 0.0122), (0.806, 0.0152), (0.812, 0.0142), (0.812, 0.0)], "metal",
                    seg=30, center=(0.0, 0.0, BORE_Z))
    slots = []
    for k in range(5):
        cutter = g.cutter_slot(0.777, 0.805, 0.0, 0.0022, 0.0065, 0.022, axis="z")
        cutter.rotation_euler = (0.0, math.radians(k * 72), 0.0)
        cutter.location = (0.0, 0.0, BORE_Z)
        slots.append(cutter)
    g.cut(hider, slots)
    g.lathe([(0.8125, 0.0), (0.8125, 0.0058), (0.813, 0.0058), (0.813, 0.0)], "rubber", seg=16,
            center=(0.0, 0.0, BORE_Z))


def _handguard(g):
    """총열 아래를 감싼 폴리머 덮개: 넓은 배 모양 단면, 손가락 골, 앞 레일 조각."""
    guard = g.prism(0.238, 0.478, [(-0.0215, -0.046), (0.0215, -0.046), (0.0275, -0.037),
                                   (0.029, -0.014), (0.025, -0.002), (-0.025, -0.002),
                                   (-0.029, -0.014), (-0.0275, -0.037)], "olive", bevel=0.0035,
                    segments=3)
    grooves = []
    for i in range(7):
        y = 0.262 + i * 0.03
        for side in (-1, 1):
            grooves.append(g.cutter_slot(y, y + 0.014, -0.024, 0.0105, side * 0.0265,
                                         side * 0.04))
    g.cut(guard, grooves)
    g.box(0.474, 0.49, -0.043, -0.004, 0.048, "metal", bevel=0.0025)


def _carry_handle(g):
    """총열에 달린 운반 손잡이: 고리와 오른쪽 위로 눕힌 팔, 점각 손잡이."""
    g.lathe([(0.505, 0.0118), (0.505, 0.0192), (0.527, 0.0192), (0.527, 0.0118)], "metal",
            seg=30, center=(0.0, 0.0, BORE_Z), closed=True)
    arm = g.box(0.508, 0.524, 0.02, 0.056, 0.007, "steel", x=0.0, bevel=0.0018)
    _turn_about_bore(arm, 62)
    grip = g.lathe([(0.395, 0.0), (0.396, 0.0085), (0.402, 0.0098), (0.424, 0.0092),
                    (0.448, 0.0102), (0.472, 0.0092), (0.494, 0.0102), (0.522, 0.0098),
                    (0.527, 0.0088), (0.528, 0.0)], "grip", seg=20, center=(0.0, 0.0, 0.058))
    _turn_about_bore(grip, 62)


def _turn_about_bore(obj, degrees):
    """총열 축 둘레로 돌린다(+면 오른쪽으로 눕힌다)."""
    from mathutils import Matrix
    center = Matrix.Translation((0.0, 0.0, BORE_Z))
    turn = Matrix.Rotation(math.radians(degrees), 4, "Y")
    obj.data.transform(center @ turn @ center.inverted())


def _bipod(g):
    """가스통 아래로 접은 양각대: 목, 다리 둘(눌러 만든 관과 안쪽 막대), 넓은 발."""
    g.box(0.502, 0.534, -0.046, -0.03, 0.034, "metal", bevel=0.0025)
    g.lathe([(-0.022, 0.0), (-0.022, 0.0055), (0.022, 0.0055), (0.022, 0.0)], "steel", seg=14,
            axis="x", center=(0.0, 0.518, -0.043))
    for side in (-1, 1):
        g.lathe([(0.3, 0.0), (0.3, 0.0068), (0.512, 0.0068), (0.512, 0.0)], "metal", seg=14,
                center=(side * 0.0145, 0.0, -0.0545))
        g.lathe([(0.262, 0.0), (0.262, 0.0048), (0.306, 0.0048), (0.306, 0.0)], "steel", seg=12,
                center=(side * 0.0145, 0.0, -0.0545))
        g.profile([(0.245, -0.062), (0.27, -0.06), (0.268, -0.048), (0.25, -0.046)], 0.013,
                  "rubber", x=side * 0.0145, bevel=0.0025)


def _ammo_box(g, extra=0.0, group="mag"):
    """왼쪽 아래에 매단 탄통(뚜껑, 옆 눌림무늬, 걸쇠)과 급탄구로 올라가는 탄띠(탄피, 탄두, 링크)."""
    left, right = -0.066 - extra * 0.35, 0.03
    x = (left + right) / 2
    width = right - left
    front, back = 0.176 + extra * 0.4, 0.034 - extra * 0.4
    bottom = -0.168 - extra * 0.75
    box = g.profile([(back + 0.004, bottom), (front - 0.004, bottom), (front, bottom + 0.012),
                     (front, -0.052), (back, -0.052), (back, bottom + 0.012)], width, "olive",
                    group, x=x, bevel=0.005, segments=3)
    cutters = []
    for side, edge in ((-1, left), (1, right)):
        depth = (edge + side * 0.01, edge - side * 0.0016)
        cutters.append(g.cutter_box(back + 0.018, front - 0.018, bottom + 0.018, -0.115,
                                    min(depth), max(depth)))
        cutters.append(g.cutter_box(back + 0.018, front - 0.018, -0.105, -0.076,
                                    min(depth), max(depth)))
    g.cut(box, cutters)
    g.box(back - 0.003, front + 0.003, -0.066, -0.048, width + 0.007, "olive", group, x=x,
          bevel=0.0035)
    # 앞 걸쇠와 리시버에 거는 고리.
    g.box(front - 0.001, front + 0.005, -0.082, -0.056, 0.022, "steel", group, x=x, bevel=0.0012)
    g.box(0.075, 0.135, -0.05, -0.039, 0.03, "metal", group, x=0.0, bevel=0.002)
    # 탄띠: 탄통 왼쪽 위에서 나와 바깥으로 휘어 급탄구로 들어간다.
    path = [(-0.05, -0.052), (-0.0535, -0.0395), (-0.0555, -0.027), (-0.056, -0.0142),
            (-0.055, -0.0015), (-0.0515, 0.0108), (-0.0445, 0.0212), (-0.0345, 0.0282),
            (-0.022, 0.0305), (-0.009, 0.0305), (0.004, 0.0305)]
    for px, pz in path:
        g.lathe([(0.07, 0.0), (0.07, 0.0056), (0.0715, 0.0056), (0.073, 0.005), (0.0745, 0.0058),
                 (0.106, 0.0054), (0.112, 0.0037), (0.12, 0.0037), (0.12, 0.0)], "brass", group,
                seg=12, center=(px, 0.0, pz))
        g.lathe([(0.119, 0.0036), (0.126, 0.0031), (0.133, 0.0017), (0.1375, 0.0)], "copper",
                group, seg=10, center=(px, 0.0, pz))
        g.lathe([(0.083, 0.0052), (0.083, 0.0064), (0.097, 0.0062), (0.097, 0.0052)], "metal",
                group, seg=10, center=(px, 0.0, pz), closed=True)


def _stock(g):
    """통짜 폴리머 개머리판: 아래가 불룩한 옆모습, 뺨 자리 홈, 어깨 받침판, 고무 개머리."""
    g.box(-0.142, -0.12, -0.034, 0.036, 0.046, "metal", bevel=0.003)
    stock = g.profile([(-0.385, 0.038), (-0.158, 0.038), (-0.138, 0.028), (-0.138, -0.026),
                       (-0.165, -0.032), (-0.232, -0.036), (-0.268, -0.058), (-0.305, -0.09),
                       (-0.385, -0.098)], 0.046, "olive", bevel=0.0075, segments=3)
    g.cut(stock, [g.cutter_slot(-0.36, -0.175, 0.014, 0.0042, side * 0.0205, side * 0.04)
                  for side in (-1, 1)] +
          [g.cutter_slot(-0.36, -0.318, -0.052, 0.012, -0.04, 0.04)])
    g.profile([(-0.392, -0.1), (-0.382, -0.1), (-0.382, 0.044), (-0.37, 0.052), (-0.352, 0.052),
               (-0.352, 0.046), (-0.392, 0.046)], 0.044, "metal", bevel=0.002)
    pad = g.box(-0.41, -0.39, -0.102, 0.044, 0.048, "rubber", bevel=0.005)
    g.cut(pad, [g.cutter_box(-0.415, -0.4065, z, z + 0.0034, -0.03, 0.03)
                for z in (-0.08, -0.06, -0.04, -0.02, 0.0, 0.02)])
    g.lathe([(-0.0225, 0.0), (-0.0225, 0.007), (-0.025, 0.007), (-0.0256, 0.005),
             (-0.0256, 0.0)], "steel", seg=16, axis="x", center=(0.0, -0.17, -0.01))
