"""build_goods.py가 내보내는 장터의 모델: 과일 궤짝, 양탄자 더미, 곡물 자루, 항아리 무리, 좌판(천을 두른 탁자)과 벽걸이.
좌판은 compound.gd의 좌판 상자(3 x 1.1 x 1.2 m)를 꽉 채운다. 좌표와 먼 모습은 propkit.py와 같다."""
import math
import os
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

from build_goods import APPLE, CRATE, DATE, LEMON, LIME, ORANGE, WHITE
from goods_layout import CELLS
from propkit import Piece, facing, place
from yard_models import kept

STALL = (3.0, 1.1, 1.2)
FOLDER = ""


def goods(name, far):
    p = Piece(name + ("_far" if far else ""), CELLS, density=400.0, far=far)
    p.smooth = 60
    return p


def jitter(color, amount=0.08):
    k = 1 + random.uniform(-amount, amount)
    return tuple(min(c * k, 1.0) for c in color)


# --- 과일 궤짝 -------------------------------------------------------------------------------------------

def fruit(p, frame, paint, far, size=CRATE):
    """구운 그림 셋으로 지은 과일 궤짝: 옆판 넷과, 원본의 높이를 따라 솟은 과일 더미."""
    long, deep, rim, peak = size
    heights = np.load(kept(FOLDER, "fruit_height.npy"))
    _, _, h_rim, h_peak = np.load(kept(FOLDER, "fruit_size.npy"))
    step = 4 if far else 2
    rows = list(range(0, heights.shape[0], step))
    cols = list(range(0, heights.shape[1], 5 if far else step))
    x, y, w, h = CELLS["fruit_top"]
    grid, flat = [], []
    for r in rows:
        line, spots = [], []
        for c in cols:
            u, v = c / (heights.shape[1] - 1), r / (heights.shape[0] - 1)
            rise = heights[r, c]
            edge = r in (0, rows[-1]) or c in (0, cols[-1])
            z = rim if edge else rim * 0.86 + (peak - rim * 0.86) * max(min((rise - h_rim * 0.80) / (h_peak - h_rim * 0.80), 1.0), 0.0)
            line.append(frame @ Vector(((u - 0.5) * long, (v - 0.5) * deep, z)))
            spots.append((x + 1 + (w - 2) * u, y + 1 + (h - 2) * (1 - v)))
        grid.append(line)
        flat.append(spots)
    p.grid(grid, flat, paint)
    for side in range(4):
        span, out = (long, deep) if side % 2 == 0 else (deep, long)
        cell = CELLS["fruit_long" if side % 2 == 0 else "fruit_short"]
        p.rect(frame @ facing(side, out / 2, rim / 2), (span, rim), cell, paint, flip=side > 1)


# --- 천 ----------------------------------------------------------------------------------------------------

def skirt(p, plane, long, tall, cell, far, seed, ripple=0.028, color=WHITE, turn=1.0):
    """위에서 늘어뜨린 천: 아래로 갈수록 주름이 깊어지고 밑단이 물결친다."""
    cols, rows = (4, 1) if far else (max(int(long / 0.115), 6), 4)
    x, y, w, h = CELLS[cell]
    grid, flat = [], []
    for r in range(rows + 1):
        v = r / rows
        line, spots = [], []
        for c in range(cols + 1):
            u = c / cols
            wave = math.sin(u * long * 15 + seed + 1.2 * math.sin(u * 7 + seed)) * 0.7 + noise.noise(Vector((u * long * 3, v * 1.5, seed))) * 0.8
            out = ripple * (0.15 + 0.85 * v) * wave if not far else 0.0
            hem = -0.012 * math.sin(u * long * 7 + seed) * v
            line.append(plane @ Vector(((u - 0.5) * long, tall * (0.5 - v) + hem, out - ripple * 0.7 * v)))
            # 긴 쪽은 무늬를 접어 되풀이한다: 늘이면 마름모가 납작해진다.
            spots.append((x + 2 + (w - 4) * (1 - abs((u * turn) % 2 - 1)), y + 2 + (h - 4) * v))
        grid.append(line)
        flat.append(spots)
    p.grid(grid, flat, color, flip=True)


# --- 자루와 항아리 -------------------------------------------------------------------------------------------

