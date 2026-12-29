"""build_yard.py가 내보내는 게임 모델: 방호벽 둘, 모래주머니 벽, 방수포 짐, 트럭의 덮개, 잔해, 탄약 상자. 이름과 크기는
game/world/crates.gd의 표와 맞는다. 좌표와 먼 모습은 propkit.py와 같다."""
import math
import os
import random

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

import sculpt_barrier
import truck_models
from propkit import Piece, facing, place, turned
from yard_layout import BARRIER_DENSITY, CELLS

WHITE = (1.0, 1.0, 1.0)
SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "varco")


def kept(folder, name):
    """구운 폴더의 파일. 거기에 없으면(VARCO 3D 원본에서 나온 것) 저장소에 남긴 것을 쓴다."""
    path = os.path.join(folder, name)
    return path if os.path.exists(path) else os.path.join(SOURCE, name)


PROFILE = sculpt_barrier.PROFILE
LONG = sculpt_barrier.LONG


def yard(name, far, density=341.0):
    return Piece(name + ("_far" if far else ""), CELLS, density=density, far=far)


# --- 콘크리트 방호벽 ---------------------------------------------------------------------------------------

def spread():
    spots = [0.0]
    for a, b in zip(PROFILE, PROFILE[1:]):
        spots.append(spots[-1] + math.dist(a, b))
    return spots


def barrier(style, far):
    """앞뒤가 같은 그림을 쓰는 방호벽. 구운 노멀은 마디마다 평평한 단면을 바탕으로 하므로 모델도 그렇게 각진다.
    모습 b는 그림을 뒤집고 들어 올리는 고리가 없다."""
    p = yard(f"barrier_300_100_60_{'ab'[style]}", far)
    p.smooth = 1
    spots = spread()
    whole = spots[-1] + PROFILE[-1][0] * 2
    x0, y0, w, h = CELLS["barrier"]
    columns = [-1.5, 1.5] if far else [-1.5, -0.75, 0.0, 0.75, 1.5]
    chain = list(zip(PROFILE, spots))
    if far:
        chain = [chain[k] for k in (0, 1, 3, 5, 6)]

    def u_of(x):
        return x0 + w * ((x if style == 0 else -x) / LONG + 0.5)
    for side in (-1, 1):
        rows, pixels = [], []
        for (deep, level), along in chain:
            rows.append([(x, side * deep, level) for x in columns])
            pixels.append([(u_of(-side * x), y0 + h * (1.0 - along / whole)) for x in columns])
        p.grid(rows, pixels, WHITE, flip=side > 0)
    top = PROFILE[-1][0]
    rows = [[(x, side * top, 1.0) for x in columns] for side in (-1, 1)]
    pixels = [[(u_of(x), y0 + h * (1.0 - share)) for x in columns] for share in (spots[-1] / whole, 1.0)]
    p.grid(rows, pixels, WHITE)
    ex, ey, ew, eh = CELLS["barrier_end"]
    outline = [point for point, _ in chain]
    for sign in (-1, 1):
        ring = [(sign * 1.5, d, z) for d, z in outline] + [(sign * 1.5, -d, z) for d, z in reversed(outline)]
        flat = [(ex + ew * (y * sign / 0.601 + 0.5), ey + eh * (1.0 - z)) for _, y, z in ring]
        if sign < 0:
            ring, flat = ring[::-1], flat[::-1]
        p.face(ring, flat, WHITE)
    if not far and style == 0:
        for x in (-0.75, 0.75):
            ring = [(x + 0.055 * math.cos(a), 0, 0.985 + 0.05 * math.sin(a)) for a in [math.pi * k / 6 for k in range(7)]]
            p.tube(ring, 0.009, "rebar", WHITE, sides=5, caps=False)
    return p


# --- 모래주머니 벽 ----------------------------------------------------------------------------------------

def sandbags(folder, far):
    """3 x 1 x 0.6 m를 채우는 모래주머니 벽. 주머니는 벽돌처럼 엇갈리고 저마다 눌린 모양과 색이 다르다."""
    random.seed(11)
    p = yard("barrier_300_100_60_c", far)
    p.smooth = 80
    shapes = [np.load(os.path.join(folder, f"bag_{k}.npy")) for k in range(3)]
    courses = 7
    tall = 1.0 / courses
    for side in (-1, 1):
        for course in range(courses):
            row(p, shapes, side, 3.0, 0.30, course, tall, far)
    for end in (-1, 1):
        for course in range(courses):
            cap(p, shapes, end, course, tall, far)
    top(p, shapes, courses, tall, far)
    return p


