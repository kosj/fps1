"""고해상도 조각에서 구운 엄폐물(콘크리트 방호벽, 모래주머니 벽)과 야적장의 짐, 잔해를 짓는다.

python tools/asset_pipeline/build_yard.py -- bake <작업 폴더>    고해상도 모델을 만들고 Cycles로 굽는다
python tools/asset_pipeline/make_yard_sheet.py ...                              구운 것에 재질을 입혀 시트를 만든다
python tools/asset_pipeline/build_yard.py -- mesh <작업 폴더> maps/props/yard.glb 게임 모델을 내보낸다

- 방호벽: sculpt_barrier.py가 거리장으로 깎은 70만 삼각형을 모서리를 깎은 게임 모델에 굽는다.
- 모래주머니: 천 두 장을 꿰매 부풀린 뒤 눌러 앉힌 천 시뮬레이션. 주머니 셋을 굽고 벽은 그것을 벽돌처럼 쌓는다.
- 방수포 짐: 상자 위에 천을 떨어뜨린 시뮬레이션을 줄여 쓴다. 밧줄은 천의 겉을 따라간다.
"""
import math
import os
import random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sculpt_barrier  # noqa: E402
from propkit import Piece, export, facing, place  # noqa: E402
from yard_layout import BARRIER_DENSITY, CELLS  # noqa: E402

WHITE = (1.0, 1.0, 1.0)
BAG = (0.60, 0.30, 0.165)  # 주머니의 길이, 폭, 높이
PROFILE = sculpt_barrier.PROFILE


def activate(obj, *others):
    bpy.ops.object.select_all(action="DESELECT")
    for one in (*others, obj):
        one.select_set(True)
    bpy.context.view_layer.objects.active = obj


def from_arrays(name, verts, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], [tuple(int(i) for i in f) for f in faces])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    return obj


# --- 굽기 ---------------------------------------------------------------------------------------------

def bake_setup(samples=12):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.render.bake.use_selected_to_active = True
    scene.render.bake.margin = 6
    scene.render.bake.use_clear = True


def bake(high, low, size, kinds, folder, stem, cage=0.03, reach=0.08):
    """low의 UV에 high를 굽는다. kinds: normal, ao, color, rough, metal, mask(정점 색 mask)."""
    mat = bpy.data.materials.new("bake_" + stem)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    low.data.materials.clear()
    low.data.materials.append(mat)
    scene = bpy.context.scene
    scene.render.bake.cage_extrusion = cage
    scene.render.bake.max_ray_distance = reach
    activate(low, high)
    for kind in kinds:
        image = bpy.data.images.new(f"{stem}_{kind}", *size, alpha=False, float_buffer=False)
        image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        nodes.active = node
        if kind == "normal":
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        elif kind == "ao":
            bpy.ops.object.bake(type="AO")
        elif kind == "color":
            bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
        elif kind == "rough":
            bpy.ops.object.bake(type="ROUGHNESS")
        else:
            bpy.ops.object.bake(type="EMIT")
        image.filepath_raw = os.path.join(folder, f"{stem}_{kind}.png")
        image.file_format = "PNG"
        image.save()
        print("BAKED", image.filepath_raw)


def emit_material(name, build):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    tree = mat.node_tree
    emission = tree.nodes.new("ShaderNodeEmission")
    tree.links.new(build(tree), emission.inputs[0])
    tree.links.new(emission.outputs[0], tree.nodes["Material Output"].inputs[0])
    return mat


## 방호벽 옆면의 UV: 단면을 아래에서 위로 편 길이(m).
def unrolled():
    spots = [0.0]
    for a, b in zip(PROFILE, PROFILE[1:]):
        spots.append(spots[-1] + math.dist(a, b))
    return spots


