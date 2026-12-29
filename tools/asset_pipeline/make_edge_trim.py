"""깨진 모서리의 띠(maps/textures/edge_trim.png)를 굽는다.

콘크리트 각재의 모서리를 깨진 조각 모양으로 도려내고(불리언) 잘게 다시 짠 고해상도 모델을 정면에서 찍는다.
R, G 노멀(오른쪽, 모서리에서 멀어지는 쪽), B 떨어져 나간 깊이(0 멀쩡함 ~ 1 깊이 파임).
가로 LONG m가 한 바퀴이고(이어진다), 세로는 모서리(위)에서 DEEP m까지다. 벽, 난간, 슬래브의 모든 모서리가 함께
쓴다(game/world/shaders/surface.gdshaderinc의 edge_trim).

    python make_edge_trim.py <작업 폴더> maps/textures/edge_trim.png      bpy 5.x, numpy, Pillow
"""

import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

LONG, DEEP = 2.5, 0.25
WIDE, TALL = 1280, 128
VOXEL = 0.0032


def cutters(rng):
    """모서리를 도려낼 조각들: 각진 공을 눌러 잡음으로 우그러뜨린 것."""
    import bmesh

    joined = bmesh.new()
    places = []
    for _ in range(54):
        # 잔 이 빠짐이 많고 큰 조각은 드물다.
        size = 0.010 + 0.075 * rng.random() ** 3.2
        places.append((rng.random() * LONG, rng.normal(0, 0.12) * size, rng.normal(0, 0.12) * size, size))
    for _ in range(11):
        size = 0.006 + 0.016 * rng.random() ** 2
        places.append((rng.random() * LONG, 0.0, -rng.random() ** 1.6 * DEEP * 0.8 - 0.01, size))
    for x, y, z, size in places:
        turn = Matrix.Rotation(rng.random() * 6.28, 4, "X") @ Matrix.Rotation(rng.random() * 6.28, 4, "Z")
        wide = rng.uniform(1.3, 3.2)
        seed = Vector((rng.random() * 50, rng.random() * 50, rng.random() * 50))
        for shift in (-LONG, 0.0, LONG):
            if not -0.3 < x + shift < LONG + 0.3:
                continue
            ball = bmesh.new()
            bmesh.ops.create_icosphere(ball, subdivisions=3, radius=1.0)
            for vert in ball.verts:
                way = vert.co.normalized()
                # 조개껍질처럼 깨진 면: 큰 각과 작은 결.
                push = 1.0 + 0.30 * noise.noise(way * 1.6 + seed) + 0.10 * noise.noise(way * 5.0 + seed)
                vert.co = way * push
            ball.transform(turn)
            ball.transform(Matrix.Diagonal((size * wide, size, size, 1.0)))
            ball.transform(Matrix.Translation((x + shift, y, z)))
            mesh = bpy.data.meshes.new("part")
            ball.to_mesh(mesh)
            joined.from_mesh(mesh)
            bpy.data.meshes.remove(mesh)
            ball.free()
    mesh = bpy.data.meshes.new("cutters")
    joined.to_mesh(mesh)
    joined.free()
    return bpy.data.objects.new("cutters", mesh)


def main():
    work, target = sys.argv[1:3]
    rng = np.random.default_rng(8)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    # 각재: 앞면이 -Y(y = 0), 윗면이 z = 0.
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(LONG / 2, 0.2, -0.2))
    bar = bpy.context.object
    bar.scale = (LONG + 0.5, 0.4, 0.4)
    bpy.ops.object.transform_apply(scale=True, location=True)
    bevel = bar.modifiers.new("round", "BEVEL")
    bevel.width, bevel.segments = 0.007, 3
    tool = cutters(rng)
    scene.collection.objects.link(tool)
    remesh = tool.modifiers.new("solid", "REMESH")
    remesh.mode, remesh.voxel_size = "VOXEL", VOXEL
    cut = bar.modifiers.new("chips", "BOOLEAN")
    cut.operation, cut.object, cut.solver = "DIFFERENCE", tool, "EXACT"
    fine = bar.modifiers.new("fine", "REMESH")
    fine.mode, fine.voxel_size = "VOXEL", VOXEL
    fine.use_smooth_shade = True
    grain = bpy.data.textures.new("grain", "CLOUDS")
    grain.noise_scale, grain.noise_depth = 0.02, 4
    rough = bar.modifiers.new("grain", "DISPLACE")
    rough.texture, rough.strength, rough.mid_level = grain, 0.0022, 0.5
    rough.texture_coords = "GLOBAL"
    tool.hide_render = True

    camera = bpy.data.cameras.new("eye")
    camera.type, camera.ortho_scale = "ORTHO", LONG
    eye = bpy.data.objects.new("eye", camera)
    eye.location = (LONG / 2, -2.0, -DEEP / 2)
    eye.rotation_euler = (np.pi / 2, 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.cycles.samples, scene.cycles.use_denoising = 24, False
    scene.render.resolution_x, scene.render.resolution_y = WIDE, TALL
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "OPEN_EXR"
    scene.view_settings.view_transform = "Raw"
    scene.world = bpy.data.worlds.new("none")

    glow = bpy.data.materials.new("read")
    glow.use_nodes = True
    tree = glow.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    lamp = tree.nodes.new("ShaderNodeEmission")
    place = tree.nodes.new("ShaderNodeNewGeometry")
    shift = tree.nodes.new("ShaderNodeVectorMath")
    shift.operation = "MULTIPLY_ADD"
    shift.inputs[1].default_value = (0.5, 0.5, 0.5)
    shift.inputs[2].default_value = (0.5, 0.5, 0.5)
    tree.links.new(shift.outputs[0], lamp.inputs["Color"])
    tree.links.new(lamp.outputs[0], out.inputs["Surface"])
    bar.data.materials.clear()
    bar.data.materials.append(glow)
    read = {}
    for title in ("Normal", "Position"):
        tree.links.new(place.outputs[title], shift.inputs[0])
        scene.render.filepath = "%s/trim_%s.exr" % (work, title)
        bpy.ops.render.render(write_still=True)
        image = bpy.data.images.load(scene.render.filepath)
        image.colorspace_settings.name = "Non-Color"
        data = np.array(image.pixels[:], dtype=np.float32).reshape(TALL, WIDE, 4)[::-1]
        read[title] = data[..., :3] * 2.0 - 1.0
    normal, spot = read["Normal"], read["Position"]
    depth = np.clip(spot[..., 1], 0, 1)
    from PIL import Image

    red = normal[..., 0] * 0.5 + 0.5
    green = -normal[..., 2] * 0.5 + 0.5
    blue = np.clip((depth - 0.0022) / 0.022, 0, 1) ** 0.7
    sheet = np.dstack([red, green, blue])
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").resize(
        (1024, 128), Image.LANCZOS).save(target)
    print("trim", target, "chipped", float((blue > 0.05).mean()))


if __name__ == "__main__":
    main()
