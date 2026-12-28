"""맵 엄폐물(컨테이너, 나무 상자)을 크기별로 모델링해 GLB로 내보낸다.

blender -b --python build_props.py -- <out_dir>  (또는 bpy가 든 python3 build_props.py -- <out_dir>)

충돌은 게임에서 상자 그대로 쓰므로, 모델은 주어진 크기 상자 안에 정확히 들어가야 한다.
크기를 늘려 쓰면 테두리 굵기가 찌그러지므로 맵에서 쓰는 크기마다 따로 만든다.
재질 슬롯 이름(panel, frame)은 게임에서 game/world/surfaces.gd 재질로 바꿔 끼운다.
크기는 Godot 기준 (x, y=높이, z)이다.
"""
import math
import os
import sys

import bpy  # bpy를 먼저 읽어야 bmesh가 보인다
import bmesh
from mathutils import Matrix, Vector

# maps/depot/depot.gd에서 쓰는 크기. 맵에 새 크기를 넣으면 여기에도 추가한다.
SIZES = {
    # 뒤의 넷은 진짜 해상 컨테이너(20피트, 40피트)다. 길을 나누는 벽은 이것으로 세운다.
    "container": [
        (4, 2.5, 1), (2, 2.5, 3), (3, 2.5, 1.5), (2, 2.5, 4),
        (6.1, 2.6, 2.45), (2.45, 2.6, 6.1), (12.2, 2.6, 2.45), (2.45, 2.6, 12.2),
    ],
    "crate": [(2, 1.2, 2), (3, 1.2, 1.2), (3, 1.2, 1.5)],
    "barrier": [(0.6, 1, 3), (3, 1, 0.6)],
    "barrels": [(1.4, 1, 1.4)],
}


