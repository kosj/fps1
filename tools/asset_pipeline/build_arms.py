"""1인칭 팔(장갑 낀 손과 소매)을 코드로 만들어 GLB와 텍스처 두 장으로 내보낸다.

python tools/asset_pipeline/build_arms.py -- <모델 폴더> [--preview <png>]
    (bpy, numpy, scipy, scikit-image, Pillow)

모델 폴더에 arms.glb, arm_skin.jpg(색), arm_relief.jpg(노멀 R·G와 거칠기 B)를 쓴다.

장갑은 편 손 하나를 거리장(arm_glove.py)으로 만들어 한 번만 펼치고(UV) 칠한다. 자세(arm_glove.POSES)마다
그 메시를 굽혀 쓰므로 팔 다섯이 텍스처 한 벌을 함께 쓴다: 오른손은 손잡이를 쥐고(arm_r), 왼손은 총열 덮개를
받친다(arm_l). 권총은 손잡이 뒤를 덮는 오른손(arm_r_pistol)과 그 위를 감싼 왼손(arm_l_grip)이 쥐고, 던지는 손은
수류탄을 쥔다(hand_throw).
소매의 주름은 sleeve_folds.py가 만든 높이다. 큰 굴곡은 메시에, 나머지는 노멀 맵에 넣는다.

정점 색: R 가림(자세마다 다르다. 손가락 사이가 어둡다), G 부위(REGIONS), B 얼룩무늬의 자리(팔마다 다르다).
셰이더는 game/world/shaders/arm.gdshaderinc다.

좌표(블렌더): 원점이 손목, 손끝이 +Y, 손등이 +Z, 오른손의 엄지는 -X 쪽.
GLB로 내보내면 Godot에서 손끝이 -Z, 손등이 +Y다(game/weapons/view_model.gd의 _aim_arm과 같은 약속).
"""
import math
import os
import sys

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
sys.path.insert(0, HERE)
import arm_glove  # noqa: E402
import sleeve_folds  # noqa: E402

## 부위 번호(정점 색 G). 셰이더가 이 값으로 잔결과 얼룩무늬를 고른다.
REGIONS = {"sleeve": 0.0, "cuff": 0.2, "glove": 0.4, "strap": 0.6}
## 얼룩무늬의 자리(정점 색 B): 두 팔의 무늬가 거울처럼 같아 보이지 않게 한다.
CAMO_SHIFT = {"arm_r": 0.1, "arm_r_pistol": 0.1, "arm_l": 0.55, "arm_l_grip": 0.55, "hand_throw": 0.8}
## 가림을 잴 때 쏘는 광선 수와 길이(m).
RAYS = 72
RAY_LENGTH = 0.06
## 장갑 그물의 네모 수(삼각형은 두 배).
GLOVE_QUADS = 2100
## 텍스처의 크기와, 그 안에서 장갑이 차지하는 아래쪽 몫. 나머지는 소매의 띠다.
SIZE = 1024
GLOVE_SHARE = 0.64
## 손목 조각의 번호(unwrap_glove).
WRIST_SIDE = 12
## 소매: 손목 쪽 끝과 먼 끝(y), 고리와 칸의 수.
NEAR, FAR = -0.062, -0.62
RINGS, SEGMENTS = 32, 30
FLAT, LIFT = 0.88, -0.004


def link(name, mesh):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def coords(mesh):
    out = np.empty(len(mesh.vertices) * 3, np.float64)
    mesh.vertices.foreach_get("co", out)
    return out.reshape(-1, 3)


def move(mesh, points):
    mesh.vertices.foreach_set("co", np.asarray(points, np.float32).ravel())
    mesh.update()


def smooth(obj):
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    return obj


def ints(mesh, name, value):
    layer = mesh.attributes.new(name, "INT", "POINT")
    layer.data.foreach_set("value", np.full(len(mesh.vertices), value, np.int32))


# ---------------------------------------------------------------- 장갑


