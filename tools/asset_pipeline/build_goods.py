"""장터의 물건(과일 궤짝, 양탄자 더미, 곡물 자루, 항아리)과 좌판을 짓는다.

python tools/asset_pipeline/build_goods.py -- bake <작업 폴더> <과일 원본.glb> <양탄자 원본.glb>
python tools/asset_pipeline/make_goods_sheet.py <작업 폴더> <자루 사진> maps/props/goods
python tools/asset_pipeline/build_goods.py -- mesh <작업 폴더> maps/props/goods.glb

과일과 양탄자는 VARCO 3D로 만든 고해상도 원본(저장소에 없다)에서 굽는다. 과일 궤짝은 원본을 위와 옆에서 본 그림으로 굽고
높이를 재어 깨끗한 격자로 다시 짓는다. 양탄자는 겉을 다시 싸서 줄인 모델에 굽는다.
"""
import math
import os
import random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_yard import activate, bake, bake_setup  # noqa: E402
from goods_layout import CELLS  # noqa: E402
from propkit import Piece, export, facing, place  # noqa: E402

WHITE = (1.0, 1.0, 1.0)
## 과일 궤짝의 크기(길이, 깊이, 테두리 높이, 더미 꼭대기 높이).
CRATE = (0.72, 0.56, 0.24, 0.36)
## 칠한 천과 과일의 색.
ORANGE, LEMON, APPLE, LIME, DATE = (0.95, 0.52, 0.13), (0.93, 0.77, 0.22), (0.66, 0.20, 0.13), (0.50, 0.58, 0.20), (0.36, 0.20, 0.13)


