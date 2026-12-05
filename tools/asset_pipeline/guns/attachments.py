"""부착물 묶음: 레드 닷·홀로그래픽 조준경 몸통, 소음기, 보정기를 한 GLB(attachments.glb)에 담는다.

game/weapons/attachment_parts.gd가 이름으로 메시를 꺼내 총에 붙인다. 유리와 조준점은 게임이 만든다.
기준점(원점)
- red_dot_<받침 높이>, holo_<받침 높이>: 조준 창 한가운데. 받침 높이는 조준점에서 레일 윗면까지
  0.1 mm 단위(예: red_dot_455는 45.5 mm). 높이가 같은 총(소총, 기관단총)은 한 메시를 같이 쓴다.
  레일 고정대 밑면의 턱은 레일 윗면 아래 6.5 mm까지 내려온다.
- suppressor, compensator: 총구(총열 축의 끝). 총구 쪽이 +Y.
조준경 높이는 무기마다 다르다(레일 높이와 조준점 높이). RAIL_TOP과 SIGHT는
attachment_parts.gd의 MOUNTS, 무기 데이터의 sight_height, attachments.gd의 optic_center와
같은 값이어야 한다(tests/test_attachments.gd가 고정대 밑면 높이를 확인한다).
"""
from gunkit import Gun, spread

## 무기 번호별 레일 윗면 높이와 쇠 가늠쇠 조준점 높이(m, 총열 축 기준).
RAIL_TOP = {0: 0.0525, 1: 0.0545, 2: 0.044}
SIGHT = {0: 0.078, 1: 0.08, 2: 0.056}
## 조준경을 달면 조준점이 이만큼 올라간다(attachments.gd optic_center).
RAISE = {"red_dot": 0.02, "holo": 0.022}
## 소음기·보정기의 기준 반지름. 게임이 총마다 굵기만 맞춘다(attachment_parts.gd).
SUPPRESSOR_RADIUS = 0.0175
COMPENSATOR_RADIUS = 0.0145


def build():
    g = Gun("attachments")
    made = set()
    for gun, rail in RAIL_TOP.items():
        for kind, maker in (("red_dot", red_dot), ("holo", holo)):
            drop = SIGHT[gun] + RAISE[kind] - rail
            group = f"{kind}_{round(drop * 10000)}"
            if group not in made:
                made.add(group)
                maker(g, group, drop)
    suppressor(g)
    compensator(g)
    root = g.build()
    spread(root)
    return root


def _clamp(g, group, y0, y1, top):
    """레일을 양옆에서 무는 고정대(top은 레일 윗면 높이): 바닥판과 턱, 오른쪽 조임 손잡이,
    왼쪽 볼트 머리."""
    base = g.box(y0, y1, top - 0.0065, top + 0.0045, 0.029, "metal", group, bevel=0.0012)
    g.cut(base, [g.cutter_box(y0 - 0.01, y1 + 0.01, top - 0.01, top, -0.0108, 0.0108)])
    middle = (y0 + y1) / 2
    g.lathe([(0.0145, 0.0), (0.0145, 0.005), (0.0205, 0.005), (0.0215, 0.004), (0.0215, 0.0)],
            "knurl", group, seg=20, axis="x", center=(0.0, middle, top - 0.0015))
    g.screw(middle, top - 0.0015, -0.0145, radius=0.0032, group=group)


def red_dot(g, group, drop):
    """원통형 레드 닷: 앞이 조금 굵은 몸통(속이 빈 관), 위·오른쪽 조절 다이얼, 받침, 레일 고정대."""
    top = -drop
    g.lathe([(-0.013, 0.0129), (-0.013, 0.0153), (-0.0115, 0.0157), (0.0085, 0.0157),
             (0.0095, 0.0163), (0.0128, 0.0163), (0.013, 0.0158), (0.013, 0.0129)],
            "optic", group, seg=32, closed=True)
    # 다이얼 받침(몸통에 붙은 네모 혹)과 너링 뚜껑. 받침은 관 안쪽(반지름 12.9 mm)에 들어가지
    # 않게 바깥 벽에서 시작한다(조준할 때 창 안에 보이지 않게).
    g.box(-0.0085, 0.0055, 0.0133, 0.0168, 0.013, "optic", group, bevel=0.001)
    g.box(-0.0085, 0.0055, -0.0065, 0.0065, 0.0042, "optic", group, x=0.0154, bevel=0.001)
    for axis in ("z", "x"):
        g.lathe([(0.0165, 0.0), (0.0165, 0.0058), (0.0195, 0.0058), (0.0198, 0.0052),
                 (0.0225, 0.0052), (0.0228, 0.0045), (0.0228, 0.0)],
                "knurl", group, seg=24, axis=axis, center=(0.0, -0.0015, 0.0))
    riser = g.profile([(-0.0125, top + 0.004), (0.0125, top + 0.004), (0.0095, -0.0133),
                       (-0.0095, -0.0133)], 0.018, "optic", group, bevel=0.0015)
    if drop > 0.04:
        # 높은 받침은 가운데를 뚫어 가볍게 보이게 한다.
        middle = (top + 0.004 - 0.0133) / 2
        g.cut(riser, [g.cutter_slot(-0.007, 0.007, middle, 0.0045, -0.02, 0.02)])
    _clamp(g, group, -0.014, 0.014, top)


