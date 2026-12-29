"""병사가 몸에 걸치는 것들: 어깨 갑옷, 챙 모자와 두건, 얼굴 가리개, 중화기병의 판, 야시경과 배낭의 짐.

dress_soldier.py가 부른다. 부품은 모두 낮은 면 수로 만들고 점마다 부품 번호(part)와 부위(zone)를 적어 둔다.
천으로 된 두건은 블렌더의 천 시뮬레이션으로 목과 조끼 위에 떨어뜨린 것을 조각으로 쓰고, 그 겉껍질을 게임에 쓴다.
좌표는 모델 키 1.0, 블렌더 축(+X 왼쪽, -Y 앞, +Z 위)이다.
"""
import math

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
import numpy as np
from mathutils import Matrix, Vector

import soldier_body

MIDDLE = soldier_body.MIDDLE
## 골라 보이는 부품. game/player/avatar_look.gd의 번호와 같아야 한다.
PARTS = {"body": 0, "left_support": 1, "left_wrap": 2, "armor": 3, "night_vision": 4,
         "bedroll": 5, "radio": 6, "holster": 7, "ally": 8, "enemy": 9, "heavy": 10, "helmet": 11}
## 부위. 번호는 굽는 동안만 쓴다. body는 조각에서 색을 옮겨 오는 몸이다.
ZONES = ["body", "glove", "gear", "pad", "lens", "belt", "plate", "metal", "strap", "roll", "hat", "scarf",
         "slab", "mask", "placard", "band"]
Z = {name: index for index, name in enumerate(ZONES)}


def ints(obj, name, value):
    """면마다 같은 정수 하나를 정점에 적는다(부품, 부위)."""
    layer = obj.data.attributes.new(name, "INT", "POINT")
    layer.data.foreach_set("value", np.full(len(obj.data.vertices), value, np.int32))


def rig(obj, weights):
    if callable(weights):
        for vert in obj.data.vertices:
            for bone, weight in weights(vert.co).items():
                group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                group.add([vert.index], weight, "REPLACE")
        return
    for bone, weight in weights.items():
        group = obj.vertex_groups.new(name=bone)
        group.add(range(len(obj.data.vertices)), weight, "REPLACE")


