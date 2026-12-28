"""병사 모델을 다시 입힌다: 쥔 손, 어깨 갑옷, 달라지는 장비, 새 UV와 손으로 나눈 옷감 텍스처.

python tools/asset_pipeline/dress_soldier.py -- <원본 soldier.glb> <나올 soldier.glb> [--size 1024] [--work 폴더]
(bpy, numpy, Pillow, scipy)

merge_character.py가 만든 GLB(편 손, 회색 한 장짜리 텍스처)를 받아
1. 소매의 모난 면을 둥글리고, 편 손을 잘라내고 build_arms.py의 장갑으로 바꾼다: 오른손은 손잡이를 쥐고(grip), 왼손은 덮개를 받치거나
   (support) 권총을 쥔 오른손을 감싼다(wrap).
2. 골라 보이는 부품(PARTS)을 더한다. 메시는 하나이고, 정점 색의 빨강에 부품 번호를 적어 두면 셰이더
   (game/world/shaders/avatar.gdshaderinc)가 고르지 않은 부품을 접는다. 그래서 그리기 호출이 늘지 않는다.
3. 면을 모양이 비슷한 덩어리로 묶어 UV를 새로 펴고, 원본의 그림과 노멀을 옮겨 굽는다.
4. 부위(ZONES)마다 색과 무늬와 때를 칠한다. 어디까지가 물드는 천인지는 점마다 둘레를 살펴 정하므로
   경계가 매끈하다. ORM의 빨강에 "팀 색으로 물드는 정도"를 적는다(가림은 색에 이미 곱했다).

원본은 저장소에 따로 두지 않는다. 다시 만들 때는 옛 커밋에서 꺼낸다(이미 입힌 모델을 넣으면 손이 두 번 잘린다):
  git show d65efb2:game/player/models/soldier.glb > /tmp/soldier_base.glb

뼈대와 동작은 그대로 다시 내보낸다. 좌표는 모델 키 1.0, 블렌더 축(+X 왼쪽, -Y 앞, +Z 위)이다.
"""
import heapq
import importlib.util
import math
import os
import sys

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image, ImageDraw
from scipy import ndimage, signal, sparse
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
## 몸의 가운데(x). 원본이 조금 비켜나 있다.
MIDDLE = 0.0292
## 원본의 손을 자르는 자리(팔 끝에서 잰 x)와 장갑의 배율(1.8 m 키, 멀리서도 손으로 읽히게 조금 크게).
WRIST = {"left": 0.4088, "right": -0.3505}
CUT = 0.004
GLOVE_SCALE = 1.06 / 1.8
GLOVE_TRIS = 720
## 소매(팔을 벌린 자세에서 가운데로부터의 거리)의 모난 면을 고르는 범위와 되풀이하는 횟수.
SLEEVE = (0.150, 0.372)
SLEEVE_ROUNDS = 10
## 소매 끝에서 오므리는 길이와 끝의 배율.
CUFF = 0.036
CUFF_SIZE = 0.80
## 골라 보이는 부품. game/player/avatar_look.gd의 번호와 같아야 한다.
PARTS = {"body": 0, "left_support": 1, "left_wrap": 2, "armor": 3, "night_vision": 4,
         "bedroll": 5, "radio": 6, "holster": 7}
PART_STEP = 16.0 / 255.0
## 굽는 지도(--keep으로 다시 칠할 때 읽는다).
MAPS = ("place", "facing", "zone", "shade", "crease", "color", "edge", "normal")
## 부위: [이름, 물드는 정도]. 번호는 굽는 동안만 쓴다.
ZONES = ["gear", "helmet", "shirt", "trousers", "pad", "boot", "glove", "face", "lens", "vest",
         "pack", "belt", "panel", "plate", "metal", "strap", "roll"]
Z = {name: index for index, name in enumerate(ZONES)}


def load_arms():
    spec = importlib.util.spec_from_file_location("build_arms", os.path.join(HERE, "build_arms.py"))
    module = importlib.util.module_from_spec(spec)
    source = open(os.path.join(HERE, "build_arms.py"), encoding="utf-8").read()
    exec(compile(source.replace("\nmain()", "\n"), "build_arms.py", "exec"), module.__dict__)
    return module


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


# ---------------------------------------------------------------- 메시


