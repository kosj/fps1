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
GLOVE_TRIS = 560
## 소매(팔을 벌린 자세에서 가운데로부터의 거리)의 모난 면을 고르는 범위와 되풀이하는 횟수.
SLEEVE = (0.150, 0.372)
SLEEVE_ROUNDS = 10
## 소매 끝에서 오므리는 길이와 끝의 배율.
CUFF = 0.036
CUFF_SIZE = 0.80
## 골라 보이는 부품. game/player/avatar_look.gd의 번호와 같아야 한다.
PARTS = {"body": 0, "left_support": 1, "left_wrap": 2, "armor": 3, "night_vision": 4,
         "bedroll": 5, "radio": 6, "holster": 7, "ally": 8, "enemy": 9, "heavy": 10}
PART_STEP = 16.0 / 255.0
## 굽는 지도(--keep으로 다시 칠할 때 읽는다).
MAPS = ("place", "facing", "zone", "shade", "crease", "color", "edge", "normal")
## 부위: [이름, 물드는 정도]. 번호는 굽는 동안만 쓴다.
ZONES = ["gear", "helmet", "shirt", "trousers", "pad", "boot", "glove", "face", "lens", "vest",
         "pack", "belt", "panel", "plate", "metal", "strap", "roll", "brim", "scarf", "slab"]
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
    if callable(weights):
        for vert in obj.data.vertices:
            for bone, weight in weights(vert.co).items():
                group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                group.add([vert.index], weight, "REPLACE")
        return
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


def shell(name, rows, zone, part, weights, side="left"):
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
    return shell(name, folded, zone, "armor", weights, side)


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
    pieces.append(shell("nape", nape, "plate", "armor", {"Spine2": 1.0}))
    return pieces


def ring(center, radii, height, count, wave=0.0):
    """가운데를 도는 점의 줄. 앞(-Y)에서 시작해 한 바퀴. wave는 양옆이 들리는 높이."""
    points = []
    for step in range(count + 1):
        angle = 2.0 * math.pi * step / count
        points.append((center[0] + math.sin(angle) * radii[0], center[1] - math.cos(angle) * radii[1],
                       height + wave * math.sin(angle) ** 2))
    return points


def add_ally_kit():
    """아군의 차림: 헬멧 덮개에 달린 둥근 챙과 띠, 목에 두른 두건. 적의 네모난 윤곽과 반대로 둥글다."""
    head = {"Head": 1.0}
    neck = {"Neck": 0.5, "Spine2": 0.5}
    middle = (0.0, 0.146)
    brim = [ring(middle, (0.066, 0.078), 0.9610, 20), ring(middle, (0.089, 0.101), 0.9545, 20),
            ring(middle, (0.103, 0.117), 0.9430, 20, 0.008), ring(middle, (0.1025, 0.1165), 0.9405, 20, 0.008),
            ring(middle, (0.066, 0.078), 0.9520, 20)]
    band = [ring(middle, (0.0835, 0.0945), 0.9555, 20), ring(middle, (0.0790, 0.0900), 0.9665, 20),
            ring(middle, (0.064, 0.074), 0.9700, 20)]
    around = (0.0, 0.158)
    scarf = [ring(around, (0.050, 0.056), 0.876, 14), ring(around, (0.066, 0.074), 0.872, 14),
             ring(around, (0.075, 0.086), 0.856, 14), ring(around, (0.066, 0.080), 0.838, 14)]
    return [shell("brim", brim, "brim", "ally", head), shell("band", band, "strap", "ally", head),
            shell("scarf", scarf, "scarf", "ally", neck)]