def open_glove(name="glove", faces=GLOVE_QUADS, pitch=0.0013):
    """편 손의 장갑 메시. 거리장의 겉면을 뽑아 고른 네모 그물로 다시 짠다(손가락을 도는 줄이 생겨 관절에서
    매끈하게 굽는다). 그물을 겉면에 다시 붙인다."""
    from skimage import measure
    low, high = np.array([-0.088, -0.082, -0.055]), np.array([0.078, 0.212, 0.036])
    count = np.ceil((high - low) / pitch).astype(int)
    axes = [low[i] + pitch * np.arange(count[i]) for i in range(3)]
    field = np.empty(count, np.float32)
    grid = np.stack(np.meshgrid(axes[1], axes[2], indexing="ij"), axis=-1).reshape(-1, 2)
    for index, x in enumerate(axes[0]):
        slab = np.concatenate([np.full((len(grid), 1), x), grid], axis=1)
        field[index] = arm_glove.distance(slab).reshape(count[1], count[2])
    points, triangles, _normal, _value = measure.marching_cubes(field, 0.0, allow_degenerate=False)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata((points * pitch + low).tolist(), [], triangles[:, ::-1].tolist())
    mesh.update()
    obj = link(name, mesh)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    # 겹친 점과 넓이 없는 면이 남으면 그물을 다시 짤 수 없다.
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=pitch * 0.02)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=pitch * 0.01)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    print("GLOVE open edges", sum(not edge.is_manifold for edge in bm.edges))
    bm.to_mesh(mesh)
    bm.free()
    activate(obj)
    # 0.1 mm보다 짧은 변을 넓이 없는 것으로 보므로 백 배로 키워 짠다.
    obj.data.transform(Matrix.Scale(100.0, 4))
    bpy.ops.object.quadriflow_remesh(
        use_mesh_symmetry=False, mode="FACES", target_faces=faces, seed=1)
    points = coords(obj.data) / 100.0
    for _round in range(4):
        way = slope_of(points)
        points -= way * arm_glove.distance(points)[:, None] * 0.8
    move(obj.data, points)
    print("GLOVE faces", len(obj.data.polygons), "vertices", len(obj.data.vertices))
    return smooth(obj)


def slope_of(points, eps=0.0007):
    """거리장이 가장 빨리 커지는 쪽(겉면의 진짜 법선)."""
    way = np.zeros_like(points)
    for corner in np.array([[1, 1, 1], [1, -1, -1], [-1, 1, -1], [-1, -1, 1]], float):
        way += corner * arm_glove.distance(points + corner * eps)[:, None]
    return way / np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-9)


def tube(name, profile, segments, flat=FLAT, lift=LIFT, start=0.0):
    """팔을 감는 관. profile은 [(y, 반지름)] 또는 [(y, 칸마다의 반지름)]. UV는 [길이 순번, 둘레 0~1]."""
    bm = bmesh.new()
    layer = bm.loops.layers.uv.new("uv")
    grid = []
    for y, radius in profile:
        row = []
        for seg in range(segments):
            angle = start + 2.0 * math.pi * seg / segments
            r = radius[seg] if hasattr(radius, "__len__") else radius
            row.append(bm.verts.new((math.cos(angle) * r, y, math.sin(angle) * r * flat + lift)))
        grid.append(row)
    travelled = [0.0]
    for (y0, r0), (y1, r1) in zip(profile, profile[1:]):
        travelled.append(travelled[-1] + math.hypot(y1 - y0, float(np.mean(r1)) - float(np.mean(r0))))
    for ring in range(len(grid) - 1):
        for seg in range(segments):
            after = (seg + 1) % segments
            face = bm.faces.new((grid[ring][seg], grid[ring][after], grid[ring + 1][after],
                                 grid[ring + 1][seg]))
            spots = ((ring, seg), (ring, seg + 1), (ring + 1, seg + 1), (ring + 1, seg))
            for loop, (a, b) in zip(face.loops, spots):
                loop[layer].uv = (travelled[a], b / segments)
    # 양 끝이 뚫린 관은 바깥을 저절로 알 수 없다. 첫 마디가 바깥을 보게 맞춘다(접힌 안쪽은 따라 뒤집힌다).
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    center = Vector((0.0, profile[0][0], lift))
    if (bm.faces[0].calc_center_median() - center).dot(bm.faces[0].normal) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return smooth(link(name, mesh))


def strap():
    """손목의 조임끈과 그 끝(찍찍이를 덮는 고무 판)."""
    ring = tube("strap", [(-0.0042, 0.0282), (-0.0035, 0.0298), (0.0122, 0.0302),
                          (0.0128, 0.0286)], 30, flat=0.82, lift=-0.003)
    ints(ring.data, "given", 1)
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    tab = bpy.context.active_object
    tab.matrix_world = Matrix.Translation((0.006, 0.0042, 0.0217)) @ Matrix.Diagonal(
        (0.0125, 0.0082, 0.0024, 1.0))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bevel = tab.modifiers.new("bevel", "BEVEL")
    bevel.width = 0.0016
    bevel.segments = 2
    bpy.ops.object.modifier_apply(modifier="bevel")
    ints(tab.data, "given", 2)
    return [ring, smooth(tab)]


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = joined.data.name = name
    return joined


