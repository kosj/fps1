"""맵의 네모난 엄폐물에 꼭 맞는 트럭. 부품은 시트마다 다른 파일에 들어간다: 차체(cover.glb의 truck_*), 천 덮개(yard.glb의
truck_cover_*), 바퀴(kit.glb의 truck_wheels_*). 세 가지를 같은 자리에 놓으면 트럭 한 대다(game/world/vehicles.gd).

충돌은 맵의 상자 그대로다. 운전석이 앞바퀴 위에 있는 꼴이라 상자의 윤곽과 실제 가림이 같다. 앞이 -Y(Godot +Z)다.
"""
import math
import random

from mathutils import Matrix, Vector, noise

from propkit import facing, place

## (폭, 높이, 길이): maps의 shed_unseen 상자와 같다.
TRUCKS = [(2.4, 2.6, 5.4), (2.2, 2.5, 4.0), (2.0, 2.5, 3.4)]
WHITE = (1.0, 1.0, 1.0)
CAB, GAP, WHEEL = 1.5, 0.09, 0.46
FLOOR = 1.02  # 짐칸 바닥의 높이


def title(size):
    return "%d_%d_%d" % tuple(round(s * 100) for s in size)


def wheel_spots(size):
    long = size[2]
    return [-long / 2 + 0.80, long / 2 - 0.62] + ([long / 2 - 1.62] if long > 3.6 else [])


def body(p, cells, size, far):
    """차체: 차대, 운전석, 짐칸 옆판, 쇠붙이. 칠 색은 게임이 곱하므로 칠한 면은 흰색이다."""
    random.seed(size[2])
    w, h, long = size
    x, front = w / 2, -long / 2
    steel, black, dirty = (0.42, 0.42, 0.42), (0.16, 0.16, 0.165), (0.86, 0.86, 0.86)
    split = front + CAB
    # 차대와 그 속의 어둠. 옆에서 보면 바퀴 사이가 비어 보이게 물러나 있다.
    p.slab(place((0, 0.42, 0.34)), (w - 0.86, long - 1.24, 0.54), "dark", WHITE, bevel=0, skip=("-z",))
    p.tube([(-w * 0.36, front + 0.80, WHEEL - 0.04), (w * 0.36, front + 0.80, WHEEL - 0.04)], 0.07, "frame", black, sides=6, caps=False)
    for side in (-1, 1):
        p.bar(place((side * 0.42, 0.1, 0.78), x=math.pi / 2, z=math.pi / 2), (long - 0.3, 0.20, 0.10), "frame", black, bevel=0.006)
    cab(p, cells, size, far, steel, black)
    # 짐칸: 바닥 보, 옆판과 뒷문(칸칸이 눌린 판), 기둥, 걸쇠
    bed0, bed1 = split + GAP, long / 2
    middle, run = (bed0 + bed1) / 2, bed1 - bed0
    p.slab(place((0, middle, FLOOR - 0.10)), (w - 0.02, run - 0.02, 0.10), "frame", black, bevel=0.006, skip=("+z",))
    p.slab(place((0, middle, FLOOR - 0.02)), (w - 0.06, run - 0.04, 0.05), "plate", dirty, bevel=0)
    board = 0.40
    for side, span, out in ((1, run, x), (3, run, x), (2, w, bed1)):
        frame = facing(side, out - 0.02, FLOOR + board / 2)
        if side != 2:
            frame = Matrix.Translation((0, middle, 0)) @ frame
        p.bar(frame, (span - 0.01, board, 0.035), "plate", WHITE, bevel=0.005, skip=("ends",))
        count = max(round(span / 0.62), 2)
        for k in range(count + 1):
            at = (k / count - 0.5) * (span - 0.07)
            p.bar(frame @ place((at, 0, 0.022), z=math.pi / 2), (board + 0.03, 0.06, 0.035), "frame", dirty, bevel=0.004, skip=("back", "ends") if far else ("back",))
            if not far and k < count:
                mid = at + (span - 0.07) / count / 2
                p.rect(frame @ Matrix.Translation((mid, 0, 0.0185)), (span / count - 0.14, board - 0.12), p.patch("plate", (span / count, board)), (0.86, 0.86, 0.86))
                p.slab(frame @ Matrix.Translation((mid, -board / 2 + 0.02, 0.026)), (0.05, 0.10, 0.025), "zinc", steel, bevel=0, skip=("-z",))
        for level in (-1, 1):
            p.bar(frame @ Matrix.Translation((0, level * (board / 2 - 0.02), 0.020)), (span - 0.02, 0.04, 0.03), "frame", WHITE, bevel=0.003, skip=("back", "ends"))
    under(p, cells, size, far, steel, black)


