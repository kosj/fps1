"""LR-12 볼트액션 저격총: 원통 리시버와 섀시, 홈 판 총열, 소염 제동기, 붙박이 조준경,
조절식 개머리판, 접은 양각대.

게임에 묶인 자리: 조준경 축 z 0.075(sight_height), 총열 축 z 0.012, 손잡이 y -0.085,
상자 탄창 y 0.035~0.128, 오른쪽 노리쇠 손잡이(움직이는 부품).
"""
import math

from mathutils import Vector

from gunkit import Gun
from guns.parts import ergo_grip, trigger_and_guard

BORE_Z = 0.012
SCOPE_Z = 0.075


def build():
    g = Gun("sniper_lr12")
    _action(g)
    _chassis(g)
    _barrel(g)
    _scope(g)
    ergo_grip(g, -0.085, -0.04, mat="grip")
    trigger_and_guard(g, -0.066, -0.04, length=0.075, depth=0.022)
    _magazine(g)
    _magazine(g, extra=0.03, group="mag_ext")
    _stock(g)
    _bipod(g)
    _markings(g)
    g.muzzle = Vector((0, 0.912, BORE_Z))
    _wear(g)
    return g.build()


def _action(g):
    """원통 리시버(배출구), 노리쇠 뒷마개, 노리쇠 손잡이와 손잡이 공, 레일."""
    receiver = g.lathe([(-0.112, 0.0), (-0.112, 0.019), (-0.108, 0.021), (0.2, 0.021),
                        (0.2, 0.0)], "park", seg=32, center=(0.0, 0.0, BORE_Z))
    g.cut(receiver, [g.cutter_box(0.02, 0.102, BORE_Z - 0.006, BORE_Z + 0.016, 0.008, 0.03)])
    g.lathe([(0.021, 0.0), (0.021, 0.0135), (0.101, 0.0135), (0.101, 0.0)], "steel", "action",
            seg=20, center=(0.0, 0.0, BORE_Z))
    g.lathe([(-0.142, 0.0), (-0.142, 0.012), (-0.135, 0.016), (-0.112, 0.016), (-0.112, 0.0)],
            "steel", "action", seg=24, center=(0.0, 0.0, BORE_Z))
    # 노리쇠 손잡이: 뿌리에서 오른쪽 아래로 꺾인 막대와 손잡이 공.
    g.lathe([(0.0, 0.0), (0.0, 0.0052), (0.046, 0.0045), (0.046, 0.0)], "steel", "action",
            seg=14, axis="x", center=(0.0, -0.06, BORE_Z - 0.004))
    g.lathe([(0.042, 0.0), (0.043, 0.008), (0.05, 0.0118), (0.06, 0.0118), (0.066, 0.009),
             (0.068, 0.0)], "knurl", "action", seg=20, axis="x",
            center=(0.0, -0.06, BORE_Z - 0.004))
    g.rail(-0.085, 0.2, 0.033)


def _chassis(g):
    """섀시: 리시버를 받치는 몸통과 앞 덮개(옆 구멍, 아래 M-LOK 홈), 받침 나사."""
    body = g.profile([(-0.13, 0.002), (0.2, 0.002), (0.2, -0.05), (0.14, -0.05), (0.13, -0.04),
                      (-0.13, -0.04)], 0.046, "olive", bevel=0.004)
    g.cut(body, [g.cutter_box(0.036, 0.127, -0.06, -0.04, -0.017, 0.017)])
    fore = g.profile([(0.2, 0.016), (0.47, 0.012), (0.475, 0.004), (0.475, -0.034),
                      (0.465, -0.042), (0.2, -0.05)], 0.05, "olive", bevel=0.004, segments=3)
    holes = []
    for i in range(4):
        y = 0.23 + i * 0.058
        for side in (-1, 1):
            holes.append(g.cutter_slot(y, y + 0.04, -0.016, 0.0075, side * 0.019, side * 0.04))
        holes.append(g.cutter_slot(y, y + 0.032, 0.0, 0.0039, -0.06, -0.034, axis="z"))
    g.cut(fore, holes)
    g.prism(0.21, 0.465, [(-0.019, -0.038), (0.019, -0.038), (0.019, 0.008), (-0.019, 0.008)],
            "rubber", bevel=0.0)
    for y in (-0.1, 0.16):
        for side in (-1, 1):
            g.screw(y, -0.02, side * 0.023, radius=0.0026)


