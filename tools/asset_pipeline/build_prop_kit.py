"""맵 소품 꾸러미를 코드로 만들어 GLB 하나로 내보낸다.

python tools/asset_pipeline/build_prop_kit.py -- maps/props/kit.glb [--preview <png>]   (bpy 또는 blender -b --python)

- 소품마다 메시 하나, 재질은 모두 하나(띠 텍스처 make_prop_trim.py). 정점 색 RGB가 칠 색(sRGB), A가 구운 가림이다.
- 소품마다 가까운 모습과 먼 모습(_far)을 함께 짓는다. 언제 무엇을 쓰는지는 game/world/prop_field.gd.
- 원점은 바닥 가운데, 높이는 +Z(Godot +Y), 정면은 -Y(Godot +Z). 단위 m. 삼각형은 대략 100~800개.
- 배치와 충돌은 game/world/props.gd가 맡는다: 소품을 더하거나 크기를 바꾸면 그쪽 표(SOLIDS)도 고친다.
"""
import math
import os
import random
import sys

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import truck_models  # noqa: E402

SHEET = 1024.0
## 가로 1024픽셀이 2 m.
PIXELS_PER_METER = 512.0
STRIPS = {
    "plain": (0, 128), "panel": (128, 256), "ribs": (256, 352), "board": (352, 448), "raw": (448, 512),
    "canvas": (512, 640), "rubber": (640, 704), "stone": (704, 800), "coil": (800, 864),
    "vents": (864, 928), "hazard": (928, 960), "labels": (960, 1024),
}
LABELS = ["warning", "volt", "up", "number", "flammable", "stripe", "panel", "blank"]
## 띠 높이에 늘 꼭 맞춰 넣는 것(무늬가 띠 전체로 하나다).
FIT = {"panel", "vents", "hazard", "rubber", "labels", "board"}
RAYS = 48
RAY_LENGTH = 0.9

## 칠 색(sRGB). 맵보다 눈에 띄지 않게 채도를 낮춘다(가장 선명한 것은 병사여야 한다).
STEEL = (0.62, 0.63, 0.64)
DARK = (0.27, 0.275, 0.285)
BLACK = (0.17, 0.17, 0.175)
WHITE = (0.88, 0.88, 0.86)
OLIVE = (0.45, 0.47, 0.36)
BLUE = (0.36, 0.47, 0.56)
YELLOW = (0.80, 0.66, 0.30)
RUST = (0.60, 0.40, 0.30)
GREEN = (0.40, 0.52, 0.45)
WOOD = (0.86, 0.80, 0.72)
OLD_WOOD = (0.62, 0.59, 0.55)
CARD = (0.78, 0.64, 0.48)
SAND = (0.76, 0.70, 0.58)
CONCRETE = (0.80, 0.79, 0.76)
RED = (0.50, 0.30, 0.26)
TARP = (0.40, 0.48, 0.52)

## 먼 모습(<이름>_far)을 짓는 중인지: 모서리를 깎지 않고, 둥근 것은 면을 줄이고, 손톱만 한 부품은 뺀다.
FAR = False
SMALL = 0.055