def cab(p, cells, size, far, steel, black):
    w, h, long = size
    x, front = w / 2, -long / 2
    back = front + CAB
    # 옆에서 본 윤곽(y, z): 앞 아래, 창 밑, 창 위, 지붕 앞, 지붕 뒤, 뒤 아래
    sill, head, top = 1.42, 2.14, h - 0.01
    outline = [(front + 0.03, 0.56), (front, 0.64), (front, sill), (front + 0.10, head), (front + 0.17, top - 0.05), (front + 0.30, top), (back - 0.10, top), (back, top - 0.09), (back, 0.62)]
    cut = 0.0 if far else 0.07
    x0, y0, cw, ch = cells["plate"]
    cx, cy, cw_, ch_ = cells["clean"]
    # 앞에서 지붕을 넘어 뒤까지 한 장으로 두른 철판. 창 자리는 비우고 유리를 물린다.
    run = 0.0
    for (ya, za), (yb, zb) in zip(outline, outline[1:]):
        step = math.dist((ya, za), (yb, zb))
        half = x - cut
        if (za, zb) == (sill, head):
            window(p, cells, [(-half, ya, za), (half, ya, za), (half, yb, zb), (-half, yb, zb)], far)
        else:
            u = (run * 400) % 500
            p.face([(-half, ya, za), (half, ya, za), (half, yb, zb), (-half, yb, zb)], [(x0 + 20, y0 + 2), (x0 + 20 + half * 800, y0 + 2), (x0 + 20 + half * 800, y0 + min(4 + step * 200, 62)), (x0 + 20, y0 + min(4 + step * 200, 62))], WHITE)
        for side in (-1, 1):  # 앞뒤 모서리를 둥글린 띠
            if cut:
                sharp = [(side * half, ya, za), (side * x, ya + (cut if ya < back - 0.5 else -cut * 0.3), za - (cut * 0.4 if za > head else 0)),
                         (side * x, yb + (cut if yb < back - 0.5 else -cut * 0.3), zb - (cut * 0.4 if zb > head else 0)), (side * half, yb, zb)]
                flat = [(x0 + 600, y0 + 8), (x0 + 600, y0 + 34), (x0 + 600 + step * 300, y0 + 34), (x0 + 600 + step * 300, y0 + 8)]
                p.face(sharp if side > 0 else sharp[::-1], flat if side > 0 else flat[::-1], WHITE)
        run += step
    # 옆면: 문 아래판, 창, 창 위. 창 밑까지는 바퀴집을 비켜 간다.
    axle = front + 0.80
    for side in (-1, 1):
        ya, yb = front + cut, back - 0.02
        plane = side * x

        def plate(corners, shade=1.0):
            points = [(plane, y, z) for y, z in corners]
            # 띠보다 넓은 판이라 늘어난다: 벗겨진 자리가 없는 조각에 입히고 때는 셰이더가 얹는다.
            flat = [(cx + 3 + (y - ya) / CAB * (cw_ - 6), cy + ch_ - 3 - (z - 0.5) / (h - 0.5) * (ch_ - 6)) for y, z in corners]
            if side < 0:
                points, flat = points[::-1], flat[::-1]
            p.face(points, flat, (shade, shade, shade))
        arch = [(axle + 0.60 * math.cos(a), WHEEL + 0.60 * math.sin(a)) for a in [math.pi * k / (4 if far else 8) for k in range((4 if far else 8) + 1)]]
        arch = [(y, max(z, 0.56)) for y, z in arch]
        low = [(yb, 0.60), (yb, sill), (ya, sill), (ya, 0.60)]
        # 바퀴집 위쪽을 부채꼴로 나눠 채운다.
        plate([(arch[0][0], arch[0][1]), (yb, 0.60), (yb, sill), (arch[0][0], sill)])
        for a, b in zip(arch, arch[1:]):
            plate([(b[0], b[1]), (a[0], a[1]), (a[0], sill), (b[0], sill)])
        plate([(ya, 0.60), (arch[-1][0], arch[-1][1]), (arch[-1][0], sill), (ya, sill)])
        plate([(ya, head), (yb, head), (yb, top - 0.09), (ya + 0.20, top - 0.06), (ya + 0.09, head)][0:1] + [(yb, head), (yb, top - 0.09), (ya + 0.16, top - 0.06)])
        # 옆창과 그 틀
        glass = [(plane - side * 0.02, y, z) for y, z in ((ya + 0.10, sill), (yb - 0.34, sill), (yb - 0.34, head), (ya + 0.16, head))]
        gx, gy, gw, gh = cells["glass"]
        flat = [(gx + 4, gy + gh - 2), (gx + 90, gy + gh - 2), (gx + 90, gy + 2), (gx + 4, gy + 2)]
        p.face(glass if side > 0 else glass[::-1], flat if side > 0 else flat[::-1], WHITE)
        plate([(yb - 0.34, sill), (yb, sill), (yb, head), (yb - 0.34, head)])
        plate([(ya, sill), (ya + 0.10, sill), (ya + 0.16, head), (ya, head)][:4])
        if far:
            continue
        face = facing(1 if side > 0 else 3, x, 0)
        flip = 1 if side > 0 else -1

        def on(y, z, lift=0.0):
            return face @ Matrix.Translation((flip * y, z, lift))
        # 문의 금: 앞, 뒤, 아래. 그리고 손잡이, 경첩, 발판
        for y in (ya + 0.06, yb - 0.30):
            p.rect(on(y, 1.36, 0.002), (0.014, 1.52), cells["dark"], WHITE)
        p.rect(on((ya + yb) / 2 - 0.12, 0.615 + 0.50, 0.002), (0.5, 0.012), cells["dark"], WHITE)
        p.rect(on((ya + yb) / 2 - 0.12, head + 0.02, 0.002), (CAB - 0.50, 0.012), cells["dark"], WHITE)
        p.slab(on(yb - 0.42, 1.27, 0.018), (0.17, 0.035, 0.028), "gasket", steel, bevel=0, skip=("-z",))
        for z in (1.02, 1.32):
            p.slab(on(ya + 0.035, z, 0.010), (0.045, 0.09, 0.022), "frame", steel, bevel=0, skip=("-z",))
        p.bar(on(yb - 0.30, 0.47, -0.09), (0.46, 0.05, 0.20), "frame", black, bevel=0, skip=("back",))
        lip = [Vector((plane + side * 0.012, y, z + 0.012)) for y, z in arch]
        p.tube(lip, 0.022, "gasket", (0.55, 0.55, 0.55), sides=4, caps=False)
        # 거울: 두 가지에 매단 긴 거울
        root = Vector((plane, ya + 0.04, 2.02))
        out = Vector((plane + side * 0.17, front + 0.02, 1.98))
        p.tube([root, out], 0.012, "gasket", WHITE, sides=4)
        p.tube([Vector((plane, ya + 0.04, 1.50)), Vector((plane + side * 0.17, front + 0.02, 1.56))], 0.012, "gasket", WHITE, sides=4)
        p.slab(place((plane + side * 0.17, front + 0.02, 1.77)), (0.17, 0.055, 0.42), "gasket", (1.4, 1.4, 1.4), bevel=0.012)
        p.rect(place((plane + side * 0.17, front + 0.0485, 1.77), x=-math.pi / 2), (0.14, 0.38), cells["glass"], (1.0, 1.0, 1.0))
    nose(p, cells, size, far, steel, black)


