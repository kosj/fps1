"""Outpost의 바위와 눈을 깎는다: maps/outpost/outpost_ridge.glb (메시 Rock, Snow).

충돌 상자를 바위의 덩어리로 삼아 부피(부호 있는 거리)로 조각한다: 지층의 턱, 갈라져 어긋난 덩이, 떨어져 나간 모서리.
그 위와 담 위에 두께가 있는 눈을 얹고, 바람이 벽 밑에 몰아 놓은 눈더미와 비탈의 눈까지 한 덩어리로 잇는다.
고해상도 모델(수십만 면)을 블렌더에서 줄이고, 고해상도의 구석진 정도와 닳은 모서리를 정점 색에 굽는다.
맵이 반 바퀴 돌려 같으므로 남쪽 절반만 만들고 게임이 두 번 놓는다(maps/outpost/outpost_rocks.gd).

    godot --headless --script res://tools/asset_pipeline/dump_layout.gd -- --map=outpost --out=outpost.json
    python make_ridge.py carve outpost.json <작업 폴더>              numpy, scipy, scikit-image
    python make_ridge.py finish <작업 폴더> maps/outpost/outpost_ridge.glb   bpy 5.x
    python make_ridge.py skirt maps/outpost/outpost_ridge.glb                numpy

정점 색: R 하늘이 보이는 정도, G 닳은 모서리(0.5가 평평함), B 바위 덩이마다 다른 값.
"""

import json
import sys

import numpy as np

CELL = 0.085
LOW = np.array([-29.4, -0.35, -1.6])
HIGH = np.array([29.4, 8.7, 37.5])
WALKED = 2.7
ROCK_FACES, SNOW_FACES = 15000, 12500
CABIN = ((-24.5, 5.5), (-12.7, 18.5))


def smooth(value, low, high):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def field(shape, step, seed):
    """부드러운 값 잡음(-1 ~ 1). step은 칸의 크기(격자 칸 수, 축마다)."""
    from scipy.ndimage import map_coordinates

    rng = np.random.default_rng(seed)
    grid = rng.random([int(n / s) + 4 for n, s in zip(shape, step)]).astype(np.float32) * 2 - 1
    axes = [np.arange(n, dtype=np.float32) / s + 1 for n, s in zip(shape, step)]
    spots = np.meshgrid(*axes, indexing="ij", copy=False)
    return map_coordinates(grid, spots, order=2, output=np.float32, mode="nearest")


def box_distance(axes, center, half, yaw=0.0):
    x, y, z = axes[0] - center[0], axes[1] - center[1], axes[2] - center[2]
    if yaw:
        c, s = np.cos(np.radians(yaw)), np.sin(np.radians(yaw))
        x, z = x * c - z * s, x * s + z * c
    dx, dy, dz = np.abs(x) - half[0], np.abs(y) - half[1], np.abs(z) - half[2]
    out = np.sqrt(np.maximum(dx, 0) ** 2 + np.maximum(dy, 0) ** 2 + np.maximum(dz, 0) ** 2)
    return out + np.minimum(np.maximum(dx, np.maximum(dy, dz)), 0)