def holo(g, group, drop):
    """홀로그래픽: 네모 창을 감싼 두꺼운 덮개, 긴 몸통(뒤에 버튼 둘, 오른쪽 전지 뚜껑),
    왼쪽 고정 레버, 레일 고정대. 창은 가로 34 mm, 세로 25 mm."""
    top = -drop
    hood = g.prism(-0.017, 0.017, [(-0.0205, -0.0165), (0.0205, -0.0165), (0.0205, 0.009),
                                   (0.0165, 0.0165), (-0.0165, 0.0165), (-0.0205, 0.009)],
                   "optic", group, bevel=0.0018)
    g.cut(hood, [g.cutter_box(-0.03, 0.03, -0.0125, 0.0125, -0.017, 0.017)])
    bottom = top + 0.004
    base = g.profile([(-0.031, bottom), (0.017, bottom), (0.017, -0.015), (-0.028, -0.015),
                      (-0.031, -0.018)], 0.03, "optic", group, bevel=0.0018)
    middle = (bottom - 0.015) / 2
    g.cut(base, [g.cutter_box(-0.026, 0.012, middle - 0.0007, middle + 0.0007, side * 0.0143,
                              side * 0.02) for side in (-1, 1)])
    for x in (-0.0065, 0.0065):
        g.lathe([(0.0, 0.0), (0.0, 0.0032), (-0.0018, 0.0032), (-0.0025, 0.0022),
                 (-0.0025, 0.0)], "rubber", group, seg=16, center=(x, -0.031, middle))
    g.lathe([(0.0148, 0.0), (0.0148, 0.0068), (0.0182, 0.0068), (0.0188, 0.006), (0.0188, 0.0)],
            "knurl", group, seg=24, axis="x", center=(0.0, -0.011, middle))
    g.box(-0.016, 0.006, top - 0.004, top + 0.001, 0.003, "metal", group, x=-0.0165,
          bevel=0.0008)
    _clamp(g, group, -0.026, 0.012, top)


def suppressor(g):
    """소음기: 뒤쪽 조임 고리(너링), 홈 두 줄이 있는 몸통, 렌치 홈이 난 앞 마개와 어두운 총구멍.
    총구 뒤 20 mm부터 앞으로 130 mm."""
    r = SUPPRESSOR_RADIUS
    can = g.lathe([(-0.02, 0.0), (-0.02, 0.0155), (-0.018, 0.0157), (-0.007, 0.0157),
                   (-0.005, r - 0.001), (-0.003, r), (0.004, r), (0.0045, r - 0.0007),
                   (0.0055, r - 0.0007), (0.006, r), (0.116, r), (0.1165, r - 0.0007),
                   (0.1175, r - 0.0007), (0.118, r), (0.124, r), (0.127, r - 0.0012),
                   (0.13, r - 0.004), (0.13, 0.0058), (0.126, 0.0052), (0.126, 0.0)],
                  "can", "suppressor", seg=32)
    g.cut(can, [_turned(g.cutter_box(0.1265, 0.135, -0.0012, 0.0012, -0.03, 0.03), turn)
                for turn in (0.0, 1.5708)])
    g.lathe([(-0.0172, 0.0), (-0.0172, 0.0162), (-0.0078, 0.0162), (-0.0078, 0.0)],
            "knurl", "suppressor", seg=32)
    g.lathe([(0.1262, 0.0), (0.1262, 0.0053), (0.1266, 0.0053), (0.1266, 0.0)], "rubber",
            "suppressor", seg=16)


def compensator(g):
    """보정기: 렌치 면이 깎인 고정 너트, 위쪽 둥근 구멍 셋과 양옆 긴 창이 뚫린 몸통.
    총구 뒤 10 mm부터 앞으로 40 mm."""
    r = COMPENSATOR_RADIUS
    nut = g.lathe([(-0.01, 0.0), (-0.01, 0.0125), (-0.009, 0.0135), (-0.003, 0.0135),
                   (-0.002, 0.0125), (-0.002, 0.0)], "metal", "compensator", seg=24)
    g.cut(nut, [g.cutter_box(-0.011, -0.001, -0.02, 0.02, side * 0.0115, side * 0.02)
                for side in (-1, 1)])
    body = g.lathe([(-0.0015, 0.0055), (-0.0015, r - 0.001), (-0.0005, r), (0.036, r),
                    (0.04, r - 0.003), (0.04, 0.0055)], "metal", "compensator", seg=32,
                   closed=True, bevel=0.0006)
    cutters = [g.cutter_slot(y - 0.0028, y + 0.0028, 0.0, 0.0028, 0.002, 0.03, axis="z")
               for y in (0.009, 0.018, 0.027)]
    cutters += [g.cutter_slot(0.012, 0.032, 0.0, 0.0042, side * 0.004, side * 0.03)
                for side in (-1, 1)]
    g.cut(body, cutters)


def _turned(cutter, angle):
    """자르개를 총열 축(Y) 둘레로 돌린다(앞 마개의 렌치 홈)."""
    cutter.rotation_euler = (0.0, angle, 0.0)
    return cutter