def lathe(p, frame, profile, cell, color, sides, squash=0.0, seed=0.0, wraps=2.0):
    """회전체에 천이나 흙의 결을 입힌다. squash가 있으면 자루처럼 울퉁불퉁하다."""
    x, y, w, h = CELLS[cell]
    total = sum(math.dist(a, b) for a, b in zip(profile, profile[1:]))
    grid, flat, run = [], [], 0.0
    for index, (radius, z) in enumerate(profile):
        if index:
            run += math.dist(profile[index - 1], profile[index])
        line, spots = [], []
        for k in range(sides + 1):
            a = 2 * math.pi * k / sides
            way = Vector((math.cos(a), math.sin(a), 0))
            bump = noise.noise(Vector((way.x * 1.6 + seed, way.y * 1.6, z * 5 + seed))) * squash
            line.append(frame @ (way * max(radius + bump, 0.002) + Vector((0, 0, z))))
            share = k / sides * wraps
            share = 1 - abs(share % 2 - 1)
            spots.append((x + 2 + (w - 4) * share, y + 2 + (h - 4) * (1 - run / total)))
        grid.append(line)
        flat.append(spots)
    p.grid(grid, flat, color)


def disc(p, frame, radius, z, cell, sides, peak=0.0):
    x, y, w, h = CELLS[cell]
    ring = [frame @ Vector((radius * math.cos(2 * math.pi * k / sides), radius * math.sin(2 * math.pi * k / sides), z)) for k in range(sides)]
    spot = [(x + w / 2 + (h / 2 - 2) * math.cos(2 * math.pi * k / sides), y + h / 2 - (h / 2 - 2) * math.sin(2 * math.pi * k / sides)) for k in range(sides)]
    top = frame @ Vector((0, 0, z + peak))
    for k in range(sides):
        n = (k + 1) % sides
        p.face([ring[k], ring[n], top], [spot[k], spot[n], (x + w / 2, y + h / 2)], WHITE)


def open_sack(p, frame, tall, radius, fill, seed, far):
    sides = 5 if far else 12
    r = radius
    # 꽉 찬 자루: 옆이 거의 곧고, 바닥이 퍼지고, 접어 내린 테가 두툼하다. 서로 눌려 둥글지 않다.
    profile = [(r * 0.96, 0.0), (r * 1.07, tall * 0.10), (r * 1.05, tall * 0.34), (r * 1.00, tall * 0.62), (r * 0.97, tall * 0.80)]
    if far:
        # 먼 자루는 몸통과 곡식뿐이다. 접은 테는 가까이서만 짓는다.
        lathe(p, frame, [(r * 1.05, 0.0), (r * 1.06, tall * 0.85), (r * 1.0, tall)], "sack", jitter(WHITE, 0.14), sides, 0.03, seed)
        disc(p, frame, r, tall * 0.99, fill, sides, tall * 0.03)
        return
    lathe(p, frame, profile, "sack", jitter(WHITE, 0.14), sides, 0.052, seed)
    rim = [(r * 0.97, tall * 0.78), (r * 1.12, tall * 0.80), (r * 1.14, tall * 0.90), (r * 1.06, tall * 0.985), (r * 0.93, tall), (r * 0.86, tall * 0.93)]
    lathe(p, frame, rim, "sack_side", jitter((0.97, 0.95, 0.92), 0.12), sides, 0.036, seed)
    disc(p, frame, r * 0.90, tall * 0.925, fill, sides, tall * 0.10)


def tied_sack(p, frame, long, radius, seed, far):
    """누운 자루: 양 끝이 묶여 오므라든다(로컬 z가 길이)."""
    sides = 6 if far else 11
    r = radius
    profile = [(0.012, 0.0), (r * 0.42, long * 0.05), (r * 0.86, long * 0.16), (r, long * 0.36), (r * 1.02, long * 0.60), (r * 0.88, long * 0.80), (r * 0.40, long * 0.92),
               (r * 0.20, long * 0.95), (r * 0.34, long * 1.0)]
    if far:
        profile = [profile[0], profile[2], profile[5], profile[7]]
    lathe(p, frame, profile, "sack", jitter(WHITE), sides, 0.026, seed)


def sacks(far):
    """벽가의 곡물 자루: 앞에 연 자루 둘, 뒤에 묶은 자루 셋. 뒤(+Y)가 벽이다."""
    random.seed(8)
    p = goods("sacks", far)
    open_sack(p, place((-0.24, -0.285, 0)), 0.52, 0.180, "wheat", 1.0, far)
    open_sack(p, place((0.22, -0.300, 0)), 0.46, 0.172, "beans", 5.0, far)
    for at, yaw, seed in (((-0.52, -0.14, 0.125), 0.03, 2.0), ((0.05, -0.14, 0.125), -0.04, 7.0), ((-0.22, -0.13, 0.345), 0.05, 4.0)):
        tied_sack(p, place(at, z=yaw) @ Matrix.Rotation(math.pi / 2, 4, "Y") @ Matrix.Diagonal((0.86, 1.0, 1.0, 1.0)), 0.66, 0.135, seed, far)
    return p