class Builder:
    def __init__(self):
        self.bm = bmesh.new()
        self.slots = ["panel", "frame"]

    def box(self, lo, hi, slot, matrix=None, skip=(), measured=False):
        """Godot 좌표(x, y, z)의 두 모서리로 상자를 더한다. skip은 만들지 않을 면의 방향(Godot 좌표)이고,
        measured면 면마다 왼쪽 위에서 잰 거리(m)와 면의 크기를 UV와 UV2에 적는다(surface.gdshaderinc PANEL)."""
        lo, hi = Vector(lo), Vector(hi)
        size = hi - lo
        center = (lo + hi) / 2
        result = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = result["verts"]
        # Godot (x, y, z) -> Blender (x, -z, y)
        bmesh.ops.scale(self.bm, vec=(size.x, size.z, size.y), verts=verts)
        if matrix is not None:
            bmesh.ops.transform(self.bm, matrix=matrix, verts=verts)
        bmesh.ops.translate(self.bm, vec=(center.x, -center.z, center.y), verts=verts)
        index = self.slots.index(slot)
        faces = {f for v in verts for f in v.link_faces}
        for face in faces:
            face.material_index = index
        if measured:
            self.measure(faces, center)
        if skip:
            hidden = [Vector((d[0], -d[2], d[1])) for d in skip]
            for face in faces:
                face.normal_update()
            bmesh.ops.delete(self.bm, context="FACES_ONLY",
                             geom=[f for f in faces if any(f.normal.dot(d) > 0.9 for d in hidden)])

    def measure(self, faces, center):
        at = self.bm.loops.layers.uv.get("at") or self.bm.loops.layers.uv.new("at")
        size = self.bm.loops.layers.uv.get("size") or self.bm.loops.layers.uv.new("size")
        for face in faces:
            face.normal_update()
            n = face.normal
            out = (round(n.x), round(n.z), round(-n.y))
            right = {(1, 0, 0): (0, 0, -1), (-1, 0, 0): (0, 0, 1), (0, 0, -1): (-1, 0, 0)}.get(out, (1, 0, 0))
            down = (0, -1, 0) if out[1] == 0 else (0, 0, out[1])
            spots = []
            for loop in face.loops:
                p = loop.vert.co
                own = (p.x - center.x, p.z - center.y, -p.y - center.z)
                spots.append((sum(a * b for a, b in zip(own, right)), sum(a * b for a, b in zip(own, down))))
            left, top = min(s[0] for s in spots), min(s[1] for s in spots)
            wide, tall = max(s[0] for s in spots) - left, max(s[1] for s in spots) - top
            for loop, spot in zip(face.loops, spots):
                # glTF로 내보낼 때 v가 뒤집히므로 미리 뒤집어 둔다.
                loop[at].uv = (spot[0] - left, 1.0 - (spot[1] - top))
                loop[size].uv = (wide, 1.0 - tall)

    def prism(self, points, along, lo, hi, slot):
        """단면 다각형 (가로, 높이)을 along 축("x" 또는 "z") 방향으로 lo~hi까지 돌출한다."""
        def place(u, h, w):
            # Godot (x, y, z) -> Blender (x, -z, y)
            return (w, -u, h) if along == "x" else (u, -w, h)
        a = [self.bm.verts.new(place(u, h, lo)) for u, h in points]
        b = [self.bm.verts.new(place(u, h, hi)) for u, h in points]
        faces = [self.bm.faces.new(a), self.bm.faces.new(list(reversed(b)))]
        count = len(points)
        for i in range(count):
            j = (i + 1) % count
            faces.append(self.bm.faces.new((a[j], a[i], b[i], b[j])))
        for face in faces:
            face.material_index = self.slots.index(slot)

    def drum(self, x, z, radius, y0, y1, slot, segments=14):
        """세로로 선 원통."""
        ring0, ring1 = [], []
        for i in range(segments):
            t = 2 * math.pi * i / segments
            px, pz = x + math.cos(t) * radius, z + math.sin(t) * radius
            ring0.append(self.bm.verts.new((px, -pz, y0)))
            ring1.append(self.bm.verts.new((px, -pz, y1)))
        faces = [self.bm.faces.new(ring0), self.bm.faces.new(list(reversed(ring1)))]
        for i in range(segments):
            j = (i + 1) % segments
            faces.append(self.bm.faces.new((ring0[j], ring0[i], ring1[i], ring1[j])))
        for face in faces:
            face.material_index = self.slots.index(slot)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for slot in self.slots:
            mat = bpy.data.materials.get(slot) or bpy.data.materials.new(slot)
            obj.data.materials.append(mat)
        return obj