def barrier_low(mirror=False):
    """굽는 데 쓰는 반쪽 모델: 앞 옆면과 윗면, 한쪽 끝면. UV는 칸 안의 0~1."""
    spots = unrolled()
    whole = spots[-1] + PROFILE[-1][0] * 2
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("uv")
    long = sculpt_barrier.LONG

    def quad(points, coords):
        face = bm.faces.new([bm.verts.new(p) for p in points])
        for loop, spot in zip(face.loops, coords):
            loop[uv].uv = spot
        face.smooth = False  # 게임 모델도 단면의 마디마다 평평하다
    for (a, b), (sa, sb) in zip(zip(PROFILE, PROFILE[1:]), zip(spots, spots[1:])):
        va, vb = sa / whole, sb / whole
        quad([(-long / 2, -a[0], a[1]), (long / 2, -a[0], a[1]), (long / 2, -b[0], b[1]), (-long / 2, -b[0], b[1])],
             [(0, va), (1, va), (1, vb), (0, vb)])
    w = PROFILE[-1][0]
    quad([(-long / 2, -w, 1.0), (long / 2, -w, 1.0), (long / 2, w, 1.0), (-long / 2, w, 1.0)],
         [(0, spots[-1] / whole), (1, spots[-1] / whole), (1, 1), (0, 1)])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    mesh = bpy.data.meshes.new("barrier_low")
    bm.to_mesh(mesh)
    side = bpy.data.objects.new("barrier_low", mesh)
    bpy.context.scene.collection.objects.link(side)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("uv")
    ring = [(p[0], p[1]) for p in PROFILE] + [(-p[0], p[1]) for p in reversed(PROFILE)]
    face = bm.faces.new([bm.verts.new((long / 2, y, z)) for y, z in ring])
    for loop, (y, z) in zip(face.loops, ring):
        loop[uv].uv = (y / 0.601 + 0.5, z)
    face.normal_update()
    if face.normal.x < 0:
        bmesh.ops.reverse_faces(bm, faces=[face])
    mesh = bpy.data.meshes.new("barrier_end")
    bm.to_mesh(mesh)
    end = bpy.data.objects.new("barrier_end", mesh)
    bpy.context.scene.collection.objects.link(end)
    return side, end


def bake_barrier(folder):
    verts, faces, fresh = sculpt_barrier.sculpt(8)
    high = from_arrays("barrier_high", verts, faces[:, ::-1] if signed(verts, faces) < 0 else faces)
    layer = high.data.color_attributes.new("mask", "FLOAT_COLOR", "POINT")
    values = np.ones((len(verts), 4), np.float32)
    values[:, 0] = values[:, 1] = values[:, 2] = fresh
    layer.data.foreach_set("color", values.ravel())

    def read(tree):
        node = tree.nodes.new("ShaderNodeVertexColor")
        node.layer_name = "mask"
        return node.outputs[0]
    high.data.materials.append(emit_material("mask", read))
    side, end = barrier_low()
    x, y, w, h = CELLS["barrier"]
    bake(high, side, (w, h), ("normal", "ao", "mask"), folder, "barrier", 0.035, 0.20)
    x, y, w, h = CELLS["barrier_end"]
    bake(high, end, (w, h), ("normal", "ao", "mask"), folder, "barrier_end", 0.03, 0.14)


def signed(verts, faces):
    a, b, c = (verts[faces[:, k]] for k in range(3))
    return float(np.einsum("ij,ij->i", a, np.cross(b, c)).sum())


# --- 모래주머니 -------------------------------------------------------------------------------------------

def bag_sim(seed):
    """천 두 장을 꿰매고 부풀려 아래위로 눌러 앉힌 주머니."""
    random.seed(seed)
    nx, ny = 60, 32
    long, wide = BAG[0] * 1.13, BAG[1] * 1.26
    bm = bmesh.new()
    sheets = []
    for z in (-0.012, 0.012):
        sheets.append([[bm.verts.new((long * (i / nx - 0.5), wide * (j / ny - 0.5), z + random.uniform(-0.001, 0.001)))
                        for i in range(nx + 1)] for j in range(ny + 1)])
    for sheet, flip in ((sheets[0], True), (sheets[1], False)):
        for j in range(ny):
            for i in range(nx):
                four = [sheet[j][i], sheet[j][i + 1], sheet[j + 1][i + 1], sheet[j + 1][i]]
                bm.faces.new(four[::-1] if flip else four)
    rim = [(0, i) for i in range(nx + 1)] + [(j, nx) for j in range(1, ny + 1)] + [(ny, i) for i in range(nx - 1, -1, -1)] + [(j, 0) for j in range(ny - 1, 0, -1)]
    for (ja, ia), (jb, ib) in zip(rim, rim[1:] + rim[:1]):
        bm.faces.new([sheets[0][ja][ia], sheets[0][jb][ib], sheets[1][jb][ib], sheets[1][ja][ia]])
    mesh = bpy.data.meshes.new(f"bag{seed}")
    bm.to_mesh(mesh)
    bag = bpy.data.objects.new(f"bag{seed}", mesh)
    bpy.context.scene.collection.objects.link(bag)
    cloth = bag.modifiers.new("cloth", "CLOTH")
    settings = cloth.settings
    settings.quality = 6
    settings.mass = 0.3
    settings.tension_stiffness = settings.compression_stiffness = 18
    settings.bending_stiffness = 0.35
    settings.use_pressure = True
    settings.uniform_pressure_force = 26
    settings.effector_weights.gravity = 0.2
    cloth.collision_settings.use_self_collision = False
    plates = []
    for sign in (-1, 1):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, sign * 0.30))
        plate = bpy.context.object
        plate.scale = (1.4, 1.0, 0.2)
        plate.modifiers.new("hit", "COLLISION")
        plate.keyframe_insert("location", frame=8)
        plate.location.z = sign * (BAG[2] / 2 + 0.1)
        plate.keyframe_insert("location", frame=26)
        plates.append(plate)
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = 1, 40
    cloth.point_cache.frame_end = 40
    for frame in range(1, 41):
        scene.frame_set(frame)
    activate(bag)
    bpy.ops.object.modifier_apply(modifier="cloth")
    for plate in plates:
        bpy.data.objects.remove(plate, do_unlink=True)
    smooth = bag.modifiers.new("sub", "SUBSURF")
    smooth.levels = 2
    bpy.ops.object.modifier_apply(modifier="sub")
    # 양 끝을 묶은 자리의 잔주름과 가운데 재봉선
    for vert in bag.data.vertices:
        p = vert.co
        share = abs(p.x) / (BAG[0] / 2)
        pucker = max(share - 0.55, 0) / 0.45
        p.y += math.sin(p.z * 190 + seed) * 0.0035 * pucker
        p.z += math.sin(p.y * 150 + p.x * 30 + seed * 2) * 0.0045 * pucker
        p.y -= 0.004 * math.exp(-((p.z - 0.018 * math.sin(p.x * 9 + seed)) / 0.004) ** 2) * (1 if p.y < 0 else -1) * -1
    bag.data.polygons.foreach_set("use_smooth", [True] * len(bag.data.polygons))
    return bag