def stained(course):
    k = random.uniform(0.84, 1.04) * (0.80 + 0.03 * course)
    return tuple(min(c * k, 1.0) for c in random.choice(((1, 0.99, 0.96), (0.95, 0.97, 0.99), (1.0, 0.95, 0.88))))


def pillow(p, frame, shape, long, tall, cell, color, far, depth=0.085):
    """볼록한 주머니의 앞면(로컬 x 길이, y 높이, z 바깥)."""
    x, y, w, h = CELLS[cell]
    flip = random.random() < 0.5
    cols, rows = ([0, 6], [0, 4]) if far else ([0, 1, 3, 5, 6], [0, 1, 3, 4])
    deepest = shape.max()
    points, pixels = [], []
    for r in rows:
        line, flat = [], []
        for c in cols:
            u, v = c / 6 - 0.5, r / 4 - 0.5
            bulge = (shape[r, 6 - c if flip else c] / deepest) if deepest > 0 else 1.0
            inside = 0 < c < 6 and 0 < r < 4
            out = -depth * (1.0 - min(max(bulge, 0.0), 1.0)) if inside else (-depth * 0.3 if far else -depth)
            line.append(frame @ Vector((u * long, v * tall, out)))
            s = (-u if flip else u) + 0.5
            flat.append((x + 2 + (w - 4) * s, y + 1 + (h - 2) * (0.5 - v)))
        points.append(line)
        pixels.append(flat)
    p.grid(points, pixels, color)


def row(p, shapes, side, long, out, course, tall, far):
    count = 5 if course % 2 == 0 else 6
    wide = long / 5
    at = -long / 2
    for k in range(count):
        size = wide if course % 2 == 0 or 0 < k < count - 1 else wide / 2
        frame = facing(0 if side < 0 else 2, out - random.uniform(0.0, 0.018), tall * (course + 0.5)) @ place((at + size / 2, random.uniform(-0.004, 0.004), 0), z=random.uniform(-0.035, 0.035))
        pick = random.randrange(3)
        pillow(p, frame, shapes[pick], size * 1.05, tall * 1.16, f"bag_{pick}", stained(course), far)
        at += size


def cap(p, shapes, end, course, tall, far):
    count = 1 if course % 2 == 0 else 2
    for k in range(count):
        at = 0.0 if count == 1 else (k - 0.5) * 0.30
        frame = facing(1 if end > 0 else 3, 1.5 - random.uniform(0, 0.012), tall * (course + 0.5)) @ place((at, 0, 0), z=random.uniform(-0.03, 0.03))
        pick = random.randrange(3)
        pillow(p, frame, shapes[pick], 0.60 / count * 1.04, tall * 1.16, f"bag_{pick}", stained(course), far)


