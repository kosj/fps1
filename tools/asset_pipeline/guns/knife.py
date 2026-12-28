"""K7 전투용 칼: 클립 포인트 날(피 홈, 등의 톱니), 손가락 막이, 골이 진 손잡이, 끝의 고리 구멍.

권총과 같은 주먹(두 손 가운데 오른손)으로 쥐므로 손잡이가 권총 손잡이 자리(y -0.055, z -0.08)를
지나고, 날은 주먹 위로 나와 앞으로 기운다. 게임에 묶인 자리: 총구(muzzle)는 칼끝이다.
"""
import math

from mathutils import Vector

from gunkit import Gun

# 손잡이 가운데와, 날이 뻗는 방향(위에서 앞으로 기운 각도).
CENTER = (-0.052, -0.078)
TILT = math.radians(28.0)


def _at(along, across):
    """칼 기준 좌표(날 방향, 날선 방향)를 총 좌표(y, z)로 바꾼다."""
    up = (math.sin(TILT), math.cos(TILT))
    edge = (math.cos(TILT), -math.sin(TILT))
    return (CENTER[0] + up[0] * along + edge[0] * across,
            CENTER[1] + up[1] * along + edge[1] * across)


def build():
    g = Gun("knife_k7")
    # 날: 몸통(두꺼운 등)과, 날선 쪽으로 얇아지는 두 겹.
    spine = [_at(0.066, -0.013), _at(0.165, -0.013), _at(0.205, -0.004), _at(0.228, 0.009),
             _at(0.2, 0.012), _at(0.15, 0.006), _at(0.066, 0.006)]
    g.profile(spine, 0.0046, "steel", bevel=0.0012, segments=2)
    edge = [_at(0.074, 0.002), _at(0.16, 0.002), _at(0.226, 0.009), _at(0.205, 0.0165),
            _at(0.16, 0.0185), _at(0.082, 0.0175), _at(0.074, 0.012)]
    g.profile(edge, 0.0022, "steel", bevel=0.0009, segments=2)
    # 피 홈(짙은 띠)과 등의 톱니.
    for side in (-1, 1):
        g.profile([_at(0.078, -0.0065), _at(0.158, -0.0065), _at(0.165, -0.004), _at(0.158, -0.002),
                   _at(0.078, -0.002)], 0.0008, "metal", x=side * 0.0024, bevel=0.0002, segments=1)
    for k in range(7):
        base = 0.082 + k * 0.0085
        g.profile([_at(base, -0.012), _at(base + 0.0062, -0.012), _at(base + 0.0018, -0.0162)],
                  0.0038, "steel", bevel=0.0003, segments=1)
    # 손가락 막이.
    g.profile([_at(0.056, -0.021), _at(0.066, -0.019), _at(0.066, 0.022), _at(0.058, 0.029),
               _at(0.052, 0.026), _at(0.056, 0.012)], 0.017, "metal", bevel=0.002, segments=3)
    # 손잡이: 가운데가 살짝 굵고, 네 군데 골이 진 고무.
    g.profile([_at(0.056, -0.0125), _at(0.02, -0.0155), _at(-0.03, -0.0145), _at(-0.058, -0.0125),
               _at(-0.058, 0.0125), _at(-0.03, 0.0165), _at(0.0, 0.0135), _at(0.03, 0.0165),
               _at(0.056, 0.0125)], 0.024, "grip", bevel=0.005, segments=4)
    for k in range(5):
        base = -0.044 + k * 0.021
        g.profile([_at(base, -0.0162), _at(base + 0.004, -0.0162), _at(base + 0.004, 0.0172),
                   _at(base, 0.0172)], 0.0252, "rubber", bevel=0.0015, segments=2)
    # 자루 끝: 쇠 마개.
    g.profile([_at(-0.056, -0.0145), _at(-0.056, 0.0145), _at(-0.07, 0.012), _at(-0.074, 0.0),
               _at(-0.07, -0.012)], 0.022, "metal", bevel=0.0025, segments=3)
    tip = _at(0.228, 0.009)
    g.muzzle = Vector((0, tip[0], tip[1]))
    return g.build()
