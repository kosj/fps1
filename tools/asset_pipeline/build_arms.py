"""1인칭 팔(장갑 낀 손과 소매)을 코드로 만들어 GLB로 내보낸다.

python tools/asset_pipeline/build_arms.py -- <out.glb> [--preview <png>]   (bpy 또는 blender -b --python)

손은 메타볼(손바닥 타원체 + 손가락 마디 캡슐)을 섞어 매끈한 장갑으로, 소매는 주름을 준 원통으로 만든다.
손가락은 자세마다 굽힌다: 오른손은 손잡이를 쥐고(arm_r), 왼손은 총열 덮개를 받치고(arm_l),
던지는 손은 수류탄을 쥔다(hand_throw).

재질은 한 벌이고 색 텍스처가 없다. 대신 정점마다 자료를 구워 두고 셰이더(game/world/shaders/arm.gdshaderinc)가
천의 올, 가죽 결, 얼룩무늬를 입힌다:
- COLOR.r 가림(주위에 막힌 정도), COLOR.g 부위(REGIONS), COLOR.b 재봉선과 주름의 골(1이 깊다)
- UV 겉면을 따라 잰 거리(m): 올과 결의 크기가 어디서나 같다.

좌표(블렌더): 원점이 손목, 손끝이 +Y, 손등이 +Z, 오른손의 엄지는 -X 쪽.
GLB로 내보내면 Godot에서 손끝이 -Z, 손등이 +Y다(game/weapons/view_model.gd의 _aim_arm과 같은 약속).
"""
import math
import os
import sys

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
from mathutils import Matrix, Quaternion, Vector, noise
from mathutils.bvhtree import BVHTree

## 부위 번호(COLOR.g). 셰이더가 이 값으로 색과 결을 고른다.
REGIONS = {"sleeve": 0.0, "cuff": 0.2, "glove": 0.4, "pad": 0.6, "guard": 0.8, "grenade": 1.0}
## 가림을 잴 때 쏘는 광선 수와 길이(m).
RAYS = 72
RAY_LENGTH = 0.07

## 손가락: [x 위치, 마디 길이 셋, 굵기(반지름)]. 오른손 기준(엄지 쪽이 -X).
FINGERS = {
    "index": (-0.027, (0.044, 0.026, 0.021), 0.0094),
    "middle": (-0.008, (0.048, 0.03, 0.023), 0.0098),
    "ring": (0.011, (0.045, 0.028, 0.021), 0.0092),
    "pinky": (0.028, (0.035, 0.022, 0.018), 0.0082),
}
KNUCKLE_Y = 0.094

## 자세: 손가락마다 [세 마디 굽힘(도), 벌림(도)], 엄지 [뻗는 방향, 굽힘 셋].
## 손잡이를 쥘 때 엄지는 총몸 옆을 따라 앞으로 곧게 뻗는다.
POSES = {
    # 권총 손잡이를 감아쥔다. 검지는 방아쇠울 위 총몸 옆에 곧게 펴 둔다.
    "grip": {
        "index": ((10, 16, 10), -2), "middle": ((72, 90, 55), 0),
        "ring": ((74, 92, 55), 2), "pinky": ((76, 94, 55), 5),
        "thumb": ((0.02, 0.62, -0.86), (-12, -14, -10)),
    },
    # 권총을 쥔 오른손을 왼손으로 감싼다. 검지까지 모두 감아 방아쇠울 앞을 쥔다.
    "wrap": {
        "index": ((55, 70, 45), -2), "middle": ((68, 86, 52), 0),
        "ring": ((70, 88, 52), 2), "pinky": ((72, 90, 52), 5),
        "thumb": ((0.05, 0.9, -0.45), (10, 20, 15)),
    },
    # 총열 덮개를 아래에서 감싸 쥔다. 손끝이 덮개 옆면에 붙어 가늠자보다 아래에 머문다.
    "support": {
        "index": ((34, 66, 44), -3), "middle": ((38, 68, 46), 0),
        "ring": ((42, 70, 46), 2), "pinky": ((48, 72, 46), 5),
        "thumb": ((-0.30, 0.80, -0.62), (6, 12, 12)),
    },
    # 수류탄을 손바닥에 쥔다.
    "throw": {
        "index": ((38, 50, 30), -6), "middle": ((42, 52, 32), -1),
        "ring": ((46, 54, 32), 4), "pinky": ((50, 56, 32), 9),
        "thumb": ((-0.35, 0.7, -0.6), (15, 25, 20)),
    },
}