def _barrel(g):
    """두꺼운 총열과 여섯 줄 홈, 옆 구멍 소염 제동기."""
    barrel = g.lathe([(0.2, 0.0), (0.2, 0.0155), (0.3, 0.0128), (0.84, 0.0108), (0.84, 0.0)],
                     "barrel", seg=36, center=(0.0, 0.0, BORE_Z))
    flutes = []
    for k in range(6):
        cutter = g.cutter_box(0.34, 0.74, -0.0018, 0.0018, 0.0098, 0.016)
        cutter.rotation_euler = (0.0, k * math.pi / 3, 0.0)
        cutter.location = (0.0, 0.0, BORE_Z)
        flutes.append(cutter)
    g.cut(barrel, flutes)
    brake = g.lathe([(0.835, 0.0), (0.835, 0.0135), (0.84, 0.0148), (0.905, 0.0148),
                     (0.91, 0.0135), (0.912, 0.012), (0.912, 0.0)], "park", seg=32,
                    center=(0.0, 0.0, BORE_Z))
    ports = []
    for y in (0.85, 0.868, 0.886):
        ports.append(g.cutter_slot(y, y + 0.012, BORE_Z, 0.0055, -0.03, 0.03))
    g.cut(brake, ports)
    g.lathe([(0.9125, 0.0), (0.9125, 0.0055), (0.913, 0.0055), (0.913, 0.0)], "rubber", seg=16,
            center=(0.0, 0.0, BORE_Z))


def _scope(g):
    """조준경: 고리(나사 달린 뚜껑), 경통, 배율 고리(너링), 대물·접안 종, 렌즈, 조절 손잡이."""
    for y in (0.0, 0.115):
        g.box(y, y + 0.022, 0.0415, 0.056, 0.03, "metal", bevel=0.002)
        g.lathe([(y, 0.0175), (y, 0.0215), (y + 0.022, 0.0215), (y + 0.022, 0.0175)], "metal",
                seg=28, center=(0.0, 0.0, SCOPE_Z), closed=True)
        for side in (-1, 1):
            g.screw(y + 0.011, SCOPE_Z + 0.006, side * 0.0215, radius=0.0022)
    g.lathe([(-0.135, 0.0), (-0.135, 0.0205), (-0.1, 0.0215), (-0.086, 0.0195), (-0.07, 0.017),
             (-0.06, 0.0165), (0.2, 0.0165), (0.25, 0.0275), (0.33, 0.0285), (0.333, 0.027),
             (0.333, 0.0)], "optic", seg=36, center=(0.0, 0.0, SCOPE_Z))
    g.lathe([(-0.1, 0.0), (-0.1, 0.0222), (-0.084, 0.0222), (-0.084, 0.0)], "knurl", seg=36,
            center=(0.0, 0.0, SCOPE_Z))
    g.lathe([(-0.137, 0.0), (-0.137, 0.022), (-0.124, 0.022), (-0.124, 0.0)], "rubber", seg=36,
            center=(0.0, 0.0, SCOPE_Z))
    g.lathe([(0.3335, 0.0), (0.3335, 0.0255), (0.3345, 0.0255), (0.3345, 0.0)], "glass", seg=32,
            center=(0.0, 0.0, SCOPE_Z))
    g.lathe([(-0.1375, 0.0), (-0.1375, 0.0185), (-0.1385, 0.0185), (-0.1385, 0.0)], "glass",
            seg=32, center=(0.0, 0.0, SCOPE_Z))
    # 조절 손잡이(위, 오른쪽)와 받침.
    g.lathe([(0.0, 0.0145), (0.0, 0.0135), (0.006, 0.0135), (0.006, 0.0)], "metal", seg=24,
            axis="z", center=(0.0, 0.07, SCOPE_Z + 0.014))
    g.lathe([(0.0, 0.0), (0.0, 0.0115), (0.012, 0.0115), (0.014, 0.0095), (0.014, 0.0)],
            "knurl", seg=28, axis="z", center=(0.0, 0.07, SCOPE_Z + 0.02))
    g.lathe([(0.016, 0.0), (0.016, 0.0115), (0.028, 0.0115), (0.03, 0.0095), (0.03, 0.0)],
            "knurl", seg=28, axis="x", center=(0.0, 0.07, SCOPE_Z))
    g.box(0.055, 0.085, SCOPE_Z - 0.012, SCOPE_Z + 0.016, 0.034, "optic", bevel=0.004)


