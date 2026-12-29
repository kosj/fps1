"""fx_sims.py가 푼 유체를 OpenVDB로 바꿔 Cycles로 그린다: 여섯 방향의 빛과 불빛을 따로.

<블렌더 파이썬> fx_render.py <장면 폴더> <결과 폴더> [--key=값 ...]        (bpy 5.x, numpy)

연기 속에서 빛이 여러 번 흩어지는 것까지 Cycles가 셈한다. 빛 하나하나를 라이트 그룹으로 나눠 두어 한 번 그리면
오른쪽, 왼쪽, 위, 아래, 앞, 뒤에서 비춘 그림 여섯 장과 스스로 내는 불빛이 함께 나온다. 게임은 이것으로 그 맵의
해와 하늘 쪽에서 비춘 연기를 만든다(game/fx/shaders/volume.gdshaderinc).

결과: <번호>.npz에 lights(6, 세로, 가로), fire(세로, 가로), alpha, flow(2, 세로, 가로: 화면 폭 기준, 1초에).
"""
import os
import sys

import bpy
import numpy as np

sys.path.append(os.path.join(bpy.utils.resource_path("LOCAL"), "python/lib/python%d.%d/site-packages" % sys.version_info[:2]))
import OpenImageIO as oiio  # noqa: E402
import openvdb  # noqa: E402

LIGHTS = {"right": (1, 0, 0), "left": (-1, 0, 0), "top": (0, 0, 1), "bottom": (0, 0, -1),
          "front": (0, -1, 0), "back": (0, 1, 0)}


def option(name, usual):
    for text in sys.argv:
        if text.startswith("--%s=" % name):
            return type(usual)(text.split("=")[1])
    return usual


SIZE = option("size", 256)
SAMPLES = option("samples", 48)
# 보는 높이(도). 90이면 바로 위에서 본다.
TILT = option("tilt", 6.0)
# 화면의 폭(m): 처음과 끝, 그리고 바닥이 화면 아래에서 이만큼 위다(폭의 비율).
WIDE = [option("from", 2.0), option("to", 5.4)]
GROUND = option("ground", 0.06)
MIDDLE = option("middle", -1.0)
THICK = option("thick", 9.0)
ALBEDO = option("albedo", 0.80)
GLOW = option("glow", 1.0)
STEP = option("step", 0.0)
ONLY = option("only", "")


def width_at(phase):
    """장면의 흐름(0~1)에 따른 화면의 폭. 셰이더의 크기 변화와 같은 식이다."""
    return WIDE[0] + (WIDE[1] - WIDE[0]) * (1 - (1 - phase) ** 2)


def look_axes():
    tilt = np.radians(TILT)
    ahead = np.array([0, np.cos(tilt), -np.sin(tilt)])
    up = np.array([0, np.sin(tilt), np.cos(tilt)])
    return np.array([1.0, 0, 0]), up, ahead


