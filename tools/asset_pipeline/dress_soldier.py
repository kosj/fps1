"""병사 모델을 만든다: 고해상도 조각에서 뜬 몸, 쥔 손, 갑옷과 장비, 새 UV와 두 벌의 옷 텍스처.

python tools/asset_pipeline/dress_soldier.py -- <옛 soldier.glb> <조각 폴더> <나올 폴더> [--work 폴더] [--keep 1]
(bpy, numpy, scipy, Pillow, scikit-image, numba, embreex, xatlas, fast-simplification)

<옛 soldier.glb>는 뼈대와 뼈의 몫, 달리기와 겨누기 동작만 쓴다. 저장소의 옛 커밋에서 꺼낸다:
  git show d65efb2:game/player/models/soldier.glb > /tmp/soldier_base.glb
<조각 폴더>에는 VARCO 3D에서 받은 high.glb, friend.glb, foe.glb와 두 장의 앞모습 그림(c_friend.png,
c_foe.png)과 동작 파일들이 있다(README.md의 "병사 원본").

1. soldier_body.py가 조각에서 겉껍질을 뜨고 옛 뼈대에 맞춘다. 편 손은 build_arms.py의 장갑으로 바꾼다:
   오른손은 손잡이를 쥐고(grip), 왼손은 덮개를 받치거나(support) 권총을 쥔 오른손을 감싼다(wrap).
2. soldier_gear.py가 골라 보이는 부품(PARTS)을 더한다. 메시는 하나이고, 정점 색의 빨강에 부품 번호를 적어 두면
   셰이더(game/world/shaders/avatar.gdshaderinc)가 고르지 않은 부품을 접는다. 그래서 그리기 호출이 늘지 않는다.
3. 면을 모양이 비슷한 덩어리로 묶어 UV를 새로 펴고, 조각의 노멀, 가림, 색을 광선으로 옮겨 굽는다.
4. soldier_paint.py가 두 벌(아군, 적)의 색과 팀 색 자리, 거칠기, 노멀을 칠한다.

나오는 것: soldier.glb(그림 없이 메시, 뼈대, 동작)와 soldier_{normal,orm,friend,foe}.jpg.
뼈대는 옛것 그대로이고 동작은 merge_character.py가 모은다. 좌표는 모델 키 1.0, 블렌더 축(+X 왼쪽, -Y 앞, +Z 위)이다.
"""
import importlib.util
import math
import os
import sys

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import merge_character  # noqa: E402
import soldier_body  # noqa: E402
import soldier_gear  # noqa: E402
import soldier_paint  # noqa: E402
from soldier_gear import PARTS, Z, ints  # noqa: E402

MIDDLE = soldier_body.MIDDLE
## 소매를 자른 자리(팔 끝에서 잰 x)와 장갑의 배율(1.8 m 키, 멀리서도 손으로 읽히게 조금 크게).
WRIST = {"left": MIDDLE + soldier_body.SLEEVE_END + 0.0035, "right": MIDDLE - soldier_body.SLEEVE_END - 0.0035}
WRIST_AT = (0.1965, 0.7835)
GLOVE_SCALE = 1.06 / 1.8
GLOVE_TRIS = 560
BODY_TRIS = 12900
## 방탄모의 아래 끝(조각의 높이). 그 위의 면은 부품 "helmet"이고 챙 모자를 쓴 아군에게는 보이지 않는다.
HELMET_RIM = 0.9335
PART_STEP = 16.0 / 255.0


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