def unwrap_glove(obj):
    """손바닥과 손가락마다 등과 안쪽의 두 조각으로 가르고, 텍스처의 아래쪽 GLOVE_SHARE에 담는다.
    1 m가 UV로 몇인지를 돌려준다."""
    mesh = obj.data
    given = np.empty(len(mesh.vertices), np.int32)
    mesh.attributes["given"].data.foreach_get("value", given)
    side = {}
    for poly in mesh.polygons:
        index = arm_glove.owner(np.array(poly.center)[None])[0][0]
        way = arm_glove.DIGITS[index].back if index >= 0 else np.array([0.0, 0.0, 1.0])
        facing = float(np.dot(np.array(poly.normal), way))
        part = given[poly.vertices[0]]
        if part == 1:
            side[poly.index] = 20 + int(poly.center.x > 0.0)
        elif part == 2:
            # 조임끈 끝의 상자: 면마다 따로.
            axis = int(np.argmax(np.abs(np.array(poly.normal))))
            side[poly.index] = 24 + axis * 2 + int(poly.normal[axis] > 0.0)
        elif index >= 0:
            side[poly.index] = index * 2 + int(facing > 0.0)
        else:
            side[poly.index] = (WRIST_SIDE if poly.center.y < -0.012 else 10) + int(facing > 0.0)
    around = {}
    for poly in mesh.polygons:
        for key in poly.edge_keys:
            around.setdefault(key, []).append(poly.index)
    # 옆면에서 앞뒤가 톱니처럼 섞이지 않게, 이웃 넷 가운데 셋이 다른 쪽이면 따라간다.
    for _round in range(6):
        for poly in mesh.polygons:
            votes = [side[other] for key in poly.edge_keys for other in around[key]
                     if other != poly.index]
            for vote in set(votes):
                if votes.count(vote) >= 3 and vote != side[poly.index] and side[poly.index] < 20:
                    side[poly.index] = vote
                    break
    for edge in mesh.edges:
        faces = around[tuple(sorted(edge.vertices))]
        edge.use_seam = bool(len(faces) != 2 or side[faces[0]] != side[faces[1]])
    if mesh.uv_layers.get("uv") is None:
        mesh.uv_layers.new(name="uv")
    mesh.uv_layers.active = mesh.uv_layers["uv"]
    activate(obj)
    best = None
    for turned in (False, True):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
        bpy.ops.uv.minimize_stretch(iterations=20)
        bpy.ops.uv.average_islands_scale()
        bpy.ops.object.mode_set(mode="OBJECT")
        flat = stand_up(mesh, corner_uv(mesh), side, turned) * [1.0, 1.0 / GLOVE_SHARE]
        set_uv(mesh, flat)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.010, rotate=False, shape_method="CONCAVE")
        bpy.ops.object.mode_set(mode="OBJECT")
        packed = corner_uv(mesh) * [1.0, GLOVE_SHARE]
        dense = math.sqrt(uv_area(mesh, packed) / sum(p.area for p in mesh.polygons))
        if best is None or dense > best[0]:
            best = (dense, packed.copy())
    set_uv(mesh, best[1])
    print("GLOVE uv per metre %.3f (%.0f px/m) fill %.2f" % (
        best[0], best[0] * SIZE, uv_area(mesh, best[1]) / GLOVE_SHARE))
    return best[0]


def corner_uv(mesh):
    out = np.empty(len(mesh.loops) * 2)
    mesh.uv_layers.active.data.foreach_get("uv", out)
    return out.reshape(-1, 2)


def set_uv(mesh, uv):
    mesh.uv_layers.active.data.foreach_set("uv", uv.ravel())


def uv_area(mesh, uv):
    total = 0.0
    for poly in mesh.polygons:
        flat = uv[poly.loop_start:poly.loop_start + poly.loop_total]
        total += abs(np.sum(flat[:, 0] * np.roll(flat[:, 1], -1)
                            - flat[:, 1] * np.roll(flat[:, 0], -1))) * 0.5
    return total


def stand_up(mesh, uv, side, turned):
    """조각마다 손끝 쪽(+Y)이 위(turned면 오른쪽)를 보게 돌린다. 잔결의 방향도 이래야 가지런하다.
    소매에 거의 가리는 손목은 작게 줄인다."""
    out = uv.copy()
    points = coords(mesh)
    loops = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", loops)
    owners = np.empty(len(mesh.loops), int)
    for poly in mesh.polygons:
        owners[poly.loop_start:poly.loop_start + poly.loop_total] = side[poly.index]
    for island in np.unique(owners):
        mine = owners == island
        at, y = uv[mine] - uv[mine].mean(axis=0), points[loops[mine], 1]
        way = np.linalg.lstsq(at, y - y.mean(), rcond=None)[0]
        angle = math.atan2(way[0], way[1]) + (math.pi / 2 if turned else 0.0)
        c, s = math.cos(angle), math.sin(angle)
        out[mine] = at @ np.array([[c, s], [-s, c]]) * (0.55 if island in (WRIST_SIDE, WRIST_SIDE + 1) else 1.0)
    return out