def _magazine(g, extra=0.0, group="mag"):
    """상자 탄창(옆 창 둘)과 바닥판. extra만큼 아래로 길게 하면 확장 탄창(mag_ext)이 된다.
    앞뒤 면은 같은 기울기로 이어진다."""
    back, front = 0.042 + extra * 0.004 / 0.072, 0.128 + extra * 0.003 / 0.067
    mag = g.profile([(0.038, -0.045), (0.125, -0.045), (front, -0.112 - extra),
                     (back, -0.117 - extra)], 0.03, "metal", group, bevel=0.003)
    g.cut(mag, [g.cutter_box(0.05, 0.115, -0.1, -0.058, side * 0.0135, side * 0.03)
                for side in (-1, 1)])
    if extra > 0.0:
        g.cut(mag, [g.cutter_box(0.054, 0.115, -0.1 - extra, -0.106, side * 0.0135, side * 0.03)
                    for side in (-1, 1)])
    shift = back - 0.042
    g.profile([(0.036 + shift, -0.112 - extra), (0.13 + shift, -0.108 - extra),
               (0.131 + shift, -0.118 - extra), (0.037 + shift, -0.123 - extra)], 0.034,
              "polymer", group, bevel=0.002)


def _stock(g):
    """조절식 개머리판: 연결 몸통, 뼈대(구멍), 뺨 받침과 조절 나사, 고무 개머리, 아래 손잡이 홈."""
    g.box(-0.22, -0.125, -0.03, 0.0, 0.03, "metal", bevel=0.002)
    stock = g.profile([(-0.44, 0.03), (-0.22, 0.03), (-0.205, 0.0), (-0.22, -0.035),
                       (-0.33, -0.05), (-0.36, -0.11), (-0.44, -0.115)], 0.042, "olive",
                      bevel=0.005, segments=3)
    g.cut(stock, [g.cutter_slot(-0.34, -0.25, -0.01, 0.009, -0.03, 0.03),
                  g.cutter_slot(-0.42, -0.375, -0.07, 0.012, -0.03, 0.03)])
    g.box(-0.37, -0.24, 0.03, 0.052, 0.036, "polymer", bevel=0.005)
    for y in (-0.34, -0.27):
        g.lathe([(0.0, 0.0), (0.0, 0.0042), (0.03, 0.0042), (0.03, 0.0)], "steel", seg=12,
                axis="z", center=(0.0, y + 0.003, 0.002))
        g.lathe([(0.0, 0.0), (0.0, 0.006), (0.006, 0.006), (0.006, 0.0)], "knurl", seg=16,
                axis="x", center=(0.021, y + 0.003, 0.015))
    pad = g.box(-0.456, -0.438, -0.118, 0.034, 0.046, "rubber", bevel=0.004)
    g.cut(pad, [g.cutter_box(-0.46, -0.453, z, z + 0.003, -0.03, 0.03)
                for z in (-0.1, -0.08, -0.06, -0.04, -0.02, 0.0, 0.02)])