JAR = [(0.30, 0.0), (0.44, 0.10), (0.92, 0.55), (1.0, 0.95), (0.90, 1.35), (0.52, 1.72), (0.42, 1.82), (0.44, 1.98), (0.60, 2.08), (0.56, 2.12), (0.38, 2.02)]
BOWL = [(0.35, 0.0), (0.42, 0.06), (0.85, 0.36), (1.0, 0.62), (0.96, 0.64), (0.75, 0.36), (0.05, 0.12)]


def jar(p, frame, radius, seed, far, paint=WHITE, shape=JAR, cell="clay"):
    profile = [(r * radius, z * radius) for r, z in shape]
    if far:
        profile = [profile[k] for k in (0, 2, 3, 5, 8)] if shape is JAR else [profile[k] for k in (0, 3, 6)]
    lathe(p, frame, profile, cell, jitter(paint), 5 if far else 12, 0.004, seed)


def pots(far):
    """벽가의 항아리 무리: 큰 것 셋과 대접, 구리 주전자."""
    random.seed(12)
    p = goods("pots", far)
    jar(p, place((-0.30, -0.24, 0)), 0.215, 1.0, far)
    jar(p, place((0.16, -0.27, 0)), 0.165, 3.0, far, (0.92, 0.84, 0.76))
    jar(p, place((0.46, -0.20, 0)), 0.125, 5.0, far, (0.86, 0.72, 0.62))
    jar(p, place((-0.02, -0.42, 0)), 0.10, 6.0, far, (0.80, 0.70, 0.62), BOWL)
    jar(p, place((-0.02, -0.42, 0.045)), 0.095, 7.0, far, (1.0, 0.9, 0.8), BOWL)
    if not far:
        jar(p, place((0.40, -0.42, 0)), 0.085, 8.0, far, WHITE, JAR, "copper")
    return p


# --- 양탄자 -----------------------------------------------------------------------------------------------