def material():
    mat = bpy.data.materials.get("arm")
    if mat is None:
        mat = bpy.data.materials.new("arm")
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (0.05, 0.05, 0.045, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.85
    return mat


## 메타볼 겉면은 원소 반지름의 약 0.575배 자리에 생긴다(단단함 2, 문턱 0.6).
## 원소끼리 장이 더해져 붙은 자리는 조금 더 두꺼워진다.
SURFACE = 0.575


def capsule(meta, start, end, radius):
    """두 점 사이의 캡슐 원소. radius는 겉면 반지름(메타볼의 캡슐은 로컬 X축 방향)."""
    element = meta.elements.new(type="CAPSULE")
    axis = end - start
    element.co = (start + end) / 2.0
    element.size_x = max(axis.length / 2.0, 0.0005)
    element.radius = radius / SURFACE
    element.rotation = Vector((1, 0, 0)).rotation_difference(axis.normalized())
    return element


def ellipsoid(meta, center, half_extents):
    """half_extents는 겉면의 반지름(x, y, z)."""
    element = meta.elements.new(type="ELLIPSOID")
    element.co = center
    radius = max(half_extents)
    element.radius = radius / SURFACE
    element.size_x, element.size_y, element.size_z = (e / radius for e in half_extents)
    return element


def finger_chain(meta, base, direction, lengths, radius, curls, curl_axis):
    """마디마다 curl_axis로 굽히며 캡슐을 이어 붙인다."""
    point = base.copy()
    heading = direction.normalized()
    path = [(base - heading * 0.02, heading.copy())]
    for index, (length, angle) in enumerate(zip(lengths, curls)):
        heading = Quaternion(curl_axis, math.radians(-angle)) @ heading
        end = point + heading * length
        size = radius * (1.0 - 0.08 * index)
        # 마디는 가운데가 조금 가늘고 관절이 도톰하다.
        capsule(meta, point.lerp(end, 0.18), point.lerp(end, 0.86), size * 0.95)
        ellipsoid(meta, point, (size * 1.04, size * 1.08, size * 1.02))
        path.append((point.copy(), heading.copy()))
        point = end
    path.append((point, heading))
    return path


def set_data(obj, region, crease=None, uv=None):
    """정점 자료를 적는다: 부위, 골의 깊이(crease(점) -> 0~1), UV(uv(점) -> (u, v) m)."""
    mesh = obj.data
    colors = mesh.color_attributes.new(name="data", type="FLOAT_COLOR", domain="POINT")
    for vertex in mesh.vertices:
        depth = crease(vertex.co) if crease else 0.0
        colors.data[vertex.index].color = (1.0, REGIONS[region], depth, 1.0)
    layer = mesh.uv_layers.new(name="uv")
    for loop in mesh.loops:
        at = mesh.vertices[loop.vertex_index].co
        layer.data[loop.index].uv = uv(at) if uv else (at.x + at.z, at.y)
    mesh.materials.clear()
    mesh.materials.append(material())
    return obj


def link(name, mesh):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def along_paths(paths):
    """점에서 가장 가까운 손가락 마디를 찾아 (손가락, 길이 방향 거리, 관절까지 거리, 뼈까지 거리)를 준다."""
    def find(at):
        best = (None, 0.0, 1.0, 9.0)
        for finger, path in paths.items():
            travelled = 0.0
            for index in range(len(path) - 1):
                start, end = path[index][0], path[index + 1][0]
                axis = end - start
                length = axis.length
                t = max(0.0, min(1.0, (at - start).dot(axis) / (length * length)))
                away = (at - start.lerp(end, t)).length
                if away < best[3]:
                    joint = min(t * length if index else 1.0,
                                (1.0 - t) * length if index < len(path) - 2 else 1.0)
                    best = (finger, travelled + t * length, joint, away)
                travelled += length
        return best
    return find


def build_glove(name, pose):
    """오른손 장갑 메타볼을 만들어 메시로 바꾸고, 관절의 주름과 재봉선, 손바닥 덧댐을 적는다."""
    meta = bpy.data.metaballs.new(name + "_meta")
    meta.resolution = 0.0026
    meta.render_resolution = 0.0026
    meta.threshold = 0.6
    obj = bpy.data.objects.new(name + "_meta", meta)
    bpy.context.scene.collection.objects.link(obj)
    spec = POSES[pose]
    # 손바닥: 손목 쪽이 조금 좁은 납작한 덩어리 두 개.
    ellipsoid(meta, Vector((0.0, 0.03, -0.003)), (0.029, 0.03, 0.0125))
    ellipsoid(meta, Vector((0.0, 0.07, -0.002)), (0.037, 0.026, 0.0115))
    # 엄지 뿌리와 새끼손가락 쪽의 두툼한 살.
    ellipsoid(meta, Vector((-0.024, 0.032, -0.012)), (0.014, 0.024, 0.011))
    ellipsoid(meta, Vector((0.024, 0.036, -0.010)), (0.010, 0.026, 0.009))
    # 장갑 손목 밴드(소매 안으로 들어간다).
    capsule(meta, Vector((0.0, -0.075, -0.003)), Vector((0.0, 0.004, -0.003)), 0.025)
    paths = {}
    for finger, (x, lengths, radius) in FINGERS.items():
        curls, spread = spec[finger]
        base = Vector((x, KNUCKLE_Y - (0.006 if finger == "pinky" else 0.0), 0.0))
        direction = Quaternion(Vector((0, 0, 1)), math.radians(-spread)) @ Vector((0, 1, 0))
        # 손바닥 쪽으로 이어지는 첫 마디 뿌리(손가락 사이 물갈퀴)와 손등의 힘줄.
        capsule(meta, base - Vector((0, 0.018, 0.0)), base, radius * 1.05)
        capsule(meta, Vector((x * 0.55, 0.03, 0.0045)), base + Vector((0, -0.006, 0.0025)), 0.0048)
        paths[finger] = finger_chain(meta, base, direction, lengths, radius, curls, Vector((1, 0, 0)))
    # 엄지: 손바닥 옆 아래 뿌리에서 자세마다 정한 방향으로 뻗어 손바닥 쪽으로 조금 굽는다.
    thumb_dir, thumb_curls = spec["thumb"]
    thumb_base = Vector((-0.03, 0.03, -0.012))
    direction = Vector(thumb_dir).normalized()
    curl_axis = direction.cross(Vector((0.55, 0.0, -1.0))).normalized()
    paths["thumb"] = finger_chain(
        meta, thumb_base, direction, (0.03, 0.025, 0.021), 0.0108, thumb_curls, curl_axis)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    glove = link(name + "_glove", bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph)))
    bpy.data.objects.remove(obj)
    finish(glove, 0.40)
    nearest = along_paths(paths)

    def crease(at):
        finger, along, joint, away = nearest(at)
        # 관절의 가로 주름과, 손가락 끝마디의 재봉선.
        depth = 0.75 * math.exp(-(joint / 0.0022) ** 2)
        # 손등과 손바닥을 잇는 옆선(z = 0 근처)과 손목 밴드의 두 줄.
        if at.y < KNUCKLE_Y - 0.012:
            depth = 0.6 * math.exp(-((at.z + 0.004) / 0.0022) ** 2) * (abs(at.x) > 0.02)
        for y in (-0.004, 0.012):
            depth = max(depth, 0.8 * math.exp(-((at.y - y) / 0.0022) ** 2))
        return min(depth, 1.0)

    def uv(at):
        finger, along, joint, away = nearest(at)
        if at.y > KNUCKLE_Y - 0.01 or finger == "thumb":
            return (at.x + at.z * 0.7, along)
        return (at.x, at.y)

    set_data(glove, "glove", crease, uv)
    # 손바닥과 손가락 안쪽(법선이 굽힘 안쪽)은 덧댄 가죽이다.
    colors = glove.data.color_attributes["data"]
    for vertex in glove.data.vertices:
        if vertex.co.y < KNUCKLE_Y - 0.02 and vertex.co.y > 0.014 and vertex.normal.z < -0.35:
            color = colors.data[vertex.index].color
            colors.data[vertex.index].color = (color[0], REGIONS["pad"], color[2], 1.0)
    return glove, paths