def bake_bags(folder):
    for index in range(3):
        bag = bag_sim(index + 3)
        xs = [v.co.x for v in bag.data.vertices]
        zs = [v.co.z for v in bag.data.vertices]
        ys = [v.co.y for v in bag.data.vertices]
        scale = Vector((BAG[0] * 1.02 / (max(xs) - min(xs)), BAG[1] / (max(ys) - min(ys)), BAG[2] * 1.06 / (max(zs) - min(zs))))
        for vert in bag.data.vertices:
            vert.co = Vector((vert.co.x * scale.x, vert.co.y * scale.y, vert.co.z * scale.z))
        np.save(os.path.join(folder, f"bag_{index}.npy"), bag_profile(bag))
        flat = bpy.data.meshes.new("flat")
        flat.from_pydata([(-BAG[0] / 2, -BAG[1] / 2 - 0.01, -BAG[2] / 2), (BAG[0] / 2, -BAG[1] / 2 - 0.01, -BAG[2] / 2),
                          (BAG[0] / 2, -BAG[1] / 2 - 0.01, BAG[2] / 2), (-BAG[0] / 2, -BAG[1] / 2 - 0.01, BAG[2] / 2)], [], [(0, 1, 2, 3)])
        layer = flat.uv_layers.new(name="uv")
        for loop, spot in zip(layer.data, ((0, 0), (1, 0), (1, 1), (0, 1))):
            loop.uv = spot
        low = bpy.data.objects.new("flat", flat)
        bpy.context.scene.collection.objects.link(low)
        _, _, w, h = CELLS[f"bag_{index}"]
        bake(bag, low, (w, h), ("normal", "ao"), folder, f"bag_{index}", 0.02, 0.30)
        bpy.data.objects.remove(low, do_unlink=True)
        bpy.data.objects.remove(bag, do_unlink=True)


def bag_profile(bag):
    """앞면이 얼마나 볼록한지: 7x5 격자의 깊이(게임 모델이 이 모양을 따른다)."""
    tree = BVHTree.FromObject(bag, bpy.context.evaluated_depsgraph_get())
    out = np.zeros((5, 7))
    for r in range(5):
        for c in range(7):
            x = BAG[0] * (c / 6 - 0.5) * 0.96
            z = BAG[2] * (r / 4 - 0.5) * 0.94
            hit = tree.ray_cast(Vector((x, -1, z)), Vector((0, 1, 0)))[0]
            out[r, c] = -hit.y if hit else 0.0
    return out


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if args[0] == "bake":
        folder = args[1]
        os.makedirs(folder, exist_ok=True)
        bake_setup()
        wanted = args[args.index("--only") + 1] if "--only" in args else ""
        if wanted in ("", "barrier"):
            bake_barrier(folder)
        if wanted in ("", "bags"):
            bake_bags(folder)
        return
    import yard_models
    yard_models.build(args[1])
    export(args[2])
    print("YARD bytes", os.path.getsize(args[2]))


if __name__ == "__main__":
    main()