def container(size):
    """골판 옆면은 텍스처로 표현하고, 형태는 모서리 기둥과 주물 모서리, 위아래 보, 문짝의 잠금봉으로 만든다."""
    x, y, z = (s / 2 for s in size)
    h = size[1]
    b = Builder()
    post, rail, inset, lip = 0.12, 0.12, 0.045, 0.008
    b.box((-x + inset, 0.02, -z + inset), (x - inset, h - 0.03, z - inset), "panel", measured=True)
    for sx in (-1, 1):
        for sz in (-1, 1):
            cx, cz = sx * (x - lip - post / 2), sz * (z - lip - post / 2)
            b.box((cx - post / 2, 0, cz - post / 2), (cx + post / 2, h, cz + post / 2), "frame",
                  skip=((-sx, 0, 0), (0, 0, -sz)))
            # 모서리마다 기둥보다 조금 튀어나온 주물(컨테이너를 거는 자리).
            for level in (0.0, h - 0.118):
                ex, ez = sx * (x - 0.081), sz * (z - 0.081)
                b.box((ex - 0.081, level, ez - 0.081), (ex + 0.081, level + 0.118, ez + 0.081), "frame")
    for level in (0.0, h - rail):
        for sz in (-1, 1):
            cz = sz * (z - lip - 0.04)
            b.box((-x + post, level, cz - 0.04), (x - post, level + rail, cz + 0.04), "frame",
                  skip=((1, 0, 0), (-1, 0, 0), (0, 0, -sz)))
        for sx in (-1, 1):
            cx = sx * (x - lip - 0.04)
            b.box((cx - 0.04, level, -z + post), (cx + 0.04, level + rail, z - post), "frame",
                  skip=((0, 0, 1), (0, 0, -1), (-sx, 0, 0)))
    # 문은 좁은 쪽 한 면에 단다.
    along_x = size[0] <= size[2]
    half_width = x if along_x else z
    face = z if along_x else x

    def fit(offset, level, wide, tall, out, skip=()):
        """문짝에 붙는 쇠붙이 하나: 문의 가로 자리, 높이, 폭, 높이, 문에서 나온 두께."""
        lo = (offset - wide / 2, level - tall / 2, face - inset)
        hi = (offset + wide / 2, level + tall / 2, face - inset + out)
        away = [(0, 0, -1)] + list(skip)
        if not along_x:
            lo, hi = (lo[2], lo[1], lo[0]), (hi[2], hi[1], hi[0])
            away = [(d[2], d[1], d[0]) for d in away]
        b.box(lo, hi, "frame", skip=away)

    ends = ((0, 1, 0), (0, -1, 0))
    middle = h / 2
    fit(0.0, middle, 0.03, h - rail * 2, 0.012, ends)
    for offset in (-0.62, -0.2, 0.2, 0.62):
        at = offset * (half_width - post * 0.5)
        fit(at, middle, 0.036, h - rail * 2, 0.034, ends)
        for level in (rail + 0.05, h - rail - 0.05):
            fit(at, level, 0.10, 0.07, 0.043)
        # 손잡이는 봉에서 문 가운데로 눕는다.
        reach = 0.30 * half_width
        fit(at - math.copysign(reach / 2, offset) * (1 if abs(offset) > 0.4 else -1),
            h * 0.42, reach, 0.035, 0.043)
    for side in (-1, 1):
        for level in (0.2, 0.5, 0.8):
            fit(side * (half_width - post - 0.045), h * level, 0.10, 0.09, 0.040)
    return b


def crate(size):
    """판자 테두리와 대각 보강목이 있는 나무 상자."""
    x, y, z = (s / 2 for s in size)
    h = size[1]
    b = Builder()
    plank, proud = 0.11, 0.03
    b.box((-x + proud, 0.0, -z + proud), (x - proud, h - proud, z - proud), "panel")
    for sx in (-1, 1):
        for sz in (-1, 1):
            cx, cz = sx * (x - plank / 2), sz * (z - plank / 2)
            b.box((cx - plank / 2, 0, cz - plank / 2), (cx + plank / 2, h, cz + plank / 2), "frame")
    for level in (0.0, h - plank):
        for sz in (-1, 1):
            cz = sz * (z - proud / 2)
            b.box((-x + plank, level, cz - proud / 2), (x - plank, level + plank, cz + proud / 2),
                  "frame")
        for sx in (-1, 1):
            cx = sx * (x - proud / 2)
            b.box((cx - proud / 2, level, -z + plank), (cx + proud / 2, level + plank, z - plank),
                  "frame")
    # 윗면 테두리
    for sz in (-1, 1):
        cz = sz * (z - plank / 2)
        b.box((-x + plank, h - proud, cz - plank / 2), (x - plank, h, cz + plank / 2), "frame")
    for sx in (-1, 1):
        cx = sx * (x - plank / 2)
        b.box((cx - plank / 2, h - proud, -z + plank), (cx + plank / 2, h, z - plank), "frame")
    # 옆면 대각 보강목
    inner_h = h - plank * 2
    for sz in (-1, 1):
        span = size[0] - plank * 2
        angle = math.atan2(inner_h, span)
        length = math.hypot(span, inner_h)
        rot = Matrix.Rotation(-angle * sz, 4, "Y")
        cz = sz * (z - proud / 2)
        b.box((-length / 2, h / 2 - plank / 2, cz - proud / 2),
              (length / 2, h / 2 + plank / 2, cz + proud / 2), "frame", None)
        # 방금 만든 상자를 기울인다(상자 중심 기준).
        verts = list(b.bm.verts)[-8:]
        center = Vector((0, -cz, h / 2))
        bmesh.ops.rotate(b.bm, cent=center, matrix=rot, verts=verts)
    for sx in (-1, 1):
        span = size[2] - plank * 2
        angle = math.atan2(inner_h, span)
        length = math.hypot(span, inner_h)
        rot = Matrix.Rotation(angle * sx, 4, "X")
        cx = sx * (x - proud / 2)
        b.box((cx - proud / 2, h / 2 - plank / 2, -length / 2),
              (cx + proud / 2, h / 2 + plank / 2, length / 2), "frame", None)
        verts = list(b.bm.verts)[-8:]
        center = Vector((cx, 0, h / 2))
        bmesh.ops.rotate(b.bm, cent=center, matrix=rot, verts=verts)
    return b