class Prop:
    """bmesh에 부품을 쌓는다. 부품마다 띠와 색을 정한다."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("uv")
        self.color = self.bm.loops.layers.float_color.new("color")

    def _paint(self, faces, color, strip, frame, label=None, fit=None, turn=False):
        """frame(점) -> 부품 안의 좌표. 면마다 긴 쪽을 가로로, 짧은 쪽을 띠 안에 맞춘다."""
        top, bottom = STRIPS[strip]
        height = bottom - top
        fit = strip in FIT if fit is None else fit
        shift = random.random() if strip not in ("vents", "panel") else 0.0
        for face in faces:
            normal = face.normal
            local = frame.to_3x3().inverted() @ normal
            axis = max(range(3), key=lambda i: abs(local[i]))
            u_axis, v_axis = [(1, 2), (0, 2), (0, 1)][axis]
            inverse = frame.inverted()
            points = [inverse @ loop.vert.co for loop in face.loops]
            us = [p[u_axis] for p in points]
            vs = [p[v_axis] for p in points]
            if (max(vs) - min(vs) > (max(us) - min(us)) * 1.02) != turn and strip != "labels":
                us, vs = vs, us
            low_u, low_v = min(us), min(vs)
            wide, tall = max(max(us) - low_u, 1e-5), max(max(vs) - low_v, 1e-5)
            for loop, u, v in zip(face.loops, us, vs):
                if label is not None:
                    flip = -1.0 if (local[axis] > 0) == (axis == 1) else 1.0
                    part = (u - low_u) / wide
                    part = 1.0 - part if flip < 0 else part
                    x = (LABELS.index(label) + 0.02 + part * 0.96) * 128.0
                    y = top + 1.5 + (1.0 - (v - low_v) / tall) * (height - 3)
                elif fit:
                    x = (u - low_u) * PIXELS_PER_METER + shift * SHEET
                    y = top + 1.5 + (1.0 - (v - low_v) / tall) * (height - 3)
                else:
                    x = (u - low_u) * PIXELS_PER_METER + shift * SHEET
                    span = tall * PIXELS_PER_METER
                    room = max(height - 4 - span, 0.0)
                    y = top + 2 + room * 0.5 + (1.0 - (v - low_v) / tall) * min(span, height - 4)
                loop[self.uv].uv = (x / SHEET, 1.0 - y / SHEET)
                loop[self.color] = (*color, 1.0)

    def _add(self, build, frame):
        before = set(self.bm.faces)
        old = set(self.bm.verts)
        build()
        verts = [v for v in self.bm.verts if v not in old]
        bmesh.ops.transform(self.bm, matrix=frame, verts=verts)
        faces = [f for f in self.bm.faces if f not in before]
        for face in faces:
            face.normal_update()
        return faces

    def box(self, at, size, color, strip="plain", turn=(0, 0, 0), bevel=0.012, label=None, taper=1.0, **more):
        """가운데 at, 크기 size의 모서리 깎은 상자. taper는 윗면이 줄어드는 비율."""
        if FAR:
            bevel = 0.0
            if max(size) < SMALL * 2 or sorted(size)[1] < SMALL:
                return
        frame = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") \
            @ Matrix.Rotation(turn[0], 4, "X")

        def build():
            made = bmesh.ops.create_cube(self.bm, size=1.0)["verts"]
            for vert in made:
                vert.co = Vector([vert.co[i] * size[i] for i in range(3)])
                if vert.co.z > 0 and taper != 1.0:
                    vert.co.x *= taper
                    vert.co.y *= taper
            if bevel > 0:
                edges = list({e for v in made for e in v.link_edges})
                bmesh.ops.bevel(self.bm, geom=edges, offset=min(bevel, min(size) * 0.3), segments=1,
                                affect="EDGES", profile=0.5)

        self._paint(self._add(build, frame), color, strip, frame, label, **more)

    def lathe(self, at, profile, color, strip="plain", turn=(0, 0, 0), sides=14, caps=None, cap_strip=None):
        """세로축(Z) 회전체. profile은 [(반지름, 높이)]. 반지름 0이면 막힌다. color가 목록이면 마디마다 다르다."""
        if FAR:
            sides = max(6, sides // 2)
            if max(r for r, _ in profile) < SMALL * 0.7:
                return
        frame = Matrix.Translation(at) @ Matrix.Rotation(turn[2], 4, "Z") @ Matrix.Rotation(turn[1], 4, "Y") \
            @ Matrix.Rotation(turn[0], 4, "X")
        rings = []
        travelled = 0.0
        colors = color if isinstance(color, list) else [color] * (len(profile) - 1)
        strips = strip if isinstance(strip, list) else [strip] * (len(profile) - 1)
        shift = random.random()
        for radius, z in profile:
            if radius <= 1e-5:
                rings.append([self.bm.verts.new(frame @ Vector((0, 0, z)))])
            else:
                rings.append([self.bm.verts.new(frame @ Vector((
                    math.cos(2 * math.pi * k / sides) * radius, math.sin(2 * math.pi * k / sides) * radius, z)))
                    for k in range(sides)])
        for ring in range(len(profile) - 1):
            low, high = rings[ring], rings[ring + 1]
            step = math.hypot(profile[ring + 1][0] - profile[ring][0], profile[ring + 1][1] - profile[ring][1])
            top, bottom = STRIPS[strips[ring]]
            height = bottom - top - 4
            span = height if strips[ring] in FIT or strips[ring] == "coil" else min(step * PIXELS_PER_METER, height)
            girth = 2 * math.pi * max(profile[ring][0], profile[ring + 1][0]) * PIXELS_PER_METER
            flat = abs(profile[ring + 1][1] - profile[ring][1]) < 0.35 * abs(profile[ring + 1][0] - profile[ring][0])
            for k in range(sides):
                after = (k + 1) % sides
                corners = [(low, k, 0, 0), (low, after, 1, 0), (high, after, 1, 1), (high, k, 0, 1)]
                if len(low) == 1:
                    corners = [corners[0], corners[2], corners[3]]
                elif len(high) == 1:
                    corners = corners[:3]
                face = self.bm.faces.new([ring_verts[index if len(ring_verts) > 1 else 0]
                                          for ring_verts, index, _, _ in corners])
                for loop, (_, index, du, dv) in zip(face.loops, corners):
                    if flat:  # 뚜껑은 위에서 내려다본 좌표로
                        local = frame.inverted() @ loop.vert.co
                        x = local.x * PIXELS_PER_METER * 0.9 + 400
                        y = top + 2 + (local.y / max(profile[ring][0], profile[ring + 1][0]) * 0.5 + 0.5) * height
                    else:
                        x = (k + du) / sides * girth + shift * SHEET
                        y = top + 2 + (height - span) * 0.5 + (1 - dv) * span
                    loop[self.uv].uv = (x / SHEET, 1 - y / SHEET)
                    loop[self.color] = (*colors[ring], 1.0)
            travelled += step

    def tube(self, points, radius, color, strip="plain", sides=8, close=False):
        """점들을 따라가는 관."""
        if FAR:
            sides = max(3, sides // 2)
            if radius < 0.012:
                return
        points = [Vector(p) for p in points]
        rings = []
        up = Vector((0, 0, 1))
        for index, point in enumerate(points):
            ahead = points[(index + 1) % len(points)] if close or index < len(points) - 1 else point
            behind = points[index - 1] if close or index > 0 else point
            way = (ahead - behind).normalized()
            side = way.cross(up)
            side = side.normalized() if side.length > 0.05 else Vector((1, 0, 0))
            top = side.cross(way).normalized()
            rings.append([self.bm.verts.new(point + (side * math.cos(2 * math.pi * k / sides)
                          + top * math.sin(2 * math.pi * k / sides)) * radius) for k in range(sides)])
        top, bottom = STRIPS[strip]
        travelled = random.random() * 2.0
        spans = len(points) if close else len(points) - 1
        for index in range(spans):
            low, high = rings[index], rings[(index + 1) % len(points)]
            step = (points[(index + 1) % len(points)] - points[index]).length
            for k in range(sides):
                after = (k + 1) % sides
                face = self.bm.faces.new([low[k], low[after], high[after], high[k]])
                for loop, (along, around) in zip(face.loops, [(0, 0), (0, 1), (1, 1), (1, 0)]):
                    x = (travelled + along * step) * PIXELS_PER_METER
                    v = (k + around) / sides
                    y = top + 6 + abs(v * 2 - 1) * min(math.pi * radius * PIXELS_PER_METER, bottom - top - 12)
                    loop[self.uv].uv = (x / SHEET, 1 - y / SHEET)
                    loop[self.color] = (*color, 1.0)
            travelled += step
        if not close:
            for ring, reverse in ((rings[0], True), (rings[-1], False)):
                face = self.bm.faces.new(list(reversed(ring)) if reverse else ring)
                for loop in face.loops:
                    loop[self.uv].uv = (0.4, 1 - (top + 20) / SHEET)
                    loop[self.color] = (*color, 1.0)

    def heap(self, at, size, color, strip, bumps, cells=9):
        """천이나 돌무더기처럼 울퉁불퉁한 언덕. bumps(x, y) -> 높이(0~1), x·y는 -1~1."""
        cells = cells // 2 if FAR else cells
        grid = []
        for row in range(cells + 1):
            line = []
            for col in range(cells + 1):
                x, y = col / cells * 2 - 1, row / cells * 2 - 1
                line.append(self.bm.verts.new((at[0] + x * size[0] / 2, at[1] + y * size[1] / 2,
                                               at[2] + bumps(x, y) * size[2])))
            grid.append(line)
        top, bottom = STRIPS[strip]
        for row in range(cells):
            for col in range(cells):
                verts = [grid[row][col], grid[row][col + 1], grid[row + 1][col + 1], grid[row + 1][col]]
                face = self.bm.faces.new(verts)
                for loop, (dc, dr) in zip(face.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
                    x = (col + dc) / cells * size[0] * PIXELS_PER_METER * 0.7
                    fold = abs(((row + dr) / cells * 2) % 2 - 1)
                    y = top + 10 + fold * (bottom - top - 20)
                    loop[self.uv].uv = (x / SHEET, 1 - y / SHEET)
                    loop[self.color] = (*color, 1.0)

    def finish(self):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for poly in mesh.polygons:
            poly.use_smooth = True
        mesh.set_sharp_from_angle(angle=math.radians(50))
        bpy.context.view_layer.objects.active = obj
        weighted = obj.modifiers.new("normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        weighted.mode = "FACE_AREA"
        bpy.ops.object.modifier_apply(modifier="normals")
        mesh.materials.append(material())
        bake_occlusion(mesh)
        print(f"PROP {self.name} tris={sum(len(p.vertices) - 2 for p in mesh.polygons)} "
              f"size={[round(d, 2) for d in (obj.dimensions.x, obj.dimensions.z, obj.dimensions.y)]}")
        return obj


def bake_occlusion(mesh):
    """꼭짓점마다 반구로 광선을 쏘아 막힌 정도를 정점 색 A에 적는다. 바닥(z = 0)도 가린다."""
    verts = [v.co.copy() for v in mesh.vertices]
    tree = BVHTree.FromPolygons(verts, [tuple(p.vertices) for p in mesh.polygons])
    colors = mesh.color_attributes["color"]
    # 내보낼 때 활성 색만 나간다. bmesh에서 온 색은 활성이 아니라서, 정하지 않으면 소품이 모두 하얗다.
    mesh.color_attributes.active_color_index = mesh.color_attributes.find("color")
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("color")
    golden = math.pi * (3 - math.sqrt(5))
    known = {}
    for poly in mesh.polygons:
        for index in poly.loop_indices:
            vertex = mesh.loops[index].vertex_index
            normal = mesh.corner_normals[index].vector
            key = (vertex, round(normal.x, 1), round(normal.y, 1), round(normal.z, 1))
            if key not in known:
                start = verts[vertex].lerp(poly.center, 0.06) + normal * 0.004
                turn = Vector((0, 0, 1)).rotation_difference(normal)
                seen = 0.0
                for ray in range(RAYS):
                    r = math.sqrt((ray + 0.5) / RAYS)
                    way = turn @ Vector((r * math.cos(ray * golden), r * math.sin(ray * golden),
                                         math.sqrt(max(0.0, 1 - r * r))))
                    hit = tree.ray_cast(start, way, RAY_LENGTH)[3]
                    if way.z < -0.02:
                        ground = max(start.z, 0.0) / -way.z
                        hit = ground if hit is None else min(hit, ground)
                    seen += 1.0 if hit is None else min(hit / RAY_LENGTH, 1.0) ** 0.6
                known[key] = 0.12 + 0.88 * seen / RAYS
            color = colors.data[index].color
            colors.data[index].color = (color[0], color[1], color[2], known[key])


def material():
    mat = bpy.data.materials.get("kit")
    if mat is None:
        mat = bpy.data.materials.new("kit")
        mat.use_nodes = True
        mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    return mat


# --- 소품 -------------------------------------------------------------------------------------------

def drum(p, color=WHITE):
    r = 0.29
    profile = [(0, 0.012), (r - 0.02, 0.012), (r, 0.0), (r, 0.022), (r - 0.012, 0.03), (r - 0.012, 0.28),
               (r + 0.006, 0.295), (r - 0.012, 0.31), (r - 0.012, 0.57), (r + 0.006, 0.585), (r - 0.012, 0.60),
               (r - 0.012, 0.85), (r, 0.86), (r, 0.88), (r - 0.02, 0.88), (r - 0.024, 0.862), (0, 0.862)]
    p.lathe((0, 0, 0), profile, color, "plain", sides=18)
    p.lathe((0.16, 0.08, 0.86), [(0.035, 0), (0.035, 0.014), (0, 0.014)], DARK, sides=8)
    p.lathe((-0.17, -0.06, 0.86), [(0.022, 0), (0.022, 0.012), (0, 0.012)], DARK, sides=8)


def jerrycan(p):
    p.box((0, 0, 0.21), (0.34, 0.15, 0.42), OLIVE, bevel=0.03)
    for side in (-1, 1):
        p.box((0, side * 0.076, 0.2), (0.03, 0.01, 0.40), OLIVE, bevel=0.003, turn=(0, 0.72, 0))
        p.box((0, side * 0.076, 0.2), (0.03, 0.01, 0.40), OLIVE, bevel=0.003, turn=(0, -0.72, 0))
    for y in (-0.045, 0, 0.045):
        p.tube([(-0.07, y, 0.41), (-0.06, y, 0.465), (0.06, y, 0.465), (0.07, y, 0.41)], 0.009, OLIVE, sides=5)
    p.lathe((0.13, 0, 0.41), [(0.03, 0), (0.03, 0.05), (0.022, 0.055), (0, 0.055)], DARK, sides=8, turn=(0, 0.4, 0))


def _pallet(p, z=0.0, yaw=0.0, color=WOOD, bevel=0.004):
    turn = Matrix.Rotation(yaw, 3, "Z")

    def put(at, size):
        spot = turn @ Vector(at)
        p.box((spot.x, spot.y, spot.z + z), size, color, "board", turn=(0, 0, yaw), bevel=bevel)

    for k in range(6):
        put((-0.55 + 0.22 * k, 0, 0.133), (0.16, 1.0, 0.022))
    for y in (-0.44, 0, 0.44):
        put((0, y, 0.072), (1.2, 0.09, 0.10))
        put((0, y, 0.011), (1.2, 0.09, 0.02))


def pallet(p):
    _pallet(p)


def pallet_stack(p):
    for k in range(5):
        _pallet(p, k * 0.146, random.uniform(-0.05, 0.05), WOOD if k % 2 else OLD_WOOD, 0.0)


def _carton(p, at, size, yaw, mark="up"):
    p.box(at, size, CARD, "plain", turn=(0, 0, yaw), bevel=0.006, fit=False)
    turn = Matrix.Rotation(yaw, 3, "Z")
    tape = turn @ Vector((0, 0, size[2] / 2 + 0.001))
    p.box((at[0] + tape.x, at[1] + tape.y, at[2] + tape.z), (size[0] * 1.002, 0.05, 0.004), SAND, "plain",
          turn=(0, 0, yaw), bevel=0)
    front = turn @ Vector((size[0] * 0.18, -size[1] / 2 - 0.001, size[2] * 0.12))
    p.box((at[0] + front.x, at[1] + front.y, at[2] + front.z), (0.18, 0.003, 0.09), WHITE, "labels", label=mark,
          turn=(0, 0, yaw), bevel=0)


def cartons(p):
    _carton(p, (-0.24, 0.02, 0.2), (0.56, 0.44, 0.40), 0.06)
    _carton(p, (0.33, -0.03, 0.17), (0.46, 0.42, 0.34), -0.14)
    _carton(p, (-0.18, 0.02, 0.55), (0.48, 0.40, 0.30), -0.2, "flammable")


def ammo_case(p):
    p.box((0, 0, 0.16), (0.72, 0.36, 0.30), OLIVE, "plain", bevel=0.015)
    p.box((0, 0, 0.33), (0.74, 0.38, 0.05), OLIVE, "plain", bevel=0.012)
    for x in (-0.22, 0.22):
        p.box((x, -0.19, 0.29), (0.06, 0.02, 0.10), DARK, bevel=0.005)
        p.box((x, 0, 0.012), (0.05, 0.36, 0.024), DARK, bevel=0.004)
    for side in (-1, 1):
        p.tube([(side * 0.36, -0.07, 0.22), (side * 0.395, -0.06, 0.2), (side * 0.395, 0.06, 0.2),
                (side * 0.36, 0.07, 0.22)], 0.01, DARK, sides=5)
    p.box((0.0, -0.182, 0.16), (0.2, 0.004, 0.1), OLIVE, "labels", label="number", bevel=0)


def cable_reel(p):
    for x in (-0.3, 0.3):
        p.lathe((x - 0.03, 0, 0.55), [(0, 0), (0.55, 0), (0.55, 0.06), (0, 0.06)], OLD_WOOD, "board",
                turn=(0, math.pi / 2, 0), sides=20)
        for k in range(6):
            angle = k * math.pi / 3
            side = -0.036 if x < 0 else 0.036
            p.box((x + side, math.cos(angle) * 0.3, 0.55 + math.sin(angle) * 0.3), (0.02, 0.1, 0.4), OLD_WOOD,
                  "board", turn=(angle + math.pi / 2, 0, 0), bevel=0)
    p.lathe((-0.27, 0, 0.55), [(0.40, 0), (0.42, 0.18), (0.41, 0.36), (0.40, 0.54)], BLACK, "coil",
            turn=(0, math.pi / 2, 0), sides=20)
    for x in (-0.35, 0.35):
        p.lathe((x, 0, 0.55), [(0.07, -0.012), (0.07, 0.012), (0, 0.013)] if x > 0 else
                [(0, -0.013), (0.07, -0.012), (0.07, 0.012)], DARK, turn=(0, math.pi / 2, 0), sides=10)


def _tyre(p, at, turn=(0, 0, 0)):
    p.lathe(at, [(0.19, 0.03), (0.23, 0.0), (0.30, 0.0), (0.345, 0.03), (0.345, 0.19), (0.30, 0.22),
                 (0.23, 0.22), (0.19, 0.19), (0.19, 0.03)], BLACK,
            ["plain", "plain", "plain", "rubber", "plain", "plain", "plain", "plain"], turn=turn, sides=18)


def tyre(p):
    _tyre(p, (0, 0, 0))


def tyre_stack(p):
    for k in range(4):
        _tyre(p, (random.uniform(-0.03, 0.03), random.uniform(-0.03, 0.03), 0.215 * k), (0, 0, k * 0.7))


def gas_bottles(p):
    p.box((0, 0, 0.03), (0.78, 0.34, 0.05), DARK, bevel=0.008)
    for x in (-0.36, 0.36):
        p.tube([(x, 0.13, 0.05), (x, 0.13, 1.1)], 0.018, DARK, sides=6)
    for z in (0.45, 0.95):
        p.box((0, 0.13, z), (0.74, 0.02, 0.05), DARK, bevel=0.004)
        p.box((0, -0.135, z), (0.74, 0.012, 0.03), DARK, bevel=0)
    for k, color in enumerate((GREEN, RUST, STEEL)):
        x = -0.235 + 0.235 * k
        p.lathe((x, 0, 0.055), [(0.108, 0), (0.108, 1.12), (0.095, 1.2), (0.055, 1.27), (0.04, 1.28), (0.04, 1.34),
                                (0.052, 1.345), (0.052, 1.42), (0, 1.43)],
                [color, color, color, color, DARK, DARK, DARK, DARK], "plain", sides=12)


def sandbags(p):
    for row in range(4):
        count = 4 if row % 2 == 0 else 3
        for k in range(count):
            x = (k - (count - 1) / 2) * 0.46 + random.uniform(-0.015, 0.015)
            p.box((x, random.uniform(-0.02, 0.02), 0.075 + row * 0.135), (0.49, 0.32, 0.165), SAND, "canvas",
                  turn=(random.uniform(-0.03, 0.03), random.uniform(-0.03, 0.03), random.uniform(-0.06, 0.06)),
                  bevel=0.055)


def generator(p):
    p.box((0, 0, 0.07), (1.5, 0.72, 0.1), DARK, bevel=0.015)
    p.box((0, 0, 0.55), (1.4, 0.66, 0.86), YELLOW, "panel", bevel=0.03)
    p.box((0, 0, 1.0), (1.44, 0.7, 0.06), DARK, bevel=0.02)
    for side in (-1, 1):
        p.box((-0.32, side * 0.332, 0.55), (0.56, 0.012, 0.44), DARK, "vents", bevel=0.004)
    p.box((0.4, -0.334, 0.66), (0.40, 0.014, 0.24), WHITE, "labels", label="panel", bevel=0)
    p.box((0.4, -0.334, 0.36), (0.22, 0.012, 0.14), WHITE, "labels", label="volt", bevel=0)
    p.tube([(-0.5, 0.1, 1.0), (-0.5, 0.1, 1.2), (-0.56, 0.1, 1.27)], 0.035, RUST, sides=8)
    p.tube([(-0.1, -0.2, 1.02), (-0.1, -0.2, 1.1), (0.4, -0.2, 1.1), (0.4, -0.2, 1.02)], 0.014, BLACK, sides=5)


def power_box(p):
    p.box((0, 0, 0.05), (0.86, 0.42, 0.1), CONCRETE, "stone", bevel=0.015)
    p.box((0, 0, 0.72), (0.80, 0.36, 1.26), STEEL, "panel", bevel=0.015, turn=(0, 0, 0))
    p.box((0, 0, 1.37), (0.86, 0.42, 0.05), STEEL, bevel=0.015)
    for x in (-0.195, 0.195):
        p.box((x, -0.184, 0.72), (0.36, 0.012, 1.14), STEEL, "plain", bevel=0.005)
        p.box((x, -0.192, 0.34), (0.24, 0.01, 0.16), STEEL, "vents", bevel=0)
    p.box((0.03, -0.196, 0.8), (0.03, 0.02, 0.14), DARK, bevel=0.006)
    p.box((-0.2, -0.193, 1.02), (0.2, 0.004, 0.13), WHITE, "labels", label="volt", bevel=0)


def air_unit(p):
    p.box((0, 0, 0.38), (0.92, 0.36, 0.64), WHITE, "plain", bevel=0.02)
    p.lathe((-0.16, -0.182, 0.38), [(0.27, 0.0), (0.27, 0.012), (0.24, 0.014), (0.235, -0.0), (0, -0.0)],
            [WHITE, WHITE, DARK, DARK], ["plain", "plain", "coil", "coil"], turn=(math.pi / 2, 0, 0), sides=18)
    p.box((0.32, -0.184, 0.38), (0.2, 0.01, 0.5), WHITE, "vents", bevel=0)
    for x in (-0.34, 0.34):
        p.box((x, 0, 0.03), (0.06, 0.38, 0.06), DARK, bevel=0.006)
    p.tube([(0.46, 0.1, 0.2), (0.52, 0.1, 0.2), (0.54, 0.1, 0.03)], 0.02, BLACK, sides=6)


def pipe_stack(p):
    for x in (-0.95, 0.95):
        p.box((x, 0, 0.04), (0.1, 0.95, 0.08), OLD_WOOD, "board", bevel=0.006)
        for side in (-1, 1):
            p.box((x, side * 0.45, 0.13), (0.1, 0.06, 0.12), OLD_WOOD, "raw", bevel=0.006)
    spots = [(-0.26, 0), (0, 0), (0.26, 0), (-0.13, 1), (0.13, 1)]
    for k, (y, row) in enumerate(spots):
        x = random.uniform(-0.06, 0.06)
        z = 0.08 + 0.125 + row * 0.215
        p.lathe((-1.4 + x, y, z), [(0.095, 0.06), (0.105, 0.0), (0.125, 0.0), (0.125, 2.8), (0.105, 2.8), (0.095, 2.74)],
                [BLACK, STEEL, RUST if k == 1 else STEEL, STEEL, BLACK], "plain", turn=(0, math.pi / 2, 0), sides=12)


def flood_light(p):
    for yaw in (0.3, 2.4, 4.5):
        away = Vector((math.cos(yaw), math.sin(yaw)))
        p.tube([(away.x * 0.62, away.y * 0.62, 0.02), (0, 0, 0.95)], 0.022, YELLOW, sides=6)
        p.tube([(away.x * 0.34, away.y * 0.34, 0.42), (0, 0, 0.34)], 0.014, YELLOW, sides=5)
    p.tube([(0, 0, 0.3), (0, 0, 2.3)], 0.026, STEEL, sides=8)
    p.box((0, 0, 2.3), (0.9, 0.05, 0.05), DARK, bevel=0.006)
    for x in (-0.27, 0.27):
        p.box((x, -0.06, 2.46), (0.42, 0.14, 0.28), YELLOW, "plain", turn=(0.35, 0, 0), bevel=0.02)
        p.box((x, -0.128, 2.434), (0.36, 0.02, 0.22), (1.0, 0.98, 0.9), "plain", turn=(0.35, 0, 0), bevel=0.004)


def lamp_post(p):
    p.box((0, 0, 0.12), (0.4, 0.4, 0.24), CONCRETE, "stone", bevel=0.03)
    p.lathe((0, 0, 0.2), [(0.12, 0), (0.12, 0.05), (0.075, 0.07), (0.05, 4.8), (0, 4.82)], STEEL, sides=10)
    p.tube([(0, 0, 4.85), (0, -0.25, 5.05), (0, -0.9, 5.12)], 0.035, STEEL, sides=8)
    p.box((0, -1.05, 5.1), (0.22, 0.52, 0.1), STEEL, bevel=0.025)
    p.box((0, -1.07, 5.045), (0.16, 0.4, 0.03), (1.0, 0.97, 0.88), bevel=0.005)
    p.box((0, -0.075, 1.0), (0.1, 0.03, 0.3), DARK, bevel=0.006)


def wall_lamp(p):
    p.box((0, -0.02, 0.0), (0.16, 0.04, 0.24), DARK, bevel=0.01)
    p.tube([(0, -0.03, 0.04), (0, -0.2, 0.12), (0, -0.28, 0.06)], 0.016, DARK, sides=6)
    p.lathe((0, -0.28, -0.08), [(0.15, 0), (0.13, 0.05), (0.05, 0.13), (0.03, 0.16), (0, 0.16)], GREEN, sides=12)
    p.lathe((0, -0.28, -0.1), [(0, 0), (0.05, 0.01), (0.06, 0.05), (0.04, 0.08)], (1.0, 0.96, 0.86), sides=10)


def cone(p):
    p.box((0, 0, 0.015), (0.36, 0.36, 0.03), BLACK, bevel=0.01)
    orange = (0.78, 0.42, 0.24)
    p.lathe((0, 0, 0.03), [(0.135, 0), (0.105, 0.16), (0.082, 0.28), (0.062, 0.38), (0.035, 0.52), (0.022, 0.53),
                           (0, 0.53)], [orange, WHITE, orange, WHITE, orange, orange], "plain", sides=14)


def road_barrier(p):
    for x in (-0.75, 0.75):
        for side in (-1, 1):
            p.box((x, side * 0.16, 0.47), (0.06, 0.035, 0.98), STEEL, turn=(side * 0.33, 0, 0), bevel=0.006)
        p.box((x, 0, 0.33), (0.04, 0.42, 0.04), STEEL, bevel=0.004)
    for z in (0.52, 0.80):
        for side in (-1, 1):
            y = side * (0.33 - z * 0.33)
            for k in range(4):
                p.box((-0.69 + 0.46 * k, y, z), (0.46, 0.022, 0.18), WHITE, "labels", label="stripe",
                      turn=(side * 0.33, 0, 0), bevel=0)


def post(p):
    p.lathe((0, 0, 0), [(0.13, 0), (0.13, 0.03), (0.085, 0.04), (0.085, 0.34), (0.085, 0.52), (0.085, 0.70),
                        (0.085, 0.92), (0.07, 0.97), (0, 0.985)],
            [DARK, DARK, YELLOW, BLACK, YELLOW, BLACK, YELLOW, YELLOW], "plain", sides=14)


def hand_truck(p):
    for x in (-0.2, 0.2):
        p.tube([(x, 0.02, 0.1), (x, 0.12, 1.1), (x * 0.8, 0.24, 1.26)], 0.018, RED, sides=6)
        p.lathe((x * 1.25 - 0.03, 0.12, 0.14), [(0, 0), (0.05, 0), (0.05, 0.005), (0.135, 0.0), (0.14, 0.015),
                (0.14, 0.05), (0.135, 0.06), (0.05, 0.055), (0, 0.06)],
                [STEEL, STEEL, BLACK, BLACK, BLACK, BLACK, BLACK, STEEL], "plain", turn=(0, math.pi / 2, 0), sides=14)
    p.tube([(-0.16, 0.24, 1.26), (0.16, 0.24, 1.26)], 0.018, BLACK, sides=6)
    for z in (0.35, 0.65, 0.95):
        p.box((0, 0.02 + z * 0.1, z), (0.4, 0.02, 0.05), RED, bevel=0.004)
    p.box((0, -0.12, 0.03), (0.46, 0.3, 0.014), STEEL, bevel=0)
    p.tube([(-0.25, 0.12, 0.14), (0.25, 0.12, 0.14)], 0.014, STEEL, sides=6)


def forklift(p):
    p.box((0, 0.35, 0.62), (1.0, 1.7, 0.62), YELLOW, "panel", bevel=0.05)
    p.box((0, 0.95, 0.82), (1.02, 0.55, 0.72), DARK, "plain", bevel=0.07)
    p.box((0, 0.98, 1.02), (0.7, 0.02, 0.16), YELLOW, "hazard", bevel=0.0)
    p.box((0, 0.30, 0.99), (0.52, 0.5, 0.14), BLACK, "canvas", bevel=0.04)
    p.box((0, 0.56, 1.25), (0.5, 0.12, 0.5), BLACK, "canvas", bevel=0.04, turn=(-0.15, 0, 0))
    p.tube([(0, -0.25, 0.9), (0, -0.12, 1.2)], 0.025, DARK, sides=6)
    p.tube([(math.cos(a) * 0.17, -0.1 + math.sin(a) * 0.06, 1.22 + math.sin(a) * 0.15)
            for a in [k * math.pi / 5 for k in range(10)]], 0.014, BLACK, sides=5, close=True)
    for x in (-0.46, 0.46):
        p.tube([(x, -0.42, 0.9), (x, -0.30, 2.08)], 0.03, DARK, sides=6)
        p.tube([(x, 0.98, 1.1), (x, 0.80, 2.08)], 0.03, DARK, sides=6)
        p.box((x, 0.25, 2.09), (0.06, 1.2, 0.05), DARK, bevel=0.01)
        p.box((x * 0.62, -0.72, 1.12), (0.09, 0.12, 2.1), DARK, "plain", bevel=0.012)
        p.box((x * 0.62, -1.36, 0.10), (0.12, 1.1, 0.045), STEEL, bevel=0.01, taper=0.96)
        p.box((x * 0.62, -0.83, 0.38), (0.12, 0.04, 0.6), STEEL, bevel=0.008)
        for y, r in ((-0.35, 0.30), (0.95, 0.24)):
            side = 1 if x > 0 else -1
            p.lathe((x + side * 0.10 - 0.1, y, r), [(0, 0.0), (r * 0.55, 0.0), (r * 0.62, 0.02), (r * 0.95, 0.0), (r, 0.03),
                    (r, 0.17), (r * 0.95, 0.2), (r * 0.62, 0.18), (r * 0.55, 0.2), (0, 0.2)],
                    [STEEL, STEEL, BLACK, BLACK, BLACK, BLACK, BLACK, STEEL, STEEL],
                    ["plain", "plain", "plain", "plain", "rubber", "plain", "plain", "plain", "plain"],
                    turn=(0, math.pi / 2, 0), sides=16)
    for k in range(5):
        p.box((0, -0.25 + k * 0.25, 2.1), (0.9, 0.04, 0.035), DARK, bevel=0.006)
    for z in (0.35, 0.62, 2.12):
        p.box((0, -0.76, z), (0.7, 0.06, 0.09), DARK, bevel=0.01)


def tarp_pile(p):
    def bumps(x, y):
        edge = max(abs(x), abs(y))
        body = 1.0 - max(0.0, (edge - 0.72) / 0.28) ** 1.4
        lumps = 0.12 * math.sin(x * 5 + 1) * math.cos(y * 4) + 0.08 * math.sin(y * 9 + x * 3)
        step = 0.76 if x > 0.12 else 1.0
        return max(0.0, body * (step + lumps * 0.7) - (0.0 if edge < 0.99 else 1.0))

    p.heap((0, 0, 0.0), (2.0, 1.4, 1.0), TARP, "canvas", bumps, 14)
    for x in (-0.55, 0.35):
        p.tube([(x + y * 0.02, y * 0.72, bumps(x, y) * 1.0 + 0.015) for y in [k / 7 * 2 - 1 for k in range(8)]],
               0.012, SAND, sides=4)


def ladder(p):
    for x in (-0.2, 0.2):
        p.box((x, 0, 1.5), (0.035, 0.07, 3.0), STEEL, bevel=0.006)
    for k in range(10):
        p.tube([(-0.2, 0, 0.25 + 0.28 * k), (0.2, 0, 0.25 + 0.28 * k)], 0.014, STEEL, sides=6)


def notice(p):
    p.tube([(0, 0.02, 0), (0, 0.02, 1.75)], 0.024, STEEL, sides=8)
    p.box((0, -0.012, 1.5), (0.62, 0.02, 0.46), DARK, bevel=0.004)
    p.box((0, -0.025, 1.5), (0.58, 0.006, 0.42), WHITE, "labels", label="warning", bevel=0)
    p.lathe((0, 0.02, 0), [(0.14, 0), (0.14, 0.05), (0.1, 0.07), (0, 0.07)], CONCRETE, "stone", sides=10)


def paint_cans(p):
    for x, y, h, color in ((-0.14, 0.02, 0.22, WHITE), (0.13, 0.05, 0.22, BLUE), (0.02, -0.17, 0.15, RUST)):
        p.lathe((x, y, 0), [(0, 0.004), (0.1, 0.004), (0.105, 0), (0.105, h), (0.095, h + 0.004), (0.09, h - 0.006),
                            (0, h - 0.006)], [DARK, DARK, color, STEEL, STEEL, STEEL], sides=14)
    p.tube([(0.03, 0.05, 0.22), (0.06, 0.03, 0.30), (0.2, 0.06, 0.30), (0.235, 0.06, 0.22)], 0.004, DARK, sides=4)


def workbench(p):
    p.box((0, 0, 0.86), (1.8, 0.7, 0.07), OLD_WOOD, "board", bevel=0.008)
    for x in (-0.8, 0.8):
        for y in (-0.28, 0.28):
            p.box((x, y, 0.41), (0.07, 0.07, 0.82), DARK, bevel=0.008)
        p.box((x, 0, 0.2), (0.05, 0.56, 0.05), DARK, bevel=0.006)
    p.box((0, 0.02, 0.22), (1.6, 0.56, 0.03), STEEL, bevel=0.005)
    p.box((0.45, 0, 0.72), (0.6, 0.62, 0.18), STEEL, "panel", bevel=0.01)
    p.box((-0.62, -0.18, 0.97), (0.16, 0.26, 0.14), BLUE, bevel=0.02)
    p.box((-0.62, -0.36, 0.99), (0.18, 0.05, 0.1), DARK, bevel=0.01)
    p.box((0.2, 0.08, 0.98), (0.46, 0.22, 0.18), RED, "plain", bevel=0.015)
    p.tube([(0.05, 0.08, 1.07), (0.08, 0.08, 1.12), (0.32, 0.08, 1.12), (0.35, 0.08, 1.07)], 0.01, DARK, sides=5)


def hose_box(p):
    p.box((0, -0.11, 0.0), (0.7, 0.22, 0.8), RED, "panel", bevel=0.02)
    p.box((0, -0.224, 0.0), (0.58, 0.01, 0.66), RED, bevel=0.004)
    p.box((0.22, -0.24, 0.02), (0.03, 0.03, 0.12), STEEL, bevel=0.006)
    p.box((-0.08, -0.232, 0.12), (0.24, 0.004, 0.15), WHITE, "labels", label="flammable", bevel=0)


def rubble(p):
    for k in range(13):
        angle, away = random.uniform(0, 6.28), random.uniform(0, 0.62) ** 0.8
        size = random.uniform(0.13, 0.34) * (1.25 - away)
        p.box((math.cos(angle) * away, math.sin(angle) * away * 0.8, size * 0.34 + max(0, 0.22 - away * 0.4)),
              (size * 1.3, size, size * 0.72), CONCRETE if k % 3 else SAND, "stone",
              turn=(random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5), angle), bevel=size * 0.12, taper=0.86)
    for k in range(4):
        x, y = random.uniform(-0.3, 0.3), random.uniform(-0.2, 0.2)
        p.tube([(x, y, 0.1), (x + random.uniform(-0.15, 0.15), y, 0.42), (x + random.uniform(-0.35, 0.35), y + 0.12,
               random.uniform(0.5, 0.68))], 0.009, RUST, sides=4)


def duct(p):
    p.box((0, -0.24, 1.0), (0.46, 0.46, 2.0), STEEL, "panel", bevel=0.012)
    for z in (0.04, 1.0, 1.96):
        p.box((0, -0.24, z), (0.52, 0.52, 0.05), STEEL, bevel=0.006)
    p.box((0, -0.472, 0.42), (0.34, 0.012, 0.3), STEEL, "vents", bevel=0)


def wall_pipes(p):
    for x, r, color in ((-0.16, 0.055, STEEL), (0.0, 0.04, GREEN), (0.13, 0.03, RUST)):
        p.tube([(x, -0.1, 0.0), (x, -0.1, 3.0)], r, color, sides=9)
        p.lathe((x, -0.1, 1.55), [(r, 0), (r + 0.022, 0.0), (r + 0.022, 0.05), (r, 0.05)], DARK, sides=9)
    for z in (0.5, 2.4):
        p.box((-0.015, -0.03, z), (0.46, 0.05, 0.05), DARK, bevel=0.006)
    p.tube([(-0.16 + math.cos(a) * 0.09, -0.2, 1.2 + math.sin(a) * 0.09) for a in [k * math.pi / 5 for k in range(10)]],
           0.011, RED, sides=5, close=True)
    p.tube([(-0.16, -0.12, 1.2), (-0.16, -0.21, 1.2)], 0.015, DARK, sides=6)


def scaffold(p):
    for x in (-1.0, 1.0):
        for y in (-0.4, 0.4):
            p.tube([(x, y, 0.02), (x, y, 2.0)], 0.024, STEEL, sides=6)
            p.box((x, y, 0.01), (0.14, 0.14, 0.02), DARK, bevel=0)
        for z in (0.35, 1.0, 1.55):
            p.tube([(x, -0.4, z), (x, 0.4, z)], 0.02, STEEL, sides=6)
    p.tube([(-1.0, 0.42, 0.3), (1.0, 0.42, 1.75)], 0.018, STEEL, sides=6)
    p.tube([(-1.0, 0.44, 1.75), (1.0, 0.44, 0.3)], 0.018, STEEL, sides=6)
    for k in range(3):
        p.box((0, -0.27 + 0.27 * k, 1.9), (2.16, 0.25, 0.045), OLD_WOOD, "board", bevel=0.005)


def pallet_lean(p):
    """벽(원점, 앞이 -Y)에 비스듬히 기댄 팔레트."""
    frame = Matrix.Translation((0, -0.34, 0.03)) @ Matrix.Rotation(-0.28, 4, "X")
    for k in range(6):
        at = frame @ Vector((0, -0.066, 0.09 + 0.2 * k))
        p.box(at, (1.0, 0.022, 0.15), WOOD if k % 3 else OLD_WOOD, "board", turn=(-0.28, 0, 0), bevel=0.004)
    for x in (-0.44, 0, 0.44):
        at = frame @ Vector((x, 0.0, 0.59))
        p.box(at, (0.09, 0.10, 1.18), OLD_WOOD, "raw", turn=(-0.28, 0, 0), bevel=0.004)


def boards_lean(p):
    """벽에 기대 둔 널빤지와 각관."""
    for k, (x, tall, wide) in enumerate(((-0.34, 2.1, 0.2), (-0.12, 2.35, 0.18), (0.1, 1.8, 0.2), (0.27, 2.5, 0.06))):
        lean = -0.13 - k * 0.012
        p.box((x, -0.03 - tall * 0.5 * 0.14, tall * 0.5), (wide, 0.03 if k < 3 else 0.06, tall),
              (WOOD, OLD_WOOD, WOOD, STEEL)[k], "board" if k < 3 else "plain", turn=(lean, 0.03 * (k - 1.5), 0), bevel=0.004)


def tyre_lean(p):
    """벽에 기대 세운 타이어."""
    _tyre(p, (0, -0.02, 0.36), (math.pi / 2 - 0.2, 0, 0))


def crates_small(p):
    """작은 나무 상자 셋(벽가)."""
    for at, size, yaw in (((-0.3, -0.22, 0.2), (0.56, 0.38, 0.4), 0.05), ((0.32, -0.21, 0.17), (0.5, 0.36, 0.34), -0.06),
                          ((-0.25, -0.2, 0.55), (0.46, 0.34, 0.28), -0.08)):
        p.box(at, size, OLD_WOOD, "board", turn=(0, 0, yaw), bevel=0.008)
        turn = Matrix.Rotation(yaw, 3, "Z")
        for side in (-1, 1):
            for top in (-1, 1):
                spot = turn @ Vector((side * (size[0] / 2 - 0.03), -size[1] / 2 - 0.006, 0))
                p.box((at[0] + spot.x, at[1] + spot.y, at[2]), (0.06, 0.016, size[2]), WOOD, "raw", turn=(0, 0, yaw), bevel=0)
                rail = turn @ Vector((0, -size[1] / 2 - 0.008, top * (size[2] / 2 - 0.03)))
                if side > 0:
                    p.box((at[0] + rail.x, at[1] + rail.y, at[2] + rail.z), (size[0], 0.016, 0.06), WOOD, "raw",
                          turn=(0, 0, yaw), bevel=0)


PROPS = [
    pallet_lean, boards_lean, tyre_lean, crates_small,
    drum, jerrycan, pallet, pallet_stack, cartons, ammo_case, cable_reel, tyre, tyre_stack, gas_bottles, sandbags,
    generator, power_box, air_unit, pipe_stack, flood_light, lamp_post, wall_lamp, cone, road_barrier, post,
    hand_truck, forklift, tarp_pile, ladder, notice, paint_cans, workbench, hose_box, rubble, duct, wall_pipes,
    scaffold,
]


def _truck_wheels(size):
    """트럭의 바퀴 한 벌(차체와 덮개는 다른 꾸러미에 있다, truck_models.py)."""
    def build(p):
        truck_models.wheels(p, size, BLACK, (0.36, 0.36, 0.35), DARK, FAR)
    build.__name__ = "truck_wheels_" + truck_models.title(size)
    return build


PROPS += [_truck_wheels(size) for size in truck_models.TRUCKS]


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = []
    global FAR
    for FAR in (False, True):
        for build in PROPS:
            random.seed(build.__name__)
            prop = Prop(build.__name__ + ("_far" if FAR else ""))
            build(prop)
            obj = prop.finish()
            if not FAR:
                made.append(obj)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=args[0], export_format="GLB", export_yup=True, export_apply=True, export_animations=False,
        export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_tangents=False)
    if b'"COLOR_0"' not in open(args[0], "rb").read(400000):
        sys.exit("kit.glb has no vertex colours")
    print("KIT", len(made), "bytes", os.path.getsize(args[0]))
    if "--preview" in args:
        preview(made, args[args.index("--preview") + 1], os.path.splitext(args[0])[0])


def preview(made, path, sheet):
    """꾸러미 전체를 늘어놓고 그린다(확인용)."""
    x = z = 0.0
    line = 0.0
    for obj in made:
        if x > 11.5:
            x, z, line = 0.0, z - line - 0.7, 0.0
        obj.location = (x + obj.dimensions.x / 2, z, 0.5 if obj.name in ("wall_lamp", "hose_box") else 0)
        x += obj.dimensions.x + 0.45
        line = max(line, obj.dimensions.y, 1.1)
    nodes, links = material().node_tree.nodes, material().node_tree.links
    shade = nodes["Principled BSDF"]
    image = nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(sheet + "_diff.jpg")
    paint = nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "color"
    power = nodes.new("ShaderNodeGamma")
    power.inputs[1].default_value = 2.2
    links.new(paint.outputs[0], power.inputs[0])
    for index, source in enumerate((power.outputs[0], paint.outputs[1])):
        mix = nodes.new("ShaderNodeMix")
        mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
        mix.inputs[0].default_value = 1.0
        links.new(source, mix.inputs[7])
        links.new(image.outputs[0] if index == 0 else last.outputs[2], mix.inputs[6])
        last = mix
    links.new(last.outputs[2], shade.inputs["Base Color"])
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y = 1500, 1000
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.72, 1)
    scene.world = world
    bpy.ops.mesh.primitive_plane_add(size=80)
    bpy.ops.object.light_add(type="SUN", rotation=(0.7, 0.2, 0.6))
    bpy.context.object.data.energy = 3
    camera = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.angle = math.radians(36)
    camera.location = (6.3, z - 13.5, 13.0)
    camera.rotation_euler = (Vector((6.3, z * 0.46, 0.4)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


main()