def bake_place(obj, size):
    """UV 위에 편 자세의 자리, 법선, 부품 번호를 굽는다(위가 0행)."""
    mesh = obj.data
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    mat = bpy.data.materials.new("place")
    mat.use_nodes = True
    nt = mat.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    emit = nt.nodes.new("ShaderNodeEmission")
    target = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = target
    nt.links.new(emit.outputs[0], out.inputs["Surface"])
    geometry = nt.nodes.new("ShaderNodeNewGeometry")
    given = nt.nodes.new("ShaderNodeAttribute")
    given.attribute_name = "given"
    mesh.materials.clear()
    mesh.materials.append(mat)
    activate(obj)
    maps = {}
    for name, socket in (("place", geometry.outputs["Position"]),
                         ("facing", geometry.outputs["Normal"]), ("given", given.outputs["Fac"])):
        image = bpy.data.images.new("bake_" + name, size, size, alpha=True, float_buffer=True)
        image.colorspace_settings.name = "Non-Color"
        target.image = image
        nt.links.new(socket, emit.inputs["Color"])
        bpy.ops.object.bake(type="EMIT", margin=0, use_clear=True)
        data = np.empty(size * size * 4, np.float32)
        image.pixels.foreach_get(data)
        maps[name] = data.reshape(size, size, 4)[::-1].copy()
        bpy.data.images.remove(image)
    mesh.materials.clear()
    return maps


# ---------------------------------------------------------------- 칠하기


def relief(height, inside, texels):
    """높이(m) 그림의 접선 공간 기울기. texels는 1 m에 든 화소 [가로, 세로]."""
    solid = ndimage.binary_erosion(inside, iterations=3)
    across = np.where(solid, ndimage.sobel(height, axis=1) / 8.0, 0.0) * texels[0]
    down = np.where(solid, ndimage.sobel(height, axis=0) / 8.0, 0.0) * texels[1]
    return -across, down


