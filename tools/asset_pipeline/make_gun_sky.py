"""내 총과 다른 병사의 총이 비추는 둘레(game/weapons/models/gun_sky.jpg)를 Cycles로 그린다.

python tools/asset_pipeline/make_gun_sky.py -- game/weapons/models/gun_sky.jpg     (bpy, numpy, scipy, Pillow)

쇠는 스스로의 색이 아니라 비추는 것으로 쇠처럼 보인다: 밝은 하늘과 구름, 또렷한 지평선, 그 아래 해가 드는 바닥,
둘레의 건물과 컨테이너가 있어야 모서리와 둥근 면에 명암이 갈린다. 어느 맵에서나 쓰므로 색은 많이 뺀다
(맑은 하늘을 그대로 비추면 총의 윗면이 남색이 된다). 해는 넣지 않는다: 햇빛의 반짝임은 셰이더가 진짜 해로 따로 그린다.

256x128 등장방형(가로 한 바퀴, 위가 하늘). 값은 sqrt(빛 / RANGE)로 적는다(game/world/shaders/held.gdshaderinc의
mirrored). 거칠기는 밉맵으로 흐린다.
"""
import math
import sys

import bpy
import numpy as np
from PIL import Image
from scipy import ndimage

RANGE = 4.0
WIDE, HIGH = 256, 128
SCALE = 2
## 색을 남기는 몫과 전체 밝기.
SATURATION = 0.20
EXPOSURE = 0.105
WARMTH = np.array([1.035, 1.0, 0.955])


def plain(name, color, rough=0.8):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    return mat


def block(where, size, mat, turn=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(where[0], where[1], size[2] / 2),
                                    rotation=(0.0, 0.0, turn))
    obj = bpy.context.active_object
    obj.scale = size
    obj.data.materials.append(mat)


def scenery():
    """안마당: 아스팔트 바닥, 컨테이너와 창고가 띄엄띄엄 선 둘레."""
    bpy.ops.mesh.primitive_plane_add(size=600.0)
    bpy.context.active_object.data.materials.append(plain("ground", (0.17, 0.16, 0.145)))
    rng = np.random.default_rng(7)
    paints = [(0.20, 0.10, 0.06), (0.10, 0.16, 0.13), (0.11, 0.15, 0.22), (0.30, 0.28, 0.25),
              (0.16, 0.16, 0.16), (0.36, 0.33, 0.28)]
    mats = [plain(f"paint{i}", c, 0.6) for i, c in enumerate(paints)]
    for index in range(17):
        angle = 2 * math.pi * (index + rng.uniform(-0.25, 0.25)) / 17
        away = rng.uniform(9.0, 26.0)
        tall = rng.choice([2.6, 5.2, 5.2, 7.5])
        block((math.cos(angle) * away, math.sin(angle) * away),
              (rng.uniform(2.4, 9.0), 2.5, tall), mats[rng.integers(len(mats))],
              angle + rng.uniform(-0.5, 0.5))
    for index in range(9):
        angle = 2 * math.pi * (index + 0.5) / 9
        block((math.cos(angle) * 60.0, math.sin(angle) * 60.0),
              (rng.uniform(14.0, 26.0), 12.0, rng.uniform(6.0, 13.0)), mats[3 + index % 3], angle)


def heaven():
    """대기 산란 하늘에 뭉게구름을 섞는다."""
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    nt = world.node_tree
    back = next(n for n in nt.nodes if n.type == "BACKGROUND")
    sky = nt.nodes.new("ShaderNodeTexSky")
    kinds = [item.identifier for item in sky.bl_rna.properties["sky_type"].enum_items]
    sky.sky_type = next(k for k in ("MULTIPLE_SCATTERING", "SINGLE_SCATTERING", "NISHITA") if k in kinds)
    sky.sun_disc = False
    sky.sun_elevation = math.radians(38.0)
    sky.sun_rotation = math.radians(130.0)
    where = nt.nodes.new("ShaderNodeTexCoord")
    stretch = nt.nodes.new("ShaderNodeMapping")
    stretch.inputs["Scale"].default_value = (1.0, 1.0, 2.6)
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 2.6
    noise.inputs["Detail"].default_value = 6.0
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs["From Min"].default_value = 0.50
    ramp.inputs["From Max"].default_value = 0.66
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs[7].default_value = (15.0, 14.4, 13.6, 1.0)
    nt.links.new(where.outputs["Generated"], stretch.inputs["Vector"])
    nt.links.new(stretch.outputs[0], noise.inputs["Vector"])
    nt.links.new(noise.outputs[0], ramp.inputs["Value"])
    nt.links.new(ramp.outputs[0], mix.inputs[0])
    nt.links.new(sky.outputs[0], mix.inputs[6])
    nt.links.new(mix.outputs[2], back.inputs[0])
    return world


def main():
    out = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scenery()
    scene.world = heaven()
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 30.0
    sun.rotation_euler = (math.radians(52.0), 0.0, math.radians(130.0))
    scene.collection.objects.link(sun)
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.type = "PANO"
    camera.data.panorama_type = "EQUIRECTANGULAR"
    camera.location = (0.0, 0.0, 1.5)
    camera.rotation_euler = (math.pi / 2, 0.0, 0.0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 64
    scene.render.resolution_x, scene.render.resolution_y = WIDE * SCALE, HIGH * SCALE
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.view_settings.view_transform = "Raw"
    path = out + ".exr"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    data = np.empty(WIDE * HIGH * SCALE * SCALE * 4, np.float32)
    image.pixels.foreach_get(data)
    light = data.reshape(HIGH * SCALE, WIDE * SCALE, 4)[::-1, :, :3].astype(np.float64)
    light = light.reshape(HIGH, SCALE, WIDE, SCALE, 3).mean(axis=(1, 3)) * EXPOSURE
    grey = (light @ np.array([0.2126, 0.7152, 0.0722]))[:, :, None]
    light = (grey + (light - grey) * SATURATION) * WARMTH
    light = ndimage.gaussian_filter(light, (0.6, 0.6, 0), mode=("nearest", "wrap", "nearest"))
    rows = [("zenith", 0.05), ("sky", 0.25), ("horizon", 0.47), ("ground", 0.56), ("foot", 0.9)]
    for name, share in rows:
        print("SKY", name, np.round(light[int(share * HIGH)].mean(axis=0), 3))
    code = np.sqrt(np.clip(light / RANGE, 0.0, 1.0))
    Image.fromarray((code * 255.0 + 0.5).astype(np.uint8)).save(out, quality=95, subsampling=0)


main()