def cut_hands(body):
    """손목 바깥을 잘라내고 구멍을 막는다."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    # UV 솔기에서 갈라진 점을 먼저 붙인다. 갈라진 채로는 잘린 둘레가 닫히지 않아 막히지 않고, 소매 끝이 뚫려
    # 찢어진 조각처럼 보인다.
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    for side, at in WRIST.items():
        sign = 1.0 if side == "left" else -1.0
        geom = [g for g in list(bm.verts) + list(bm.edges) + list(bm.faces)]
        cut = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(at - sign * CUT, 0, 0),
                                     plane_no=(sign, 0, 0), clear_outer=True)
        edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        lids = bmesh.ops.holes_fill(bm, edges=edges, sides=0)["faces"]
        for lid in lids:
            lid.normal_update()
            if lid.normal.x * sign < 0.0:
                lid.normal_flip()
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(body.data)
    bm.free()


def smooth_sleeves(body):
    """소매의 모난 면을 둥글린다. 부풀렸다 줄이기를 번갈아 하므로(타우빈) 팔이 가늘어지지 않는다.
    원본의 모난 노멀도 버린다."""
    activate(body)
    if body.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    mesh = body.data
    points = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    edges = np.array([edge.vertices[:] for edge in mesh.edges])
    wide = np.abs(points[:, 0] - MIDDLE)
    inner, outer = SLEEVE
    share = np.clip((wide - inner) / 0.03, 0.0, 1.0) * np.clip((outer - wide) / 0.02, 0.0, 1.0)
    share *= points[:, 2] > 0.70
    count = np.zeros(len(points))
    np.add.at(count, edges[:, 0], 1.0)
    np.add.at(count, edges[:, 1], 1.0)
    for step in range(SLEEVE_ROUNDS * 2):
        total = np.zeros_like(points)
        np.add.at(total, edges[:, 0], points[edges[:, 1]])
        np.add.at(total, edges[:, 1], points[edges[:, 0]])
        move = total / np.maximum(count, 1.0)[:, None] - points
        points += move * (share * (0.5 if step % 2 == 0 else -0.52))[:, None]
    mesh.vertices.foreach_set("co", points.ravel())
    mesh.update()


def fit_cuffs(body):
    """소매 끝을 손목에 맞게 오므리고, 손을 따라 꺾여 삐져나오지 않게 손 뼈의 몫을 모두 아래팔로 옮긴다."""
    for side, at in WRIST.items():
        sign = 1.0 if side == "left" else -1.0
        cuff = [vert for vert in body.data.vertices
                if (at - vert.co.x) * sign < CUFF and vert.co.z > 0.70]
        middle = sum((vert.co for vert in cuff), Vector()) / len(cuff)
        for vert in cuff:
            near = 1.0 - max((at - vert.co.x) * sign - CUT, 0.0) / (CUFF - CUT)
            size = 1.0 - (1.0 - CUFF_SIZE) * near * near * (3.0 - 2.0 * near)
            vert.co.y = middle.y + (vert.co.y - middle.y) * size
            vert.co.z = middle.z + (vert.co.z - middle.z) * size
    groups = body.vertex_groups
    for cap in ("Left", "Right"):
        hand, fore = groups[cap + "Hand"].index, groups[cap + "ForeArm"]
        for vert in body.data.vertices:
            moved = sum(group.weight for group in vert.groups if group.group == hand)
            if moved > 0.0:
                fore.add([vert.index], moved, "ADD")
        groups[cap + "Hand"].remove(range(len(body.data.vertices)))


def ints(obj, name, value):
    """면마다 같은 정수 하나를 정점에 적는다(부품, 부위)."""
    layer = obj.data.attributes.new(name, "INT", "POINT")
    layer.data.foreach_set("value", np.full(len(obj.data.vertices), value, np.int32))


def rig(obj, weights):
    for bone, weight in weights.items():
        group = obj.vertex_groups.new(name=bone)
        group.add(range(len(obj.data.vertices)), weight, "REPLACE")


def add_glove(arms, pose, side, part):
    """build_arms.py의 장갑을 손 뼈 자리에 맞춘다(팔을 벌린 자세: 손끝이 바깥, 손등이 위, 엄지가 앞)."""
    glove = arms.build_glove("soldier_%s_%s" % (side, pose), pose)
    activate(glove)
    ratio = GLOVE_TRIS / sum(len(p.vertices) - 2 for p in glove.data.polygons)
    modifier = glove.modifiers.new("fewer", "DECIMATE")
    modifier.ratio = min(ratio, 1.0)
    bpy.ops.object.modifier_apply(modifier="fewer")
    # 손목 밴드는 아래팔을 따라간다: 손목이 꺾여도 소매 밖으로 삐져나오지 않는다. "data"는 편 자세의 자리다.
    along = [layer.color[1] for layer in glove.data.attributes["data"].data]
    # 오른손 장갑은 손끝 +Y, 손등 +Z, 엄지 -X다. 오른팔은 -X로 뻗으므로 왼쪽으로 90도 돌리면
    # 손끝이 -X, 엄지가 -Y(앞)가 된다. 왼손은 그것을 가운데에서 뒤집은 것이다.
    turn = Matrix.Rotation(math.radians(90.0), 4, "Z")
    place = Matrix.Translation((0.0, 0.0, 0.0)) @ turn @ Matrix.Scale(GLOVE_SCALE, 4)
    glove.data.transform(place)
    if side == "left":
        glove.data.transform(Matrix.Scale(-1.0, 4, Vector((1, 0, 0))))
        glove.data.flip_normals()
    glove.data.transform(Matrix.Translation((WRIST[side], 0.1963, 0.7847)))
    ints(glove, "part", part)
    ints(glove, "zone", Z["glove"])
    cap = "Left" if side == "left" else "Right"
    hand, fore = glove.vertex_groups.new(name=cap + "Hand"), glove.vertex_groups.new(name=cap + "ForeArm")
    for index, at in enumerate(along):
        weight = min(max((at + 0.022) / 0.03, 0.0), 1.0)
        hand.add([index], weight, "REPLACE")
        fore.add([index], 1.0 - weight, "REPLACE")
    return glove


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
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    ints(obj, "part", PARTS[part])
    ints(obj, "zone", Z[zone])
    rig(obj, weights)
    return obj


def shoulder_plate(name, side, outline, thick, place, zone, part, weights, bow=0.35):
    """모서리를 깎은 네모난 판을 어깨에 맞춰 휜다. outline은 (안팎 길이, 앞뒤 길이, 깎는 길이)."""
    long, wide, corner = outline
    rows, cols = 5, 7
    bm = bmesh.new()
    grid = {}
    for layer in (0, 1):
        for r in range(rows):
            for c in range(cols):
                u, v = r / (rows - 1) - 0.5, c / (cols - 1) - 0.5
                x, y = u * long, v * wide
                # 바깥쪽 두 모서리만 비스듬히 자른다(네모난 어깨).
                over = abs(y) - (wide * 0.5 - corner) + max(0.0, x - (long * 0.5 - corner))
                if x > long * 0.5 - corner and over > 0.0:
                    y -= math.copysign(over, y)
                drop = -bow * (y / wide) ** 2 * wide - bow * 0.9 * max(u + 0.1, 0.0) ** 2 * long
                grid[layer, r, c] = bm.verts.new((x, y, drop - layer * thick))
    for r in range(rows - 1):
        for c in range(cols - 1):
            q = [(r, c), (r + 1, c), (r + 1, c + 1), (r, c + 1)]
            bm.faces.new([grid[0, a, b] for a, b in q])
            bm.faces.new([grid[1, a, b] for a, b in reversed(q)])
    ring = [(0, c) for c in range(cols)] + [(r, cols - 1) for r in range(1, rows)] \
        + [(rows - 1, c) for c in range(cols - 2, -1, -1)] + [(r, 0) for r in range(rows - 2, 0, -1)]
    for i, (a, b) in enumerate(ring):
        n = ring[(i + 1) % len(ring)]
        bm.faces.new([grid[0, a, b], grid[0, n[0], n[1]], grid[1, n[0], n[1]], grid[1, a, b]])
    turn = place
    if side == "right":
        turn = Matrix.Scale(-1.0, 4, Vector((1, 0, 0))) @ place
    return finish_piece(name, bm, Matrix.Translation((MIDDLE, 0, 0)) @ turn, zone, part, weights)


def add_armor():
    """적만 차는 네모난 어깨 갑옷: 어깨 위의 넓은 판과 그 밑의 덧판, 위팔의 판. 목 뒤의 판까지 한 벌."""
    pieces = []
    for side in ("left", "right"):
        cap = "Left" if side == "left" else "Right"
        body = {"Spine2": 0.45, cap + "Shoulder": 0.55}
        top = Matrix.Translation((0.138, 0.188, 0.853)) @ Matrix.Rotation(0.20, 4, "Y")
        pieces.append(shoulder_plate("pad_" + side, side, (0.100, 0.118, 0.018), 0.009, top,
                                     "plate", "armor", body, 0.30))
        rim = Matrix.Translation((0.1405, 0.188, 0.8435)) @ Matrix.Rotation(0.20, 4, "Y")
        pieces.append(shoulder_plate("rim_" + side, side, (0.110, 0.128, 0.019), 0.007, rim,
                                     "metal", "armor", body, 0.30))
        arm = Matrix.Translation((0.196, 0.196, 0.839)) @ Matrix.Rotation(0.06, 4, "Y")
        pieces.append(shoulder_plate("lame_" + side, side, (0.066, 0.100, 0.016), 0.008, arm,
                                     "plate", "armor", {cap + "Arm": 1.0}, 0.42))
    nape = Matrix.Rotation(math.radians(20.0), 4, "X")
    pieces.append(block("nape", (MIDDLE, 0.250, 0.856), (0.120, 0.014, 0.048), "plate", "armor",
                        {"Spine2": 1.0}, 0.006, nape, taper=(0.72, 1.0)))
    return pieces


def add_kit():
    """사람마다 다르게 다는 장비: 헬멧의 야시경, 배낭 밑의 말이, 배낭 위의 무전기, 허벅지의 권총집. 모두 머리보다 낮거나 헬멧 안쪽이다."""
    head = {"Head": 1.0}
    back = {"Spine1": 0.5, "Spine2": 0.5}
    pieces = [
        block("nv_arm", (MIDDLE, 0.062, 0.968), (0.020, 0.040, 0.012), "metal", "night_vision", head,
              0.003, Matrix.Rotation(-0.35, 4, "X")),
        block("nv_body", (MIDDLE, 0.047, 0.976), (0.058, 0.018, 0.020), "gear", "night_vision", head,
              0.004, Matrix.Rotation(-0.35, 4, "X")),
    ]
    for sign in (-1.0, 1.0):
        x = MIDDLE + sign * 0.0175
        pieces.append(rod("nv_tube", (x, 0.050, 0.970), (x, 0.034, 1.000), 0.0115, "gear",
                          "night_vision", head, 10, 0.0095))
    pieces.append(rod("roll", (MIDDLE - 0.078, 0.290, 0.598), (MIDDLE + 0.078, 0.290, 0.598), 0.026,
                      "roll", "bedroll", back, 12))
    for sign in (-1.0, 1.0):
        x = MIDDLE + sign * 0.045
        pieces.append(rod("roll_strap", (x - 0.005, 0.290, 0.598), (x + 0.005, 0.290, 0.598), 0.0275,
                          "strap", "bedroll", back, 12))
    pieces.append(block("radio", (MIDDLE - 0.060, 0.288, 0.766), (0.030, 0.026, 0.074), "belt", "radio",
                        back, 0.004))
    pieces.append(rod("radio_whip", (MIDDLE - 0.068, 0.292, 0.798), (MIDDLE - 0.080, 0.306, 0.930),
                      0.0024, "metal", "radio", back, 5, 0.0014))
    thigh = {"RightUpLeg": 1.0}
    lean = Matrix.Rotation(0.09, 4, "Y")
    pieces.append(block("holster", (MIDDLE - 0.129, 0.164, 0.432), (0.020, 0.046, 0.078), "belt",
                        "holster", thigh, 0.005, lean))
    pieces.append(block("holster_grip", (MIDDLE - 0.127, 0.180, 0.484), (0.014, 0.022, 0.034), "metal",
                        "holster", thigh, 0.003, lean @ Matrix.Rotation(-0.28, 4, "X")))
    return pieces


def shade_vertices(obj, blockers, rays=64, length=0.10):
    """정점마다 둘레에 막힌 정도(1이 트임)를 적는다. blockers는 함께 보이는 것들뿐이다: 고르지 않아 접힐
    부품이 옷에 그림자를 남기면 안 된다."""
    points, faces = [], []
    for blocker in blockers:
        base = len(points)
        points += [v.co.copy() for v in blocker.data.vertices]
        faces += [tuple(base + index for index in p.vertices) for p in blocker.data.polygons]
    tree = BVHTree.FromPolygons(points, faces)
    golden = math.pi * (3.0 - math.sqrt(5.0))
    fan = []
    for index in range(rays):
        r = math.sqrt((index + 0.5) / rays)
        fan.append(Vector((r * math.cos(index * golden), r * math.sin(index * golden),
                           math.sqrt(1.0 - r * r))))
    shades = np.empty(len(obj.data.vertices), np.float32)
    for vertex in obj.data.vertices:
        turn = Vector((0, 0, 1)).rotation_difference(vertex.normal)
        start = vertex.co + vertex.normal * 0.0012
        seen = 0.0
        for way in fan:
            hit = tree.ray_cast(start, turn @ way, length)
            seen += 1.0 if hit[0] is None else (hit[3] / length) ** 0.8
        shades[vertex.index] = seen / rays
    layer = obj.data.attributes.new("shade", "FLOAT", "POINT")
    layer.data.foreach_set("value", shades)


def shade_all(body, pieces):
    armor = [p for p in pieces if p.data.attributes["part"].data[0].value == PARTS["armor"]]
    shade_vertices(body, [body])
    for piece in pieces:
        if piece in armor:
            shade_vertices(piece, [body, *armor])
        elif piece.name.endswith("_glove"):
            shade_vertices(piece, [piece])
        else:
            shade_vertices(piece, [body, piece])


def join(body, pieces):
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(body.data)
    bm.free()
    for poly in body.data.polygons:
        poly.use_smooth = True
    return body


# ---------------------------------------------------------------- UV


def face_table(body):
    mesh = body.data
    mesh.calc_loop_triangles()
    corners = np.array([p.vertices[:] for p in mesh.polygons])
    points = np.array([v.co[:] for v in mesh.vertices])
    a, b, c = points[corners[:, 0]], points[corners[:, 1]], points[corners[:, 2]]
    cross = np.cross(b - a, c - a)
    area = np.linalg.norm(cross, axis=1) * 0.5
    normal = cross / np.maximum(area[:, None] * 2.0, 1e-12)
    return corners, (a + b + c) / 3.0, normal, area


def neighbours(corners):
    edges = {}
    for face, (a, b, c) in enumerate(corners):
        for pair in ((a, b), (b, c), (c, a)):
            edges.setdefault((min(pair), max(pair)), []).append(face)
    around = [[] for _ in range(len(corners))]
    for faces in edges.values():
        for first in faces:
            for second in faces:
                if first != second:
                    around[first].append(second)
    return around, edges


def make_charts(corners, center, normal, area, tone, count, rounds=9):
    """면을 count개쯤의 둥글고 고른 덩어리로 묶는다(변분 근사: 대표 방향에서 가장 덜 벗어나는 면부터 붙인다)."""
    around, edges = neighbours(corners)
    # 잔주름에 흔들리지 않게 방향을 둘레와 고르게 한다.
    smooth = normal * area[:, None]
    for _ in range(6):
        spread = smooth.copy()
        for face, others in enumerate(around):
            for other in others:
                spread[face] += smooth[other]
        smooth = spread
    smooth /= np.maximum(np.linalg.norm(smooth, axis=1, keepdims=True), 1e-12)
    # 이어지지 않은 조각마다 씨앗이 하나는 있어야 한다.
    piece = np.full(len(corners), -1)
    pieces = 0
    for face in range(len(corners)):
        if piece[face] >= 0:
            continue
        stack = [face]
        piece[face] = pieces
        while stack:
            for other in around[stack.pop()]:
                if piece[other] < 0:
                    piece[other] = pieces
                    stack.append(other)
        pieces += 1
    rng = np.random.default_rng(3)
    seeds = [int(np.argmax(np.where(piece == p, area, -1.0))) for p in range(pieces)]
    seeds += list(rng.choice(len(corners), count, p=area / area.sum(), replace=False))
    chart = np.full(len(corners), -1)
    for step in range(rounds):
        chart[:] = -1
        way = smooth[seeds].copy()
        color = tone[seeds].copy()
        heap = []
        for index, seed in enumerate(seeds):
            heapq.heappush(heap, (0.0, index, seed))
        reach = np.array([center[s] for s in seeds])
        while heap:
            cost, index, face = heapq.heappop(heap)
            if chart[face] >= 0:
                continue
            chart[face] = index
            for other in around[face]:
                if chart[other] >= 0:
                    continue
                off = 1.0 - float(smooth[other] @ way[index])
                far = float(np.linalg.norm(center[other] - reach[index]))
                odd = 0.35 * abs(tone[other] - color[index])
                heapq.heappush(heap, (off + odd + far * 1.6 + (9.0 if off > 0.95 else 0.0),
                                      index, other))
        if step == rounds - 1:
            break
        fresh = []
        for index in range(len(seeds)):
            mine = np.nonzero(chart == index)[0]
            if len(mine) == 0:
                continue
            mean = (smooth[mine] * area[mine, None]).sum(0)
            mean /= max(np.linalg.norm(mean), 1e-9)
            mid = np.average(center[mine], axis=0, weights=area[mine])
            fresh.append(int(mine[np.argmin(
                1.0 - smooth[mine] @ mean + np.linalg.norm(center[mine] - mid, axis=1) * 2.0)]))
        seeds = fresh
    return chart, edges


def split_crumpled(chart, center, area, uv):
    """펴 보니 뒤집히거나 심하게 찌그러진 덩어리(대롱 모양)를 긴 쪽에서 둘로 나눈다. 나눈 수를 돌려준다."""
    signed = flat_area(uv)
    count = chart.max() + 1
    broken = 0
    for index in range(count):
        faces = np.nonzero(chart == index)[0]
        if len(faces) < 6:
            continue
        side = 1.0 if signed[faces].sum() >= 0.0 else -1.0
        folded = area[faces][signed[faces] * side <= 0.0].sum() / area[faces].sum()
        ratio = np.abs(signed[faces]) / area[faces].clip(1e-12)
        spread = np.percentile(ratio, [8, 92])
        if folded < 0.01 and spread[1] < spread[0] * 4.5:
            continue
        offset = center[faces] - center[faces].mean(axis=0)
        long = np.linalg.svd(offset, full_matrices=False)[2][0]
        chart[faces[offset @ long > 0.0]] = count + broken
        broken += 1
    return broken


def corner_uv(mesh, name):
    uv = np.empty(len(mesh.loops) * 2)
    mesh.uv_layers[name].data.foreach_get("uv", uv)
    return uv.reshape(-1, 3, 2)


def flat_area(uv):
    first, second = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    return (first[:, 0] * second[:, 1] - first[:, 1] * second[:, 0]) * 0.5


def place_all(pieces, scale, grid, gap):
    """큰 덩어리부터 왼쪽 아래의 빈자리에 넣는다. 겹치는지는 합성곱으로 한꺼번에 잰다. 안 들어가면 None."""
    taken = np.zeros((grid, grid), np.float32)
    spots = {}
    rows, cols = np.mgrid[0:grid, 0:grid]
    for index, piece in pieces:
        best = None
        for turn in range(4):
            angle = turn * math.pi / 4.0
            spin = np.array([[math.cos(angle), -math.sin(angle)], [math.sin(angle), math.cos(angle)]])
            flat = piece @ spin * scale * grid
            flat -= flat.reshape(-1, 2).min(axis=0) - gap - 1.0
            wide, high = np.ceil(flat.reshape(-1, 2).max(axis=0) + gap + 1.0).astype(int)
            if wide >= grid or high >= grid:
                continue
            mask = Image.new("L", (int(wide), int(high)))
            draw = ImageDraw.Draw(mask)
            for triangle in flat:
                draw.polygon([tuple(p) for p in triangle], fill=1, outline=1)
            shape = ndimage.binary_dilation(np.asarray(mask) > 0, iterations=gap)
            hits = signal.fftconvolve(taken, shape[::-1, ::-1].astype(np.float32), mode="valid")
            free = hits < 0.5
            if not free.any():
                continue
            score = np.where(free, rows[:free.shape[0], :free.shape[1]] + high
                             + 0.35 * (cols[:free.shape[0], :free.shape[1]] + wide), np.inf)
            at = np.unravel_index(np.argmin(score), score.shape)
            if best is None or score[at] < best[0]:
                best = (score[at], at, shape, flat)
        if best is None:
            return None
        _score, (row, col), shape, flat = best
        taken[row:row + shape.shape[0], col:col + shape.shape[1]] += shape
        spots[index] = (flat + [col, row]) / grid
    return spots


def pack(uv, area, chart, grid=768, gap=1):
    """덩어리마다 넓이를 실제 넓이에 맞추고, 다 들어가는 가장 큰 배율을 찾아 빈틈없이 놓는다."""
    signed = flat_area(uv)
    pieces = []
    for index in np.unique(chart):
        mine = chart == index
        flat = max(np.abs(signed[mine]).sum(), 1e-12)
        pieces.append((index, uv[mine] * math.sqrt(area[mine].sum() / flat / area.sum())))
    pieces.sort(key=lambda item: -np.prod(np.ptp(item[1].reshape(-1, 2), axis=0)))
    low, high, best = 0.55, 0.95, None
    for _ in range(6):
        middle = (low + high) * 0.5
        spots = place_all(pieces, middle, grid, gap)
        if spots is None:
            high = middle
        else:
            low, best = middle, spots
    placed = np.empty_like(uv)
    for index, _piece in pieces:
        placed[chart == index] = best[index]
    return placed


def islands(chart, edges):
    """솔기로 갈라져 서로 떨어진 조각마다 새 번호를 준다. 떨어진 조각을 한 덩어리로 놓으면 그 사이가 모두
    버려져 그림이 흐려지고, 심하면 다 들어가지 않는다."""
    joined = [faces for faces in edges.values()
              if len(faces) == 2 and chart[faces[0]] == chart[faces[1]]]
    first, second = np.array(joined).T
    links = sparse.coo_matrix((np.ones(len(first)), (first, second)), shape=(len(chart),) * 2)
    return sparse.csgraph.connected_components(links, directed=False)[1]


def unwrap(body, luma, count):
    corners, center, normal, area = face_table(body)
    chart, edges = make_charts(corners, center, normal, area, luma, count)
    mesh = body.data
    fresh = mesh.uv_layers.new(name="atlas")
    mesh.uv_layers.active = fresh
    activate(body)
    for _round in range(6):
        for edge in mesh.edges:
            faces = edges.get((min(edge.vertices), max(edge.vertices)), [])
            edge.use_seam = bool(len(faces) != 2 or chart[faces[0]] != chart[faces[1]])
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.003)
        bpy.ops.uv.minimize_stretch(iterations=40)
        bpy.ops.object.mode_set(mode="OBJECT")
        broken = split_crumpled(chart, center, area, corner_uv(mesh, "atlas"))
        print("UV round", _round, "charts", len(np.unique(chart)), "split", broken)
        if broken == 0:
            break
    chart = islands(chart, edges)
    uv = pack(corner_uv(mesh, "atlas"), area, chart)
    mesh.uv_layers["atlas"].data.foreach_set("uv", uv.reshape(-1))
    signed = flat_area(uv)
    stretch = np.abs(signed) / np.abs(signed).sum() / np.maximum(area / area.sum(), 1e-12)
    print("UV charts %d used %.2f stretch p5 %.2f p95 %.2f" % (
        len(np.unique(chart)), np.abs(signed).sum(), *np.percentile(stretch, [5, 95])))


# ---------------------------------------------------------------- 굽기


def bake(body, size, work):
    """새 UV에 자리, 방향, 부위, 가림, 원본의 밝기, 뾰족한 정도, 노멀을 굽는다(MAPS)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 0
    scene.render.bake.use_clear = True
    mat = body.data.materials[0]
    tree = mat.node_tree
    nodes, links = tree.nodes, tree.links
    out = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
    keep = out.inputs["Surface"].links[0].from_socket
    old_uv = nodes.new("ShaderNodeUVMap")
    old_uv.uv_map = "UVMap"
    textures = {n.image.name: n for n in nodes if n.type == "TEX_IMAGE"}
    for node in textures.values():
        links.new(old_uv.outputs[0], node.inputs["Vector"])
    normal_node = next(n for n in nodes if n.type == "NORMAL_MAP")
    normal_node.uv_map = "UVMap"
    target = nodes.new("ShaderNodeTexImage")
    emit = nodes.new("ShaderNodeEmission")
    geometry = nodes.new("ShaderNodeNewGeometry")
    zone = nodes.new("ShaderNodeAttribute")
    zone.attribute_name = "zone"
    shade = nodes.new("ShaderNodeAttribute")
    shade.attribute_name = "shade"
    crease = nodes.new("ShaderNodeAttribute")
    crease.attribute_name = "data"
    # 더한 부품은 원본 그림이 없다.
    body.data.uv_layers.active = body.data.uv_layers["atlas"]
    activate(body)
    maps = {}

    def run(name, socket, kind="EMIT", samples=1, noncolor=True):
        path = os.path.join(work, "bake_%s_%d.npy" % (name, size))
        image = bpy.data.images.new("bake_" + name, size, size, alpha=True, float_buffer=True)
        image.colorspace_settings.name = "Non-Color" if noncolor else "sRGB"
        target.image = image
        nodes.active = target
        scene.cycles.samples = samples
        if socket is not None:
            links.new(socket, emit.inputs["Color"])
            links.new(emit.outputs[0], out.inputs["Surface"])
        else:
            links.new(keep, out.inputs["Surface"])
        extra = {"normal_space": "TANGENT"} if kind == "NORMAL" else {}
        bpy.ops.object.bake(type=kind, margin=0, **extra)
        data = np.empty(size * size * 4, np.float32)
        image.pixels.foreach_get(data)
        maps[name] = data.reshape(size, size, 4)[::-1].copy()
        np.save(path, maps[name])
        bpy.data.images.remove(image)
        print("BAKE", name)

    run("place", geometry.outputs["Position"])
    run("facing", geometry.outputs["Normal"])
    run("zone", zone.outputs["Fac"])
    run("shade", shade.outputs["Fac"])
    run("crease", crease.outputs["Color"])
    run("color", textures["Image_0"].outputs["Color"])
    run("edge", geometry.outputs["Pointiness"])
    run("normal", None, "NORMAL", 4)
    links.new(keep, out.inputs["Surface"])
    for node in (target, emit, geometry, zone, shade, crease, old_uv):
        nodes.remove(node)
    return maps