def build_guards(name, paths):
    """손가락 뿌리 관절을 덮는 단단한 보호대 넷과 마디 위의 작은 덧댐."""
    parts = []
    for finger, (x, lengths, radius) in FINGERS.items():
        base, _ = paths[finger][1]
        heading = paths[finger][1][1]
        back = Vector((1, 0, 0)).cross(heading).normalized()
        plates = [(base - Vector((0, 0.004, 0)) + Vector((0, 0, radius * 0.95)), Vector((0, 1, 0)),
                   (radius * 0.86, 0.0125, 0.0042))]
        middle = base + heading * lengths[0] * 0.52
        plates.append((middle + back * radius * 0.92, heading, (radius * 0.72, 0.0095, 0.0026)))
        for center, axis, size in plates:
            bpy.ops.mesh.primitive_cube_add(size=2.0)
            plate = bpy.context.active_object
            up = Vector((1, 0, 0)).cross(axis).normalized()
            turn = Matrix((Vector((1, 0, 0)), axis, up)).transposed().to_4x4()
            plate.matrix_world = Matrix.Translation(center) @ turn @ Matrix.Diagonal((*size, 1.0))
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            bevel = plate.modifiers.new("bevel", "BEVEL")
            bevel.width = min(size) * 0.75
            bevel.segments = 2
            bpy.ops.object.modifier_apply(modifier="bevel")
            parts.append(set_data(plate, "guard"))
    # 손목의 조임끈과 찍찍이 끝.
    for center, size in (((0.0, 0.004, -0.003), (0.0, 0.0, 0.0)),):
        ring = tube(name + "_strap", [(-0.0035, 0.0278), (-0.003, 0.0296), (0.0115, 0.0296),
                                      (0.012, 0.0278)], 28, flat=0.80, lift=center[2])
        parts.append(set_data(ring, "guard"))
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    tab = bpy.context.active_object
    tab.matrix_world = Matrix.Translation((0.006, 0.0042, 0.0212)) @ Matrix.Diagonal(
        (0.013, 0.0085, 0.0022, 1.0))
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bevel = tab.modifiers.new("bevel", "BEVEL")
    bevel.width = 0.0014
    bpy.ops.object.modifier_apply(modifier="bevel")
    parts.append(set_data(tab, "pad"))
    return parts