def window(p, cells, corners, far):
    """앞유리 한 장: 유리, 둘레의 고무, 가운데 기둥, 와이퍼."""
    a, b, c, d = [Vector(q) for q in corners]
    gx, gy, gw, gh = cells["glass"]
    p.face([a, b, c, d], [(gx + 2, gy + gh - 1), (gx + gw - 2, gy + gh - 1), (gx + gw - 2, gy + 1), (gx + 2, gy + 1)], WHITE)
    if far:
        return
    n = (b - a).cross(d - a).normalized()
    for start, end in ((a, b), (b, c), (c, d), (d, a), ((a + b) / 2, (c + d) / 2)):
        p.tube([start + n * 0.006, end + n * 0.006], 0.020, "gasket", WHITE, sides=5, caps=False)
    for sign in (-1, 1):
        root = (a + b) / 2 + Vector((sign * 0.16, 0, 0)) + n * 0.030
        tip = root + (d - a) * 0.52 + Vector((sign * 0.52, 0, 0))
        p.tube([root, tip], 0.008, "gasket", WHITE, sides=4)
        mid = tip - Vector((sign * 0.02, 0, 0))
        p.tube([mid - (d - a) * 0.30, mid + (d - a) * 0.26], 0.007, "gasket", WHITE, sides=3)