def _bipod(g):
    """접은 양각대: 받침, 다리 둘(관과 안쪽 막대), 고무 발."""
    g.box(0.4, 0.44, -0.058, -0.042, 0.036, "metal", bevel=0.002)
    g.lathe([(-0.02, 0.0), (-0.02, 0.005), (0.02, 0.005), (0.02, 0.0)], "steel", seg=12,
            axis="x", center=(0.0, 0.43, -0.05))
    for sx in (-1, 1):
        g.lathe([(0.21, 0.0), (0.21, 0.0062), (0.42, 0.0062), (0.42, 0.0)], "metal", seg=14,
                center=(sx * 0.013, 0.0, -0.06))
        g.lathe([(0.19, 0.0), (0.19, 0.0045), (0.215, 0.0045), (0.215, 0.0)], "steel", seg=12,
                center=(sx * 0.013, 0.0, -0.06))
        g.lathe([(0.175, 0.0), (0.175, 0.0055), (0.178, 0.0068), (0.192, 0.0068),
                 (0.192, 0.0)], "rubber", seg=14, center=(sx * 0.013, 0.0, -0.06))


def _markings(g):
    """각인: 섀시의 이름과 구경, 탄창 삽입구 위의 제조 번호, 방아쇠 뒤의 안전 표시."""
    for side in (-1, 1):
        g.label("LR-12", 0.168, -0.024, side * 0.023, 0.05, 0.0185, "white", "olive", bold=True)
        g.label(".338 MAG", 0.036, -0.0125, side * 0.023, 0.034, 0.0072, "dark", "olive")
    g.label("IRONYARD DEFENSE\nSERIAL LR 120446", -0.045, -0.022, -0.023, 0.048, 0.011, "dark",
            "olive")
    g.label("[bullet]", -0.108, -0.031, -0.023, 0.009, 0.005, "red", "olive")


def _wear(g):
    """찍을 모양과 닳는 자리. 섀시는 국방색으로 구운 알루미늄, 리시버는 인산염 피막이다."""
    g.eyes = [((-0.17, -0.3, 0.17), 1.3), ((0.0, -0.2, 0.16), 0.8)]
    g.stamp("line", "s", (0.0, 0.0006), size=[0.26, 0.0010], deep=0.0006, plane=0.023)
    g.stamp("pocket", "s", (-0.060, -0.007), size=[0.110, 0.0070], deep=0.0007, corner=0.003, plane=0.023)
    g.stamp("pocket", "s", (0.085, -0.007), size=[0.050, 0.0070], deep=0.0007, corner=0.003, plane=0.023)
    g.stamp("line", "s", (0.1995, -0.016), size=[0.062, 0.0009], lean=90.0, deep=0.0006)
    for y in (-0.120, 0.188):
        g.stamp("screw", "s", (y, -0.030), r=0.0028, plane=0.023, drive="hex", mat="steel")
    for at, r, k in (((None, -0.060, 0.008), 0.050, 0.75), ((0.055, -0.060, 0.008), 0.026, 0.95),
                     ((None, 0.0, 0.052), 0.030, 0.35), ((None, 0.085, -0.050), 0.050, 0.6),
                     ((None, 0.470, -0.016), 0.036, 0.65), ((0.0, 0.070, 0.105), 0.020, 0.7),
                     ((None, -0.090, 0.075), 0.024, 0.6), ((None, 0.330, 0.075), 0.022, 0.6),
                     ((None, 0.912, 0.012), 0.030, 0.85), ((None, -0.125, 0.0), 0.030, 0.5)):
        g.zone("rub", at, r, k)
    g.zone("soot", (0.0, 0.900, 0.012), 0.060, 0.90)
    g.zone("heat", (None, 0.800, None), 0.13, 0.75)