def export(objects, out, images):
    """새 그림을 입혀 GLB로 내보낸다. 정점 색의 빨강은 부품 번호다."""
    body = next(o for o in objects if o.type == "MESH")
    mesh = body.data
    part = np.empty(len(mesh.vertices), np.int32)
    mesh.attributes["part"].data.foreach_get("value", part)
    for name in ("part", "zone", "data", "shade"):
        if name in mesh.attributes:
            mesh.attributes.remove(mesh.attributes[name])
    colors = mesh.color_attributes.new(name="part_color", type="FLOAT_COLOR", domain="POINT")
    paint = np.ones((len(part), 4), np.float32)
    paint[:, 0] = part * PART_STEP
    paint[:, 1] = paint[:, 2] = 0.0
    colors.data.foreach_set("color", paint.ravel())
    mesh.color_attributes.active_color = colors
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("part_color")
    for name in [layer.name for layer in mesh.uv_layers if layer.name != "atlas"]:
        mesh.uv_layers.remove(mesh.uv_layers[name])
    mesh.uv_layers["atlas"].name = "UVMap"
    tree = mesh.materials[0].node_tree
    for node in tree.nodes:
        if node.type == "TEX_IMAGE":
            node.image = images[node.image.name]
        elif node.type == "NORMAL_MAP":
            node.uv_map = "UVMap"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out, export_format="GLB", use_selection=True, export_yup=True,
        export_image_format="JPEG", export_image_quality=90,
        export_animations=True, export_animation_mode="NLA_TRACKS",
        export_optimize_animation_size=True, export_force_sampling=True, export_skins=True,
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
    )
    print("SOLDIER tris=%d bytes=%d" % (len(mesh.polygons), os.path.getsize(out)))