def source(path, long_x=True):
    """원본을 읽어 긴 쪽을 x로, 길이 1, 바닥 가운데를 원점으로 놓는다."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    parts = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    activate(parts[0], *parts[1:])
    if len(parts) > 1:
        bpy.ops.object.join()
    high = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    pts = np.array([v.co for v in high.data.vertices])
    lo, hi = pts.min(0), pts.max(0)
    turn = Matrix.Rotation(math.pi / 2, 4, "Z") if (hi[1] - lo[1] > hi[0] - lo[0]) == long_x else Matrix.Identity(4)
    high.data.transform(turn @ Matrix.Translation(-Vector(((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]))))
    size = hi - lo
    print("SOURCE", os.path.basename(path), len(high.data.polygons), np.round(size, 3))
    return high


def square(high):
    """궤짝이 비스듬히 선 원본을 축에 맞춘다: 아래쪽 단면의 가장 작은 네모를 찾는다."""
    pts = np.array([v.co for v in high.data.vertices])
    low = pts[pts[:, 2] < np.percentile(pts[:, 2], 40)][:, :2]
    best = min(range(0, 90), key=lambda d: np.ptp(low @ np.array([math.cos(math.radians(d)), math.sin(math.radians(d))]))
               * np.ptp(low @ np.array([-math.sin(math.radians(d)), math.cos(math.radians(d))])))
    high.data.transform(Matrix.Rotation(math.radians(-best), 4, "Z"))
    pts = np.array([v.co for v in high.data.vertices])
    if np.ptp(pts[:, 1]) > np.ptp(pts[:, 0]):
        high.data.transform(Matrix.Rotation(math.pi / 2, 4, "Z"))
    print("SQUARE", best)


def plane(name, corners):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(corners, [], [(0, 1, 2, 3)])
    layer = mesh.uv_layers.new(name="uv")
    for loop, spot in zip(layer.data, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop.uv = spot
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def bake_fruit(folder, path):
    high = source(path)
    square(high)
    pts = np.array([v.co for v in high.data.vertices])
    lo, hi = np.percentile(pts, 0.3, 0), np.percentile(pts, 99.7, 0)
    low = pts[pts[:, 2] < lo[2] + (hi[2] - lo[2]) * 0.4]
    lo[:2], hi[:2] = np.percentile(low[:, :2], 0.5, 0), np.percentile(low[:, :2], 99.5, 0)
    top = pts[:, 2].max() + 0.01
    x0, y0, x1, y1, z0 = lo[0], lo[1], hi[0], hi[1], pts[:, 2].min()
    rows, cols = 17, 21
    tree = BVHTree.FromObject(high, bpy.context.evaluated_depsgraph_get())
    heights = np.zeros((rows, cols))
    for r in range(rows):
        for c in range(cols):
            hit = tree.ray_cast(Vector((x0 + (x1 - x0) * (0.012 + 0.976 * c / (cols - 1)), y0 + (y1 - y0) * (0.012 + 0.976 * r / (rows - 1)), top)), Vector((0, 0, -1)))[0]
            heights[r, c] = (hit.z if hit else z0) - z0
    np.save(os.path.join(folder, "fruit_height.npy"), heights)
    # 궤짝의 테두리 높이: 가장자리 줄의 가운뎃값
    rim = float(np.median(np.concatenate([heights[0], heights[-1], heights[:, 0], heights[:, -1]])))
    np.save(os.path.join(folder, "fruit_size.npy"), np.array([x1 - x0, y1 - y0, rim, heights.max()]))
    print("FRUIT size", x1 - x0, y1 - y0, "rim", rim, "peak", heights.max())
    reach = (top - z0) * 1.2
    kinds = ("color", "normal", "rough", "ao")
    views = {"fruit_top": [(x0, y0, top), (x1, y0, top), (x1, y1, top), (x0, y1, top)],
             "fruit_long": [(x0, y0 - 0.02, z0), (x1, y0 - 0.02, z0), (x1, y0 - 0.02, z0 + rim), (x0, y0 - 0.02, z0 + rim)],
             "fruit_short": [(x1 + 0.02, y0, z0), (x1 + 0.02, y1, z0), (x1 + 0.02, y1, z0 + rim), (x1 + 0.02, y0, z0 + rim)]}
    for name, corners in views.items():
        low = plane(name, corners)
        bake(high, low, CELLS[name][2:], kinds, folder, name, 0.02, reach)
        bpy.data.objects.remove(low, do_unlink=True)
    bpy.data.objects.remove(high, do_unlink=True)


def bake_rugs(folder, path, tris=760):
    high = source(path)
    pts = np.array([v.co for v in high.data.vertices])
    long = np.ptp(pts[:, 0])
    high.data.transform(Matrix.Scale(1 / long, 4))
    activate(high)
    bpy.ops.object.duplicate()
    low = bpy.context.view_layer.objects.active
    remesh = low.modifiers.new("shell", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = 0.012
    bpy.ops.object.modifier_apply(modifier="shell")
    fewer = low.modifiers.new("fewer", "DECIMATE")
    fewer.ratio = tris / (len(low.data.polygons) * 2)
    fewer.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="fewer")
    bm = bmesh.new()
    bm.from_mesh(low.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -0.7 and f.calc_center_median().z < 0.04], context="FACES")
    bm.to_mesh(low.data)
    bm.free()
    activate(low)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(55))
    while low.data.uv_layers:
        low.data.uv_layers.remove(low.data.uv_layers[0])
    low.data.uv_layers.new(name="uv")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    bake(high, low, CELLS["rugs"][2:], ("color", "normal", "ao"), folder, "rugs", 0.03, 0.08)
    bpy.data.objects.remove(high, do_unlink=True)
    activate(low)
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, "rugs_low.glb"), use_selection=True, export_materials="NONE")
    print("RUGS low", len(low.data.polygons))


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if args[0] == "bake":
        os.makedirs(args[1], exist_ok=True)
        bake_setup()
        if "--rugs" not in args:
            bake_fruit(args[1], args[2])
        if "--fruit" not in args:
            bake_rugs(args[1], args[3])
        return
    import goods_models
    goods_models.build(args[1])
    export(args[2])
    print("GOODS bytes", os.path.getsize(args[2]))


if __name__ == "__main__":
    main()