def build(folder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 10
    scene.cycles.volume_bounces = 8
    scene.cycles.transparent_max_bounces = 8
    scene.cycles.use_adaptive_sampling = False
    scene.render.threads_mode = "FIXED"
    scene.render.threads = int(os.environ.get("CYCLES_THREADS", "2"))
    scene.render.resolution_x = scene.render.resolution_y = SIZE
    scene.render.film_transparent = True
    scene.render.use_persistent_data = False
    scene.view_settings.view_transform = "Raw"
    scene.render.image_settings.media_type = "MULTI_LAYER_IMAGE"
    scene.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"
    scene.render.image_settings.color_depth = "16"
    layer = scene.view_layers[0]
    world = bpy.data.worlds.new("none")
    scene.world = world
    for name, way in LIGHTS.items():
        layer.lightgroups.add(name=name)
        light = bpy.data.lights.new(name, "SUN")
        light.energy = np.pi
        light.angle = 0.9
        lamp = bpy.data.objects.new(name, light)
        right, up, ahead = look_axes()
        toward = right * way[0] + up * way[2] - ahead * -way[1]
        lamp.rotation_mode = "QUATERNION"
        from mathutils import Vector
        lamp.rotation_quaternion = Vector(toward).to_track_quat("Z", "Y")
        lamp.lightgroup = name
        scene.collection.objects.link(lamp)
    layer.lightgroups.add(name="fire")
    camera = bpy.data.cameras.new("eye")
    camera.type = "ORTHO"
    camera.clip_end = 100
    eye = bpy.data.objects.new("eye", camera)
    scene.collection.objects.link(eye)
    scene.camera = eye
    return scene, eye


def material():
    made = bpy.data.materials.new("gas")
    made.use_nodes = True
    nodes, links = made.node_tree.nodes, made.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    gas = nodes.new("ShaderNodeVolumePrincipled")
    gas.inputs["Color"].default_value = (ALBEDO, ALBEDO, ALBEDO, 1)
    gas.inputs["Anisotropy"].default_value = 0.25
    gas.inputs["Density Attribute"].default_value = ""
    smoke = nodes.new("ShaderNodeAttribute")
    smoke.attribute_name = "density"
    scale = nodes.new("ShaderNodeMath")
    scale.operation = "MULTIPLY"
    scale.inputs[1].default_value = THICK
    links.new(smoke.outputs["Fac"], scale.inputs[0])
    links.new(scale.outputs[0], gas.inputs["Density"])
    fire = nodes.new("ShaderNodeAttribute")
    fire.attribute_name = "glow"
    bright = nodes.new("ShaderNodeMath")
    bright.operation = "MULTIPLY"
    bright.inputs[1].default_value = GLOW
    links.new(fire.outputs["Fac"], bright.inputs[0])
    links.new(bright.outputs[0], gas.inputs["Emission Strength"])
    links.new(gas.outputs[0], out.inputs["Volume"])
    made.cycles.volume_step_rate = 1.0
    return made


def grid(name, values, dx, origin):
    made = openvdb.FloatGrid()
    made.copyFromArray(np.ascontiguousarray(values, np.float32), tolerance=1e-3)
    made.name = name
    made.gridClass = openvdb.GridClass.FOG_VOLUME
    move = openvdb.createLinearTransform([[dx, 0, 0, 0], [0, dx, 0, 0], [0, 0, dx, 0], [*origin, 1]])
    made.transform = move
    return made


def flow(data, smoke, center, wide):
    """카메라에서 본 속도: 앞쪽 연기의 무게로 평균 내서 화면 폭에 대한 비율(1초에)로."""
    right, up, ahead = look_axes()
    from scipy.ndimage import map_coordinates
    size, deep = 64, 48
    axis = (np.arange(size) + 0.5) / size - 0.5
    s, t = np.meshgrid(axis * wide, -axis * wide)
    left, total = np.ones((size, size)), np.zeros((2, size, size))
    dx = float(data["dx"])
    half = np.array(smoke.shape) * dx / 2
    reach = half[1] * 1.5
    fields = [np.asarray(data[k], np.float32) for k in ("u", "v", "w")]
    weight = np.zeros((size, size)) + 1e-4
    for d in np.linspace(-reach, reach, deep):
        at = center + right * s[..., None] + up * t[..., None] + ahead * d
        spot = np.stack([(at[..., 0] + half[0]) / dx, (at[..., 1] + half[1]) / dx, at[..., 2] / dx]) - 0.5
        thick = map_coordinates(smoke, spot, order=1, cval=0.0) * THICK * (2 * reach / deep)
        part = left * (1 - np.exp(-thick))
        speed = np.stack([map_coordinates(f, (spot + 0.5) / 2 - 0.5, order=1, mode="nearest") for f in fields])
        total[0] += part * np.tensordot(right, speed, 1)
        total[1] += part * np.tensordot(up, speed, 1)
        weight += part
        left *= np.exp(-thick)
    return (total / weight / wide).astype(np.float32)


def main():
    source, target = [a for a in sys.argv[1:] if not a.startswith("--")][:2]
    os.makedirs(target, exist_ok=True)
    names = sorted(n for n in os.listdir(source) if n.endswith(".npz"))
    chosen = [int(k) for k in ONLY.split(",")] if ONLY else range(len(names))
    scene, eye = build(target)
    look = material()
    right, up, ahead = look_axes()
    for index in chosen:
        data = np.load(os.path.join(source, names[index]))
        smoke = np.asarray(data["smoke"], np.float32)
        heat = np.asarray(data["heat"], np.float32)
        dx = float(data["dx"])
        nx, ny, _nz = smoke.shape
        origin = [(-nx / 2 + 0.5) * dx, (-ny / 2 + 0.5) * dx, 0.5 * dx]
        # 빛나는 정도는 열의 네제곱에 가깝게(흑체), 너무 식은 것은 빼고.
        glow = np.clip(heat - 0.10, 0, 1.6) ** 2.2
        path = os.path.join(target, "gas.vdb")
        openvdb.write(path, [grid("density", smoke, dx, origin), grid("glow", glow, dx, origin)])
        phase = index / max(len(names) - 1, 1)
        wide = width_at(phase)
        height = MIDDLE if MIDDLE >= 0 else wide * (0.5 - GROUND)
        center = np.array([0.0, 0.0, 0.0]) + up * height if TILT < 45 else np.array([0.0, 0.0, max(height, 0.5)])
        eye.data.ortho_scale = wide
        eye.location = center - ahead * 30
        from mathutils import Matrix, Vector
        turn = Matrix((right, up, -ahead)).transposed()
        eye.rotation_mode = "QUATERNION"
        eye.rotation_quaternion = turn.to_quaternion()
        gas = bpy.data.volumes.new("gas")
        gas.filepath = path
        if STEP > 0:
            gas.render.step_size = STEP
        thing = bpy.data.objects.new("gas", gas)
        thing.lightgroup = "fire"
        gas.materials.append(look)
        scene.collection.objects.link(thing)
        scene.render.filepath = os.path.join(target, "out")
        bpy.ops.render.render(write_still=True)
        made = scene.render.filepath + ".exr"
        image = oiio.ImageInput.open(made)
        layers = {}
        part = -1
        while image.seek_subimage(part + 1, 0):
            part = image.current_subimage()
            spec = image.spec()
            pixels = np.asarray(image.read_image(part, 0, 0, spec.nchannels, oiio.FLOAT)).reshape(SIZE, SIZE, -1)
            for k, name in enumerate(spec.channelnames):
                layers[name] = pixels[..., k]
        image.close()

        def channel(group):
            return next(v for k, v in layers.items() if group in k and k.endswith(".G"))

        alpha = next(v for k, v in layers.items() if k.endswith("Combined.A"))
        np.savez(os.path.join(target, "%03d.npz" % index), lights=np.stack([channel(n) for n in LIGHTS]),
                 fire=channel("fire"), alpha=alpha, flow=flow(data, smoke, center, wide), wide=wide,
                 time=float(data["time"]))
        bpy.data.objects.remove(thing)
        bpy.data.volumes.remove(gas)
        print("drawn", index, "wide %.2f" % wide, "alpha %.2f" % float(alpha.max()), flush=True)


main()