def old_soldier(path):
    """옛 병사의 [뼈대, 점, 뼈 이름, 뼈의 몫 표]. 손 뼈의 몫은 아래팔로 옮긴다(손은 장갑이 맡는다)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    armature = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    old = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature())
    armature.data.pose_position = "REST"
    names = [group.name for group in old.vertex_groups]
    points = np.array([vertex.co[:] for vertex in old.data.vertices])
    table = np.zeros((len(points), len(names)))
    for vertex in old.data.vertices:
        for group in vertex.groups:
            table[vertex.index, group.group] = group.weight
    for side in ("Left", "Right"):
        hand, fore = names.index(side + "Hand"), names.index(side + "ForeArm")
        table[:, fore] += table[:, hand]
        table[:, hand] = 0.0
    for obj in [o for o in bpy.data.objects if o.type == "MESH"]:
        bpy.data.objects.remove(obj, do_unlink=True)
    return armature, points, names, table


def body_objects(points, source, faces, names, weights):
    """몸과 방탄모를 따로 만든다(방탄모는 접히는 부품이라 점을 나눠 갖지 않는다). 노멀은 나누기 전의 것이다."""
    whole = bpy.data.meshes.new("whole")
    whole.from_pydata(points.tolist(), [], faces.tolist())
    normals = np.empty(len(points) * 3)
    whole.vertices.foreach_get("normal", normals)
    normals = normals.reshape(-1, 3)
    helmet = source[faces][:, :, 2].mean(axis=1) > HELMET_RIM
    helmet &= np.abs(source[faces][:, :, 0].mean(axis=1) - MIDDLE) < 0.09
    made = []
    for name, mine, part in (("soldier", ~helmet, "body"), ("helmet", helmet, "helmet")):
        used, own = np.unique(faces[mine], return_inverse=True)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(points[used].tolist(), [], own.reshape(-1, 3).tolist())
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        ints(obj, "part", PARTS[part])
        ints(obj, "zone", Z["body"])
        mesh.attributes.new("firm", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", normals[used].ravel())
        mesh.attributes.new("source", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", source[used].ravel())
        mesh.attributes.new("data", "FLOAT_COLOR", "POINT")
        for column, bone in enumerate(names):
            group = obj.vertex_groups.new(name=bone)
            share = weights[used, column]
            for index in np.nonzero(share > 0.004)[0]:
                group.add([int(index)], float(share[index]), "REPLACE")
        made.append(obj)
    return made


def body_weights(points, names, old_points, old_weights):
    """옛 병사의 몫을 빌리고, 딱딱한 것(머리에 쓴 것, 조끼의 판과 주머니, 허리띠)은 한두 뼈만 따르게 한다."""
    return stiffen(soldier_body.borrow_weights(points, old_points, old_weights), names, points)


def stiffen(table, names, points):
    x, z = np.abs(points[:, 0] - MIDDLE), points[:, 2]
    smooth = soldier_body.smooth

    def follow(table, share, bones):
        """share만큼 bones [이름, 몫]을 따르게 한다."""
        rigid = np.zeros_like(table)
        for name, part in bones:
            rigid[:, names.index(name)] += part
        return table * (1.0 - share[:, None]) + rigid * share[:, None]

    # 조끼: 배에서 가슴까지 등뼈 두 마디에 나눠 매단다. 허리의 옷은 그 사이에서 늘어난다. 팔은 뺀다.
    vest = smooth(0.600, 0.628, z) * smooth(0.850, 0.815, z)
    vest *= np.maximum(smooth(0.128, 0.104, x), smooth(0.735, 0.712, z) * (x < 0.16))
    high = smooth(0.640, 0.800, z)
    table = follow(table, 0.92 * vest, [("Spine1", 1.0 - high), ("Spine2", high)])
    belt = smooth(0.520, 0.545, z) * smooth(0.606, 0.590, z)
    table = follow(table, belt, [("Hips", 1.0)])
    head = smooth(0.858, 0.880, z) * (x < 0.12)
    return follow(table, head, [("Head", 1.0)])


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
    glove.data.transform(Matrix.Translation((WRIST[side], *WRIST_AT)))
    ints(glove, "part", part)
    ints(glove, "zone", Z["glove"])
    cap = "Left" if side == "left" else "Right"
    hand, fore = glove.vertex_groups.new(name=cap + "Hand"), glove.vertex_groups.new(name=cap + "ForeArm")
    for index, at in enumerate(along):
        weight = min(max((at + 0.022) / 0.03, 0.0), 1.0)
        hand.add([index], weight, "REPLACE")
        fore.add([index], 1.0 - weight, "REPLACE")
    return glove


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


def corner_uv(mesh, name):
    uv = np.empty(len(mesh.loops) * 2)
    mesh.uv_layers[name].data.foreach_get("uv", uv)
    return uv.reshape(-1, 3, 2)


def unwrap(body, cost):
    """UV를 새로 편다(xatlas): 고르게 휜 면끼리 묶어 펴고, 1K에서 석 점씩 띄워 빈틈없이 놓는다."""
    import xatlas
    mesh = body.data
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    corners = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", corners)
    corners = corners.reshape(-1, 3)
    atlas = xatlas.Atlas()
    atlas.add_mesh(points, corners.astype(np.uint32))
    chart, pack = xatlas.ChartOptions(), xatlas.PackOptions()
    chart.max_cost, chart.max_iterations = cost, 4
    chart.normal_deviation_weight, chart.roundness_weight, chart.straightness_weight = 1.2, 0.02, 4.0
    # 너무 큰 덩어리는 xatlas가 줄여 놓아 그 자리(종아리)만 그림이 흐려진다.
    spots = points[corners]
    whole = np.linalg.norm(np.cross(spots[:, 1] - spots[:, 0], spots[:, 2] - spots[:, 0]), axis=1).sum() * 0.5
    chart.max_chart_area = float(whole) * 0.018
    pack.resolution, pack.padding, pack.bruteForce = 1024, 3, True
    atlas.generate(chart, pack)
    _old, order, flat = atlas[0]
    uv = flat[order.reshape(-1)].reshape(-1, 3, 2).astype(np.float64)
    mesh.uv_layers.active = mesh.uv_layers.new(name="atlas")
    mesh.uv_layers["atlas"].data.foreach_set("uv", uv.reshape(-1).astype(np.float32))
    print("UV charts %d used %.2f" % (atlas.chart_count, atlas.utilization))


# ---------------------------------------------------------------- 굽기


def raster(body, size):
    """새 UV의 칸마다 자리, 조각에서의 자리, 노멀과 접선, 부위, 부품, 장갑의 편 자세 자리를 적는다."""
    mesh = body.data
    mesh.calc_tangents(uvmap="atlas")
    count = len(mesh.loops)

    def loops(name, width):
        values = np.empty(count * width)
        mesh.loops.foreach_get(name, values)
        return values.reshape(-1, 3, width)

    def points(name, width, field):
        values = np.empty(len(mesh.vertices) * width)
        mesh.attributes[name].data.foreach_get(field, values)
        return values.reshape(len(mesh.vertices), width)[corner]

    corner = loops("vertex_index", 1)[:, :, 0].astype(int)
    place = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", place)
    face, share = soldier_body.fill_uv(corner_uv(mesh, "atlas"), size)
    inside = face >= 0
    mine, share = face[inside], share[inside].astype(np.float64)

    def mix(values):
        return soldier_body.spread(share, values[mine])

    maps = {"inside": inside, "place": mix(place.reshape(-1, 3)[corner]), "source": mix(points("source", 3, "vector")),
            "normal": soldier_body.unit(mix(loops("normal", 3))), "data": mix(points("data", 4, "color"))[:, :3]}
    maps["tangent"] = soldier_body.unit(mix(loops("tangent", 3)))
    sign = loops("bitangent_sign", 1)[mine, 0, 0]
    maps["bitangent"] = np.cross(maps["normal"], maps["tangent"]) * sign[:, None]
    maps["zone"] = points("zone", 1, "value")[mine, 0, 0].astype(int)
    maps["part"] = points("part", 1, "value")[mine, 0, 0].astype(int)
    # 점이 이웃보다 튀어나온 정도(0.5가 평평하다). 모서리의 닳은 자국에 쓴다.
    ends = np.array([edge.vertices[:] for edge in mesh.edges])
    at = place.reshape(-1, 3)
    normal = np.empty(len(at) * 3)
    mesh.vertices.foreach_get("normal", normal)
    normal = normal.reshape(-1, 3)
    way = soldier_body.unit(at[ends[:, 1]] - at[ends[:, 0]])
    bend, near = np.zeros(len(at)), np.zeros(len(at))
    for one, other, turn in ((0, 1, 1.0), (1, 0, -1.0)):
        np.add.at(bend, ends[:, one], -(normal[ends[:, one]] * way * turn).sum(axis=1))
        np.add.at(near, ends[:, one], 1.0)
    maps["edge"] = mix((0.5 + 0.5 * bend / np.maximum(near, 1.0))[corner][:, :, None])[:, 0]
    # 새로 만든 장비의 모서리는 폭이 좁은 면(깎은 모서리)이다.
    spots = at[corner[:, :, 0]] if corner.ndim == 3 else at[corner]
    sides = np.stack([np.linalg.norm(spots[:, one] - spots[:, other], axis=1) for one, other in ((0, 1), (1, 2), (2, 0))])
    area = np.linalg.norm(np.cross(spots[:, 1] - spots[:, 0], spots[:, 2] - spots[:, 0]), axis=1)
    maps["bevel"] = (1.0 - soldier_body.smooth(0.0045, 0.0085, area / np.maximum(sides.max(axis=0), 1e-9)))[mine]
    return maps


def tangent_space(maps, mine, normal):
    return np.stack([(maps[name][mine] * normal).sum(axis=1) for name in ("tangent", "bitangent", "normal")], axis=1)


def sparse_openness(maps, mine, high, place, normal, size, length):
    """가림은 네 칸에 한 번만 재고 이웃에 퍼뜨린다."""
    rows, cols = np.nonzero(maps["inside"])
    chosen = np.nonzero(mine)[0]
    some = (rows[chosen] % 2 == 0) & (cols[chosen] % 2 == 0)
    value = np.full((size, size), np.nan, np.float32)
    value[rows[chosen[some]], cols[chosen[some]]] = high.openness(place[some], normal[some], 32, length)
    known = np.isfinite(value)
    near = ndimage.distance_transform_edt(~known, return_distances=False, return_indices=True)
    full = value[near[0], near[1]]
    return ndimage.gaussian_filter(full, 1.0)[rows[chosen], cols[chosen]]


def bake(body, pieces_seen, highs, fronts, scarf_high, size):
    """조각의 노멀, 가림, 두 벌의 색과 거칠기를 옮긴다. 몸이 아닌 것은 제 모양의 노멀과 가림만 잰다."""
    maps = raster(body, size)
    count = len(maps["zone"])
    maps["bump"] = np.tile([0.0, 0.0, 1.0], (count, 1))
    maps["shade"] = np.ones(count)
    for name in ("friend", "foe"):
        maps[name], maps[name + "_front"] = np.zeros((count, 3)), np.zeros((count, 3))
        maps[name + "_seen"], maps[name + "_rough"] = np.zeros(count), np.zeros(count)
    mine = maps["zone"] == Z["body"]
    # 조각의 자리에서 잰 겉면의 노멀(팔다리를 옮기기 전이라 광선이 곧게 닿는다).
    face, share, spot, missed = highs["friend"].closest(maps["source"][mine], maps["normal"][mine], 0.0085)
    print("BAKE body texels %d, missed %.3f" % (mine.sum(), missed.mean()))
    detail = highs["friend"].normal_at(face, share)
    wrong = (detail * maps["normal"][mine]).sum(axis=1) < 0.05
    detail[wrong] = maps["normal"][mine][wrong]
    maps["bump"][mine] = tangent_space(maps, mine, detail)
    maps["shade"][mine] = sparse_openness(maps, mine, highs["friend"], spot, detail, size, 0.10)
    for name in ("friend", "foe"):
        maps[name][mine] = highs[name].color_at("Image_0", face, share)
        maps[name + "_rough"][mine] = highs[name].color_at("Image_1", face, share)[:, 1]
        maps[name + "_front"][mine], maps[name + "_seen"][mine] = fronts[name].color(spot, detail)
    cloth = maps["zone"] == Z["scarf"]
    face, share, spot, missed = scarf_high.closest(maps["place"][cloth], maps["normal"][cloth], 0.006)
    print("BAKE scarf texels %d, missed %.3f" % (cloth.sum(), missed.mean()))
    detail = scarf_high.normal_at(face, share)
    wrong = (detail * maps["normal"][cloth]).sum(axis=1) < 0.05
    detail[wrong] = maps["normal"][cloth][wrong]
    maps["bump"][cloth] = tangent_space(maps, cloth, detail)
    maps["shade"][cloth] = sparse_openness(maps, cloth, scarf_high, spot, detail, size, 0.05)
    for parts, scene in pieces_seen:
        some = np.isin(maps["part"], [PARTS[part] for part in parts]) & (maps["zone"] != Z["body"]) & ~cloth
        maps["shade"][some] = sparse_openness(maps, some, scene, maps["place"][some], maps["normal"][some], size, 0.08)
    return maps


def solid(objects):
    """메시 여럿을 광선이 맞는 한 덩어리로."""
    points, faces = [], []
    for obj in objects:
        start = len(points)
        points += [vertex.co[:] for vertex in obj.data.vertices]
        obj.data.calc_loop_triangles()
        faces += [[start + index for index in triangle.vertices] for triangle in obj.data.loop_triangles]
    return soldier_body.High(np.array(points), np.array(faces))


def read_glb(path):
    """메시 하나짜리 GLB의 [점, 면, 귀퉁이 UV, 그림들]."""
    before = set(bpy.data.objects)
    pictures_before = set(bpy.data.images)
    bpy.ops.import_scene.gltf(filepath=path)
    fresh = [o for o in bpy.data.objects if o not in before]
    mesh = max((o for o in fresh if o.type == "MESH"), key=lambda o: len(o.data.polygons)).data
    points = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get("co", points)
    faces = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", faces)
    uv = np.empty(len(mesh.loops) * 2, np.float32)
    mesh.uv_layers[0].data.foreach_get("uv", uv)
    pictures = {}
    for image in [i for i in bpy.data.images if i not in pictures_before and i.size[0] > 1]:
        pixels = np.empty(image.size[0] * image.size[1] * 4, np.float32)
        image.pixels.foreach_get(pixels)
        grid = pixels.reshape(image.size[1], image.size[0], 4)[::-1, :, :3]
        pictures[image.name.split(".")[0]] = (np.clip(grid, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)
        bpy.data.images.remove(image)
    for obj in fresh:
        bpy.data.objects.remove(obj, do_unlink=True)
    return points.reshape(-1, 3).astype(np.float64) + soldier_body.OFFSET, faces.reshape(-1, 3), \
        uv.reshape(-1, 3, 2), pictures


def build(old_path, sources, work, size, charts):
    armature, old_points, names, old_weights = old_soldier(old_path)
    highs, fronts = {}, {}
    for name in ("friend", "foe"):
        points, faces, uv, pictures = read_glb(os.path.join(sources, name + ".glb"))
        highs[name] = soldier_body.High(points, faces, uv, pictures)
        picture = np.asarray(Image.open(os.path.join(sources, "c_%s.png" % name)).convert("RGB"))
        fronts[name] = soldier_body.Front(highs[name], "Image_0", picture)
        print("FRONT", name, fronts[name].place.round(3))
    points, faces = soldier_body.weld(highs["friend"].points.astype(np.float64), highs["friend"].faces)
    source, faces = soldier_body.shell(points, faces, BODY_TRIS, trim=soldier_body.body_trim)
    points = soldier_body.fit(source)
    weights = body_weights(points, names, old_points, old_weights)
    body, helmet = body_objects(points, source, faces, names, weights)
    arms = load_arms()
    high_points, high_faces, *scarf = soldier_gear.drape_scarf(points, faces)
    gloves = [add_glove(arms, "grip", "right", PARTS["body"]),
              add_glove(arms, "support", "left", PARTS["left_support"]),
              add_glove(arms, "wrap", "left", PARTS["left_wrap"])]
    groups = {"armor": soldier_gear.add_armor(), "kit": soldier_gear.add_kit(),
              "ally": soldier_gear.add_ally_kit(scarf), "enemy": soldier_gear.add_enemy_kit(),
              "heavy": soldier_gear.add_heavy_kit()}
    gear = [piece for group in groups.values() for piece in group]
    print("BODY tris %d + %d" % (len(body.data.polygons), len(helmet.data.polygons)),
          [(p.name, len(p.data.polygons)) for p in gloves + gear])
    # 가림은 함께 보이는 것끼리만 잰다: 고르지 않아 접힐 부품이 옷에 그림자를 남기면 안 된다.
    seen = [(("body",), solid(gloves[:1])), (("left_support",), solid(gloves[1:2])), (("left_wrap",), solid(gloves[2:])),
            (("armor",), solid([body, *groups["armor"]])), (("ally",), solid([body, *groups["ally"]])),
            (("enemy",), solid([body, helmet, *groups["enemy"]])), (("heavy",), solid([body, *groups["heavy"]])),
            (("night_vision", "bedroll", "radio", "holster"), solid([body, helmet, *groups["kit"]]))]
    material = bpy.data.materials.new("soldier")
    pieces = [helmet, *gloves, *gear]
    for piece in [body, *pieces]:
        mesh = piece.data
        if "source" not in mesh.attributes:
            place = np.empty(len(mesh.vertices) * 3)
            mesh.vertices.foreach_get("co", place)
            mesh.attributes.new("source", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", place)
        if "data" not in mesh.attributes:
            mesh.attributes.new("data", "FLOAT_COLOR", "POINT")
        mesh.materials.clear()
        mesh.materials.append(material)
        for layer in [layer.name for layer in mesh.uv_layers]:
            mesh.uv_layers.remove(mesh.uv_layers[layer])
    join(body, pieces)
    body.parent = armature
    body.modifiers.new("Armature", "ARMATURE").object = armature
    unwrap(body, charts)
    use_firm_normals(body)
    maps = bake(body, seen, highs, fronts, soldier_body.High(high_points, high_faces), size)
    armature.data.pose_position = "POSE"
    np.savez(os.path.join(work, "maps.npz"), **maps)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, "soldier.blend"))
    return maps


def export(out):
    """그림 없이 GLB로 내보낸다(그림은 avatar_look.gd가 따로 읽는다). 정점 색의 빨강은 부품 번호다."""
    objects = [o for o in bpy.data.objects if o.type in ("ARMATURE", "MESH")]
    mesh = next(o for o in objects if o.type == "MESH").data
    part = np.empty(len(mesh.vertices), np.int32)
    mesh.attributes["part"].data.foreach_get("value", part)
    for name in ("part", "zone", "data", "source", "firm"):
        if name in mesh.attributes:
            mesh.attributes.remove(mesh.attributes[name])
    colors = mesh.color_attributes.new(name="part_color", type="FLOAT_COLOR", domain="POINT")
    paint = np.ones((len(part), 4), np.float32)
    paint[:, 0] = part * PART_STEP
    paint[:, 1] = paint[:, 2] = 0.0
    colors.data.foreach_set("color", paint.ravel())
    mesh.color_attributes.active_color = colors
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("part_color")
    mesh.uv_layers["atlas"].name = "UVMap"
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=out, export_format="GLB", use_selection=True, export_yup=True,
        export_animations=True, export_animation_mode="NLA_TRACKS",
        export_optimize_animation_size=True, export_force_sampling=True, export_skins=True,
        export_vertex_color="ACTIVE", export_all_vertex_colors=False,
    )
    print("SOLDIER tris=%d bytes=%d" % (len(mesh.polygons), os.path.getsize(out)))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    old, sources, out = args[:3]
    options = dict(zip(args[3::2], args[4::2]))
    work = options.get("--work", os.path.join(out, "work"))
    os.makedirs(work, exist_ok=True)
    size = 2048
    # --keep 1이면 앞서 구운 것을 그대로 쓰고 다시 칠하기만 한다.
    if "--keep" in options:
        maps = dict(np.load(os.path.join(work, "maps.npz")))
        bpy.ops.wm.open_mainfile(filepath=os.path.join(work, "soldier.blend"))
    else:
        maps = build(old, sources, work, size, float(options.get("--charts", "6")))
    for name, picture in soldier_paint.paint(maps).items():
        Image.fromarray(picture).save(os.path.join(out, "soldier_%s.jpg" % name), quality=94, subsampling=0)
    if "--paint" not in options:
        rig, body = (next(o for o in bpy.data.objects if o.type == kind) for kind in ("ARMATURE", "MESH"))
        merge_character.add_clips(rig, body, sources)
        export(os.path.join(out, "soldier.glb"))


if __name__ == "__main__":
    main()