def rugs(p, frame, size, far):
    """구운 양탄자 더미를 크기(길이, 높이, 깊이)에 맞춘다."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=kept(FOLDER, "rugs_low.glb"))
    low = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
    low.data.transform(low.matrix_world)
    if far:
        bpy.context.view_layer.objects.active = low
        fewer = low.modifiers.new("fewer", "DECIMATE")
        fewer.ratio = 0.16
        bpy.ops.object.modifier_apply(modifier="fewer")
    pts = np.array([v.co for v in low.data.vertices])
    lo, hi = pts.min(0), pts.max(0)
    scale = (size[0] / (hi[0] - lo[0]), size[2] / (hi[1] - lo[1]), size[1] / (hi[2] - lo[2]))
    x, y, w, h = CELLS["rugs"]
    layer = low.data.uv_layers[0].data
    for poly in low.data.polygons:
        points = [frame @ Vector(((pts[i][0] - (lo[0] + hi[0]) / 2) * scale[0], (pts[i][1] - (lo[1] + hi[1]) / 2) * scale[1], (pts[i][2] - lo[2]) * scale[2])) for i in poly.vertices]
        p.face(points, [(x + w * layer[i].uv[0], y + h * (1 - layer[i].uv[1])) for i in poly.loop_indices], WHITE)
    bpy.data.objects.remove(low, do_unlink=True)


# --- 좌판 -------------------------------------------------------------------------------------------------

def table(p, cloth, far, seed):
    """탁자: 나무 상판과 다리, 바닥까지 늘어뜨린 천. 상판의 높이를 돌려준다."""
    long, high, deep = STALL
    deck = 0.74
    if far:
        p.rect(place((0, 0, deck)), (long - 0.02, deep - 0.02), CELLS["wood"], (0.9, 0.86, 0.8))
    else:
        for k in range(6):
            y = (k - 2.5) * deep / 6
            p.bar(place((0, y, deck - 0.018), x=-math.pi / 2), (long - 0.01, 0.036, deep / 6 - 0.012), "wood", jitter((0.95, 0.90, 0.84)), bevel=0.004, skip=("bottom",))
    for side in range(4):
        span, out = (long, deep) if side % 2 == 0 else (deep, long)
        skirt(p, facing(side, out / 2 - 0.012, deck * 0.5 + 0.005), span - 0.02, deck - 0.03, cloth, far, seed + side * 2.1, turn=2.0 if side % 2 == 0 else 0.8)
        if not far:  # 천을 누른 각목
            p.bar(facing(side, out / 2 - 0.008, deck - 0.02), (span - 0.004, 0.045, 0.022), "wood", (0.82, 0.76, 0.70), bevel=0.004, skip=("back",))
    return deck


def stall(kind, far):
    """장터의 좌판. kind a 과일, b 곡물과 향신료, c 양탄자와 그릇."""
    random.seed("abc".index(kind) + 30)
    p = goods("stall_" + kind, far)
    long, high, deep = STALL
    deck = table(p, "kilim_" + kind, far, "abc".index(kind) * 3.0)
    if kind == "a":
        paints = [ORANGE, LEMON, APPLE, ORANGE, LIME, APPLE, DATE, LEMON]
        for k in range(8):
            at = ((k % 4 - 1.5) * 0.745, (k // 4 - 0.5) * 0.585, deck + 0.012)
            lift = 0.03 if k // 4 else 0.0
            fruit(p, place((at[0], at[1], at[2] + lift), z=random.uniform(-0.03, 0.03) + (math.pi if k % 3 == 0 else 0)), jitter(paints[k]), far)
    elif kind == "b":
        fills = ["wheat", "beans", "spice", "dates", "spice", "wheat"]
        for k in range(12):
            at = ((k % 6 - 2.5) * 0.485, (k // 6 - 0.5) * 0.56, deck)
            open_sack(p, place((at[0] + random.uniform(-0.015, 0.015), at[1], at[2])), random.uniform(0.31, 0.36), 0.215, fills[(k * 5 + k // 6) % 6], k * 1.7, far)
        if not far:  # 저울 접시와 국자
            jar(p, place((0.22, -0.52, deck)), 0.07, 2.0, far, WHITE, BOWL, "copper")
    else:
        rugs(p, place((-0.88, 0.02, deck)), (1.14, 0.42, 0.98), far)
        rugs(p, place((0.32, 0.10, deck), z=math.pi / 2), (0.96, 0.40, 1.02), far)
        jar(p, place((1.06, 0.30, deck)), 0.165, 2.0, far)
        jar(p, place((1.30, -0.02, deck)), 0.115, 4.0, far, (0.9, 0.8, 0.7))
        jar(p, place((1.02, -0.20, deck)), 0.15, 5.0, far, WHITE, JAR, "copper")
        for k in range(1 if far else 3):
            jar(p, place((1.24, -0.40, deck + k * 0.035)), 0.14, 6.0 + k, far, (0.95, 0.85, 0.75), BOWL)
    return p


def wall_rug(kind, far):
    """벽에 건 양탄자: 나무 봉에 걸려 조금 처지고 밑에 술이 달렸다. 뒤(+Y)가 벽이고 원점은 가운데다."""
    p = goods("wall_rug_" + kind, far)
    plane = facing(0, 0.034, 0.0)
    cols, rows = (3, 3) if far else (12, 12)
    x, y, w, h = CELLS["kilim_" + kind]
    wide, tall = 1.5, 2.1
    grid, flat = [], []
    for r in range(rows + 1):
        v = r / rows
        line, spots = [], []
        for c in range(cols + 1):
            u = c / cols
            sag = 0.035 * (abs(math.sin(u * math.pi * 3)) - 1) * (1 - v) ** 3
            out = 0.020 * math.sin(u * 14 + "abc".index(kind)) * (0.3 + 0.7 * v) + 0.012 * noise.noise(Vector((u * 5, v * 5, 3)))
            line.append(plane @ Vector(((u - 0.5) * wide, tall * (0.5 - v) + sag, max(out, -0.028))))
            spots.append((x + 2 + (w - 4) * (1 - v), y + 2 + (h - 4) * (1 - u)))
        grid.append(line)
        flat.append(spots)
    p.grid(grid, flat, WHITE, flip=True)
    p.tube([(-wide * 0.56, -0.05, tall / 2 + 0.012), (wide * 0.56, -0.05, tall / 2 + 0.012)], 0.020, "wood", (0.8, 0.7, 0.6), sides=7)
    p.rect(plane @ Matrix.Translation((0, -tall / 2 - 0.035, 0.0)), (wide * 0.98, 0.075), CELLS["fringe"], (0.95, 0.92, 0.85))
    return p


def build(folder):
    global FOLDER
    FOLDER = folder
    for far in (False, True):
        for kind in "abc":
            stall(kind, far).finish(reach=0.6)
            wall_rug(kind, far).finish(ground=False, reach=0.5)
        sacks(far).finish(reach=0.5)
        pots(far).finish(reach=0.5)
        for name, paint in (("fruit_a", ORANGE), ("fruit_b", APPLE), ("fruit_c", LEMON)):
            p = goods(name, far)
            fruit(p, place((0, -0.27, 0)), paint, far, (0.70, 0.52, 0.24, 0.36))
            p.finish(reach=0.5)