def add_enemy_kit():
    """적의 차림: 얼굴을 덮는 각진 판과 눈구멍, 귀를 덮는 판, 가슴의 두꺼운 판."""
    head = {"Head": 1.0}
    mask = []
    for z, front, wide in ((0.9500, 0.0480, 0.066), (0.9340, 0.0420, 0.070), (0.9080, 0.0400, 0.069),
                           (0.8820, 0.0480, 0.058), (0.8660, 0.0620, 0.044), (0.8640, 0.0760, 0.038)):
        mask.append([(x * wide, front + 0.060 * abs(x) ** 2.2, z) for x in (-1.0, -0.62, -0.22, 0.22, 0.62, 1.0)])
    slit = []
    for z, out in ((0.9365, -0.0005), (0.9350, 0.0022), (0.9250, 0.0022), (0.9235, -0.0005)):
        slit.append([(x * 0.0695, 0.0415 + 0.060 * abs(x) ** 2.2 - out, z + 0.004 * abs(x))
                     for x in (-0.80, -0.55, -0.22, 0.22, 0.55, 0.80)])
    pieces = [shell("mask", mask, "pad", "enemy", head), shell("slit", slit, "lens", "enemy", head)]
    for sign in (-1.0, 1.0):
        turn = Matrix.Rotation(sign * 0.10, 4, "Y")
        pieces.append(block("ear", (MIDDLE + sign * 0.0790, 0.146, 0.922), (0.014, 0.048, 0.046), "pad",
                            "enemy", head, 0.004, turn))
    chest = {"Spine2": 0.75, "Spine1": 0.25}
    pieces.append(block("placard", (MIDDLE, 0.0520, 0.762), (0.128, 0.032, 0.098), "plate", "enemy", chest,
                        0.006, Matrix.Rotation(-0.10, 4, "X"), taper=(0.80, 0.9)))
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
    pieces.append(shell("collar", collar, "slab", "heavy", {"Spine2": 1.0}))
    for sign, cap in ((-1.0, "Right"), (1.0, "Left")):
        thigh, shin = {cap + "UpLeg": 1.0}, {cap + "Leg": 1.0}
        pieces.append(block("thigh", (MIDDLE + sign * 0.082, 0.0880, 0.430), (0.088, 0.034, 0.130), "slab",
                            "heavy", thigh, 0.008, taper=(1.1, 1.0)))
        pieces.append(block("shin", (MIDDLE + sign * 0.101, 0.1240, 0.180), (0.076, 0.034, 0.130), "slab",
                            "heavy", shin, 0.008, taper=(1.1, 1.0)))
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
    def together(number):
        return [p for p in pieces if p.data.attributes["part"].data[0].value == PARTS[number]]

    armor, foes, heavy = together("armor"), together("enemy"), together("heavy")
    shade_vertices(body, [body])
    for piece in pieces:
        if piece in armor:
            shade_vertices(piece, [body, *armor])
        elif piece in foes:
            shade_vertices(piece, [body, *foes])
        elif piece in heavy:
            shade_vertices(piece, [body, *heavy])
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


def use_firm_normals(body):
    """더한 부품의 노멀을 firm_normals의 것으로 정한다. 몸과 장갑은 그대로다."""
    mesh = body.data
    firm = np.empty(len(mesh.vertices) * 3)
    mesh.attributes["firm"].data.foreach_get("vector", firm)
    firm = firm.reshape(-1, 3)
    normals = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("normal", normals)
    normals = np.where((np.abs(firm).sum(axis=1) > 0.5)[:, None], firm, normals.reshape(-1, 3))
    mesh.normals_split_custom_set_from_vertices(normals.tolist())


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
    for name in ("part", "zone", "data", "shade", "firm"):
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
              add_glove(arms, "wrap", "left", PARTS["left_wrap"]), *add_armor(), *add_kit(),
              *add_ally_kit(), *add_enemy_kit(), *add_heavy_kit()]
    print("BODY tris", len(body.data.polygons),
          [(p.name, len(p.data.polygons)) for p in pieces])
    shade_all(body, pieces)
    for piece in pieces:
        piece.data.uv_layers.new(name="UVMap")
        piece.data.materials.clear()
        piece.data.materials.append(body.data.materials[0])
    join(body, pieces)
    unwrap(body, face_tone(body, bpy.data.images["Image_0"]), charts)
    use_firm_normals(body)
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