def tube(name, profile, segments, flat=0.86, lift=-0.004, wrinkle=None):
    """팔을 감는 관. profile은 [(y, 반지름)], wrinkle(각도, y)는 반지름에 곱하는 값."""
    bm = bmesh.new()
    grid = []
    for y, radius in profile:
        row = []
        for seg in range(segments):
            angle = 2.0 * math.pi * seg / segments
            r = radius * (wrinkle(angle, y) if wrinkle else 1.0)
            row.append(bm.verts.new((math.cos(angle) * r, y, math.sin(angle) * r * flat + lift)))
        grid.append(row)
    for ring in range(len(grid) - 1):
        for seg in range(segments):
            bm.faces.new((grid[ring][seg], grid[ring][(seg + 1) % segments],
                          grid[ring + 1][(seg + 1) % segments], grid[ring + 1][seg]))
    # 양 끝이 뚫린 관은 바깥을 저절로 알 수 없다. 첫 마디가 바깥을 보게 맞춘다(접힌 안쪽은 따라 뒤집힌다).
    bm.normal_update()
    bm.faces.ensure_lookup_table()
    center = Vector((0.0, profile[0][0], lift))
    if (bm.faces[0].calc_center_median() - center).dot(bm.faces[0].normal) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = link(name, mesh)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def build_sleeve(name):
    """주름진 소매와 단추 채운 끝단. 손목 쪽 끝이 y=-0.045, 반대쪽 끝은 y=-0.62
    (팔꿈치를 넘어 화면 밖까지 가도록 넉넉히. 1인칭에서는 아래팔만 보인다)."""
    near, far = -0.062, -0.62
    rings = 34

    def folds(angle, y):
        # 팔을 비스듬히 감는 굵은 주름 + 잔주름. 손목 가까이에서 천이 몰려 더 잦다.
        crowd = 1.0 + 1.1 * math.exp((y - near) / 0.07)
        twist = angle + y * 7.0
        fold = noise.noise(Vector((math.cos(twist) * 1.5, y * 20.0 * crowd, math.sin(twist) * 1.5)))
        ridge = 1.0 - abs(noise.noise(
            Vector((math.cos(twist) * 2.4 + 5.0, y * 26.0 * crowd, math.sin(twist) * 2.4)))) * 2.0
        return 1.0 + 0.075 * fold + 0.05 * (ridge - 0.4)

    profile = []
    for ring in range(rings + 1):
        t = ring / rings
        y = near + (far - near) * t ** 1.25
        profile.append((y, 0.0365 + 0.0145 * min(t * 1.8, 1.0)))
    sleeve = tube(name + "_sleeve", profile, 30, wrinkle=folds)

    def valley(at):
        angle = math.atan2((at.z + 0.004) / 0.86, at.x)
        return max(0.0, min(1.0, (1.0 - folds(angle, at.y)) * 11.0))

    def wrap(at):
        return (math.atan2(at.z + 0.004, at.x) * 0.05, at.y)

    set_data(sleeve, "sleeve", valley, wrap)
    # 끝단: 조금 조인 납작한 띠. 안쪽 턱이 있어 소매 속이 들여다보이지 않는다.
    cuff = tube(name + "_cuff", [
        (-0.070, 0.0385), (-0.066, 0.0392), (-0.046, 0.0362), (-0.0425, 0.0350),
        (-0.0425, 0.0330), (-0.050, 0.028), (-0.055, 0.023),
    ], 30)

    def stitch(at):
        return max(math.exp(-((at.y + 0.0485) / 0.0016) ** 2) * 0.8,
                   math.exp(-((at.y + 0.0655) / 0.0016) ** 2))

    set_data(cuff, "cuff", stitch, wrap)
    return [sleeve, cuff]


