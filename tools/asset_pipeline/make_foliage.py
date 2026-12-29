"""경기장 밖 나무의 그림을 굽는다: maps/textures/{spruce,palm,tree}.webp (512x512, 두 그루, 알파).

가지와 잎을 하나하나 세운 모델(그루마다 수만 면)을 Cycles로 옆에서 찍는다. 게임은 이 그림을 엇갈린 네모 두 장에
입힌다(maps/dressing.gd의 add_cards): 삼각형 넷으로 천 개가 넘는 잎이 보인다.

    python make_foliage.py spruce <작업 폴더> maps/textures/spruce.webp      bpy 5.x, numpy, Pillow
"""

import sys

import bpy
import numpy as np

# 그림 한 칸이 담는 크기(m): 가로, 세로. maps/dressing.gd의 CARDS와 같아야 한다.
FRAMES = {"spruce": (5.6, 11.2), "palm": (7.0, 9.4), "tree": (9.0, 9.0)}


class Leaves:
    def __init__(self):
        self.points, self.faces, self.colors = [], [], []

    def strip(self, spine, wide, side, color):
        """등뼈를 따라가는 띠."""
        first = len(self.points)
        for index, at in enumerate(spine):
            w = wide[index]
            self.points += [at - side * w, at + side * w]
            self.colors += [color, color]
        for index in range(len(spine) - 1):
            a = first + index * 2
            self.faces.append((a, a + 1, a + 3, a + 2))

    def tube(self, spine, radius, color, sides=8):
        first = len(self.points)
        for index, at in enumerate(spine):
            for k in range(sides):
                a = 2 * np.pi * k / sides
                self.points.append(at + np.array([np.cos(a), np.sin(a), 0]) * radius[index])
                self.colors.append(color)
        for index in range(len(spine) - 1):
            for k in range(sides):
                a, b = first + index * sides + k, first + index * sides + (k + 1) % sides
                self.faces.append((a, b, b + sides, a + sides))


def unit(v):
    return v / max(np.linalg.norm(v), 1e-6)


def spruce(rng):
    made = Leaves()
    tall = rng.uniform(9.6, 10.4)
    made.tube([np.array([0, 0, z]) for z in np.linspace(0, tall, 9)], np.linspace(0.17, 0.02, 9), (0.10, 0.075, 0.055))
    z = 0.9
    while z < tall - 0.25:
        share = z / tall
        reach = 2.35 * (1 - share) ** 0.86 + 0.12
        count = int(8 + 3 * (1 - share))
        shift = rng.random() * 6.28
        for k in range(count):
            turn = shift + 2 * np.pi * k / count + rng.normal(0, 0.16)
            out = np.array([np.cos(turn), np.sin(turn), 0])
            long = reach * rng.uniform(0.74, 1.12)
            droop = 0.30 + 0.24 * (1 - share)
            spine = []
            for t in np.linspace(0, 1, 7):
                spine.append(np.array([0, 0, z + rng.normal(0, 0.05)]) + out * long * t
                             + np.array([0, 0, long * (0.10 * t - droop * t * t + 0.17 * t ** 4)]))
            made.tube(spine, np.linspace(0.03, 0.008, 7), (0.09, 0.07, 0.05), 4)
            side = np.array([-out[1], out[0], 0])
            # 곁가지마다 아래로 처진 바늘잎 뭉치.
            for t in np.linspace(0.12, 1.0, int(8 + long * 9)):
                at = np.array([np.interp(t, np.linspace(0, 1, 7), [s[i] for s in spine]) for i in range(3)])
                for way in (-1, 1):
                    span = long * 0.30 * (1.05 - 0.6 * t) * rng.uniform(0.6, 1.25)
                    twig = unit(side * way + out * rng.uniform(0.3, 0.9) + np.array([0, 0, rng.uniform(-0.42, 0.02)]))
                    line = [at + twig * span * s + np.array([0, 0, -0.10 * span * s * s]) for s in (0, 0.35, 0.7, 1.0)]
                    tone = rng.uniform(0.7, 1.3)
                    color = (0.030 * tone, 0.058 * tone, 0.040 * tone)
                    face = unit(np.cross(twig, np.array([0, 0, 1.0])))
                    made.strip(line, np.array([0.055, 0.085, 0.07, 0.01]) * rng.uniform(0.8, 1.2), face, color)
                    hang = np.array([0, 0, 1.0])
                    made.strip([p - hang * 0.05 for p in line], np.array([0.05, 0.075, 0.06, 0.01]), hang, color)
        z += 0.17 + 0.22 * (1 - share) * rng.uniform(0.8, 1.2)
    return made