def melt(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def window(axes_1d, center, reach):
    """상자 둘레만 셈하기 위한 조각."""
    cuts = []
    for axis in range(3):
        a = np.searchsorted(axes_1d[axis], center[axis] - reach[axis])
        b = np.searchsorted(axes_1d[axis], center[axis] + reach[axis])
        cuts.append(slice(int(a), int(max(b, a + 1))))
    return tuple(cuts)


def carve(layout_path, work):
    from scipy.spatial import cKDTree
    from scipy.ndimage import distance_transform_edt, gaussian_filter, gaussian_filter1d
    from skimage.measure import marching_cubes

    layout = json.load(open(layout_path))
    axes_1d = [np.arange(LOW[i], HIGH[i], CELL, dtype=np.float32) for i in range(3)]
    shape = tuple(len(a) for a in axes_1d)
    plane_shape = (shape[0], shape[2])
    print("grid", shape)
    X, Y, Z = np.meshgrid(*axes_1d, indexing="ij", copy=False, sparse=True)
    near = [b for b in layout["boxes"] if b["at"][2] + b["size"][2] / 2 > LOW[2] + 0.5]
    rocks = [b for b in near if b["kind"] == "rock_unseen"]
    walls = [b for b in near if b["kind"] == "stone" and b["size"][0] < 40 and b["size"][2] < 40]
    ramps = [r for r in layout["ramps"] if r["kind"].startswith("snow")]

    # ---------------------------------------------------------------- 바위
    solid = np.full(shape, 3.0, dtype=np.float32)
    top = np.full(shape, 9.0, dtype=np.float32)
    for index, box in enumerate(rocks):
        at, size = np.array(box["at"]), np.array(box["size"])
        half = size / 2
        crown = at[1] + half[1]
        walked = crown < WALKED
        # 밟는 턱은 윗면이 평평하고, 못 오르는 바위는 어깨가 떨어져 나갔다.
        round_ = 0.10 if walked else 0.22
        cut = window(axes_1d, at, half + 1.2)
        axes = (X[cut[0], :, :], Y[:, cut[1], :], Z[:, :, cut[2]])
        # 밟는 턱의 바위는 눈보다 조금 낮다: 줄인 메시에서도 눈 위로 비치지 않는다.
        core, middle = half.copy(), at.copy()
        if walked:
            core[1] -= 0.035
            middle[1] -= 0.035
        d = box_distance(axes, middle, core - round_) - round_
        if not walked:
            rng = np.random.default_rng(90 + index)
            for _ in range(7):
                way = rng.normal(size=3)
                way[1] = abs(way[1]) * 0.8 + 0.15
                way /= np.linalg.norm(way)
                corner = at + half * np.sign(way)
                deep = rng.uniform(0.10, 0.34) * min(1.0, min(half) * 1.2)
                plane = (axes[0] - corner[0]) * way[0] + (axes[1] - corner[1]) * way[1]
                plane = plane + (axes[2] - corner[2]) * way[2] + deep
                d = np.maximum(d, plane)
        solid[cut] = melt(solid[cut], d.astype(np.float32), 0.09)
        if walked:
            top[cut] = np.minimum(top[cut], np.abs(axes[1] - crown))
    for ramp in ramps:
        solid = np.minimum(solid, wedge(ramp, X, Y, Z, 0.16))
    skin = np.argwhere(np.abs(solid) < 0.42)
    spots = skin * CELL + LOW
    print("skin", len(skin))
    # 갈라진 덩이: 가로로 납작한 칸마다 들고 나는 깊이가 다르고, 칸과 칸 사이는 틈이다.
    push = np.zeros(len(skin), dtype=np.float32)
    mark = np.zeros(len(skin), dtype=np.float32)
    for seed, wide, tall, deep, gap in ((3, 1.25, 0.60, 0.17, 0.08), (4, 0.50, 0.24, 0.065, 0.03)):
        rng = np.random.default_rng(seed)
        warp = np.stack([field(shape, (22, 22, 22), seed * 10 + k)[tuple(skin.T)] for k in range(3)], 1)
        scaled = (spots + warp * wide * 0.28) / np.array([wide, tall, wide])
        # 지층은 살짝 기울었다.
        scaled[:, 1] += scaled[:, 0] * 0.16 + scaled[:, 2] * 0.07
        lo, hi = np.floor(scaled.min(0)).astype(int) - 1, np.ceil(scaled.max(0)).astype(int) + 1
        cells = np.stack(np.meshgrid(*[np.arange(a, b) for a, b in zip(lo, hi)], indexing="ij"), -1)
        seeds = cells.reshape(-1, 3) + rng.uniform(0.12, 0.88, (cells.size // 3, 3))
        dist, who = cKDTree(seeds).query(scaled, k=2, workers=2)
        level = rng.random(len(seeds))
        crack = np.clip(1.0 - (dist[:, 1] - dist[:, 0]) / 0.16, 0, 1)
        push += level[who[:, 0]].astype(np.float32) * deep + (crack ** 1.5 * gap).astype(np.float32)
        if seed == 3:
            mark = level[who[:, 0]].astype(np.float32)
    grain = field(shape, (4, 3, 4), 71)[tuple(skin.T)] * 0.018 + field(shape, (11, 7, 11), 72)[tuple(skin.T)] * 0.035
    flat = smooth(top[tuple(skin.T)], 0.10, 0.45)
    offset = (push + grain) * (0.12 + 0.88 * flat) - 0.065 * flat
    solid[tuple(skin.T)] += offset
    # 땅속까지 이어 둔다.
    rock_v, rock_f, _, _ = marching_cubes(solid, 0.0, spacing=(CELL,) * 3)
    rock_v = rock_v + LOW
    tree = cKDTree(spots)
    rock_mark = mark[tree.query(rock_v, workers=2)[1]]

    # ---------------------------------------------------------------- 눈
    snow = np.full(shape, 3.0, dtype=np.float32)
    wave = field(plane_shape, (14, 14), 81)
    fine = field(plane_shape, (5, 5), 82)
    rough = field(shape, (6, 5, 6), 83)
    ground = np.zeros(plane_shape, dtype=bool)
    plan = np.meshgrid(axes_1d[0], axes_1d[2], indexing="ij")
    wind = (wave * 0.7 + fine * 0.3)[:, None, :]
    capped = [(b, "rock") for b in rocks] + [(b, "wall") for b in walls]
    half_arena = np.array(layout["arena"]) / 2
    for side in (-1.0, 1.0):
        capped.append(({"at": [side * (half_arena[0] + 0.5), 2.2, 19.0], "size": [1.0, 4.4, 38.0], "yaw": 0}, "edge"))
    capped.append(({"at": [0, 2.2, half_arena[1] + 0.5], "size": [2 * half_arena[0] + 2, 4.4, 1.0], "yaw": 0}, "edge"))
    for box, kind in capped:
        at, size = np.array(box["at"], float), np.array(box["size"], float)
        half = size / 2
        crown = at[1] + half[1]
        walked = kind == "rock" and crown < WALKED
        inset = 0.10 if kind == "rock" and not walked else -0.05
        thick = {"wall": 0.085, "edge": 0.20}.get(kind, 0.03 if walked else 0.24)
        if kind == "rock" and not walked:
            thick = min(thick, min(half[0], half[2]) * 0.4)
        reach = np.array([half[0] + 0.7, 0.9, half[2] + 0.7])
        if box.get("yaw"):
            reach[[0, 2]] = np.hypot(half[0], half[2]) + 0.7
        cut = window(axes_1d, np.array([at[0], crown, at[2]]), reach)
        axes = (X[cut[0], :, :], Y[:, cut[1], :], Z[:, :, cut[2]])
        sway = wind[cut[0], :, :][:, :, cut[2]]
        plate = half - np.array([inset, 0, inset])
        x, z = axes[0] - at[0], axes[2] - at[2]
        if box.get("yaw"):
            c, s = np.cos(np.radians(box["yaw"])), np.sin(np.radians(box["yaw"]))
            x, z = x * c - z * s, x * s + z * c
        qx, qz = np.abs(x) - plate[0], np.abs(z) - plate[2]
        rim = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qz, 0) ** 2) + np.minimum(np.maximum(qx, qz), 0)
        rim = rim - 0.075 * sway - 0.03
        # 위: 가장자리에서 둥글게 내려온다. 아래: 군데군데 처진 자락.
        inside = np.clip(-rim / (0.16 if kind == "wall" else 0.34), 0, 1)
        swell = 0.03 + thick * (0.72 + 0.40 * sway) * (1 - (1 - inside) ** 2.2) if not walked else 0.022 + 0.012 * sway
        above = axes[1] - (crown + swell)
        droop = 0.05 + (0.30 if kind != "wall" else 0.13) * np.clip(sway * 1.3 - 0.15, 0, 1) * np.clip(1 + rim / 0.22, 0, 1)
        below = (crown - droop) - axes[1]
        d = np.maximum(np.maximum(above, below), rim)
        # 모서리를 둥글린다.
        d = np.where((above > -0.09) & (rim > -0.09),
            np.sqrt(np.maximum(above + 0.09, 0) ** 2 + np.maximum(rim + 0.09, 0) ** 2) - 0.09, d)
        d = np.maximum(d, below)
        snow[cut] = melt(snow[cut], d.astype(np.float32), 0.07)
    for ramp in ramps:
        snow = melt(snow, blanket(ramp, X, Y, Z, wind), 0.10)
    # 벽 밑의 눈더미: 땅과 언덕 위에서 벽까지의 거리로 높이를 정한다.
    for floor in (0.0, 2.6):
        blocked = np.zeros(plane_shape, dtype=bool)
        roofed = np.zeros(plane_shape, dtype=bool)
        lies = np.ones(plane_shape, dtype=bool) if floor == 0.0 else np.zeros(plane_shape, dtype=bool)
        for box in near:
            at, half = np.array(box["at"]), np.array(box["size"]) / 2
            px, pz = plan[0] - at[0], plan[1] - at[2]
            if box["yaw"]:
                c, s = np.cos(np.radians(box["yaw"])), np.sin(np.radians(box["yaw"]))
                px, pz = px * c - pz * s, px * s + pz * c
            foot = (np.abs(px) <= half[0]) & (np.abs(pz) <= half[2])
            if box["kind"] == "rock_unseen" and abs(at[1] + half[1] - 2.6) < 0.05 and floor > 0:
                lies |= foot
            elif at[1] - half[1] < floor + 0.3 and at[1] + half[1] > floor + 0.8:
                blocked |= foot
            elif at[1] - half[1] >= floor + 0.3:
                roofed |= foot
        for ramp in ramps:
            blocked |= wedge_plan(ramp, plan, floor)
        edge = (np.abs(plan[0]) > half_arena[0]) | (np.abs(plan[1]) > half_arena[1])
        blocked |= edge & (floor == 0.0)
        for sign in (1, -1):
            inside = (sign * plan[0] > CABIN[0][0]) & (sign * plan[0] < CABIN[1][0])
            roofed |= inside & (sign * plan[1] > CABIN[0][1]) & (sign * plan[1] < CABIN[1][1])
        away = distance_transform_edt(~blocked) * CELL
        reach = 0.35 + 0.75 * smooth(wave, -0.5, 0.8)
        tall = 0.07 + 0.36 * smooth(wave + 0.35 * fine, -0.35, 0.85)
        mound = tall * np.clip(1 - away / (reach + 0.25), 0, 1) ** 1.9
        keep = distance_transform_edt(~roofed) * CELL
        mound = mound * smooth(keep, 0.05, 0.6)
        if floor > 0:
            rim = distance_transform_edt(lies) * CELL
            mound = mound * smooth(rim, 0.2, 0.7)
        mound = gaussian_filter(mound, 1.4)
        mound = np.where(blocked, gaussian_filter(np.where(blocked, 0.0, mound), 2.2) * 2.0, mound)
        level = floor - 0.045 + mound
        d = Y - level[:, None, :]
        d = np.maximum(d, floor - 0.12 - Y)
        d = np.where((mound > 0.004)[:, None, :], d, np.maximum(d, 0.03))
        snow = melt(snow, (d * 0.8).astype(np.float32), 0.05)
    snow = snow + rough * 0.012
    snow = np.maximum(snow, (LOW[1] + 0.27) - Y)
    snow[:, :, axes_1d[2] < LOW[2] + 0.2] = 1.0
    # 맵의 절반에서 끊는다: 비탈 말고는 z = 0 너머를 다른 절반이 그린다.
    beyond = axes_1d[2] < 0.0
    ramp_zone = np.zeros(shape[0], dtype=bool)
    for ramp in ramps:
        if ramp["low"][2] < 1.0:
            ramp_zone |= np.abs(axes_1d[0] - ramp["low"][0]) < ramp["width"] / 2 + 1.2
    snow[np.ix_(~ramp_zone, np.ones(shape[1], bool), beyond)] = 1.0
    snow_v, snow_f, _, _ = marching_cubes(snow, 0.0, spacing=(CELL,) * 3)
    snow_v = snow_v + LOW
    print("rock", len(rock_f), "snow", len(snow_f))
    np.savez(work + "/ridge.npz", rock_v=rock_v, rock_f=rock_f, rock_mark=rock_mark, snow_v=snow_v, snow_f=snow_f)


def ramp_frame(ramp):
    low, high = np.array(ramp["low"]), np.array(ramp["high"])
    run = np.array([high[0] - low[0], 0, high[2] - low[2]])
    long = np.linalg.norm(run)
    run = run / long
    return low, high, run, np.array([-run[2], 0, run[0]]), long


def wedge(ramp, X, Y, Z, sink):
    """비탈을 받치는 바위: 윗면은 눈 밑으로 sink만큼 낮다."""
    low, high, run, side, long = ramp_frame(ramp)
    t = (X - low[0]) * run[0] + (Z - low[2]) * run[2]
    w = np.abs((X - low[0]) * side[0] + (Z - low[2]) * side[2])
    rise = high[1] - low[1]
    lean = rise / long
    slope = 1 / np.sqrt(1 + lean * lean)
    deck = (Y - low[1] - np.clip(t, 0, long) * lean + sink) * slope
    # 옆구리는 아래로 갈수록 조금 벌어진다.
    flare = 0.10 + 0.20 * np.clip(1 - (Y - low[1]) / rise, 0, 1)
    d = np.maximum(np.maximum(deck, w - ramp["width"] / 2 - flare), np.maximum(-t, t - long - 0.3))
    return d.astype(np.float32)


def blanket(ramp, X, Y, Z, wind):
    """비탈의 눈: 윗면은 걷는 비탈 그대로이고, 옆으로 넘쳐 처졌다."""
    low, high, run, side, long = ramp_frame(ramp)
    t = (X - low[0]) * run[0] + (Z - low[2]) * run[2]
    w = np.abs((X - low[0]) * side[0] + (Z - low[2]) * side[2])
    lean = (high[1] - low[1]) / long
    slope = 1 / np.sqrt(1 + lean * lean)
    over = w - ramp["width"] / 2 - 0.10 - 0.16 * wind
    crown = low[1] + np.clip(t, -0.6, long + 0.4) * lean
    crown = np.minimum(crown, high[1] + 0.012)
    above = (Y - crown - 0.012 - 0.022 * wind) * slope
    droop = 0.14 + 0.34 * np.clip(wind * 1.2, 0, 1)
    below = ((crown - droop) - Y) * slope
    d = np.maximum(above, over)
    bend = 0.17
    d = np.where((above > -bend) & (over > -bend),
        np.sqrt(np.maximum(above + bend, 0) ** 2 + np.maximum(over + bend, 0) ** 2) - bend, d)
    d = np.maximum(np.maximum(d, below), np.maximum(-t - 0.5, t - long - 0.35))
    return d.astype(np.float32)


def wedge_plan(ramp, plan, floor):
    """비탈이 이 바닥에서 막아선 자리."""
    low, high, run, side, long = ramp_frame(ramp)
    t = (plan[0] - low[0]) * run[0] + (plan[1] - low[2]) * run[2]
    w = np.abs((plan[0] - low[0]) * side[0] + (plan[1] - low[2]) * side[2])
    if floor > 0:
        return np.zeros_like(t, dtype=bool)
    return (t > 1.0) & (t < long) & (w < ramp["width"] / 2 + 0.1)


# ---------------------------------------------------------------- 블렌더
def finish(work, target):
    import bpy

    data = np.load(work + "/ridge.npz")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene

    def build(name, points, faces):
        # 고도 (x, y, z) -> 블렌더 (x, -z, y)
        points = np.stack([points[:, 0], -points[:, 2], points[:, 1]], 1).astype(np.float32)
        mesh = bpy.data.meshes.new(name)
        mesh.vertices.add(len(points))
        mesh.vertices.foreach_set("co", points.ravel())
        mesh.loops.add(faces.size)
        mesh.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
        mesh.polygons.add(len(faces))
        mesh.polygons.foreach_set("loop_start", np.arange(len(faces), dtype=np.int32) * 3)
        mesh.update(calc_edges=True)
        thing = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(thing)
        return thing

    def normals_out(thing):
        mesh = thing.data
        count = len(mesh.polygons)
        normal = np.empty(count * 3, np.float32)
        mesh.polygons.foreach_get("normal", normal)
        center = np.empty(count * 3, np.float32)
        mesh.polygons.foreach_get("center", center)
        area = np.empty(count, np.float32)
        mesh.polygons.foreach_get("area", area)
        volume = float((normal.reshape(-1, 3) * center.reshape(-1, 3)).sum(1) @ area)
        if volume < 0:
            mesh.flip_normals()

    made = []
    for name, limit in (("Rock", ROCK_FACES), ("Snow", SNOW_FACES)):
        key = name.lower()
        high = build(name + "High", data[key + "_v"], data[key + "_f"])
        normals_out(high)
        low = high.copy()
        low.data = high.data.copy()
        low.name = low.data.name = name
        scene.collection.objects.link(low)
        bpy.context.view_layer.objects.active = low
        low.select_set(True)
        # 보이지 않는 면(땅 밑)은 줄이기 전에 버린다.
        bpy.ops.object.mode_set(mode="EDIT")
        import bmesh

        body = bmesh.from_edit_mesh(low.data)
        floor = -0.06 if name == "Snow" else -0.14
        hidden = [f for f in body.faces if f.calc_center_median().z < floor]
        bmesh.ops.delete(body, geom=hidden, context="FACES")
        # 부스러기를 버린다.
        bmesh.update_edit_mesh(low.data)
        bpy.ops.object.mode_set(mode="OBJECT")
        drop_crumbs(low, 90)
        thin = low.modifiers.new("thin", "DECIMATE")
        thin.ratio = min(1.0, limit / max(len(low.data.polygons), 1))
        thin.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=thin.name)
        for polygon in low.data.polygons:
            polygon.use_smooth = True
        if name == "Rock":
            bpy.ops.object.shade_auto_smooth(angle=np.radians(27))
        # 노멀은 고해상도 모델에서 가져온다.
        if name == "Snow":
            hand = low.modifiers.new("normals", "DATA_TRANSFER")
            hand.object = high
            hand.use_loop_data = True
            hand.data_types_loops = {"CUSTOM_NORMAL"}
            hand.loop_mapping = "POLYINTERP_NEAREST"
            for polygon in high.data.polygons:
                polygon.use_smooth = True
        low.select_set(False)
        made.append((low, high))
        print(name, len(high.data.polygons), "->", len(low.data.polygons))
    paint(scene, made, data)
    bpy.ops.object.select_all(action="DESELECT")
    for low, high in made:
        bpy.data.objects.remove(high)
        low.select_set(True)
        low.data.materials.clear()
        low.data.materials.append(bpy.data.materials.new(low.name.lower()))
    bpy.ops.export_scene.gltf(filepath=target, use_selection=True, export_format="GLB", export_yup=True,
        export_apply=True, export_normals=True, export_texcoords=False, export_materials="EXPORT",
        export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("saved", target)


def drop_crumbs(thing, least):
    """작은 외딴 조각을 버린다."""
    import bmesh

    body = bmesh.new()
    body.from_mesh(thing.data)
    seen = set()
    for vert in body.verts:
        if vert in seen:
            continue
        stack, island = [vert], []
        seen.add(vert)
        while stack:
            here = stack.pop()
            island.append(here)
            for edge in here.link_edges:
                there = edge.other_vert(here)
                if there not in seen:
                    seen.add(there)
                    stack.append(there)
        if len(island) < least:
            bmesh.ops.delete(body, geom=island, context="VERTS")
            body.verts.ensure_lookup_table()
    body.to_mesh(thing.data)
    body.free()


def paint(scene, made, data):
    """고해상도 모델의 가려짐과 볼록함을 저해상도의 정점 색으로 굽는다."""
    import bpy
    from mathutils.bvhtree import BVHTree
    from mathutils.kdtree import KDTree

    points, faces = [], []
    for low, high in made:
        mesh = low.data
        first = len(points)
        points += [v.co.copy() for v in mesh.vertices]
        faces += [tuple(first + i for i in p.vertices) for p in mesh.polygons]
    first = len(points)
    from mathutils import Vector

    points += [Vector((-40, 10, 0)), Vector((40, 10, 0)), Vector((40, -50, 0)), Vector((-40, -50, 0))]
    faces.append((first, first + 1, first + 2, first + 3))
    tree = BVHTree.FromPolygons(points, faces)
    rays = []
    for k in range(48):
        y = 1 - 2 * (k + 0.5) / 48
        turn = k * np.pi * (3 - 5 ** 0.5)
        rays.append(Vector((np.cos(turn) * (1 - y * y) ** 0.5, np.sin(turn) * (1 - y * y) ** 0.5, y)))
    mark = KDTree(len(data["rock_v"]))
    for index, at in enumerate(data["rock_v"]):
        mark.insert((at[0], -at[2], at[1]), index)
    mark.balance()
    for low, high in made:
        mesh = low.data
        layer = mesh.color_attributes.new("bake", "FLOAT_COLOR", "POINT")
        mesh.color_attributes.active_color = layer
        mesh.color_attributes.render_color_index = mesh.color_attributes.find("bake")
        links = [[] for _ in mesh.vertices]
        for edge in mesh.edges:
            a, b = edge.vertices
            links[a].append(b)
            links[b].append(a)
        for vert in mesh.vertices:
            start = vert.co + vert.normal * 0.03
            open_, total = 0.0, 0.0
            for ray in rays:
                facing = ray.dot(vert.normal)
                if facing <= 0.05:
                    continue
                total += facing
                hit = tree.ray_cast(start, ray, 2.2)
                open_ += facing * (1.0 if hit[0] is None else min(hit[3] / 2.2, 1.0) ** 0.7)
            bulge = 0.0
            for other in links[vert.index]:
                step = mesh.vertices[other].co - vert.co
                bulge -= step.normalized().dot(vert.normal)
            bulge = bulge / max(len(links[vert.index]), 1)
            who = data["rock_mark"][mark.find(vert.co)[1]] if low.name == "Rock" else 0.5
            layer.data[vert.index].color = (
                open_ / max(total, 0.001), min(max(0.5 + bulge * 0.9, 0), 1), float(who), 1.0)


def skirt(path):
    """눈더미의 끝자락을 땅속으로 길게 묻는다: 면을 줄이면 끝이 판자처럼 서기 쉽다. GLB를 그 자리에서 고친다."""
    import struct

    raw = bytearray(open(path, "rb").read())
    size = struct.unpack_from("<I", raw, 12)[0]
    head = json.loads(raw[20:20 + size])
    base = 20 + size + 8
    part = next(m for m in head["meshes"] if m["name"].startswith("Snow"))["primitives"][0]

    def view(index, kind, wide):
        found = head["accessors"][index]
        start = base + head["bufferViews"][found["bufferView"]]["byteOffset"] + found.get("byteOffset", 0)
        return np.frombuffer(raw, dtype=kind, count=found["count"] * wide, offset=start).reshape(-1, wide)

    spots = view(part["attributes"]["POSITION"], np.float32, 3)
    normals = view(part["attributes"]["NORMAL"], np.float32, 3)
    kind = {5123: np.uint16, 5125: np.uint32}[head["accessors"][part["indices"]]["componentType"]]
    faces = view(part["indices"], kind, 1).reshape(-1, 3).astype(np.int64)
    whole, back = np.unique(spots.round(4), axis=0, return_inverse=True)
    back = back.ravel()
    faces = back[faces]
    whole = whole.astype(np.float64)
    edges = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    key, count = np.unique(np.sort(edges, axis=1), axis=0, return_counts=True)
    rim = np.unique(key[count == 1])
    heart = np.zeros_like(whole)
    links = np.zeros(len(whole))
    for a, b in ((0, 1), (1, 0)):
        np.add.at(heart, key[:, a], whole[key[:, b]])
        np.add.at(links, key[:, a], 1)
    heart /= np.maximum(links, 1)[:, None]
    moved = np.zeros(len(whole), bool)
    for floor in (0.0, 2.6):
        for at in rim[np.abs(whole[rim, 1] - floor) < 0.30]:
            out = whole[at] - heart[at]
            out[1] = 0
            long = np.linalg.norm(out)
            if long > 1e-4:
                whole[at] += out / long * 0.22
            whole[at, 1] = floor - 0.07
            moved[at] = True
    a, b, c = (whole[faces[:, i]] for i in range(3))
    flat = np.cross(b - a, c - a)
    fresh = np.zeros_like(whole)
    for i in range(3):
        np.add.at(fresh, faces[:, i], flat)
    fresh /= np.maximum(np.linalg.norm(fresh, axis=1), 1e-9)[:, None]
    # 끝자락과 그 이웃은 위를 보게 눕힌다: 땅의 눈과 이어져 보인다.
    near = moved.copy()
    for i, j in ((0, 1), (1, 0)):
        near[key[moved[key[:, i]], j]] = True
    fresh[near] += [0, 1.6, 0]
    fresh[moved] += [0, 4.0, 0]
    fresh /= np.maximum(np.linalg.norm(fresh, axis=1), 1e-9)[:, None]
    spots[:] = whole[back]
    normals[near[back]] = fresh[back][near[back]]
    bounds = head["accessors"][part["attributes"]["POSITION"]]
    print("skirt", int(moved.sum()), "of", len(whole), "bounds", bounds["min"], spots.min(0), spots.max(0))
    open(path, "wb").write(raw)


if __name__ == "__main__":
    if sys.argv[1] == "carve":
        carve(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "skirt":
        skirt(sys.argv[2])
    else:
        finish(sys.argv[2], sys.argv[3])