def nose(p, cells, size, far, steel, black):
    """앞면: 그릴, 전조등, 방향등, 범퍼, 번호판, 차양, 지붕의 작은 등."""
    w, h, long = size
    x, front = w / 2, -long / 2
    face = facing(0, -front, 0)
    p.rect(face @ Matrix.Translation((0, 1.02, 0.004)), (w * 0.52, 0.46), cells["dark"], WHITE)
    for k in range(3 if far else 7):
        z = 0.83 + 0.38 * k / (2 if far else 6)
        p.bar(face @ place((0, z, 0.016), x=0.35), (w * 0.50, 0.030, 0.012), "frame", (0.62, 0.62, 0.62), bevel=0, skip=("ends", "back"))
    for side in (-1, 1):
        spot = face @ Matrix.Translation((side * (x - 0.30), 0.93, 0.0))
        if far:
            p.rect(spot @ Matrix.Translation((0, 0, 0.01)), (0.24, 0.24), cells["lamp"], WHITE)
            continue
        p.slab(spot @ Matrix.Translation((0, 0, 0.012)), (0.42, 0.30, 0.03), "frame", (0.40, 0.40, 0.40), bevel=0.010, skip=("-z",))
        sides = 14
        ring = [(math.cos(2 * math.pi * k / sides), math.sin(2 * math.pi * k / sides)) for k in range(sides)]
        lx, ly, lw, lh = cells["lamp"]
        shift = Matrix.Translation((-side * 0.05, 0, 0.0))
        for (r0, z0), (r1, z1), cell in (((0.128, 0.026), (0.112, 0.048), "zinc"), ((0.112, 0.048), (0.102, 0.034), "zinc")):
            cx, cy, cw, cch = cells[cell]
            for k in range(sides):
                a, b = ring[k], ring[(k + 1) % sides]
                p.face([spot @ shift @ Vector((a[0] * r0, a[1] * r0, z0)), spot @ shift @ Vector((b[0] * r0, b[1] * r0, z0)),
                        spot @ shift @ Vector((b[0] * r1, b[1] * r1, z1)), spot @ shift @ Vector((a[0] * r1, a[1] * r1, z1))],
                       [(cx + 4 + k * 6, cy + 14), (cx + 10 + k * 6, cy + 14), (cx + 10 + k * 6, cy + 6), (cx + 4 + k * 6, cy + 6)], WHITE)
        for k in range(sides):
            a, b = ring[k], ring[(k + 1) % sides]
            p.face([spot @ shift @ Vector((a[0] * 0.102, a[1] * 0.102, 0.034)), spot @ shift @ Vector((b[0] * 0.102, b[1] * 0.102, 0.034)), spot @ shift @ Vector((0, 0, 0.060))],
                   [(lx + lw / 2 + a[0] * 11, ly + lh / 2 - a[1] * 11), (lx + lw / 2 + b[0] * 11, ly + lh / 2 - b[1] * 11), (lx + lw / 2, ly + lh / 2)], WHITE)
        p.slab(spot @ Matrix.Translation((side * 0.145, 0, 0.030)), (0.075, 0.19, 0.03), "amber", WHITE, bevel=0.006, skip=("-z",))
        p.slab(face @ Matrix.Translation((side * (x * 0.62), h - 0.075, -0.15)), (0.09, 0.045, 0.06), "amber", WHITE, bevel=0, skip=("-z",))
    p.bar(face @ Matrix.Translation((0, 0.50, 0.02)), (w - 0.03, 0.25, 0.15), "frame", (0.56, 0.56, 0.55), bevel=0.03)
    if far:
        return
    p.rect(face @ Matrix.Translation((0, 0.50, 0.0965)), (0.52, 0.115), p.patch("zinc", (0.52, 0.115)), (1.25, 1.25, 1.2))
    for side in (-1, 1):
        p.slab(face @ Matrix.Translation((side * w * 0.30, 0.50, 0.100)), (0.16, 0.085, 0.02), "amber" if side < 0 else "lamp", (0.8, 0.8, 0.8), bevel=0, skip=("-z",))
        p.tube([face @ Vector((side * w * 0.20 + 0.035 * math.cos(a), 0.37 + 0.035 * math.sin(a), 0.07)) for a in [math.pi * k / 4 for k in range(9)]], 0.010, "rust", (0.7, 0.7, 0.7), sides=4, caps=False)
    p.bar(face @ place((0, 2.205, 0.02), x=-0.75), (w - 0.18, 0.15, 0.014), "frame", (0.55, 0.55, 0.55), bevel=0.003)


