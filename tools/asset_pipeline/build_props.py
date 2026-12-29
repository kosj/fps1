"""맵 엄폐물(나무 궤짝, 드럼통, 컨테이너)을 크기마다 지어 maps/props/cover.glb와 container.glb로 내보낸다.

python tools/asset_pipeline/build_props.py -- <출력 폴더> [--only crate|barrels|container]   (bpy가 든 python)

충돌은 게임에서 상자 그대로 쓰므로 모델은 그 상자를 꽉 채운다(겉에서 3 cm 넘게 물러나지 않는다). 크기를 늘려 쓰면
널과 형강의 굵기가 달라지므로 맵에서 쓰는 크기마다 따로 짓는다. 긴 쪽이 늘 x축이고, 게임(game/world/covers.gd)이 돌려 놓는다.
이름은 <종류>_<폭>_<높이>_<깊이>_<모습>, 먼 모습은 뒤에 _far가 붙는다. 크기는 Godot 기준 (x, y=높이, z)이다.

- 궤짝: 널 한 장 한 장이 따로 선 상자다. 모습 셋(가새, 세로 널과 쇠 띠, 군용).
- 트럭의 차체도 이 시트를 쓴다(truck_models.py).
- 드럼통: 팔레트 위의 네 통. 옆면의 굴림 띠와 테는 모양이고 잔 요철은 노멀 맵이다. 통마다 우그러진 자리가 다르다.
- 컨테이너: 틀과 문은 cover 시트를 쓰는 모델, 몸통(body_)은 골판 재질(container.gdshaderinc)을 입는 판이다. 판의 UV는
  왼쪽 위에서 잰 거리(m), UV2는 판의 크기(m). 판은 군데군데 우그러지고 지붕의 앞뒤 보는 조금 처진다.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cover_layout import BOARD, CELLS  # noqa: E402
from propkit import Piece, export, facing, material, occlusion, place  # noqa: E402
import truck_models  # noqa: E402

CRATES = [(2, 1.2, 2), (3, 1.2, 1.2), (3, 1.2, 1.5)]
CRATE_STYLES = 3
BARRELS = [(1.4, 1, 1.4)]
BARREL_STYLES = 3
# 뒤의 둘은 진짜 해상 컨테이너(20피트, 40피트)다.
CONTAINERS = [(4, 2.5, 1), (4, 2.5, 2), (3, 2.5, 2), (3, 2.5, 1.5), (6.1, 2.6, 2.45), (12.2, 2.6, 2.45)]
WHITE = (1.0, 1.0, 1.0)


def title(kind, size, style=None):
    name = "%s_%d_%d_%d" % (kind, *(round(s * 100) for s in size))
    return name if style is None else f"{name}_{'abc'[style]}"


def tone(base=WHITE, spread=0.10, warm=0.03):
    """널마다 조금씩 다른 밝기와 색."""
    k, w = 1.0 + random.uniform(-spread, spread * 0.6), random.uniform(-warm, warm)
    return tuple(min(max(c * k * f, 0.0), 1.0) for c, f in zip(base, (1 + w, 1.0, 1 - w)))


# --- 나무 궤짝 ------------------------------------------------------------------------------------------

def crate(size, style, far):
    random.seed(100 * style + int(size[2] * 10))
    p = Piece(title("crate", size, style) + ("_far" if far else ""), CELLS, far=far)
    sx, h, sz = size
    thick, proud = 0.024, 0.024
    base = [(0.96, 0.95, 0.95), (0.88, 0.91, 0.93), (0.56, 0.63, 0.58)][style]
    foot = 0.075 if style == 2 else 0.0
    lid = h - thick - proud * (0 if style == 2 else 1)
    core = 0.052
    # 속: 널 사이로 비치는 어둠
    inside = (sx - core * 2, sz - core * 2, lid - foot - 0.01)
    if not far:
        p.slab(place((0, 0, foot + inside[2] / 2)), inside, "dark", WHITE, bevel=0)
    for side in range(4):
        long, deep = (sx, sz) if side % 2 == 0 else (sz, sx)
        plane = facing(side, deep / 2 - proud - thick / 2)
        if style == 1:
            upright(p, plane, long - 0.02, foot, lid, thick, side, base, far)
        else:
            planks(p, plane, long - 0.02, foot, lid, thick, side + style, base, far)
        front = facing(side, deep / 2 - proud / 2)
        dress(p, front, long, foot, lid, proud, side, style, far)
    top_boards(p, (sx, sz), lid, thick, style, base, far)
    if style == 2:
        for x in (-sx * 0.33, sx * 0.33):
            p.bar(place((x, 0, foot / 2), z=math.pi / 2), (sz - 0.06, foot, 0.10), "board_5", tone((0.7, 0.68, 0.62)), ends="ends")
    return p


def planks(p, plane, long, low, high, thick, shift, base, far):
    """가로 널을 쌓은 옆면. 먼 모습은 같은 널이 이어진 그림 한 장이다."""
    count = max(round((high - low) / 0.19), 1)
    wide = (high - low) / count
    first = (shift * 3) % (9 - count) if count < 8 else 0
    if far:
        x, y, w, _ = CELLS["boards"]
        p.rect(plane @ Matrix.Translation((0, (low + high) / 2, thick / 2)), (long, high - low), (x, y + first * BOARD, w, BOARD * count), base)
        return
    for k in range(count):
        at = high - wide * (k + 0.5)
        frame = plane @ place((random.uniform(-0.004, 0.004), at, random.uniform(-0.005, 0.003)), z=random.uniform(-0.003, 0.003))
        p.board(frame, long - random.uniform(0, 0.012), wide - random.uniform(0.004, 0.013), thick, first + k, tone(base))


def upright(p, plane, long, low, high, thick, shift, base, far):
    """세로 널을 늘어세운 옆면."""
    count = max(round(long / 0.20), 2)
    wide = long / count
    if far:
        x, y, w, _ = CELLS["boards"]
        left = 0
        while left < count:
            some = min(8, count - left)
            spot = -long / 2 + wide * (left + some / 2)
            p.rect(plane @ Matrix.Translation((spot, (low + high) / 2, thick / 2)), (wide * some, high - low),
                   (x, y, w * 0.5, BOARD * some), base, turn=True)
            left += some
        return
    for k in range(count):
        at = -long / 2 + wide * (k + 0.5)
        frame = plane @ place((at, (low + high) / 2, random.uniform(-0.005, 0.003)), z=math.pi / 2 + random.uniform(-0.003, 0.003))
        p.board(frame, high - low - random.uniform(0, 0.02), wide - random.uniform(0.004, 0.013), thick, k, tone(base))


def batten(p, frame, length, wide, proud, row, color, far, ends=True):
    if far:
        x, y, w, h = CELLS[f"board_{row % 8}"]
        p.bar(frame, (length, wide, proud), f"board_{row % 8}", color, skip=("back", "ends"))
        return
    p.board(frame, length, wide, proud, row, color, bevel=0.006)


def dress(p, front, long, low, high, proud, side, style, far):
    """옆면 위에 덧댄 띠장, 가새, 모서리 쇠."""
    dark = {0: (0.93, 0.90, 0.86), 1: (0.86, 0.80, 0.74), 2: (0.47, 0.54, 0.49)}[style]
    tall = high - low
    middle = (low + high) / 2
    row = 3 + side * 2
    if style == 0:
        for x in (-1, 1):
            batten(p, front @ place((x * (long / 2 - 0.052), middle, 0), z=math.pi / 2), tall, 0.104, proud, row + (x > 0), tone(dark), far)
        for y in (low + 0.055, high - 0.055):
            batten(p, front @ place((0, y, 0)), long - 0.212, 0.11, proud * 0.94, row + 2, tone(dark), far)
        span, rise = long - 0.23, tall - 0.23
        lean = math.atan2(rise, span) * (1 if side % 2 else -1)
        batten(p, front @ place((0, middle, -0.0015), z=lean), math.hypot(span, rise) - 0.10, 0.105, proud * 0.86, row + 4, tone(dark), far)
    elif style == 1:
        for y in (low + 0.10, middle, high - 0.10):
            batten(p, front @ place((0, y, 0)), long - 0.004, 0.105, proud * 0.95, row + int(y * 5), tone(dark), far)
    else:
        for x in (-1, 1):
            batten(p, front @ place((x * (long / 2 - 0.055), middle, 0), z=math.pi / 2), tall, 0.11, proud, row, tone(dark), far)
        if long > 2.4:
            batten(p, front @ place((0, middle, 0), z=math.pi / 2), tall, 0.11, proud * 0.97, row + 1, tone(dark), far)
        if not far:  # 밧줄 손잡이
            grip = [front @ Vector((0.17 * math.cos(a), high - 0.30 + 0.12 * math.sin(a), 0.004 + 0.010 * abs(math.sin(a)))) for a in
                    [math.pi + math.pi * k / 7 for k in range(8)]]
            shift = Vector((0, 0, 0)) if long <= 2.4 else (front.to_3x3() @ Vector((long * 0.25, 0, 0)))
            p.tube([g + shift for g in grip], 0.011, "rope", (0.95, 0.92, 0.85), sides=5)
    if far:
        return
    if style != 1:
        for x in (-1, 1):
            for y in (low + 0.05, high - 0.05):
                p.rect(front @ place((x * (long / 2 - 0.05), y, proud / 2 + 0.0025)), (0.094, 0.094), CELLS["bracket"], (0.42, 0.42, 0.41))
    else:
        for x in (-long * 0.30, long * 0.30):  # 짐을 묶은 쇠 띠
            p.rect(front @ place((x, middle, proud / 2 + 0.003)), (0.034, tall), p.patch("strap", (tall, 0.034)), WHITE, turn=True)


def top_boards(p, size, lid, thick, style, base, far):
    sx, sz = size
    count = max(round(sz / 0.20), 2)
    wide = sz / count
    if far:
        x, y, w, _ = CELLS["boards"]
        row = 0
        while row < count:
            some = min(8, count - row)
            p.rect(Matrix.Translation((0, sz / 2 - wide * (row + some / 2), lid + thick)), (sx, wide * some), (x, y, w, BOARD * some), base)
            row += some
    else:
        for k in range(count):
            frame = place((random.uniform(-0.004, 0.004), sz / 2 - wide * (k + 0.5), lid + thick / 2 + random.uniform(-0.003, 0.002)), z=random.uniform(-0.002, 0.002))
            outer = {"top"} if k == 0 else ({"bottom"} if k == count - 1 else set())
            p.board(frame, sx - random.uniform(0.0, 0.012), wide - random.uniform(0.004, 0.012), thick, k + 1, tone(base), edges=outer)
    if style == 2:
        return
    dark = (0.90, 0.86, 0.81)
    for index, x in enumerate((-sx / 2 + 0.07, 0.0, sx / 2 - 0.07) if style == 0 else (-sx * 0.30, sx * 0.30)):
        batten(p, place((x, 0, lid + thick + 0.012), z=math.pi / 2), sz - 0.01, 0.11, 0.024, 4 + index, tone(dark), far)


# --- 드럼통 ---------------------------------------------------------------------------------------------
PAINTS = [(0.30, 0.42, 0.50), (0.62, 0.50, 0.24), (0.36, 0.44, 0.34), (0.50, 0.29, 0.22), (0.70, 0.69, 0.65), (0.24, 0.28, 0.31)]


def drum(p, at, radius, tall, paint, turn, seed, far, lean=None):
    x0, y0, w, h = CELLS["drum"]
    sides = 12 if far else 16
    # 테와 굴림 띠의 볼록한 자리(그림의 높이와 같은 곳)
    levels = [0.0, 1.0] if far else [0.0, 0.03, 0.30, 0.341, 0.382, 0.618, 0.659, 0.70, 0.97, 1.0]
    frame = Matrix.Translation(at) @ (lean or Matrix.Identity(4)) @ Matrix.Rotation(turn, 4, "Z")
    rows, pixels = [], []
    for level in levels:
        out = 0.0 if far else {0.0: 0.0, 0.012: 0.004, 0.03: -0.006, 0.341: 0.006, 0.659: 0.006, 0.97: -0.006, 0.988: 0.004, 1.0: 0.0}.get(level, -0.005)
        ring, spots = [], []
        for k in range(sides + 1):
            angle = 2 * math.pi * k / sides
            way = Vector((math.cos(angle), math.sin(angle), 0))
            dent = 0.0
            if not far and 0.03 < level < 0.97:
                sample = noise.noise(Vector((way.x * 1.4 + seed * 7.1, way.y * 1.4, level * 2.2 + seed)))
                dent = max(sample - 0.24, 0.0) * 0.13
            ring.append(frame @ (way * (radius + out - dent) + Vector((0, 0, level * tall))))
            spots.append((x0 + w * k / sides, y0 + h * (1.0 - level)))
        rows.append(ring)
        pixels.append(spots)
    p.grid(rows, pixels, paint)
    lx, ly, lw, lh = CELLS["lid_a" if seed % 2 else "lid_b"]
    sink = 0.0 if far else 0.014
    lip = radius - 0.014

    def disc(r, z, flip=False):
        ring = [frame @ Vector((r * math.cos(2 * math.pi * k / sides), r * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)]
        scale = r / radius * 0.5
        spots = [(lx + lw * (0.5 + scale * math.cos(2 * math.pi * k / sides)), ly + lh * (0.5 - scale * math.sin(2 * math.pi * k / sides))) for k in range(sides)]
        return ring, spots
    if far:
        ring, spots = disc(radius, tall)
        p.face(ring, spots, paint)
        return
    outer, spots_o = disc(radius, tall)
    inner, spots_i = disc(lip, tall - sink)
    for k in range(sides):
        n = (k + 1) % sides
        p.face([outer[k], outer[n], inner[n], inner[k]], [spots_o[k], spots_o[n], spots_i[n], spots_i[k]], paint)
    p.face(inner, spots_i, paint)


def pallet(p, at, size, tall, far, tint=(0.92, 0.88, 0.82)):
    """팔레트: 위 널, 받침 각목 셋, 아래 널."""
    sx, sy = size
    deck = 0.022
    if far:
        p.slab(Matrix.Translation(Vector(at) + Vector((0, 0, tall / 2))), (sx, sy, tall), "board_3", tint)
        return
    count = max(round(sx / 0.20), 3)
    for k in range(count):
        x = at[0] + (k + 0.5 - count / 2) * sx / count
        frame = place((x, at[1], at[2] + tall - deck / 2), z=math.pi / 2)
        p.board(frame, sy, sx / count - 0.04, deck, k + 2, tone(tint))
    for y in (-sy / 2 + 0.05, 0, sy / 2 - 0.05):
        p.bar(place((at[0], at[1] + y, at[2] + (tall - deck) / 2 + 0.008), x=math.pi / 2), (sx, tall - deck - 0.018, 0.095), "board_5", tone(tint), ends="ends",
              skip=("back", "front") if y == 0 else ())
        p.bar(place((at[0], at[1] + y, at[2] + 0.009), x=math.pi / 2), (sx, 0.018, 0.10), "board_1", tone(tint), skip=("back", "ends"))


def barrels(size, style, far):
    random.seed(40 + style)
    p = Piece(title("barrels", size, style) + ("_far" if far else ""), CELLS, far=far)
    sx, h, sz = size
    base = 0.125
    pallet(p, (0, 0, 0), (sx, sz), base, far)
    radius = sx / 4 - 0.012
    shades = [(0, 0, 1, 0), (1, 3, 1, 5), (2, 4, 2, 2)][style]
    for index, (ix, iy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        paint = tone(PAINTS[shades[index]], 0.12, 0.02)
        drum(p, (ix * sx / 4, iy * sz / 4, base), radius, h - base, paint, random.uniform(0, 6.28), style * 4 + index, far)
    if far:
        return p
    # 네 통을 두른 띠
    if style != 1:
        points = []
        for ix, iy, start in ((1, -1, -90), (1, 1, 0), (-1, 1, 90), (-1, -1, 180)):
            for step in range(5):
                a = math.radians(start + step * 22.5)
                points.append((ix * sx / 4 + math.cos(a) * (radius + 0.003), iy * sz / 4 + math.sin(a) * (radius + 0.003)))
        z = base + (h - base) * 0.5
        x, y, w, tall = CELLS["strap"]
        run = 0.0
        for k in range(len(points)):
            a, b = points[k], points[(k + 1) % len(points)]
            step = min(math.dist(a, b) * 400, w - 2)
            run = 0.0 if run + step > w - 2 else run
            p.face([(*a, z - 0.017), (*b, z - 0.017), (*b, z + 0.017), (*a, z + 0.017)],
                   [(x + run, y + tall), (x + run + step, y + tall), (x + run + step, y), (x + run, y)], WHITE)
            run += step
    return p


# --- 컨테이너 -------------------------------------------------------------------------------------------
## 몸통이 충돌 상자보다 들어간 깊이. game/world/container_marks.gd의 INSET과 같다.
INSET = 0.045
POST, RAIL, LIP = 0.13, 0.115, 0.006


def sag(size, x, seed):
    """지붕 옆보가 가운데로 갈수록 처지고 군데군데 얻어맞은 깊이(m)."""
    share = x / size[0] * 2
    wave = noise.noise(Vector((x * 0.9 + seed * 3.7, seed, 0.3)))
    return 0.010 * (1 - share * share) + max(wave - 0.15, 0.0) * 0.05


def container(size, far):
    p = Piece(title("container", size) + ("_far" if far else ""), CELLS, far=far)
    random.seed(int(size[0] * 100 + size[2]))
    p.smooth = 35
    sx, h, sz = size
    x, y = sx / 2, sz / 2
    # 모서리 기둥
    for ix in (-1, 1):
        for iy in (-1, 1):
            at = (ix * (x - LIP - POST / 2), iy * (y - LIP - POST / 2), h / 2)
            hidden = ("+z", "-z", "-x" if ix > 0 else "+x", "-y" if iy > 0 else "+y") if far else ("+z", "-z")
            p.slab(Matrix.Translation(at), (POST, POST, h - 0.2), "frame", WHITE, bevel=0.012, skip=hidden, fit=True)
            for level in (0.0, h - 0.118):
                cx, cy, cz = CELLS["casting"], CELLS["casting"], CELLS["plate"]
                spot = (ix * (x - 0.089), iy * (y - 0.081), level + 0.059)
                faces = {"+x": cx, "-x": cx, "+y": cy, "-y": cy, "+z": cx, "-z": cx}
                hide = ("-x" if ix > 0 else "+x", "-y" if iy > 0 else "+y", "-z" if level < 0.5 else "")
                if far and level > 0.5:
                    hide += ("-z",)
                p.slab(Matrix.Translation(spot), (0.178, 0.162, 0.118), "casting", (0.86, 0.86, 0.86), bevel=0.008, boxes=faces,
                       skip=hide if far else hide[:2])
    steps = 1 if far else max(round(sx / 0.75), 4)
    span = sx - 0.356
    # 위아래의 긴 보. 위의 것은 마디를 나눠 처지고 찌그러지게 한다.
    for iy in (-1, 1):
        beam(p, size, span, steps, iy, h - RAIL * 0.5, RAIL, far)
        beam(p, size, span, 1, iy, RAIL * 0.7, RAIL * 1.35, far)
        if sx > 5 and not far:  # 지게차 구멍
            for ix in (-1.03, 1.03):
                p.rect(facing(0 if iy < 0 else 2, y - LIP + 0.002, RAIL * 0.70) @ Matrix.Translation((ix, 0, 0)), (0.33, 0.105), CELLS["dark"], WHITE)
    for ix, side in ((-1, 3), (1, 1)):
        for level, tall in ((h - RAIL * 0.5, RAIL), (RAIL * 0.6, RAIL * 1.2)):
            p.bar(facing(side, x - LIP - 0.035, level), (sz - 0.324, tall, 0.07), "frame", WHITE, bevel=0.008, skip=("ends", "back"))
    doors(p, size, far)
    return p


def beam(p, size, span, steps, iy, level, tall, far):
    """긴 쪽의 보. 정면은 조금 안으로 기울고, 위쪽 보는 sag만큼 내려앉는다."""
    sx, h, sz = size
    upper = level > h / 2
    out = sz / 2 - LIP
    x0, y0, w, bh = CELLS["frame"]
    seed = iy * 2 + sx
    rows, pixels = [], []
    run = min(span * 400, 1022)
    profile = [(0.0, 0.0), (0.0, 1.0), (0.07, 1.0)] if upper else [(0.07, 0.0), (0.0, 0.0), (0.0, 1.0), (0.07, 1.0)]
    marks = [0.0, 1.0, 0.6] if upper else [0.5, 0.0, 1.0, 0.6]
    if upper:
        profile = [(0.07, 0.0)] + profile
        marks = [0.45] + marks
    for (deep, share), mark in zip(profile, marks):
        line, spots = [], []
        for k in range(steps + 1):
            x = -span / 2 + span * k / steps
            low = sag(size, x, seed) if upper and not far else 0.0
            dent = max(noise.noise(Vector((x * 1.3, seed * 5.0, 1.0))) - 0.2, 0.0) * 0.045 if upper and not far else 0.0
            line.append((x, iy * (out - deep - dent), level - tall / 2 + tall * share - low * share))
            spots.append((x0 + 1 + run * k / steps, y0 + 1 + (bh - 2) * (1.0 - mark)))
        rows.append(line)
        pixels.append(spots)
    p.grid(rows, pixels, WHITE, flip=iy > 0)


def doors(p, size, far):
    """+x 끝의 문: 두 짝의 눌린 판, 고무 틈, 잠금봉과 캠, 손잡이, 경첩."""
    sx, h, sz = size
    inner = sz / 2 - POST - LIP
    low, high = RAIL * 1.2 + 0.012, h - RAIL - 0.012
    tall = high - low
    face = sx / 2 - 0.052
    leaf = inner - 0.012
    plane = facing(1, face, (low + high) / 2)
    for iy in (-1, 1):
        middle = plane @ Matrix.Translation((iy * (leaf / 2 + 0.006), 0, 0))
        if far:
            p.rect(middle, (leaf, tall), p.patch("plate", (tall, leaf)), WHITE, turn=True)
            continue
        panels = 4
        edge = 0.055
        step = (tall - edge) / panels
        x0, y0, w, bh = CELLS["plate"]

        def sheet(points, shift=0.0, bright=1.0):
            local = middle.inverted()
            spots = []
            for q in points:
                v = local @ Vector(q)
                spots.append((x0 + 20 + (v.y + tall / 2) * 400 % 990, y0 + 32 + max(min(v.x * 400 * 0.28, 30), -30)))
            p.face(points, spots, (bright, bright, bright))
        for k in range(panels):
            y0_, y1_ = -tall / 2 + edge + step * k, -tall / 2 + step * (k + 1)
            xs = leaf / 2 - edge
            outer = [middle @ Vector(q) for q in ((-xs, y0_, 0), (xs, y0_, 0), (xs, y1_, 0), (-xs, y1_, 0))]
            d = 0.030
            inset = [middle @ Vector(q) for q in ((-xs + d, y0_ + d, -0.016), (xs - d, y0_ + d, -0.016), (xs - d, y1_ - d, -0.016), (-xs + d, y1_ - d, -0.016))]
            sheet(inset, bright=0.97)
            for a in range(4):
                b = (a + 1) % 4
                sheet([outer[a], outer[b], inset[b], inset[a]])
        for k in range(panels + 1):  # 판 사이의 가로 살
            yy = -tall / 2 + step * k
            sheet([middle @ Vector(q) for q in ((-leaf / 2, yy, 0), (leaf / 2, yy, 0), (leaf / 2, yy + edge, 0), (-leaf / 2, yy + edge, 0))])
            if k < panels:
                for ix in (-1, 1):
                    a, b = sorted((ix * leaf / 2, ix * (leaf / 2 - edge)))
                    sheet([middle @ Vector(q) for q in ((a, yy + edge, 0), (b, yy + edge, 0), (b, yy + step, 0), (a, yy + step, 0))])
    # 고무 틈
    for iy, wide in ((0, 0.026),) if far else ((0, 0.026), (-1, 0.018), (1, 0.018)):
        p.bar(plane @ place((iy * (inner - 0.004), 0, 0.003), z=math.pi / 2), (tall, wide, 0.02), "gasket", WHITE, skip=("ends", "back"), bevel=0.004)
    bars = (-0.70, -0.24, 0.24, 0.70)
    for index, share in enumerate(bars):
        at = share * leaf
        metal = (0.62, 0.62, 0.62)
        if far:
            p.bar(plane @ place((at, 0, 0.026), z=math.pi / 2), (tall, 0.036, 0.026), "frame", metal, skip=("ends", "back"))
            continue
        p.tube([plane @ Vector((at, -tall / 2 - 0.05, 0.032)), plane @ Vector((at, tall / 2 + 0.05, 0.032))], 0.0175, "zinc", metal, sides=6, caps=False)
        for level in (-1, 1):  # 캠과 받이
            p.slab(plane @ Matrix.Translation((at, level * (tall / 2 + 0.035), 0.022)), (0.075, 0.062, 0.050), "frame", metal, bevel=0, skip=("-z",))
            p.slab(plane @ Matrix.Translation((at, level * (tall / 2 - 0.10), 0.018)), (0.095, 0.05, 0.036), "frame", metal, bevel=0, skip=("-z",))
        for level in (-0.18, 0.22):
            p.slab(plane @ Matrix.Translation((at, level * tall, 0.018)), (0.085, 0.045, 0.040), "frame", metal, bevel=0, skip=("-z",))
        # 손잡이: 봉에서 문 가운데로 눕고, 걸쇠에 걸려 있다.
        way = (1 if share < 0 else -1) * (1 if abs(share) > 0.5 else -1)
        reach = min(0.36 * leaf, 0.34)
        level = -0.10 * tall - 0.03 * (index % 2)
        p.bar(plane @ place((at + way * reach / 2, level, 0.046), z=random.uniform(-0.03, 0.03)), (reach, 0.030, 0.012), "zinc", metal, skip=("back",), bevel=0)
        p.slab(plane @ Matrix.Translation((at + way * reach * 0.86, level, 0.026)), (0.06, 0.075, 0.034), "frame", metal, bevel=0, skip=("-z",))
    for iy in (-1, 1):
        for share in (0.08, 0.36, 0.64, 0.92):
            spot = plane @ Matrix.Translation((iy * (inner + 0.012), -tall / 2 + tall * share, 0.012))
            if far:
                continue
            p.slab(spot, (0.10, 0.085, 0.030), "hinge", (0.88, 0.88, 0.88), bevel=0, skip=("-z",), boxes={"+z": CELLS["hinge"]})


def body(size, far):
    """골판 옆면 셋과 지붕. UV는 판의 왼쪽 위에서 잰 거리(m), UV2는 판의 크기(m). 문 쪽 면은 문이 가린다."""
    import bmesh
    name = title("body", size) + ("_far" if far else "")
    bm = bmesh.new()
    at, extent = bm.loops.layers.uv.new("at"), bm.loops.layers.uv.new("size")
    color = bm.loops.layers.float_color.new("color")
    sx, h, sz = size
    x, y = sx / 2 - INSET, sz / 2 - INSET
    low, high = 0.03, h - 0.02
    seed = sx * 3.1 + sz
    sides = [(0, x * 2, y), (1, y * 2, x), (2, x * 2, y), (3, y * 2, x)]
    for side, long, out in sides:
        flat = far or side == 1
        across, down = (1, 1) if flat else (max(round(long / 0.55), 2), 4)
        frame = facing(side, out)
        spots = []
        for row in range(down + 1):
            line = []
            for col in range(across + 1):
                u, v = col / across, row / down
                px, py = -long / 2 + long * u, low + (high - low) * v
                rim = min(u, 1 - u, v, 1 - v) * 4
                dent = 0.0
                if not flat:
                    at_noise = noise.noise(Vector((px * 0.8 + side * 9.0 + seed, py * 0.9, seed * 0.37)))
                    dent = max(at_noise - 0.10, 0.0) * 0.16 * min(rim, 1.0) * (1.25 - 0.5 * v)
                line.append((bm.verts.new(frame @ Vector((px, py, -min(dent, 0.055)))), (u * long, (1 - v) * (high - low))))
            spots.append(line)
        panel(bm, spots, (long, high - low), at, extent, color)
    # 지붕: 가운데가 조금 내려앉는다. 골은 짧은 쪽으로 눕는다(u가 길이).
    across, down = (1, 1) if far else (max(round(sx / 0.8), 2), 3)
    spots = []
    for row in range(down + 1):
        line = []
        for col in range(across + 1):
            u, v = col / across, row / down
            px, py = -x + 2 * x * u, -y + 2 * y * v
            rim = min(min(u, 1 - u) * sx, min(v, 1 - v) * sz * 1.5)
            low_by = 0.0 if far else min(rim, 1.0) * (0.018 + max(noise.noise(Vector((px * 0.7, py * 0.9, seed))), 0) * 0.05)
            line.append((bm.verts.new((px, py, h - 0.022 - low_by)), (u * 2 * x, (1 - v) * 2 * y)))
        spots.append(line)
    panel(bm, spots, (2 * x, 2 * y), at, extent, color)
    # 바닥: 크레인에 매달리거나 위에 얹힌 것은 밑이 보인다.
    under = [[(bm.verts.new((px, py, 0.05)), (px + x, (py + y))) for px in (-x, x)] for py in (y, -y)]
    panel(bm, under, (2 * x, 2 * y), at, extent, color)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(40))
    mesh.materials.append(material())
    return obj


def panel(bm, spots, size, at, extent, color):
    for row in range(len(spots) - 1):
        for col in range(len(spots[0]) - 1):
            four = [spots[row][col], spots[row][col + 1], spots[row + 1][col + 1], spots[row + 1][col]]
            face = bm.faces.new([v for v, _ in four])
            for loop, (_, uv) in zip(face.loops, four):
                # glTF로 내보낼 때 v가 뒤집히므로 미리 뒤집어 둔다.
                loop[at].uv = (uv[0], 1.0 - uv[1])
                loop[extent].uv = (size[0], 1.0 - size[1])
                loop[color] = (1, 1, 1, 1)


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out = args[0]
    only = args[args.index("--only") + 1] if "--only" in args else ""
    os.makedirs(out, exist_ok=True)
    if only in ("", "cover", "crate", "barrels"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        for far in (False, True):
            for size in CRATES if only != "barrels" else []:
                for style in range(CRATE_STYLES):
                    crate(size, style, far).finish()
            for size in BARRELS if only != "crate" else []:
                for style in range(BARREL_STYLES):
                    barrels(size, style, far).finish()
            for size in truck_models.TRUCKS if only in ("", "cover") else []:
                p = Piece("truck_" + truck_models.title(size) + ("_far" if far else ""), CELLS, far=far)
                p.smooth = 32
                truck_models.body(p, CELLS, size, far)
                p.finish(reach=0.6)
        export(os.path.join(out, "cover.glb"))
    if only in ("", "container"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        for far in (False, True):
            for size in CONTAINERS:
                skin = body(size, far)
                frame = container(size, far).finish(blockers=[skin])
                occlusion(skin.data, [frame], True, 0.9, 0.2)
        export(os.path.join(out, "container.glb"))
    print("PROPS", {name: os.path.getsize(os.path.join(out, name)) for name in sorted(os.listdir(out)) if name.endswith(".glb")})


main()