def top(p, shapes, courses, tall, far):
    for k in range(10):
        x, y = (k // 2 - 2) * 0.60, (k % 2 - 0.5) * 0.30
        frame = place((x, y, 0.998 - random.uniform(0, 0.012)), z=random.uniform(-0.05, 0.05))
        pick = random.randrange(3)
        pillow(p, frame, shapes[pick], 0.62, 0.325, f"bag_{pick}", stained(courses), far, depth=0.055)


def low_bags(folder, far):
    """벽에 붙여 쌓은 낮은 모래주머니(1.8 x 0.56 x 0.32 m). 뒤(+Y)가 벽이다."""
    random.seed(17)
    p = yard("sandbags_low", far)
    p.smooth = 80
    shapes = [np.load(os.path.join(folder, f"bag_{k}.npy")) for k in range(3)]
    courses, tall, long = 4, 0.14, 1.8
    for course in range(courses):
        count = 3 if course % 2 == 0 else 4
        at = -long / 2
        for k in range(count):
            size = 0.6 if course % 2 == 0 or 0 < k < count - 1 else 0.3
            pick = random.randrange(3)
            frame = facing(0, 0.32 - random.uniform(0, 0.02), tall * (course + 0.5)) @ place((at + size / 2, random.uniform(-0.005, 0.005), 0), z=random.uniform(-0.05, 0.05))
            pillow(p, frame, shapes[pick], size * 1.05, tall * 1.18, f"bag_{pick}", stained(course), far)
            at += size
        for end in (-1, 1):
            pick = random.randrange(3)
            frame = facing(1 if end > 0 else 3, long / 2 - random.uniform(0, 0.02), tall * (course + 0.5)) @ place((-end * 0.16, 0, 0), z=random.uniform(-0.04, 0.04))
            pillow(p, frame, shapes[pick], 0.33, tall * 1.16, f"bag_{pick}", stained(course), far)
    for k in range(3):
        pick = random.randrange(3)
        frame = place(((k - 1) * 0.60, -0.16, courses * tall - random.uniform(0, 0.012)), z=random.uniform(-0.06, 0.06))
        pillow(p, frame, shapes[pick], 0.62, 0.34, f"bag_{pick}", stained(courses + 1), far, depth=0.055)
    return p


# --- 방수포를 씌운 짐 --------------------------------------------------------------------------------------

def drape(size, seed):
    """상자 몇 개 위에 천을 떨어뜨린 시뮬레이션. 겉이 충돌 상자를 넘지 않게 다듬는다."""
    random.seed(seed)
    sx, h, sz = size
    blocks = []
    layout = [((-0.25, 0.0), (0.48, 0.96), 0.93), ((0.26, 0.22), (0.44, 0.50), 0.90), ((0.24, -0.26), (0.46, 0.44), 0.83)]
    for (cx, cy), (bx, by), tall in layout:
        bpy.ops.mesh.primitive_cube_add(size=1, location=(cx * sx, cy * sz, tall * h / 2))
        block = bpy.context.object
        block.scale = (bx * sx, by * sz, tall * h)
        block.modifiers.new("hit", "COLLISION")
        block.collision.thickness_outer = 0.012
        blocks.append(block)
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0))
    floor = bpy.context.object
    floor.scale = (8, 8, 1)
    floor.modifiers.new("hit", "COLLISION")
    blocks.append(floor)
    over = h * 1.02
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=64, y_subdivisions=64, size=1, location=(0, 0, h + 0.05))
    cloth = bpy.context.object
    cloth.scale = (sx + over * 2, sz + over * 2, 1)
    bpy.ops.object.transform_apply(scale=True, location=True)
    mod = cloth.modifiers.new("cloth", "CLOTH")
    mod.settings.quality = 7
    mod.settings.mass = 0.5
    mod.settings.tension_stiffness = mod.settings.compression_stiffness = 30
    mod.settings.bending_stiffness = 1.6
    mod.collision_settings.distance_min = 0.012
    mod.collision_settings.use_self_collision = False
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, 60
    mod.point_cache.frame_end = 60
    for frame in range(1, 61):
        scene.frame_set(frame)
    bpy.ops.object.select_all(action="DESELECT")
    cloth.select_set(True)
    bpy.context.view_layer.objects.active = cloth
    bpy.ops.object.modifier_apply(modifier="cloth")
    verts = np.array([v.co for v in cloth.data.vertices]).reshape(65, 65, 3)
    for block in (*blocks, cloth):
        bpy.data.objects.remove(block, do_unlink=True)
    # 충돌 상자 밖으로 퍼진 자락은 상자 겉에 바짝 당긴다(묶어 둔 것처럼).
    for axis, half in ((0, sx / 2), (1, sz / 2)):
        over_by = np.abs(verts[..., axis]) - half
        pull = np.where(over_by > 0, np.sign(verts[..., axis]) * (half + 0.03 * np.tanh(over_by / 0.25)), verts[..., axis])
        verts[..., axis] = pull
    verts[..., 2] = np.clip(verts[..., 2], 0.004, h)
    return verts


def tarp(size, name, seed, paint, far):
    p = yard(name, far, density=320.0)
    p.smooth = 75
    key = (size, seed)
    if key not in tarp.cache:
        tarp.cache[key] = drape(size, seed)
    verts = tarp.cache[key]
    step = 8 if far else 2
    rows = verts[::step, ::step]
    x0, y0, w, h = CELLS["tarp"]

    def fold(value, span):
        """무늬를 앞뒤로 접어 이음매 없이 되풀이한다."""
        value = value % (2 * span)
        return span - abs(value - span)
    count = len(rows)
    scale = 0.075 * step * (w / 0.8) / 2
    for r in range(count - 1):
        for c in range(count - 1):
            four = [(r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c)]
            points = [Vector(rows[a][b]) for a, b in four]
            if max(q.z for q in points) < 0.03 or (points[2] - points[0]).cross(points[3] - points[1]).length < 1e-5:
                continue
            flat = [(x0 + 1 + (w - 2) * fold(b * scale / w, 1.0), y0 + 1 + (h - 2) * fold(a * scale / h, 1.0)) for a, b in four]
            p.face(points, flat, paint)
    if far:
        return p
    # 천의 겉을 따라가는 밧줄: 가로 둘, 세로 하나
    sx, tall, sz = size
    side = len(verts)
    for along, share in ((1, 0.36), (1, 0.64), (0, 0.5)):
        index = int(round(share * (side - 1)))
        line = verts[:, index] if along else verts[index, :]
        kept = [Vector(q) for q in line if q[2] > 0.02]
        kept = kept[::3]
        middle = Vector((0, 0, tall * 0.45))
        p.tube([q + (q - middle).normalized() * 0.012 for q in kept], 0.011, "rope", (0.95, 0.92, 0.86), sides=4, caps=False)
    return p