def under(p, cells, size, far, steel, black):
    """차 밑: 연료통, 공구함, 흙받이, 배기관, 뒤 등과 범퍼."""
    w, h, long = size
    x, end = w / 2, long / 2
    spots = wheel_spots(size)
    gap0, gap1 = spots[0] + 0.62, min(spots[1:]) - 0.62
    if gap1 - gap0 > 0.35:
        mid, run = (gap0 + gap1) / 2, gap1 - gap0
        p.tube([(x - 0.26, mid - run / 2, 0.52), (x - 0.26, mid + run / 2, 0.52)], 0.23, "zinc", steel, sides=12)
        for k in (-0.28, 0.28):
            p.bar(place((x - 0.26, mid + run * k, 0.52), z=0), (0.475, 0.475, 0.05), "strap", WHITE, bevel=0, fit=True) if not far else None
        p.slab(place((-x + 0.24, mid, 0.52)), (0.44, run, 0.42), "frame", black, bevel=0.012)
        if not far:
            p.slab(place((-x + 0.012, mid, 0.56)), (0.02, 0.14, 0.05), "zinc", steel, bevel=0)
    for side in (-1, 1):
        for y in spots[1:]:
            if far:
                continue
            fan = [math.pi * k / 6 for k in range(7)]
            rows = [[(side * (x - r), y + 0.56 * math.cos(a), WHEEL + 0.56 * math.sin(a)) for a in fan] for r in (0.02, 0.34)]
            fx, fy, fw, fh = cells["gasket"]
            p.grid(rows, [[(fx + 10 + k * 30, fy + 2 + 20 * r) for k in range(7)] for r in range(2)], (1.2, 1.2, 1.2), flip=side > 0)
        flap = facing(2, end - 0.10, 0.42) @ Matrix.Translation((side * (x - 0.26), 0, 0))
        p.slab(flap, (0.44, 0.44, 0.02), "gasket", (1.3, 1.3, 1.3), bevel=0)
        lamp = facing(2, end - 0.03, 0.83) @ Matrix.Translation((side * (x - 0.24), 0, 0))
        p.slab(lamp, (0.36, 0.13, 0.06), "frame", black, bevel=0.006)
        p.rect(lamp @ Matrix.Translation((side * 0.07, 0, 0.0315)), (0.19, 0.10), cells["tail"], WHITE)
        p.rect(lamp @ Matrix.Translation((-side * 0.09, 0, 0.0315)), (0.12, 0.10), cells["amber"], WHITE)
    p.bar(facing(2, end - 0.06, 0.56), (w - 0.20, 0.10, 0.08), "frame", (0.5, 0.5, 0.5), bevel=0.008)
    if not far:
        y = -long / 2 + CAB + 0.03
        p.tube([(-x + 0.20, y, 0.75), (-x + 0.20, y, h - 0.35), (-x + 0.20, y + 0.03, h - 0.05)], 0.055, "rust", (0.9, 0.9, 0.9), sides=8)
        p.tube([(-x + 0.20, y, 1.25), (-x + 0.20, y, 1.95)], 0.085, "zinc", steel, sides=8)