def palm(rng):
    made = Leaves()
    tall = rng.uniform(6.2, 6.9)
    bend = rng.uniform(0.2, 0.7) * rng.choice([-1, 1])
    spine = [np.array([bend * (t ** 1.7), 0, tall * t]) for t in np.linspace(0, 1, 26)]
    made.tube(spine, [0.21 - 0.07 * t + 0.022 * (i % 2) for i, t in enumerate(np.linspace(0, 1, 26))], (0.22, 0.165, 0.115), 10)
    crown = spine[-1]
    for k in range(34):
        turn = k * 2.39996 + rng.normal(0, 0.1)
        lift = 1.15 - 1.75 * (k / 33) ** 1.1
        long = rng.uniform(2.5, 3.2)
        out = np.array([np.cos(turn), np.sin(turn), 0])
        at, way, line = crown.copy(), unit(out * np.cos(lift) + np.array([0, 0, np.sin(lift)])), [crown.copy()]
        for _ in range(12):
            at = at + way * long / 12
            way = unit(way + np.array([0, 0, -0.115]))
            line.append(at.copy())
        dry = k > 27
        base = np.array([0.30, 0.22, 0.12]) if dry else np.array([0.085, 0.125, 0.042])
        made.tube(line, np.linspace(0.028, 0.006, 13), tuple(base * 1.2), 4)
        for index in range(2, 13):
            t = index / 12
            for sub in (0.0, 0.33, 0.66):
                spot = line[index - 1] * (1 - sub) + line[index] * sub
                along = unit(line[index] - line[index - 1])
                side = unit(np.cross(along, np.array([0, 0, 1.0])))
                for s in (-1, 1):
                    leaf = 0.62 * np.sin(np.pi * min(t * 0.86 + 0.13, 1)) + 0.08
                    tip = unit(side * s + along * 0.75 + np.array([0, 0, -0.42 - rng.random() * 0.4]))
                    tone = rng.uniform(0.75, 1.3)
                    made.strip([spot, spot + tip * leaf * 0.5, spot + tip * leaf + np.array([0, 0, -0.08])],
                               [0.012, 0.021, 0.003], unit(np.cross(tip, side * s + np.array([0, 0, 0.6]))), tuple(base * tone))
    return made


def tree(rng):
    made = Leaves()
    bark = (0.085, 0.066, 0.05)

    def grow(at, way, long, radius, depth):
        spine = [at]
        for _ in range(5):
            way = unit(way + rng.normal(0, 0.13, 3) + np.array([0, 0, 0.05]))
            spine.append(spine[-1] + way * long / 5)
        made.tube(spine, np.linspace(radius, radius * 0.62, 6), bark, 6)
        if depth >= 3:
            for spot in spine[1:]:
                for _ in range(52):
                    where = spot + rng.normal(0, 0.34, 3)
                    normal = unit(rng.normal(0, 1, 3) + np.array([0, 0, 0.8]))
                    side = unit(np.cross(normal, rng.normal(0, 1, 3)))
                    up = np.cross(side, normal)
                    tone = rng.uniform(0.6, 1.45)
                    size = rng.uniform(0.07, 0.12)
                    made.strip([where, where + up * size, where + up * size * 2], [0.02, size * 0.8, 0.004], side,
                               (0.062 * tone, 0.092 * tone, 0.026 * tone))
        if depth >= 4:
            return
        for k in range(3 if depth else 5):
            out = unit(way * (0.7 if depth else 1.0) + rng.normal(0, 0.62, 3) + np.array([0, 0, 0.12]))
            grow(spine[rng.integers(3, 6)], out, long * rng.uniform(0.62, 0.82), radius * 0.6, depth + 1)

    grow(np.zeros(3), np.array([0, 0, 1.0]), 2.5, 0.2, 0)
    return made