def barrier(size):
    """콘크리트 방호벽: 아래가 넓고 위가 좁은 단면을 길이 방향으로 돌출한다."""
    b = Builder()
    along = "z" if size[2] > size[0] else "x"
    width = min(size[0], size[2]) / 2
    length = max(size[0], size[2]) / 2
    h = size[1]
    top = width * 0.38
    mid = width * 0.5
    profile = [(-width, 0), (width, 0), (width, h * 0.14), (mid, h * 0.36), (top, h),
               (-top, h), (-mid, h * 0.36), (-width, h * 0.14)]
    b.prism(profile, along, -length, length, "panel")
    # 양 끝의 연결 홈과 지게차 구멍 자리를 어두운 띠로 표시한다.
    for end in (-1, 1):
        w = end * (length - 0.04)
        lo, hi = sorted((w, w + end * 0.045))
        band = [(-top * 0.9, h * 0.4), (top * 0.9, h * 0.4), (top * 0.9, h * 0.92), (-top * 0.9, h * 0.92)]
        b.prism(band, along, lo, hi, "frame")
    return b


def barrels(size):
    """드럼통 네 개. 충돌 상자를 채우도록 2x2로 세운다."""
    b = Builder()
    x, z = size[0] / 2, size[2] / 2
    h = size[1]
    radius = min(x, z) / 2 - 0.01
    for i, (sx, sz) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        cx, cz = sx * x / 2, sz * z / 2
        top = h - (0.06 if i == 3 else 0.0)
        b.drum(cx, cz, radius, 0.0, top, "panel")
        for level in (0.0, top * 0.33, top * 0.66, top - 0.03):
            b.drum(cx, cz, radius + 0.012, level, level + 0.03, "frame")
    return b


def file_name(kind, size):
    return "%s_%d_%d_%d" % (kind, round(size[0] * 100), round(size[1] * 100), round(size[2] * 100))


def main():
    out_dir = sys.argv[sys.argv.index("--") + 1]
    os.makedirs(out_dir, exist_ok=True)
    makers = {"container": container, "crate": crate, "barrier": barrier, "barrels": barrels}
    for kind, sizes in SIZES.items():
        for size in sizes:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            name = file_name(kind, size)
            obj = makers[kind](size).finish(name)
            # 원점은 상자 중심(게임의 상자 중심과 같게).
            obj.data.transform(Matrix.Translation((0, 0, -size[1] / 2)))
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            if kind == "barrels":
                bpy.ops.object.shade_smooth_by_angle(angle=math.radians(40))
            else:
                bpy.ops.object.shade_flat()
            path = os.path.join(out_dir, name + ".glb")
            bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                      export_yup=True)
            obj.data.calc_loop_triangles()
            dims = obj.dimensions
            print(f"PROP {name} tris={len(obj.data.loop_triangles)} bytes={os.path.getsize(path)} "
                  f"dims={dims.x:.2f},{dims.z:.2f},{dims.y:.2f}")


main()
