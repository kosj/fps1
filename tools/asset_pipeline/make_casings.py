#!/usr/bin/env python3
"""총이 뱉는 탄피와 탄띠 고리를 실제 치수로 만든다: 5.56, 7.62(병목, 추출홈, 테), 9 mm, .357(테 있는 통),
12게이지(붉은 플라스틱 통과 놋쇠 밑동), M13 고리. 결과는 game/fx/casings/casings.glb와 casings.jpg.

  blender python: python make_casings.py [--preview out.png]

탄피는 돌려 깎은 단면(반지름, 길이 mm)이다. 원점은 가운데, 입구가 앞(-Z, Blender의 +Y), 밑면이 뒤.
그림 한 장(512x256)을 여럿이 나눠 쓴다: 종류마다 가로띠 하나(왼쪽이 밑동, 오른쪽이 입구)와 밑면 그림 하나.
놋쇠는 새것의 금색이 아니라 쏜 뒤의 색이다: 어깨와 목은 풀림 열로 붉고 푸르게 바랬고, 입구는 그을음으로 검고,
몸통은 약실에 쓸린 세로 자국과 손때가 있고, 밑면에는 뇌관 자국과 각인이 있다. 거칠기는 셰이더가 밝기에서 얻는다.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "game", "fx", "casings")
WIDTH, HEIGHT = 512, 256
STRIPS = 6
STRIP = 32  # 띠 하나의 높이(px). 아래쪽 64 px에 밑면 그림을 놓는다.
HEAD = 64

# (길이 mm, 반지름 mm): 밑면 가장자리부터 테 → 추출홈 → 몸통 → 어깨 → 목 → 입구 → 안쪽 벽.
R556 = [(0.0, 4.35), (0.35, 4.78), (1.1, 4.78), (1.35, 4.2), (2.4, 4.2), (3.1, 4.76),
        (36.5, 4.5), (39.8, 3.22), (44.4, 3.2), (44.7, 3.1), (44.5, 2.86), (36.0, 2.8)]
R762 = [(0.0, 5.5), (0.4, 5.96), (1.3, 5.96), (1.6, 5.2), (3.0, 5.2), (3.9, 5.94),
        (39.6, 5.75), (43.8, 4.38), (50.8, 4.34), (51.2, 4.22), (51.0, 3.95), (41.0, 3.9)]
P9 = [(0.0, 4.55), (0.3, 4.96), (1.2, 4.96), (1.4, 4.35), (2.2, 4.35), (3.0, 4.95),
      (18.8, 4.82), (19.15, 4.72), (19.0, 4.5), (9.0, 4.4)]
P357 = [(0.0, 5.2), (0.3, 5.58), (1.35, 5.58), (1.5, 4.72), (2.2, 4.72), (2.8, 4.81),
        (32.4, 4.79), (32.7, 4.68), (32.5, 4.45), (20.0, 4.4)]
G12 = [(0.0, 10.7), (0.4, 11.2), (1.6, 11.2), (1.9, 10.3), (12.0, 10.28), (12.3, 10.1),
       (66.0, 10.15), (68.5, 10.4), (69.0, 10.2), (68.0, 9.5), (52.0, 9.3)]
# 이름: (단면, 둘레 조각 수, 밑면 뇌관 반지름 mm, 각인)
KINDS = {
    "case_556": (R556, 12, 2.2, ("5.56", "M27")),
    "case_762": (R762, 12, 2.65, ("7.62", "M80")),
    "case_9mm": (P9, 12, 2.2, ("9 mm", "LUGER")),
    "case_357": (P357, 12, 2.2, (".357", "MAG")),
    "case_12g": (G12, 14, 3.1, ("12", "GAUGE")),
}


def strip_box(index):
    return index * STRIP + 1, (index + 1) * STRIP - 1


def lathe(name, index, profile, segments, bore):
    """단면을 돌려 메시를 만든다. UV: 몸통은 (길이, 둘레), 밑면은 원 그림."""
    mesh = bpy.data.meshes.new(name)
    length = max(p[0] for p in profile)
    verts, faces, uvs, smooth = [], [], [], []
    y0, y1 = strip_box(index)
    run = [0.0]
    for (za, ra), (zb, rb) in zip(profile, profile[1:]):
        run.append(run[-1] + math.hypot(zb - za, rb - ra))
    def at(ring, turn):
        z, r = profile[ring]
        a = math.tau * turn / segments
        return Vector((math.cos(a) * r, z - length / 2, math.sin(a) * r)) * 0.001
    def uv(ring, turn):
        return (4 + (WIDTH - 8) * run[ring] / run[-1]) / WIDTH, 1 - (y0 + (y1 - y0) * turn / segments) / HEIGHT
    for ring in range(len(profile)):
        for turn in range(segments):
            verts.append(at(ring, turn))
    for ring in range(len(profile) - 1):
        for turn in range(segments):
            n = (turn + 1) % segments
            a, b = ring * segments + turn, ring * segments + n
            faces.append((a, a + segments, b + segments, b))
            uvs.append((uv(ring, turn), uv(ring + 1, turn), uv(ring + 1, turn + 1), uv(ring, turn + 1)))
            smooth.append(True)
    # 밑면: 뇌관을 조금 파고 가운데에 공이 자국을 낸다.
    cx = (index * HEAD + HEAD / 2) / WIDTH
    cy = 1 - (STRIPS * STRIP + HEAD / 2) / HEIGHT
    outer = profile[0][1]
    rings = [(outer, 0.0), (bore, 0.0), (bore * 0.45, 0.14), (0.0, 0.6)]
    def head_uv(r, turn):
        a = math.tau * turn / segments
        k = r / outer * (HEAD / 2 - 2)
        return cx + math.cos(a) * k / WIDTH, cy + math.sin(a) * k / HEIGHT
    base = len(verts)
    for r, deep in rings[:-1]:
        for turn in range(segments):
            a = math.tau * turn / segments
            verts.append(Vector((math.cos(a) * r, deep - length / 2, math.sin(a) * r)) * 0.001)
    verts.append(Vector((0, rings[-1][1] - length / 2, 0)) * 0.001)
    for k in range(len(rings) - 1):
        for turn in range(segments):
            n = (turn + 1) % segments
            a, b = base + k * segments + turn, base + k * segments + n
            ra, rb = rings[k][0], rings[k + 1][0]
            if k == len(rings) - 2:
                faces.append((a, b, len(verts) - 1))
                uvs.append((head_uv(ra, turn), head_uv(ra, turn + 1), (cx, cy)))
            else:
                faces.append((a, b, b + segments, a + segments))
                uvs.append((head_uv(ra, turn), head_uv(ra, turn + 1), head_uv(rb, turn + 1), head_uv(rb, turn)))
            smooth.append(True)
    # 안쪽 바닥: 입구를 들여다보면 검은 속이 보인다.
    last = (len(profile) - 1) * segments
    faces.append(tuple(last + turn for turn in range(segments)))
    dark = (WIDTH - 5) / WIDTH, 1 - (y0 + y1) / 2 / HEIGHT
    uvs.append(tuple(dark for _ in range(segments)))
    smooth.append(True)
    return finish(mesh, name, verts, faces, uvs, smooth)


def link(name, index):
    """M13 고리: 탄피를 감싸는 얇은 쇠 띠 두 개를 허리로 이은 것(두께 0.8 mm)."""
    mesh = bpy.data.meshes.new(name)
    verts, faces, uvs, smooth = [], [], [], []
    y0, y1 = strip_box(index)
    def band(center, radius, start, end, near, far, steps):
        first = len(verts)
        for k in range(steps + 1):
            a = math.radians(start + (end - start) * k / steps)
            for r in (radius, radius + 0.8):
                for y in (near, far):
                    verts.append(Vector((center + math.cos(a) * r, y, math.sin(a) * r)) * 0.001)
        for k in range(steps):
            a = first + k * 4
            for quad in ((a, a + 1, a + 5, a + 4), (a + 2, a + 6, a + 7, a + 3),
                         (a, a + 4, a + 6, a + 2), (a + 1, a + 3, a + 7, a + 5)):
                faces.append(quad)
                u0, u1 = 8 + 480 * k / steps, 8 + 480 * (k + 1) / steps
                uvs.append(tuple(((u0 if i in (0, 3) else u1) / WIDTH, 1 - (y0 if i < 2 else y1) / HEIGHT)
                                 for i in range(4)))
                smooth.append(True)
        for a in (first, first + steps * 4):
            faces.append((a, a + 2, a + 3, a + 1))
            uvs.append(tuple((0.05, 1 - (y0 + 8) / HEIGHT) for _ in range(4)))
            smooth.append(False)
    band(-6.6, 6.0, 212, 508, -9.0, -1.0, 9)
    band(6.6, 6.0, 32, 328, 1.0, 9.0, 9)
    band(0.0, 1.4, 180, 360, -8.6, 8.6, 2)
    return finish(mesh, name, verts, faces, uvs, smooth)


def finish(mesh, name, verts, faces, uvs, smooth):
    # 게임의 앞은 -Z다. 위 좌표의 +Y가 앞(입구)이 되고, glTF로 내보낼 때 Y가 -Z가 된다.
    mesh.from_pydata(verts, [], faces)
    layer = mesh.uv_layers.new(name="uv")
    corner = 0
    for face, face_uv in zip(mesh.polygons, uvs):
        face.use_smooth = smooth[face.index]
        for one in face_uv:
            layer.data[corner].uv = one
            corner += 1
    mesh.validate()
    made = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(made)
    bpy.context.view_layer.objects.active = made
    made.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # 테와 홈의 모서리는 꺾이고 몸통과 어깨는 매끈하다. 넓은 면이 결을 이끌게 면적으로 무게를 준다.
    made.modifiers.new("edges", "EDGE_SPLIT").split_angle = math.radians(50)
    made.modifiers.new("weighted", "WEIGHTED_NORMAL").keep_sharp = True
    for modifier in list(made.modifiers):
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    made.select_set(False)
    return made


def noise(rng, height, width, scale_y, scale_x):
    """부드러운 얼룩(0~1). 조각 수(scale)를 정해 키우고 이어 붙인다."""
    grid = rng.random((max(scale_y, 1) + 1, max(scale_x, 1) + 1))
    grid[-1] = grid[0]
    small = Image.fromarray((grid * 255).astype(np.uint8))
    return np.asarray(small.resize((width, height), Image.BICUBIC), np.float32) / 255.0


def mix(a, b, k):
    return a + (np.asarray(b, np.float32) - a) * k[..., None]


def paint():
    rng = np.random.default_rng(556)
    sheet = np.zeros((HEIGHT, WIDTH, 3), np.float32)
    sheet[:] = (0.08, 0.07, 0.06)
    brass, dull, warm, blue, soot = ((0.68, 0.545, 0.335), (0.46, 0.365, 0.235), (0.50, 0.325, 0.215),
                                     (0.35, 0.33, 0.35), (0.070, 0.063, 0.057))
    for index, (name, (profile, _, _, _)) in enumerate(KINDS.items()):
        top = index * STRIP
        run = [0.0]
        for (za, ra), (zb, rb) in zip(profile, profile[1:]):
            run.append(run[-1] + math.hypot(zb - za, rb - ra))
        u = (np.arange(WIDTH) - 4) / (WIDTH - 8) * run[-1]
        along = np.interp(u, run, [p[0] for p in profile])
        length = max(p[0] for p in profile)
        mouth = run[int(np.argmax([p[0] for p in profile]))]
        inside = np.clip((u - mouth) / 1.2, 0, 1)
        full = np.ones((STRIP, 1), np.float32)
        base = np.empty((STRIP, WIDTH, 3), np.float32)
        base[:] = brass
        stain = noise(rng, STRIP, WIDTH, 3, 11) * 0.6 + noise(rng, STRIP, WIDTH, 7, 34) * 0.4
        base = mix(base, dull, np.clip((stain - 0.42) * 2.1, 0, 0.75))
        # 약실에 쓸린 세로 자국(길이 방향으로 길다).
        rub = noise(rng, STRIP, WIDTH, 31, 5)
        base *= (0.90 + 0.22 * rub)[..., None]
        if name == "case_12g":
            red, worn = (0.42, 0.060, 0.045), (0.52, 0.12, 0.09)
            hull = full * np.clip((along - 12.1) / 0.3, 0, 1)
            flutes = 0.93 + 0.10 * np.sin(np.arange(STRIP) / STRIP * math.tau * 16)[:, None]
            body = np.empty_like(base)
            body[:] = red
            body = mix(body, worn, np.clip((stain - 0.55) * 2.0, 0, 0.6)) * flutes[..., None]
            # 접혔던 입구의 주름과 그을음.
            body = mix(body, soot, full * np.clip((along - 58.0) / 11.0, 0, 1) ** 1.6 * 0.75)
            base = mix(base, (0, 0, 0), hull) + body * hull[..., None]
        elif name in ("case_556", "case_762"):
            neck = length * 0.80
            heat = np.exp(-((along - neck) / (length * 0.055)) ** 2)
            base = mix(base, warm, full * heat * 0.75)
            tip = np.exp(-((along - length * 0.90) / (length * 0.05)) ** 2)
            base = mix(base, blue, full * tip * 0.6)
        smoke = np.clip((along - length * 0.88) / (length * 0.12), 0, 1) ** 2
        if name != "case_12g":
            uneven = noise(rng, STRIP, WIDTH, 6, 20)
            base = mix(base, soot, full * smoke * (0.35 + 0.55 * uneven))
        # 추출홈은 때가 껴 어둡고, 테에는 갈고리에 긁힌 밝은 자국이 있다.
        shade = np.interp(along, [0, 1.2, 1.5, 2.6, 3.4], [1.0, 1.0, 0.62, 0.62, 1.0])
        base *= (full * shade)[..., None]
        base[2:6, :14] = np.minimum(base[2:6, :14] * 1.45, 0.85)
        base = mix(base, soot, full * inside)
        sheet[top:top + STRIP] = base
        head(sheet, rng, index, name)
    # 고리: 인산염을 입힌 검은 쇠, 모서리는 벗겨져 밝다.
    top = 5 * STRIP
    stain = noise(rng, STRIP, WIDTH, 5, 40)
    steel = np.empty((STRIP, WIDTH, 3), np.float32)
    steel[:] = (0.20, 0.20, 0.205)
    steel = mix(steel, (0.33, 0.32, 0.31), np.clip((stain - 0.6) * 3, 0, 1))
    steel[:3] = steel[-3:] = (0.42, 0.41, 0.40)
    sheet[top:top + STRIP] = steel
    return sheet


def head(sheet, rng, index, name):
    """밑면: 놋쇠 원판, 각인, 공이에 찍힌 뇌관, 뇌관 둘레의 홈."""
    profile, _, bore, words = KINDS[name]
    size = HEAD * 4
    y, x = np.mgrid[0:size, 0:size] - (size - 1) / 2
    r = np.hypot(x, y) / (size / 2 - 8) * profile[0][1]
    stain = noise(rng, size, size, 5, 5)
    disk = np.empty((size, size, 3), np.float32)
    disk[:] = (0.62, 0.50, 0.31)
    disk = mix(disk, (0.43, 0.345, 0.22), np.clip((stain - 0.4) * 1.8, 0, 0.7))
    stamp = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(stamp)
    font = ImageFont.load_default(int(size * 0.15))
    for word, side in ((words[0], -1), (words[1], 1)):
        draw.text((size / 2, size / 2 + side * size * 0.345), word, fill=255, font=font, anchor="mm")
    disk = mix(disk, (0.20, 0.14, 0.08), np.asarray(stamp, np.float32) / 255 * 0.85)
    primer = r < bore
    disk[primer] = (0.60, 0.50, 0.36)
    disk = mix(disk, (0.10, 0.08, 0.06), np.exp(-((r - bore) / 0.13) ** 2) * 0.9)
    disk = mix(disk, (0.22, 0.18, 0.13), np.clip(1 - r / (bore * 0.45), 0, 1) ** 0.6)
    small = Image.fromarray((np.clip(disk, 0, 1) * 255).astype(np.uint8)).resize((HEAD, HEAD), Image.LANCZOS)
    top = STRIPS * STRIP
    sheet[top:top + HEAD, index * HEAD:(index + 1) * HEAD] = np.asarray(small, np.float32) / 255


def main():
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = [lathe(name, index, *spec[:3]) for index, (name, spec) in enumerate(KINDS.items())]
    made.append(link("link_762", 5))
    picture = Image.fromarray((np.clip(paint(), 0, 1) * 255).astype(np.uint8))
    texture = os.path.join(OUT, "casings.jpg")
    picture.save(texture, quality=88, optimize=True)
    for one in made:
        one.data.calc_loop_triangles()
        print("%-9s %4d triangles, %.1f x %.1f mm" % (
            one.name, len(one.data.loop_triangles), one.dimensions.y * 1000, one.dimensions.x * 1000))
        one.select_set(True)
    model = os.path.join(OUT, "casings.glb")
    bpy.ops.export_scene.gltf(filepath=model, export_format="GLB", use_selection=True,
                              export_materials="NONE", export_yup=True, export_apply=True,
                              export_tangents=False, export_animations=False)
    print("%d + %d bytes" % (os.path.getsize(model), os.path.getsize(texture)))
    if "--preview" in sys.argv:
        preview(made, texture, sys.argv[sys.argv.index("--preview") + 1])


def preview(made, texture, path):
    """Cycles로 나란히 놓고 본다(만드는 동안 눈으로 확인하는 용도)."""
    scene = bpy.context.scene
    material = bpy.data.materials.new("brass")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    shader = nodes["Principled BSDF"]
    image = nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(texture)
    material.node_tree.links.new(image.outputs[0], shader.inputs["Base Color"])
    shader.inputs["Metallic"].default_value = 0.85
    shader.inputs["Roughness"].default_value = 0.34
    for k, one in enumerate(made):
        one.data.materials.clear()
        one.data.materials.append(material)
        one.location = ((k % 3 - 1) * 0.05, 0, -(k // 3) * 0.05)
        one.rotation_euler = (0.45, 0.0, -1.05)
        twin = one.copy()
        scene.collection.objects.link(twin)
        twin.location = ((k % 3 - 1) * 0.05 + 0.012, 0.01, -(k // 3) * 0.05 - 0.024)
        twin.rotation_euler = (0.3, 0.0, 2.2)
    camera = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
    scene.collection.objects.link(camera)
    camera.location, camera.rotation_euler = (0, -0.42, -0.035), (math.pi / 2, 0, 0)
    camera.data.lens = 90
    scene.camera = camera
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.42, 0.5, 1)
    for at, power in (((-0.3, -0.3, 0.4), 6), ((0.4, -0.2, 0.1), 2)):
        lamp = bpy.data.objects.new("lamp", bpy.data.lights.new("lamp", "AREA"))
        lamp.data.energy, lamp.data.size = power, 0.2
        lamp.location = at
        lamp.rotation_euler = (Vector((0, 0, 0)) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(lamp)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = 1100, 800
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


main()