def face_tone(body, image):
    """면 가운데의 원본 밝기(천은 밝고 장비는 어둡다). 덩어리를 옷과 장비의 경계에서 나누는 데 쓴다."""
    size = image.size[0]
    pixels = np.empty(size * size * 4, np.float32)
    image.pixels.foreach_get(pixels)
    luma = pixels.reshape(size, size, 4)[:, :, :3].mean(axis=2)
    mesh = body.data
    uv = np.empty(len(mesh.loops) * 2)
    mesh.uv_layers["UVMap"].data.foreach_get("uv", uv)
    middle = uv.reshape(-1, 3, 2).mean(axis=1) % 1.0
    at = np.clip((middle * size).astype(int), 0, size - 1)
    return np.clip((luma[at[:, 1], at[:, 0]] - 0.30) / 0.2, 0.0, 1.0)


def build(source, work, size, charts):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=source)
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and not obj.find_armature():
            bpy.data.objects.remove(obj, do_unlink=True)
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = next(o for o in bpy.data.objects if o.type == "MESH")
    armature.data.pose_position = "REST"
    arms = load_arms()
    cut_hands(body)
    activate(body)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-6)
    bpy.ops.object.mode_set(mode="OBJECT")
    smooth_sleeves(body)
    fit_cuffs(body)
    ints(body, "part", 0)
    ints(body, "zone", 0)
    body.data.attributes.new("data", "FLOAT_COLOR", "POINT")
    pieces = [add_glove(arms, "grip", "right", PARTS["body"]),
              add_glove(arms, "support", "left", PARTS["left_support"]),
              add_glove(arms, "wrap", "left", PARTS["left_wrap"]), *add_armor(), *add_kit()]
    print("BODY tris", len(body.data.polygons),
          [(p.name, len(p.data.polygons)) for p in pieces])
    shade_all(body, pieces)
    for piece in pieces:
        piece.data.uv_layers.new(name="UVMap")
        piece.data.materials.clear()
        piece.data.materials.append(body.data.materials[0])
    join(body, pieces)
    unwrap(body, face_tone(body, bpy.data.images["Image_0"]), charts)
    maps = bake(body, size, work)
    armature.data.pose_position = "POSE"
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, "soldier.blend"))
    return maps


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    source, out = args[0], args[1]
    options = dict(zip(args[2::2], args[3::2]))
    size = int(options.get("--size", "1024"))
    work = options.get("--work", os.path.join(os.path.dirname(out) or ".", "work"))
    os.makedirs(work, exist_ok=True)
    # 넉넉한 크기로 굽고 칠한 뒤 절반으로 줄인다. --keep을 주면 앞서 구운 것을 그대로 쓴다.
    big = size * 2
    if "--keep" in options:
        bpy.ops.wm.open_mainfile(filepath=os.path.join(work, "soldier.blend"))
        maps = {name: np.load(os.path.join(work, "bake_%s_%d.npy" % (name, big)))
                for name in MAPS}
    else:
        maps = build(source, work, big, int(options.get("--charts", "90")))
    sys.path.insert(0, HERE)
    import soldier_paint
    pictures = soldier_paint.paint(maps, size)
    images = {}
    for name, picture in pictures.items():
        path = os.path.join(work, name + ".png")
        Image.fromarray(picture).save(path)
        image = bpy.data.images.load(path)
        image.name = "new_" + name
        image.colorspace_settings.name = "sRGB" if name == "Image_0" else "Non-Color"
        images[name] = image
    for name, image in images.items():
        old = bpy.data.images.get(name)
        old.name = "old_" + name
        image.name = name
        for mat in bpy.data.materials:
            for node in mat.node_tree.nodes if mat.node_tree else []:
                if node.type == "TEX_IMAGE" and node.image == old:
                    node.image = image
    objects = [o for o in bpy.data.objects if o.type in ("ARMATURE", "MESH")]
    export(objects, out, images)


if __name__ == "__main__":
    main()