def main():
    kind, work, target = sys.argv[1:4]
    wide, tall = FRAMES[kind]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    paint = bpy.data.materials.new("leaf")
    paint.use_nodes = True
    tree_ = paint.node_tree
    nodes, links = tree_.nodes, tree_.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    through = nodes.new("ShaderNodeBsdfTranslucent")
    both = nodes.new("ShaderNodeMixShader")
    both.inputs[0].default_value = 0.28 if kind != "spruce" else 0.1
    tint = nodes.new("ShaderNodeAttribute")
    tint.attribute_name = "paint"
    source = tint.outputs["Color"]
    if kind == "spruce":
        # 위를 보는 데마다 눈이 얹혔다.
        place = nodes.new("ShaderNodeNewGeometry")
        split = nodes.new("ShaderNodeSeparateXYZ")
        links.new(place.outputs["True Normal"], split.inputs[0])
        size = nodes.new("ShaderNodeMath")
        size.operation = "ABSOLUTE"
        links.new(split.outputs["Z"], size.inputs[0])
        grain = nodes.new("ShaderNodeTexNoise")
        grain.inputs["Scale"].default_value = 2.6
        add = nodes.new("ShaderNodeMath")
        add.operation = "MULTIPLY_ADD"
        links.new(grain.outputs[0], add.inputs[0])
        add.inputs[1].default_value = 1.5
        links.new(size.outputs[0], add.inputs[2])
        step = nodes.new("ShaderNodeMapRange")
        step.inputs["From Min"].default_value = 1.30
        step.inputs["From Max"].default_value = 1.62
        links.new(add.outputs[0], step.inputs["Value"])
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        links.new(step.outputs[0], mix.inputs["Factor"])
        links.new(source, mix.inputs[6])
        mix.inputs[7].default_value = (0.80, 0.83, 0.88, 1)
        source = mix.outputs[2]
    links.new(source, diffuse.inputs["Color"])
    links.new(source, through.inputs["Color"])
    links.new(diffuse.outputs[0], both.inputs[1])
    links.new(through.outputs[0], both.inputs[2])
    links.new(both.outputs[0], out.inputs["Surface"])
    for index in range(2):
        made = {"spruce": spruce, "palm": palm, "tree": tree}[kind](np.random.default_rng(40 + index))
        mesh = bpy.data.meshes.new(kind)
        points = np.array(made.points, np.float32) + np.array([(index - 0.5) * wide, 0, 0], np.float32)
        mesh.from_pydata(points.tolist(), [], made.faces)
        layer = mesh.color_attributes.new("paint", "FLOAT_COLOR", "POINT")
        layer.data.foreach_set("color", np.hstack([np.array(made.colors), np.ones((len(points), 1))]).astype(np.float32).ravel())
        mesh.materials.append(paint)
        scene.collection.objects.link(bpy.data.objects.new(kind, mesh))
        print(kind, len(made.faces), "faces", points.min(0), points.max(0))
    from mathutils import Vector

    lamp = bpy.data.lights.new("sun", "SUN")
    lamp.energy, lamp.angle, lamp.color = 3.4, 0.1, (1.0, 0.94, 0.86)
    sun = bpy.data.objects.new("sun", lamp)
    sun.rotation_euler = Vector((0.55, -0.75, 0.75)).to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.72, 0.9, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    camera = bpy.data.cameras.new("eye")
    camera.type, camera.ortho_scale = "ORTHO", max(wide * 2, tall)
    eye = bpy.data.objects.new("eye", camera)
    eye.location, eye.rotation_euler = (0, -40, tall / 2 - 0.02), (np.pi / 2, 0, 0)
    scene.collection.objects.link(eye)
    scene.camera = eye
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.cycles.samples, scene.cycles.use_denoising = 40, False
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = 1024, round(1024 * tall / (wide * 2))
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = "%s/%s.png" % (work, kind)
    bpy.ops.render.render(write_still=True)
    from PIL import Image
    from scipy.ndimage import distance_transform_edt

    image = Image.open(scene.render.filepath).convert("RGBA").resize((1024, 1024), Image.LANCZOS)
    data = np.asarray(image).astype(np.float32) / 255
    # 줄일 때 가장자리에 검은 테가 생기지 않게 잎의 색을 빈 데로 번지게 한다.
    where = distance_transform_edt(data[..., 3] < 0.5, return_distances=False, return_indices=True)
    data[..., :3] = data[..., :3][tuple(where)]
    data = data.reshape(512, 2, 512, 2, 4).mean((1, 3))
    data[..., 3] = np.clip(data[..., 3] * 1.25, 0, 1)
    Image.fromarray((data * 255 + 0.5).astype(np.uint8), "RGBA").save(target, quality=88, method=6)


if __name__ == "__main__":
    main()