def bake_occlusion(obj):
    """정점마다 반구로 광선을 쏘아 막힌 정도를 COLOR.r에 적는다."""
    mesh = obj.data
    tree = BVHTree.FromPolygons(
        [v.co.copy() for v in mesh.vertices], [tuple(p.vertices) for p in mesh.polygons])
    golden = math.pi * (3.0 - math.sqrt(5.0))
    colors = mesh.color_attributes["data"]
    for vertex in mesh.vertices:
        normal = vertex.normal
        start = vertex.co + normal * 0.0008
        open_part = 0.0
        turn = Vector((0, 0, 1)).rotation_difference(normal)
        for index in range(RAYS):
            # 코사인 분포(위로 갈수록 촘촘하다).
            r = math.sqrt((index + 0.5) / RAYS)
            way = turn @ Vector((r * math.cos(index * golden), r * math.sin(index * golden),
                                 math.sqrt(max(0.0, 1.0 - r * r))))
            hit = tree.ray_cast(start, way, RAY_LENGTH)
            open_part += 1.0 if hit[0] is None else min(hit[3] / RAY_LENGTH, 1.0) ** 0.7
        color = colors.data[vertex.index].color
        colors.data[vertex.index].color = (open_part / RAYS, color[1], color[2], 1.0)


def build_grenade():
    """던지는 손에 쥔 수류탄(짙은 녹색 몸통과 금속 손잡이)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.03,
                                         location=(-0.002, 0.1, -0.04))
    body = bpy.context.active_object
    body.scale = (1.0, 1.0, 1.18)
    body.name = "grenade"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return set_data(body, "grenade")


def join(objects, name):
    """부품을 하나로 합친다. 변환을 먼저 메시에 굳혀 원점(손목)과 축이 그대로 남게 한다."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = name
    for poly in joined.data.polygons:
        poly.use_smooth = True
    return joined