def block(name, points, size, zone, part, weights, bevel=0.004, turn=None, segments=1, taper=None):
    """모서리를 깎은 상자. points는 가운데, turn은 회전(Matrix 4x4), taper는 위쪽 면의 배율(x, y)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for vert in bm.verts:
        if taper and vert.co.z > 0.0:
            vert.co.x *= taper[0]
            vert.co.y *= taper[1]
        vert.co = Vector((vert.co.x * size[0], vert.co.y * size[1], vert.co.z * size[2]))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments, profile=0.5,
                        affect="EDGES", clamp_overlap=True)
    return finish_piece(name, bm, Matrix.Translation(points) @ (turn or Matrix.Identity(4)),
                        zone, part, weights)


def rod(name, start, end, radius, zone, part, weights, sides=10, end_radius=None):
    start, end = Vector(start), Vector(end)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=radius,
                          radius2=end_radius or radius, depth=(end - start).length)
    turn = Vector((0, 0, 1)).rotation_difference((end - start).normalized()).to_matrix().to_4x4()
    return finish_piece(name, bm, Matrix.Translation((start + end) * 0.5) @ turn, zone, part, weights)


def finish_piece(name, bm, place, zone, part, weights):
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.transform(place)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    # 열린 판은 안팎이 뒤집힐 수 있다: 가운데에서 바깥을 보게 맞춘다.
    middle = sum((vert.co for vert in bm.verts), Vector()) / len(bm.verts)
    if sum(face.normal.dot(face.calc_center_median() - middle) * face.calc_area() for face in bm.faces) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    ints(obj, "part", PARTS[part])
    ints(obj, "zone", Z[zone])
    firm_normals(mesh)
    rig(obj, weights)
    return obj


def firm_normals(mesh):
    """점의 노멀을 넓은 면 쪽으로 기울여 "firm"에 적는다. 점을 가르지 않고도 넓은 면은 평평하고 깎은 모서리만 둥글게
    보인다(가르면 몸을 부풀릴 때 모서리가 벌어진다)."""
    firm = np.zeros((len(mesh.vertices), 3))
    for face in mesh.polygons:
        firm[list(face.vertices)] += np.array(face.normal) * face.area ** 1.5
    firm /= np.maximum(np.linalg.norm(firm, axis=1, keepdims=True), 1e-12)
    mesh.attributes.new("firm", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", firm.ravel())


def sheet(name, rows, zone, part, weights, side="left"):
    """점의 줄(rows)을 이어 겉면을 만든다. 줄마다 점의 수가 같다. weights가 함수면 자리마다 뼈의 몫을 정한다."""
    bm = bmesh.new()
    grid = [[bm.verts.new(point) for point in row] for row in rows]
    for first, second in zip(grid, grid[1:]):
        for index in range(len(first) - 1):
            bm.faces.new([first[index], first[index + 1], second[index + 1], second[index]])
    flip = Matrix.Scale(-1.0, 4, Vector((1, 0, 0))) if side == "right" else Matrix.Identity(4)
    return finish_piece(name, bm, Matrix.Translation((MIDDLE, 0, 0)) @ flip, zone, part, weights)


def cap_line(x, half, top, low, inset=0.0):
    """팔을 두르는 네모난 단면 한 줄: 앞쪽 아래에서 위를 넘어 뒤쪽 아래까지. 모서리만 깎아 둥글지 않다."""
    middle, wide = 0.198, half - inset
    crest = top - inset
    outline = [(-1.0, low), (-1.0, crest - 0.020), (-0.90, crest - 0.007), (-0.66, crest - 0.001),
               (0.0, crest + 0.002)]
    outline += [(-y, z) for y, z in reversed(outline[:-1])]
    return [(x, middle + y * wide, z) for y, z in outline]


def pauldron(name, side, lines, inward, zone, weights):
    """어깨를 덮는 상자 모양의 판. lines는 [x, 앞뒤 반 폭, 윗면, 아랫단] 줄이다. 바깥 끝과 아랫단을 inward만큼
    안으로 접어 넣어 막으므로, 팔을 들어도 얇은 쟁반의 어두운 뒷면이 드러나지 않는다."""
    rows = [cap_line(*line) for line in lines]
    x, half, top, low = lines[-1]
    # 바깥 끝을 비스듬히 내린 뒤 안쪽으로 막는다.
    rows.append(cap_line(x + 0.005, half - 0.004, top - 0.010, low + 0.002))
    rows.append(cap_line(x + 0.004, half - inward, top - inward, low + 0.004))
    rows.append(cap_line(x - 0.012, half - inward * 1.5, top - inward * 1.5, low + 0.004))
    # 앞뒤의 아랫단도 몸쪽으로 접는다.
    folded = []
    for row in rows:
        front, back = Vector(row[0]), Vector(row[-1])
        tuck = Vector((0.0, inward, 0.003))
        folded.append([tuple(front + tuck), *row, tuple(back + Vector((0.0, -inward, 0.003)))])
    return sheet(name, folded, zone, "armor", weights, side)


def add_armor():
    """적만 차는 네모난 어깨 갑옷: 어깨를 감싸는 상자 모양의 덮개와 위팔의 덧판, 목 뒤의 판까지 한 벌.
    아랫단의 고무 띠는 그림이다(soldier_paint.py).
    덮개는 빗장뼈와 위팔을 함께 따른다. 빗장뼈만 따르면 팔을 들 때 어깨에서 떠 보인다."""
    pieces = []
    for side in ("left", "right"):
        cap = "Left" if side == "left" else "Right"

        def share(at, cap=cap):
            arm = min(max((abs(at.x - MIDDLE) - 0.095) / 0.075, 0.0), 1.0)
            arm = 0.10 + 0.52 * arm * arm * (3.0 - 2.0 * arm)
            return {cap + "Arm": arm, cap + "Shoulder": (1.0 - arm) * 0.72, "Spine2": (1.0 - arm) * 0.28}

        pieces.append(pauldron("pad_" + side, side, [
            (0.074, 0.050, 0.858, 0.828), (0.100, 0.057, 0.861, 0.812), (0.130, 0.060, 0.860, 0.801),
            (0.160, 0.060, 0.855, 0.798)], 0.015, "plate", share))
        pieces.append(pauldron("lame_" + side, side, [
            (0.150, 0.0505, 0.8445, 0.782), (0.190, 0.0535, 0.8440, 0.776), (0.224, 0.0505, 0.8390, 0.779)],
            0.010, "plate", {cap + "Arm": 1.0}))
    # 목 뒤를 두르는 판: 두께가 있는 반달 모양.
    nape = []
    for radius, z in ((0.074, 0.838), (0.086, 0.842), (0.088, 0.866), (0.084, 0.872), (0.074, 0.870)):
        nape.append([(radius * math.sin(turn), 0.158 + radius * 1.06 * math.cos(turn), z)
                     for turn in np.radians(np.linspace(-78.0, 78.0, 9))])
    pieces.append(sheet("nape", nape, "plate", "armor", {"Spine2": 1.0}))
    return pieces


def ring(center, radii, height, count, wave=0.0):
    """가운데를 도는 점의 줄. 앞(-Y)에서 시작해 한 바퀴. wave는 양옆이 들리는 높이."""
    points = []
    for step in range(count + 1):
        angle = 2.0 * math.pi * step / count
        points.append((center[0] + math.sin(angle) * radii[0], center[1] - math.cos(angle) * radii[1],
                       height + wave * math.sin(angle) ** 2))
    return points


def add_ally_kit(scarf):
    """아군의 차림: 부드러운 챙 모자와 물들인 띠, 목에 두른 두건(drape_scarf). 적의 각진 윤곽과 반대로 둥글다."""
    head = {"Head": 1.0}
    neck = {"Neck": 0.45, "Spine2": 0.55}
    middle = (0.0, 0.150)

    def droop(row, amount):
        """챙은 앞뒤가 처지고 옆이 들린다. 천이라 고르지 않다."""
        made = []
        for x, y, z in row:
            angle = math.atan2(x, 0.150 - y)
            wave = 0.55 * math.cos(2.0 * angle) + 0.22 * math.sin(3.0 * angle + 0.8) + 0.12 * math.sin(5.0 * angle)
            made.append((x, y, z - amount * wave))
        return made

    brim = [droop(ring(middle, (0.0640, 0.0755), 0.9450, 24), 0.0),
            droop(ring(middle, (0.0830, 0.0955), 0.9420, 24), 0.004),
            droop(ring(middle, (0.1010, 0.1140), 0.9350, 24), 0.010),
            droop(ring(middle, (0.1005, 0.1135), 0.9318, 24), 0.010),
            droop(ring(middle, (0.0640, 0.0755), 0.9405, 24), 0.0),
            ring(middle, (0.0200, 0.0240), 0.9390, 24)]
    crown = [ring(middle, (0.0655, 0.0770), 0.9430, 24), ring(middle, (0.0650, 0.0765), 0.9590, 24),
             ring(middle, (0.0635, 0.0740), 0.9760, 24), ring(middle, (0.0590, 0.0690), 0.9880, 24),
             ring(middle, (0.0520, 0.0610), 0.9935, 24), ring(middle, (0.0250, 0.0290), 0.9965, 24),
             ring(middle, (0.0010, 0.0010), 0.9970, 24)]
    band = [ring(middle, (0.0672, 0.0787), 0.9465, 24), ring(middle, (0.0672, 0.0787), 0.9600, 24)]
    pieces = [sheet("brim", brim, "hat", "ally", head), sheet("crown", crown, "hat", "ally", head),
              sheet("hatband", band, "band", "ally", head)]
    points, faces = scarf
    bm = bmesh.new()
    made = [bm.verts.new(point) for point in points]
    for face in faces:
        bm.faces.new([made[index] for index in face])
    pieces.append(finish_piece("scarf", bm, Matrix.Identity(4), "scarf", "ally", neck))
    return pieces


def drape_scarf(body_points, body_faces, target=640):
    """두건: 목보다 훨씬 긴 천 고리를 목 둘레에 놓고 천 시뮬레이션으로 조끼와 어깨 위에 떨어뜨린다.
    돌려주는 것은 [조각의 점, 면, 겉껍질의 점, 면]."""
    scene = bpy.context.scene
    ground = bpy.data.meshes.new("scarf_ground")
    # 머리는 빼고 목과 어깨에만 걸리게 한다(귀마개에 걸려 매달리지 않는다).
    under_chin = body_faces[(body_points[body_faces][:, :, 2].max(axis=1) < 0.872)]
    ground.from_pydata(body_points.tolist(), [], under_chin.tolist())
    under = bpy.data.objects.new("scarf_ground", ground)
    scene.collection.objects.link(under)
    under.modifiers.new("hit", "COLLISION")
    under.collision.thickness_outer = 0.0022
    under.collision.cloth_friction = 6.0
    around, across = 120, 20
    rng = np.random.default_rng(4)
    waves = [(n, rng.uniform(0.0, 6.28), rng.uniform(0.4, 1.0)) for n in (3, 5, 8, 11, 14)]
    points, faces = [], []
    for row in range(across):
        t = row / (across - 1.0)
        for col in range(around):
            angle = 2.0 * math.pi * col / around
            ruffle = sum(size * math.sin(n * angle + shift + t * 2.2) for n, shift, size in waves)
            # 위는 턱 밑, 아래는 어깨 위로 넓다. 앞이 더 길게 늘어진다.
            reach = 0.0465 + 0.058 * t + 0.0034 * ruffle * (0.25 + t)
            front = max(math.cos(angle), 0.0)
            points.append((MIDDLE + math.sin(angle) * reach,
                           0.153 - math.cos(angle) * (reach * 1.05 + 0.016 * front * t),
                           0.871 + 0.016 * math.sin(t * math.pi) + 0.006 * t + 0.0030 * ruffle * t))
    for row in range(across - 1):
        for col in range(around):
            follow = (col + 1) % around
            faces.append((row * around + col, row * around + follow, (row + 1) * around + follow,
                          (row + 1) * around + col))
    mesh = bpy.data.meshes.new("scarf_cloth")
    mesh.from_pydata(points, [], faces)
    cloth = bpy.data.objects.new("scarf_cloth", mesh)
    scene.collection.objects.link(cloth)
    # 목에 감긴 위쪽 두 줄은 그대로 두고, 나머지가 그 아래로 겹쳐 늘어진다.
    held = cloth.vertex_groups.new(name="held")
    held.add(list(range(around * 2)), 1.0, "REPLACE")
    solver = cloth.modifiers.new("cloth", "CLOTH")
    solver.settings.vertex_group_mass = "held"
    solver.settings.quality = 5
    solver.settings.mass = 0.18
    solver.settings.tension_stiffness = solver.settings.compression_stiffness = 12.0
    solver.settings.shear_stiffness = 4.0
    solver.settings.bending_stiffness = 0.35
    # 짧은 고무줄처럼 줄어들며 목에 감긴다.
    solver.settings.shrink_min = 0.0
    solver.settings.effector_weights.gravity = 1.0
    solver.collision_settings.distance_min = 0.0022
    solver.collision_settings.use_self_collision = False
    solver.point_cache.frame_start, solver.point_cache.frame_end = 1, 40
    for frame in range(1, 41):
        scene.frame_set(frame)
    settled = cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    place = np.array([vertex.co[:] for vertex in settled.vertices])
    bpy.data.objects.remove(cloth, do_unlink=True)
    bpy.data.objects.remove(under, do_unlink=True)
    # 두 겹으로 두께를 주고 잘게 나눈 것이 조각이다.
    high = bpy.data.meshes.new("scarf_high")
    high.from_pydata(place.tolist(), [], faces)
    thick = bpy.data.objects.new("scarf_high", high)
    scene.collection.objects.link(thick)
    solid = thick.modifiers.new("thick", "SOLIDIFY")
    solid.thickness, solid.offset = 0.0042, 0.6
    finer = thick.modifiers.new("fine", "SUBSURF")
    finer.levels = finer.render_levels = 2
    made = thick.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    made.calc_loop_triangles()
    high_points = np.array([vertex.co[:] for vertex in made.vertices])
    high_faces = np.array([triangle.vertices[:] for triangle in made.loop_triangles])
    bpy.data.objects.remove(thick, do_unlink=True)
    low_points, low_faces = soldier_body.shell(high_points, high_faces, target, 0.0018)
    return high_points, high_faces, low_points, low_faces


def add_enemy_kit():
    """적의 차림: 얼굴을 덮는 각진 방탄 가면과 눈구멍, 귀를 덮는 판, 가슴의 두꺼운 판."""
    head = {"Head": 1.0}
    # 가면의 줄마다 [높이, 가운데 앞, 반 폭]. 옆으로 갈수록 뒤로 꺾이는 여섯 면이다.
    columns = [(-1.0, 0.052), (-0.80, 0.026), (-0.44, 0.0055), (-0.16, 0.0), (0.16, 0.0), (0.44, 0.0055),
               (0.80, 0.026), (1.0, 0.052)]
    rows = [(0.9400, 0.0700, 0.062), (0.9385, 0.0655, 0.0640), (0.9305, 0.0630, 0.0655), (0.9150, 0.0635, 0.0660),
            (0.8980, 0.0585, 0.0650), (0.8760, 0.0575, 0.0560), (0.8560, 0.0660, 0.0420), (0.8500, 0.0730, 0.0380),
            (0.8505, 0.0800, 0.0360)]
    mask = [[(x * wide, front + back, z + 0.010 * abs(x) ** 2 * (z < 0.90)) for x, back in columns]
            for z, front, wide in rows]
    slit = []
    for z, out in ((0.9315, -0.0004), (0.9300, 0.0022), (0.9165, 0.0026), (0.9150, -0.0004)):
        slit.append([(x * 0.0660, 0.0632 + back - out, z + 0.0035 * abs(x))
                     for x, back in ((-0.90, 0.038), (-0.78, 0.0245), (-0.44, 0.0055), (0.0, 0.0),
                                     (0.44, 0.0055), (0.78, 0.0245), (0.90, 0.038))])
    pieces = [sheet("mask", mask, "mask", "enemy", head), sheet("slit", slit, "lens", "enemy", head)]
    for sign in (-1.0, 1.0):
        turn = Matrix.Rotation(sign * 0.06, 4, "Y")
        pieces.append(block("ear", (MIDDLE + sign * 0.0735, 0.152, 0.905), (0.016, 0.050, 0.058), "mask",
                            "enemy", head, 0.006, turn))
    chest = {"Spine2": 0.75, "Spine1": 0.25}
    pieces.append(block("placard", (MIDDLE, 0.0730, 0.7660), (0.122, 0.026, 0.078), "placard", "enemy", chest,
                        0.006, Matrix.Rotation(-0.10, 4, "X"), taper=(0.82, 0.9)))
    return pieces


def add_heavy_kit():
    """저거넛과 중화기병이 더 차는 것: 통짜 가슴판과 배의 겹판, 목을 두르는 깃, 허벅지와 정강이의 판."""
    chest = {"Spine2": 0.6, "Spine1": 0.4}
    waist = {"Spine1": 0.4, "Spine": 0.6}
    pieces = [
        block("breast", (MIDDLE, 0.0500, 0.742), (0.176, 0.054, 0.142), "slab", "heavy", chest, 0.010,
              Matrix.Rotation(-0.08, 4, "X"), taper=(0.80, 0.85)),
        block("belly_1", (MIDDLE, 0.0400, 0.652), (0.150, 0.040, 0.046), "slab", "heavy", chest, 0.007),
        block("belly_2", (MIDDLE, 0.0480, 0.604), (0.138, 0.036, 0.046), "slab", "heavy", waist, 0.007),
        block("back", (MIDDLE, 0.3080, 0.715), (0.150, 0.030, 0.190), "slab", "heavy",
              {"Spine2": 0.5, "Spine1": 0.5}, 0.008),
    ]
    around = (0.0, 0.158)
    # 깃은 앞이 낮고 옆과 뒤가 높다(턱과 총을 가리지 않는다).
    collar = []
    for radii, base, tall in (((0.088, 0.098), 0.826, 0.0), ((0.094, 0.104), 0.840, 1.0),
                              ((0.086, 0.096), 0.840, 1.0), ((0.080, 0.090), 0.826, 0.0)):
        line = ring(around, radii, base, 16)
        collar.append([(x, y, z + tall * (0.018 + 0.034 * min(max((y - 0.075) / 0.10, 0.0), 1.0)))
                       for x, y, z in line])
    pieces.append(sheet("collar", collar, "slab", "heavy", {"Spine2": 1.0}))
    for sign, cap in ((-1.0, "Right"), (1.0, "Left")):
        thigh, shin = {cap + "UpLeg": 1.0}, {cap + "Leg": 1.0}
        pieces.append(block("thigh", (MIDDLE + sign * 0.082, 0.0880, 0.430), (0.088, 0.034, 0.130), "slab",
                            "heavy", thigh, 0.008, taper=(1.1, 1.0)))
        pieces.append(block("shin", (MIDDLE + sign * 0.101, 0.1240, 0.180), (0.076, 0.034, 0.130), "slab",
                            "heavy", shin, 0.008, taper=(1.1, 1.0)))
    return pieces


def add_kit():
    """사람마다 다르게 다는 장비: 헬멧의 야시경, 등 아래의 말이와 그 위의 무전기, 허벅지의
    권총집. 모두 머리보다 낮거나 헬멧 안쪽이다."""
    head = {"Head": 1.0}
    # 조끼와 같은 뼈를 따라야 몸을 굽혀도 떨어져 보이지 않는다(dress_soldier.py의 stiffen).
    low_back, back = {"Spine1": 1.0}, {"Spine1": 0.15, "Spine2": 0.85}
    pieces = [
        block("nv_arm", (MIDDLE, 0.078, 0.966), (0.020, 0.040, 0.012), "metal", "night_vision", head,
              0.003, Matrix.Rotation(-0.35, 4, "X")),
        block("nv_body", (MIDDLE, 0.063, 0.974), (0.058, 0.018, 0.020), "gear", "night_vision", head,
              0.004, Matrix.Rotation(-0.35, 4, "X")),
    ]
    for sign in (-1.0, 1.0):
        x = MIDDLE + sign * 0.0175
        pieces.append(rod("nv_tube", (x, 0.066, 0.968), (x, 0.050, 0.998), 0.0115, "gear",
                          "night_vision", head, 10, 0.0095))
    pieces.append(rod("roll", (MIDDLE - 0.078, 0.281, 0.632), (MIDDLE + 0.078, 0.281, 0.632), 0.026,
                      "roll", "bedroll", low_back, 12))
    for sign in (-1.0, 1.0):
        x = MIDDLE + sign * 0.045
        pieces.append(rod("roll_strap", (x - 0.005, 0.281, 0.632), (x + 0.005, 0.281, 0.632), 0.0275,
                          "strap", "bedroll", low_back, 12))
    pieces.append(block("radio", (MIDDLE - 0.060, 0.276, 0.766), (0.030, 0.026, 0.074), "belt", "radio",
                        back, 0.004))
    pieces.append(rod("radio_whip", (MIDDLE - 0.068, 0.280, 0.798), (MIDDLE - 0.080, 0.294, 0.930),
                      0.0024, "metal", "radio", back, 5, 0.0014))
    thigh = {"RightUpLeg": 1.0}
    lean = Matrix.Rotation(0.09, 4, "Y")
    pieces.append(block("holster", (MIDDLE - 0.140, 0.164, 0.432), (0.020, 0.046, 0.078), "belt",
                        "holster", thigh, 0.005, lean))
    pieces.append(block("holster_grip", (MIDDLE - 0.138, 0.180, 0.484), (0.014, 0.022, 0.034), "metal",
                        "holster", thigh, 0.003, lean @ Matrix.Rotation(-0.28, 4, "X")))
    return pieces