tarp.cache = {}


# --- 잔해와 탄약 상자 --------------------------------------------------------------------------------------

def chunk(p, at, size, seed, color, far):
    """각진 콘크리트 조각: 상자를 비스듬한 면으로 여러 번 잘라 낸다."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    for _ in range(2 if far else 5):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.8, 1))).normalized()
        reach = sum(abs(n[k]) * size[k] / 2 for k in range(3)) * rng.uniform(0.62, 0.86)
        cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=n * reach, plane_no=n, clear_outer=True)
        edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.contextual_create(bm, geom=edges)
    frame = place(at, rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45), rng.uniform(0, 6.28))
    x, y, w, h = CELLS["rubble"]
    for face in bm.faces:
        n = face.normal
        a = n.orthogonal().normalized()
        b = n.cross(a)
        us = [v.co.dot(a) * 330 for v in face.verts]
        vs = [v.co.dot(b) * 330 for v in face.verts]
        wide, tall = max(us) - min(us), max(vs) - min(vs)
        fit = min(1.0, (w - 4) / max(wide, 1), (h - 4) / max(tall, 1))
        ox, oy = rng.uniform(0, max(w - 4 - wide * fit, 0)), rng.uniform(0, max(h - 4 - tall * fit, 0))
        pixels = [(x + 2 + ox + (u - min(us)) * fit, y + 2 + oy + (v - min(vs)) * fit) for u, v in zip(us, vs)]
        p.face([frame @ v.co for v in face.verts], pixels, color)
    bm.free()


def rubble(far):
    """벽가에 무너져 쌓인 콘크리트: 큰 조각, 자갈 더미, 휜 철근. 뒤(+Y)가 벽이다."""
    random.seed(21)
    p = yard("rubble_heap", far)
    p.smooth = 25
    x0, y0, w, h = CELLS["crumbs"]
    cols, rows = (6, 3) if far else (14, 6)
    grid, flat = [], []
    for r in range(rows + 1):
        line, spots = [], []
        for c in range(cols + 1):
            u, v = c / cols * 2 - 1, r / rows
            hill = max(0.0, 1 - u * u) ** 0.8 * (0.25 + 0.75 * v)
            z = 0.24 * hill * (1 + 0.35 * noise.noise(Vector((u * 3, v * 3, 0.5)))) + 0.04 * hill * noise.noise(Vector((u * 9, v * 9, 2)))
            z = 0.0 if r == 0 or c in (0, cols) else max(z, 0.0)
            edge = 0.06 * noise.noise(Vector((u * 4, 7, 1)))
            line.append((u * 0.85, -0.44 * (1 - v) * (0.72 + 0.28 * (1 - u * u)) + edge * (1 - v), z))
            spots.append((x0 + 2 + (w - 4) * (u * 0.5 + 0.5), y0 + 2 + (h - 4) * (1 - v)))
        grid.append(line)
        flat.append(spots)
    p.grid(grid, flat, WHITE)
    chunks = [((-0.30, -0.18, 0.20), (0.42, 0.30, 0.17)), ((0.22, -0.13, 0.24), (0.36, 0.26, 0.20)), ((0.02, -0.33, 0.09), (0.26, 0.20, 0.13)),
              ((0.58, -0.20, 0.08), (0.24, 0.22, 0.12)), ((-0.62, -0.22, 0.07), (0.22, 0.18, 0.12)), ((-0.12, -0.12, 0.36), (0.30, 0.20, 0.12)),
              ((0.40, -0.36, 0.05), (0.14, 0.12, 0.09)), ((-0.42, -0.36, 0.05), (0.13, 0.11, 0.08)), ((0.74, -0.35, 0.03), (0.10, 0.09, 0.06)),
              ((-0.05, -0.42, 0.03), (0.09, 0.08, 0.06)), ((-0.76, -0.36, 0.03), (0.09, 0.09, 0.06)), ((0.20, -0.42, 0.03), (0.08, 0.07, 0.05))]
    for k, (at, size) in enumerate(chunks[:6] if far else chunks):
        shade = random.uniform(0.85, 1.08)
        chunk(p, at, size, 40 + k, (shade, shade * 0.99, shade * 0.97), far)
    for a, b, c in (((-0.36, -0.18, 0.24), (-0.52, -0.20, 0.42), (-0.66, -0.16, 0.48)), ((0.28, -0.12, 0.30), (0.34, -0.16, 0.50), (0.26, -0.22, 0.60)),
                    ((0.18, -0.20, 0.28), (0.10, -0.34, 0.40), (0.12, -0.42, 0.38)), ((-0.20, -0.14, 0.40), (-0.16, -0.12, 0.56), (-0.05, -0.10, 0.62))):
        p.tube([a, b, c], 0.0085, "rebar", WHITE, sides=5)
    # 길로 55 cm 넘게 나오지 않는다(tests/test_look.gd의 REACH).
    bmesh.ops.transform(p.bm, matrix=Matrix.Diagonal((1.0, 0.92, 1.0, 1.0)), verts=p.bm.verts)
    return p


def ammo(far):
    """탄약 상자 셋과 뚜껑 열린 철통: 벽가의 군수품."""
    random.seed(4)
    p = yard("ammo_pile", far, density=400.0)
    green = (0.40, 0.42, 0.30)
    boxes = [((-0.36, -0.20, 0.0), (0.78, 0.36, 0.26), 0.03), ((0.42, -0.21, 0.0), (0.70, 0.36, 0.26), -0.05), ((-0.28, -0.19, 0.26), (0.74, 0.34, 0.24), -0.04)]
    for at, size, yaw in boxes:
        shade = random.uniform(0.85, 1.05)
        paint = tuple(c * shade for c in green)
        base = place(at, z=yaw)
        body = size[2] - 0.035
        p.slab(base @ Matrix.Translation((0, 0, body / 2)), (size[0], size[1], body), "olive", paint, bevel=0.007, skip=("-z",))
        p.slab(base @ Matrix.Translation((0, 0, size[2] - 0.016)), (size[0] + 0.012, size[1] + 0.012, 0.032), "olive", tuple(c * 1.06 for c in paint), bevel=0.006)
        if far:
            continue
        for x in (-size[0] * 0.30, size[0] * 0.30):
            p.slab(base @ Matrix.Translation((x, -size[1] / 2 - 0.004, size[2] - 0.055)), (0.05, 0.012, 0.085), "iron", WHITE, bevel=0.002, skip=("+y",))
            p.slab(base @ Matrix.Translation((x, -size[1] / 2 - 0.002, body / 2 - 0.02)), (0.032, 0.008, body - 0.06), "olive", tuple(c * 0.85 for c in paint), bevel=0.002, skip=("+y",))
        for side in (-1, 1):
            grip = [base @ Vector((side * (size[0] / 2 + 0.004 + 0.022 * math.sin(math.pi * k / 5)), 0.10 * (k / 2.5 - 1), size[2] * 0.62 - 0.03 * math.sin(math.pi * k / 5))) for k in range(6)]
            p.tube(grip, 0.008, "rope", (0.9, 0.88, 0.8), sides=4, caps=False)
    can = place((0.44, -0.20, 0.26), z=0.35)
    p.slab(can @ Matrix.Translation((0, 0, 0.085)), (0.28, 0.14, 0.17), "olive", (0.34, 0.37, 0.27), bevel=0.008, skip=("-z",))
    p.slab(can @ Matrix.Translation((0, 0, 0.180)), (0.29, 0.15, 0.022), "olive", (0.36, 0.39, 0.28), bevel=0.004)
    if not far:
        p.tube([can @ Vector((0.06 * math.cos(a), 0, 0.19 + 0.028 * math.sin(a))) for a in [math.pi * k / 4 for k in range(5)]], 0.006, "iron", WHITE, sides=4, caps=False)
        p.slab(can @ Matrix.Translation((0.146, 0, 0.13)), (0.014, 0.05, 0.10), "iron", WHITE, bevel=0.002)
    return p


def build(folder):
    for far in (False, True):
        for style in range(2):
            barrier(style, far).finish(reach=0.7)
        sandbags(folder, far).finish(reach=0.5)
        low_bags(folder, far).finish(reach=0.5)
        for name, seed, paint in (("crate_200_120_200_d", 3, (0.42, 0.46, 0.36)), ("crate_200_120_200_e", 8, (0.36, 0.45, 0.50))):
            tarp((2.0, 1.2, 2.0), name, seed, paint, far).finish(reach=0.8)
        tarp((2.0, 1.0, 1.4), "tarp_load", 5, (0.46, 0.48, 0.42), far).finish(reach=0.8)
        for size in truck_models.TRUCKS:
            p = yard("truck_cover_" + truck_models.title(size), far)
            p.smooth = 60
            truck_models.cover(p, CELLS, size, far)
            p.finish(reach=0.5, ground=False)
        rubble(far).finish(reach=0.6)
        ammo(far).finish(reach=0.6)