def cover(p, cells, size, far):
    """짐칸의 천 덮개: 쇠 살 사이로 처지고, 아랫단이 울고, 뒤는 끈으로 여민 자락 둘."""
    w, h, long = size
    seed = long * 3.3
    x = w / 2 - 0.004
    y0, y1 = -long / 2 + CAB + GAP + 0.015, long / 2 - 0.012
    base = FLOOR + 0.36
    hoops = max(round((y1 - y0) / 0.72), 2)
    across = [(-x, base), (-x, base + 0.45), (-x, h - 0.34), (-x * 0.94, h - 0.12), (-x * 0.70, h - 0.02), (0, h), (x * 0.70, h - 0.02), (x * 0.94, h - 0.12), (x, h - 0.34), (x, base + 0.45), (x, base)]
    if far:
        across = [across[k] for k in (0, 2, 4, 6, 8, 10)]
    steps = 1 if far else hoops * 4
    tx, ty, tw, th = cells["tarp"]
    rows, flat = [], []
    for k in range(steps + 1):
        v = k / steps
        between = math.sin(math.pi * v * hoops) ** 2
        line, spots, run = [], [], 0.0
        for j, (px, pz) in enumerate(across):
            if j:
                run += math.dist(across[j - 1], across[j])
            away = Vector((px, 0, pz - (h + base) / 2)).normalized()
            sag = 0.0 if far else between * (0.050 if 2 < j < 8 else 0.026) + 0.014 * noise.noise(Vector((px * 2, v * long * 1.7, pz * 2 + seed)))
            q = Vector((px, y0 + (y1 - y0) * v, pz)) - away * max(sag, 0.0)
            if pz == base and not far:
                q.z += 0.018 * math.sin(v * hoops * math.pi * 2 + seed)
            line.append(q)
            spots.append((tx + 1 + (tw - 2) * (1 - abs((v * (y1 - y0) / 1.0) % 2 - 1)), ty + 1 + (th - 2) * (1 - abs((run / 1.05) % 2 - 1))))
        rows.append(line)
        flat.append(spots)
    p.grid(rows, flat, WHITE)
    for end, sign in ((y1, 1), (y0, -1)):  # 뒤와 앞을 막은 자락
        # 자락의 옆선은 옆 덮개의 끝(across)과 같은 점을 지난다.
        levels = [(base, 1.0), (h - 0.34, 1.0), (h - 0.12, 0.94), (h - 0.02, 0.70)] if far else \
            [(base, 1.0), (base + 0.45, 1.0), (h - 0.34, 1.0), (h - 0.12, 0.94), (h - 0.02, 0.70), (h - 0.004, 0.12)]
        cols, lines = 1 if far else 8, len(levels) - 1
        grid, look = [], []
        for r in range(lines + 1):
            line, spots = [], []
            for c in range(cols + 1):
                z, share = levels[r]
                u, v = c / cols * 2 - 1, (z - base) / (h - base)
                wide = x * share
                fold = 0.0 if far or sign < 0 else 0.016 * math.sin(u * 19 + seed) * (1 - v * 0.6) + 0.02 * math.exp(-(u / 0.06) ** 2)
                line.append((u * wide, end - sign * (0.012 - fold * (1 - abs(u) ** 6)), z))
                spots.append((tx + 1 + (tw - 2) * (1 - abs((u + 1) % 2 - 1) if cols > 1 else (c * 0.9)), ty + 1 + (th - 2) * (1 - v)))
            grid.append(line)
            look.append(spots)
        p.grid(grid, look, (0.90, 0.90, 0.90), flip=sign > 0)
    if far:
        return
    for k in range(hoops + 1):  # 살 위를 덮은 띠와 아랫단을 묶은 밧줄
        y = y0 + (y1 - y0) * k / hoops
        for side in (-1, 1):
            p.tube([(side * (x + 0.004), y, base + 0.02), (side * (x + 0.012), y + 0.05, base - 0.10), (side * (x + 0.010), y + 0.02, base - 0.20)], 0.007, "rope", WHITE, sides=3)


def wheels(prop, size, tyre, steel, dark, far):
    """바퀴(kit 꾸러미의 Prop). 뒷바퀴는 겹바퀴라 두껍고 바퀴살이 깊이 물려 있다."""
    w, _, long = size
    r = WHEEL
    for index, y in enumerate(wheel_spots(size)):
        rear = index > 0
        for side in (-1, 1):
            wide = 0.46 if rear else 0.28
            deep = 0.13 if rear else 0.03
            turn = (0, side * math.pi / 2, 0)
            at = (side * (w / 2 - 0.03 - wide), y, r)
            profile = [(r - 0.05, 0.0), (r, 0.05), (r, wide - 0.05), (r - 0.045, wide - 0.008), (0.30, wide), (0.275, wide - 0.02), (0.255, wide - deep), (0.13, wide - deep + 0.02), (0.12, wide - deep + 0.08), (0.0, wide - deep + 0.085)]
            colors = [tyre, tyre, tyre, tyre, steel, steel, steel, dark, dark]
            strips = ["plain", "rubber", "plain", "plain", "plain", "plain", "plain", "plain", "plain"]
            if far:
                keep = (1, 2, 4, 6, 9)
                profile = [profile[k] for k in keep]
                colors, strips = [tyre, tyre, steel, steel], ["rubber", "plain", "plain", "plain"]
            prop.lathe(at, profile, colors, strips, turn=turn, sides=15)
            if far:
                continue
            for k in range(6):
                a = 2 * math.pi * k / 6
                bolt = (at[0] + side * (wide - deep + 0.02), y + 0.185 * math.cos(a), r + 0.185 * math.sin(a))
                prop.box(bolt, (0.026, 0.030, 0.030), dark, bevel=0)