def finish(obj, ratio):
    """삼각형 수를 줄이고 노멀을 매끈하게."""
    decimate = obj.modifiers.new("decimate", "DECIMATE")
    decimate.ratio = ratio
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="decimate")
    for poly in obj.data.polygons:
        poly.use_smooth = True


def build_arm(name, pose, mirror=False, grenade=False):
    glove, paths = build_glove(name, pose)
    parts = [glove, *build_guards(name, paths), *build_sleeve(name)]
    if grenade and "--grenade" in sys.argv:
        parts.append(build_grenade())
    arm = join(parts, name)
    bake_occlusion(arm)
    if mirror:
        arm.data.transform(Matrix.Scale(-1.0, 4, Vector((1, 0, 0))))
        arm.data.flip_normals()
    print(f"ARM {name} pose={pose} tris={sum(len(p.vertices) - 2 for p in arm.data.polygons)} "
          f"dims={[round(d, 3) for d in arm.dimensions]}")
    return arm


def preview(objects, path):
    """확인용 렌더(손등 위, 옆)."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.render.resolution_x, scene.render.resolution_y = 900, 500
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.55, 0.6, 1.0)
    scene.world = world
    for index, obj in enumerate(objects):
        obj.location.x = index * 0.22 - 0.22
    bpy.ops.object.light_add(type="SUN", rotation=(0.7, 0.3, 0.4))
    bpy.context.active_object.data.energy = 3.0
    bpy.ops.object.camera_add(location=(0.0, -0.05, 0.75), rotation=(0.0, 0.0, 0.0))
    camera = bpy.context.active_object
    camera.data.lens = 32
    scene.camera = camera
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    # 엄지 쪽 비스듬한 아래에서(총을 쥔 손을 볼 때와 비슷한 각도).
    camera.location = (-0.5, -0.25, -0.35)
    direction = Vector((0.0, 0.05, 0.0)) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Z").to_euler()
    camera.data.lens = 50
    scene.render.filepath = path.replace(".png", "_side.png")
    bpy.ops.render.render(write_still=True)
    for obj in objects:
        obj.location.x = 0.0


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    out = args[0]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arms = [
        build_arm("arm_r", "grip"),
        build_arm("arm_l", "support", mirror=True),
        # 권총: 왼손도 손잡이를 쥔 오른손을 감싸 쥔다.
        build_arm("arm_l_grip", "wrap", mirror=True),
        build_arm("hand_throw", "throw", grenade=True),
    ]
    if "--preview" in args:
        preview(arms, args[args.index("--preview") + 1])
    bpy.ops.object.select_all(action="DESELECT")
    for arm in arms:
        arm.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True,
                              export_yup=True, export_apply=True, export_animations=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print(f"ARMS done bytes={os.path.getsize(out)}")


main()
