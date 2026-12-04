"""1인칭 팔(장갑 낀 손과 소매)을 코드로 만들어 GLB로 내보낸다.

blender -b --python build_arms.py -- <out.glb> [--preview <png>]

AI로 만든 팔은 손이 뭉툭하고 소매가 납작한 판처럼 보여서, 손은 메타볼(손바닥 타원체 +
손가락 마디 캡슐)을 섞어 매끈한 장갑으로, 소매는 주름을 준 원통으로 직접 만든다.
손가락은 자세마다 굽힌다: 오른손은 손잡이를 쥐고(arm_r), 왼손은 총열 덮개를 받치고(arm_l),
던지는 손은 수류탄을 쥔다(hand_throw).

좌표(블렌더): 원점이 손목, 손끝이 +Y, 손등이 +Z, 오른손의 엄지는 -X 쪽.
GLB로 내보내면 Godot에서 손끝이 -Z, 손등이 +Y다(game/weapons/view_model.gd의 _aim_arm과 같은 약속).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector, noise

## 장갑(짙은 숯색 합성 가죽), 손가락 마디 덧댐, 소매(국방색 면), 소매 끝단.
## 한낮 맵 조명(해 1.6 + 하늘빛)에서도 검은 장갑과 짙은 국방색으로 보이도록 어둡게 잡는다.
MATERIALS = {
    "glove": ((0.011, 0.011, 0.012), 0.66),
    "sleeve": ((0.042, 0.047, 0.028), 0.92),
    "cuff": ((0.034, 0.038, 0.022), 0.95),
}

## 손가락: [x 위치, 마디 길이 셋, 굵기(반지름)]. 오른손 기준(엄지 쪽이 -X).
FINGERS = {
    "index": (-0.027, (0.044, 0.026, 0.021), 0.0098),
    "middle": (-0.008, (0.048, 0.03, 0.023), 0.0102),
    "ring": (0.011, (0.045, 0.028, 0.021), 0.0096),
    "pinky": (0.028, (0.035, 0.022, 0.018), 0.0086),
}
KNUCKLE_Y = 0.094

## 자세: 손가락마다 [세 마디 굽힘(도), 벌림(도)], 엄지 [뻗는 방향, 굽힘 셋].
## 손잡이를 쥘 때 엄지는 총몸 옆을 따라 앞으로 곧게 뻗는다.
POSES = {
    # 권총 손잡이를 감아쥔다. 검지는 방아쇠울 위 총몸 옆에 곧게 펴 둔다.
    "grip": {
        "index": ((10, 16, 10), -2), "middle": ((72, 90, 55), 0),
        "ring": ((74, 92, 55), 2), "pinky": ((76, 94, 55), 5),
        "thumb": ((0.05, 0.9, -0.42), (5, 10, 10)),
    },
    # 권총을 쥔 오른손을 왼손으로 감싼다. 검지까지 모두 감아 방아쇠울 앞을 쥔다.
    "wrap": {
        "index": ((55, 70, 45), -2), "middle": ((68, 86, 52), 0),
        "ring": ((70, 88, 52), 2), "pinky": ((72, 90, 52), 5),
        "thumb": ((0.05, 0.9, -0.45), (10, 20, 15)),
    },
    # 총열 덮개를 아래에서 받친다(손가락을 반쯤 굽혀 감싼다).
    "support": {
        "index": ((30, 38, 20), -4), "middle": ((34, 40, 22), 0),
        "ring": ((36, 42, 22), 3), "pinky": ((38, 44, 24), 7),
        "thumb": ((-0.55, 0.75, -0.35), (10, 15, 10)),
    },
    # 수류탄을 손바닥에 쥔다.
    "throw": {
        "index": ((38, 50, 30), -6), "middle": ((42, 52, 32), -1),
        "ring": ((46, 54, 32), 4), "pinky": ((50, 56, 32), 9),
        "thumb": ((-0.35, 0.7, -0.6), (15, 25, 20)),
    },
}


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    color, rough = MATERIALS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = rough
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
    for index, (length, angle) in enumerate(zip(lengths, curls)):
        heading = Quaternion(curl_axis, math.radians(-angle)) @ heading
        end = point + heading * length
        capsule(meta, point, end, radius * (1.0 - 0.07 * index))
        point = end
    return point


def build_glove(name, pose):
    """오른손 장갑 메타볼을 만들어 메시로 바꾼다."""
    meta = bpy.data.metaballs.new(name + "_meta")
    meta.resolution = 0.0032
    meta.render_resolution = 0.0032
    meta.threshold = 0.6
    obj = bpy.data.objects.new(name + "_meta", meta)
    bpy.context.scene.collection.objects.link(obj)
    spec = POSES[pose]
    # 손바닥: 손목 쪽이 조금 좁은 납작한 덩어리 두 개.
    ellipsoid(meta, Vector((0.0, 0.03, -0.003)), (0.03, 0.03, 0.013))
    ellipsoid(meta, Vector((0.0, 0.07, -0.002)), (0.038, 0.026, 0.012))
    # 엄지 뿌리 두툼한 살.
    ellipsoid(meta, Vector((-0.024, 0.032, -0.012)), (0.014, 0.024, 0.011))
    # 장갑 손목 밴드(소매 안으로 들어간다).
    capsule(meta, Vector((0.0, -0.075, -0.003)), Vector((0.0, 0.004, -0.003)), 0.026)
    for finger, (x, lengths, radius) in FINGERS.items():
        curls, spread = spec[finger]
        base = Vector((x, KNUCKLE_Y - (0.006 if finger == "pinky" else 0.0), 0.0))
        direction = Quaternion(Vector((0, 0, 1)), math.radians(-spread)) @ Vector((0, 1, 0))
        # 손바닥 쪽으로 이어지는 첫 마디 뿌리(손가락 사이 물갈퀴).
        capsule(meta, base - Vector((0, 0.018, 0.0)), base, radius * 1.05)
        finger_chain(meta, base, direction, lengths, radius, curls, Vector((1, 0, 0)))
    # 엄지: 손바닥 옆 아래 뿌리에서 자세마다 정한 방향으로 뻗어 손바닥 쪽으로 조금 굽는다.
    thumb_dir, thumb_curls = spec["thumb"]
    thumb_base = Vector((-0.03, 0.03, -0.012))
    direction = Vector(thumb_dir).normalized()
    curl_axis = direction.cross(Vector((0.55, 0.0, -1.0))).normalized()
    finger_chain(meta, thumb_base, direction, (0.03, 0.025, 0.021), 0.0112, thumb_curls, curl_axis)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    bpy.data.objects.remove(obj)
    glove = bpy.data.objects.new(name + "_glove", mesh)
    bpy.context.scene.collection.objects.link(glove)
    glove.data.materials.append(material("glove"))
    return glove


def build_sleeve(name):
    """주름진 소매 원통과 접어 올린 끝단. 손목 쪽 끝이 y=-0.05, 반대쪽 끝은 y=-0.62
    (팔꿈치를 넘어 화면 밖까지 가도록 넉넉히. 1인칭에서는 아래팔만 보인다)."""
    bm = bmesh.new()
    rings, segments = 30, 28
    near, far = -0.05, -0.62
    grid = []
    for ring in range(rings + 1):
        t = ring / rings
        y = near + (far - near) * t
        radius = 0.043 + 0.016 * min(t * 1.6, 1.0)
        row = []
        for seg in range(segments):
            angle = 2.0 * math.pi * seg / segments
            # 주름: 팔을 따라 비스듬히 지나가는 굵은 결 + 잔결.
            fold = noise.noise(Vector((math.cos(angle) * 2.2, y * 18.0, math.sin(angle) * 2.2)))
            fold += 0.4 * noise.noise(Vector((math.cos(angle) * 6.0, y * 40.0 + 3.0, math.sin(angle) * 6.0)))
            r = radius * (1.0 + 0.085 * fold)
            row.append(bm.verts.new((math.cos(angle) * r, y, math.sin(angle) * r * 0.86 - 0.004)))
        grid.append(row)
    for ring in range(rings):
        for seg in range(segments):
            a, b = grid[ring][seg], grid[ring][(seg + 1) % segments]
            c, d = grid[ring + 1][(seg + 1) % segments], grid[ring + 1][seg]
            bm.faces.new((a, b, c, d))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_sleeve")
    bm.to_mesh(mesh)
    bm.free()
    sleeve = bpy.data.objects.new(name + "_sleeve", mesh)
    bpy.context.scene.collection.objects.link(sleeve)
    sleeve.data.materials.append(material("sleeve"))
    # 끝단: 두툼한 고리(접어 올린 소맷부리). 안쪽이 보이지 않게 막는다.
    bpy.ops.mesh.primitive_torus_add(major_radius=0.04, minor_radius=0.0085, major_segments=28,
                                     minor_segments=10, location=(0.0, near - 0.002, -0.004),
                                     rotation=(math.pi / 2.0, 0.0, 0.0))
    cuff = bpy.context.active_object
    cuff.name = name + "_cuff"
    cuff.scale = (1.0, 1.0, 0.86)
    cuff.data.materials.append(material("cuff"))
    return [sleeve, cuff]


def build_grenade():
    """던지는 손에 쥔 수류탄(짙은 녹색 몸통과 금속 손잡이)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=0.03,
                                         location=(-0.002, 0.1, -0.04))
    body = bpy.context.active_object
    body.scale = (1.0, 1.0, 1.18)
    mat = bpy.data.materials.new("grenade")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.05, 0.065, 0.035, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.6
    body.data.materials.append(mat)
    body.name = "grenade"
    return body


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
    glove = build_glove(name, pose)
    finish(glove, 0.45)
    parts = [glove, *build_sleeve(name)]
    if grenade and "--grenade" in sys.argv:
        parts.append(build_grenade())
    arm = join(parts, name)
    if mirror:
        arm.data.transform(Matrix.Scale(-1.0, 4, Vector((1, 0, 0))))
        arm.data.flip_normals()
    print(f"ARM {name} pose={pose} tris={sum(len(p.vertices) - 2 for p in arm.data.polygons)} "
          f"dims={[round(d, 3) for d in arm.dimensions]}")
    return arm


def preview(objects, path):
    """확인용 렌더(손등 위, 옆)."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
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
                              export_yup=True, export_apply=True, export_animations=False)
    print(f"ARMS done bytes={os.path.getsize(out)}")


main()