def true_slope(maps, points, facing, inside):
    """삼각형을 줄이며 잃은 굴곡: 거리장의 진짜 법선을 줄인 메시의 접선 공간 기울기로 바꾼다."""
    real = slope_of(points)
    place = maps["place"][:, :, :3].astype(np.float64)
    step = np.zeros_like(place)
    step[:, 1:-1] = place[:, 2:] - place[:, :-2]
    tangent = step[inside]
    tangent -= facing * (tangent * facing).sum(axis=1, keepdims=True)
    tangent /= np.maximum(np.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    step[:] = 0.0
    step[1:-1] = place[:-2] - place[2:]
    up = np.cross(facing, tangent)
    up *= np.sign((up * step[inside]).sum(axis=1, keepdims=True))
    height = np.maximum((real * facing).sum(axis=1), 0.35)
    out = []
    # 조임끈은 거리장에 없고, 조각의 가장자리에서는 이웃 화소가 없다.
    valid = ndimage.binary_erosion(inside, iterations=2)[inside]
    valid &= np.rint(maps["given"][inside][:, 0]) == 0
    for axis in (tangent, up):
        grid = np.zeros(inside.shape)
        grid[inside] = np.clip((real * axis).sum(axis=1) / height, -1.2, 1.2) * valid
        out.append(ndimage.gaussian_filter(grid, 1.0))
    return out


def spread_out(values, inside):
    """빈 곳을 가장 가까운 점으로 채운다(밉맵에 테가 생기지 않는다)."""
    nearest = ndimage.distance_transform_edt(~inside, return_distances=False, return_indices=True)
    return values[nearest[0], nearest[1]]


def noise_map(shape, scale, seed, octaves=4):
    """이어지지 않아도 되는 부드러운 잡음(0~1)."""
    rng = np.random.default_rng(seed)
    total, weight = np.zeros(shape, np.float32), 0.0
    for octave in range(octaves):
        cells = max(int(scale * 2 ** octave), 2)
        rows = max(int(cells * shape[0] / shape[1]), 2)
        coarse = rng.random((rows + 3, cells + 3)).astype(np.float32)
        ys = np.linspace(1.0, rows + 1.0, shape[0])
        xs = np.linspace(1.0, cells + 1.0, shape[1])
        layer = ndimage.map_coordinates(coarse, np.meshgrid(ys, xs, indexing="ij"), order=3,
                                        mode="nearest")
        total += layer * 0.5 ** octave
        weight += 0.5 ** octave
    return total / weight


def paint_glove(maps, dense, size):
    inside = maps["place"][:, :, 3] > 0.5
    points = maps["place"][inside][:, :3].astype(np.float64)
    facing = maps["facing"][inside][:, :3].astype(np.float64)
    given = np.rint(maps["given"][inside][:, 0]).astype(int)
    color, rough, height, skin = arm_glove.paint(points, facing, given)
    shape = inside.shape
    grid = np.zeros(shape)
    grid[inside] = height
    filled = spread_out(grid, inside)
    # 골은 때가 껴 어둡고, 솟은 데는 닳아 밝다.
    raised = filled - ndimage.gaussian_filter(filled, dense * size * 0.0016)
    cavity = np.clip(raised / 0.00045, -1.0, 1.0)[inside]
    dirt = noise_map(shape, 9, 5)[inside]
    fine = noise_map(shape, 60, 7, 3)[inside]
    leather = np.isin(skin, [arm_glove.LEATHER])
    color = color * (1.0 + np.where(cavity < 0.0, 0.62, 0.30) * cavity)[:, None]
    color = color * (0.84 + 0.32 * dirt)[:, None] * (0.94 + 0.12 * fine)[:, None]
    # 가죽은 많이 닿는 데가 빛바랬다.
    pale = np.clip(dirt - 0.52, 0.0, 0.3) * leather
    color = color * (1.0 - pale[:, None]) + np.array([0.19, 0.15, 0.11]) * pale[:, None]
    rough = rough + 0.10 * (dirt - 0.5) - 0.10 * np.clip(cavity, 0.0, 1.0) * leather
    across, down = relief(filled, inside, (dense * size, dense * size))
    side, drop = true_slope(maps, points, facing, inside)
    across, down = across + side, down + drop
    canvas = np.zeros((*shape, 3))
    canvas[inside] = color
    rough_map = np.zeros(shape)
    rough_map[inside] = rough
    return canvas, across, down, rough_map, inside


def base_radius(y):
    """소매를 두른 매끈한 관의 반지름: 손목에서 팔꿈치로 굵어진다."""
    t = np.clip((np.asarray(y, float) - NEAR) / (FAR - NEAR), 0.0, 1.0)
    return 0.0345 + 0.0145 * np.minimum(t * 1.8, 1.0)


def coarse_folds(folds):
    """메시에 넣는 큰 굴곡."""
    return ndimage.gaussian_filter(folds, (folds.shape[0] / SEGMENTS * 0.42,
                                           folds.shape[1] / RINGS * 0.42), mode=("wrap", "nearest"))


def build_sleeve(folds):
    """주름진 소매와 끝단. 손목 쪽 끝이 y=-0.0425, 반대쪽 끝은 FAR(팔꿈치를 넘어 화면 밖까지)."""
    big = coarse_folds(folds)
    rows, columns = big.shape
    profile = []
    for ring in range(RINGS + 1):
        share = (ring / RINGS) ** 1.15
        y = NEAR + (FAR - NEAR) * share
        at = np.stack([np.arange(SEGMENTS) / SEGMENTS * rows, np.full(SEGMENTS, share * (columns - 1))])
        bump = ndimage.map_coordinates(big, at, order=1, mode="wrap")
        profile.append((y, base_radius(y) + bump))
    sleeve = tube("sleeve", profile, SEGMENTS, start=-math.pi / 2)
    uv = corner_uv(sleeve.data)
    points = coords(sleeve.data)
    loops = np.empty(len(sleeve.data.loops), np.int32)
    sleeve.data.loops.foreach_get("vertex_index", loops)
    uv[:, 0] = (points[loops, 1] - NEAR) / (FAR - NEAR)
    uv[:, 1] = GLOVE_SHARE + (1.0 - GLOVE_SHARE) * (SLEEVE_PAD + (1.0 - 2.0 * SLEEVE_PAD) * uv[:, 1])
    uv[:, 0] = 0.06 + 0.94 * uv[:, 0]
    set_uv(sleeve.data, uv)
    cuff = tube("cuff", [
        (-0.0705, 0.0380), (-0.0660, 0.0392), (-0.0465, 0.0366), (-0.0428, 0.0354),
        (-0.0425, 0.0334), (-0.050, 0.028), (-0.055, 0.023),
    ], SEGMENTS, start=-math.pi / 2)
    uv = corner_uv(cuff.data)
    uv[:, 0] = 0.004 + 0.050 * np.clip(uv[:, 0] / 0.034, 0.0, 1.0)
    uv[:, 1] = GLOVE_SHARE + (1.0 - GLOVE_SHARE) * (SLEEVE_PAD + (1.0 - 2.0 * SLEEVE_PAD) * uv[:, 1])
    set_uv(cuff.data, uv)
    return [sleeve, cuff]


## 소매 띠의 위아래에 남기는 여백(띠 높이에서 차지하는 몫).
SLEEVE_PAD = 0.018


def paint_sleeve(folds, size):
    """소매 띠의 [명암, 기울기 둘, 거칠기]. 명암은 회색이고 얼룩무늬는 셰이더가 입힌다."""
    high = int(round(size * (1.0 - GLOVE_SHARE)))
    pad = SLEEVE_PAD
    around = ((np.arange(high) + 0.5) / high - pad) / (1.0 - 2.0 * pad)
    # 텍스처의 위가 UV의 1이다.
    around = around[::-1]
    along = ((np.arange(size) + 0.5) / size - 0.06) / 0.94
    rows, columns = folds.shape
    at = np.meshgrid((around % 1.0) * rows, np.clip(along, 0.0, 1.0) * (columns - 1), indexing="ij")
    height = ndimage.map_coordinates(folds, at, order=1, mode="grid-wrap")
    big = ndimage.map_coordinates(coarse_folds(folds), at, order=1, mode="grid-wrap")
    girth = 2.0 * math.pi * 0.0455
    texels = (size * 0.94 / (NEAR - FAR), high * (1.0 - 2.0 * pad) / girth)
    # 박음질: 소매 밑의 솔기(둘레의 0.5)와 팔꿈치 덧댐의 테.
    away = (around - 0.30) * girth
    run = np.clip(along, 0.0, 1.0) * (NEAR - FAR)
    seam = np.repeat(away[:, None], size, axis=1)
    travelled = np.repeat(run[None, :], high, axis=0)
    detail = height - big
    detail += -0.0007 * np.exp(-(seam / 0.0009) ** 2) + 0.0006 * arm_glove.step(0.0004, 0.0018, seam) \
        * arm_glove.step(0.0085, 0.0065, seam)
    thread = np.maximum(arm_glove._stitch(seam, travelled, 0.0024), arm_glove._stitch(
        seam, travelled, 0.0060))
    detail += 0.0003 * thread
    hem = np.where(along[None, :] < 0.0, 1.0, 0.0) * np.ones((high, 1))
    edge = (along + 0.06 / 0.94) / (0.06 / 0.94) * 0.034
    cuff_run = np.repeat(edge[None, :], high, axis=0)
    ring = np.repeat((around * girth)[:, None], size, axis=1)
    lines = np.maximum(arm_glove._stitch(cuff_run - 0.0052, ring, 0.0),
                       arm_glove._stitch(cuff_run - 0.0215, ring, 0.0))
    detail = np.where(hem > 0.5, 0.0003 * lines - 0.0004 * np.exp(-((cuff_run - 0.0235) / 0.0008) ** 2),
                      detail)
    thread = np.where(hem > 0.5, lines, thread)
    inside = np.ones(height.shape, bool)
    across = -ndimage.sobel(detail, axis=1) / 8.0 * texels[0]
    down = ndimage.sobel(detail, axis=0) / 8.0 * texels[1]
    # 골은 어둡고 등은 빛바랬다.
    valley = height - ndimage.gaussian_filter(height, (texels[1] * 0.010, texels[0] * 0.010),
                                              mode=("wrap", "nearest"))
    tight = height - ndimage.gaussian_filter(height, (texels[1] * 0.0035, texels[0] * 0.0035),
                                             mode=("wrap", "nearest"))
    shade = 1.0 + np.clip(valley / 0.0034, -1.0, 0.7) * 0.46 + np.clip(tight / 0.0009, -1.0, 0.7) * 0.24
    dirt = noise_map(height.shape, 7, 21)
    shade = np.where(hem > 0.5, 0.92, shade) * (0.88 + 0.24 * dirt)
    shade -= 0.40 * np.exp(-(seam / 0.0010) ** 2) * (hem < 0.5)
    shade = np.clip(shade, 0.18, 1.45) * 0.60
    shade = shade + (0.62 - shade) * thread * 0.7
    warm = 1.0 + 0.10 * (noise_map(height.shape, 5, 33) - 0.5)
    canvas = np.stack([shade * warm, shade, shade / warm], axis=2)
    rough = np.clip(0.93 - 0.06 * np.clip(valley / 0.003, 0.0, 1.0), 0.0, 1.0)
    del inside
    return canvas, across, down, rough


def emblem(canvas, maps):
    """고무 표찰과 조임끈 끝의 무늬. 왼손은 거울에 비춘 메시라 글자 대신 좌우가 같은 무늬를 쓴다."""
    inside = maps["place"][:, :, 3] > 0.5
    x, y, z = (maps["place"][:, :, axis] for axis in range(3))
    given = np.rint(maps["given"][:, :, 0]).astype(int)
    line = np.zeros(inside.shape)
    # 표찰: 겹친 꺾쇠 둘과 양옆의 짧은 막대 셋.
    side = np.abs(x - 0.001)
    for shift in (0.0, 0.0034):
        away = np.abs(y - 0.0438 - shift + 0.62 * side)
        line = np.maximum(line, arm_glove.step(0.00095, 0.00065, away) * (side < 0.0056))
    for shift in (-0.0033, 0.0, 0.0033):
        away = np.maximum(np.abs(y - 0.0455 - shift) - 0.0007, np.abs(side - 0.0102) - 0.0022)
        line = np.maximum(line, arm_glove.step(0.0002, -0.0002, away))
    line *= inside & (z > 0.004) & (given == 0) & (np.abs(y - 0.0455) < 0.008) & (side < 0.0135)
    # 조임끈 끝: 가로 홈 셋.
    tab = inside & (given == 2) & (z > 0.02)
    ridge = np.zeros(inside.shape)
    for shift in (-0.0028, 0.0, 0.0028):
        ridge = np.maximum(ridge, arm_glove.step(0.0009, 0.0005, np.abs(y - 0.0042 - shift)))
    ridge *= tab & (np.abs(x - 0.006) < 0.0085)
    canvas += (np.array([0.27, 0.27, 0.26]) - canvas) * (line * 0.85)[:, :, None]
    canvas *= (1.0 - 0.55 * ridge)[:, :, None]


def write_textures(folder, maps, dense, folds):
    """두 배로 칠해 넷을 하나로 줄인다."""
    big = SIZE * 2
    canvas, across, down, rough, inside = paint_glove(maps, dense, big)
    emblem(canvas, maps)
    color, side, drop, matte = paint_sleeve(folds, big)
    high = color.shape[0]
    canvas[:high], across[:high], down[:high], rough[:high] = color, side, drop, matte
    inside = inside.copy()
    inside[:high] = True
    canvas, across, down, rough = (spread_out(part, inside) for part in (canvas, across, down, rough))
    canvas, across, down, rough = (
        part.reshape(SIZE, 2, SIZE, 2, -1).mean(axis=(1, 3)) for part in (canvas, across, down, rough))
    long = np.sqrt(across ** 2 + down ** 2 + 1.0)
    normal = np.concatenate([across / long, down / long], axis=2) * 0.5 + 0.5
    second = np.concatenate([normal, np.clip(rough, 0.0, 1.0)], axis=2)
    first = np.clip(canvas, 0.0, 1.0)
    first = np.where(first <= 0.0031308, first * 12.92,
                     1.055 * np.maximum(first, 0.0031308) ** (1.0 / 2.4) - 0.055)
    for name, picture in (("arm_skin.jpg", first), ("arm_relief.jpg", second)):
        path = os.path.join(folder, name)
        Image.fromarray((np.clip(picture, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(
            path, quality=93, subsampling=0)
        print("TEXTURE", name, os.path.getsize(path))


# ---------------------------------------------------------------- 팔


def bake_occlusion(obj, region, shift):
    """정점마다 반구로 광선을 쏘아 막힌 정도를 정점 색의 R에 적는다. region은 정점마다의 부위."""
    mesh = obj.data
    tree = BVHTree.FromPolygons(
        [v.co.copy() for v in mesh.vertices], [tuple(p.vertices) for p in mesh.polygons])
    golden = math.pi * (3.0 - math.sqrt(5.0))
    fan = []
    for index in range(RAYS):
        # 코사인 분포(위로 갈수록 촘촘하다).
        r = math.sqrt((index + 0.5) / RAYS)
        fan.append(Vector((r * math.cos(index * golden), r * math.sin(index * golden),
                           math.sqrt(max(0.0, 1.0 - r * r)))))
    colors = np.ones((len(mesh.vertices), 4), np.float32)
    for vertex in mesh.vertices:
        start = vertex.co + vertex.normal * 0.0008
        turn = Vector((0, 0, 1)).rotation_difference(vertex.normal)
        seen = 0.0
        for way in fan:
            hit = tree.ray_cast(start, turn @ way, RAY_LENGTH)
            seen += 1.0 if hit[0] is None else min(hit[3] / RAY_LENGTH, 1.0) ** 0.7
        colors[vertex.index, 0] = seen / RAYS
    colors[:, 1] = region
    colors[:, 2] = shift
    layer = mesh.color_attributes.new(name="data", type="FLOAT_COLOR", domain="POINT")
    layer.data.foreach_set("color", colors.ravel())
    mesh.color_attributes.active_color = layer
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("data")


def material():
    mat = bpy.data.materials.get("arm") or bpy.data.materials.new("arm")
    mat.use_nodes = True
    return mat


def build_arm(name, pose, glove, sleeve, mirror=False):
    """편 장갑을 자세대로 굽히고 소매를 이어 팔 하나를 만든다."""
    hand = link(name + "_hand", glove.data.copy())
    points = coords(hand.data)
    given = np.empty(len(points), np.int32)
    hand.data.attributes["given"].data.foreach_get("value", given)
    bent = arm_glove.bend(points, pose)
    move(hand.data, np.where(given[:, None] > 0, points, bent))
    parts, regions = [hand], [np.where(given > 0, REGIONS["strap"], REGIONS["glove"])]
    for piece, region in zip(sleeve, ("sleeve", "cuff")):
        copy = link(name + "_" + region, piece.data.copy())
        parts.append(copy)
        regions.append(np.full(len(copy.data.vertices), REGIONS[region]))
    arm = join(parts, name)
    for layer in [layer.name for layer in arm.data.attributes if layer.name == "given"]:
        arm.data.attributes.remove(arm.data.attributes[layer])
    arm.data.materials.clear()
    arm.data.materials.append(material())
    smooth(arm)
    bake_occlusion(arm, np.concatenate(regions), CAMO_SHIFT[name])
    if mirror:
        arm.data.transform(Matrix.Scale(-1.0, 4, Vector((1, 0, 0))))
        arm.data.flip_normals()
    print(f"ARM {name} pose={pose} tris={sum(len(p.vertices) - 2 for p in arm.data.polygons)} "
          f"dims={[round(d, 3) for d in arm.dimensions]}")
    return arm


def build_glove(name, pose):
    """병사의 손(dress_soldier.py): 자세대로 굽힌 장갑. 정점 색 "data"에 편 자세의 자리(m)를 적어 두므로
    그쪽에서도 arm_glove.paint로 같은 겉감을 칠한다."""
    glove = open_glove(name + "_glove", 3000)
    points = coords(glove.data)
    layer = glove.data.color_attributes.new(name="data", type="FLOAT_COLOR", domain="POINT")
    layer.data.foreach_set("color", np.concatenate(
        [points, np.ones((len(points), 1))], axis=1).astype(np.float32).ravel())
    move(glove.data, arm_glove.bend(points, pose))
    return glove


def preview(objects, folder, path):
    """확인용 렌더(손등 위, 엄지 쪽 비스듬한 아래)."""
    mat = material()
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    skin = nt.nodes.new("ShaderNodeTexImage")
    skin.image = bpy.data.images.load(os.path.join(folder, "arm_skin.jpg"))
    bump = nt.nodes.new("ShaderNodeTexImage")
    bump.image = bpy.data.images.load(os.path.join(folder, "arm_relief.jpg"))
    bump.image.colorspace_settings.name = "Non-Color"
    split = nt.nodes.new("ShaderNodeSeparateColor")
    build = nt.nodes.new("ShaderNodeCombineColor")
    build.inputs[2].default_value = 0.95
    normal = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(bump.outputs[0], split.inputs[0])
    nt.links.new(split.outputs[0], build.inputs[0])
    nt.links.new(split.outputs[1], build.inputs[1])
    nt.links.new(split.outputs[2], bsdf.inputs["Roughness"])
    nt.links.new(build.outputs[0], normal.inputs["Color"])
    nt.links.new(normal.outputs[0], bsdf.inputs["Normal"])
    nt.links.new(skin.outputs[0], bsdf.inputs["Base Color"])
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.render.resolution_x, scene.render.resolution_y = 1500, 900
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.6, 1.0)
    scene.world = world
    for index, obj in enumerate(objects):
        obj.location.x = index * 0.16 - 0.24
    bpy.ops.object.light_add(type="SUN", rotation=(0.7, 0.3, 0.4))
    bpy.context.active_object.data.energy = 3.5
    bpy.ops.object.camera_add(location=(0.0, 0.0, 0.85), rotation=(0.0, 0.0, 0.0))
    camera = bpy.context.active_object
    camera.data.lens = 42
    scene.camera = camera
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    camera.location = (-0.55, 0.10, -0.55)
    direction = Vector((0.0, 0.03, 0.0)) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path.replace(".png", "_side.png")
    bpy.ops.render.render(write_still=True)
    for obj in objects:
        obj.location.x = 0.0


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    folder = args[0]
    options = dict(zip(args[1::2], args[2::2]))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    folds = sleeve_folds.folds()
    glove = join([open_glove(), *strap_with_zero()], "glove")
    dense = unwrap_glove(glove)
    maps = bake_place(glove, SIZE * 2)
    write_textures(folder, maps, dense, folds)
    sleeve = build_sleeve(folds)
    arms = [
        build_arm("arm_r", "grip", glove, sleeve),
        build_arm("arm_l", "support", glove, sleeve, mirror=True),
        # 권총: 두 손으로 쥔다.
        build_arm("arm_r_pistol", "pistol", glove, sleeve),
        build_arm("arm_l_grip", "cup", glove, sleeve, mirror=True),
        build_arm("hand_throw", "throw", glove, sleeve),
    ]
    for obj in (glove, *sleeve):
        bpy.data.objects.remove(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for arm in arms:
        arm.data.materials.clear()
        arm.select_set(True)
    out = os.path.join(folder, "arms.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print(f"ARMS done bytes={os.path.getsize(out)}", flush=True)
    if "--preview" in options:
        for arm in arms:
            arm.data.materials.append(material())
        preview(arms, folder, options["--preview"])


def strap_with_zero():
    """조임끈 두 부품. 장갑에는 부품 번호 0을 적어 합칠 때 이어지게 한다."""
    ints(bpy.data.objects["glove"].data, "given", 0)
    return strap()


main()
