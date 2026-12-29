"""시트 한 장을 나눠 쓰는 소품 모델을 짓는 도구(bpy). build_props.py와 build_goods.py가 쓴다.

좌표는 Blender(+Z 위, 정면 -Y)이고 내보낼 때 Godot(+Y 위, 정면 +Z)이 된다. 단위 m, 원점은 바닥 가운데.
소품마다 가까운 모습과 먼 모습(<이름>_far)을 함께 짓는다. 정점 색 RGB는 칠 색(sRGB), A는 광선으로 잰 가림이다.
"""
import math
import random

import bpy  # bmesh, mathutils보다 먼저
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

RAYS = 40
GOLDEN = math.pi * (3 - math.sqrt(5))


def turned(x=0.0, y=0.0, z=0.0):
    return Matrix.Rotation(z, 4, "Z") @ Matrix.Rotation(y, 4, "Y") @ Matrix.Rotation(x, 4, "X")


def place(at, x=0.0, y=0.0, z=0.0):
    return Matrix.Translation(at) @ turned(x, y, z)


## 상자의 한 옆면을 보는 자세: 로컬 x가 보는 사람의 오른쪽, y가 위, z가 바깥.
def facing(side, out, up=0.0):
    """side 0 정면(-Y), 1 오른쪽(+X), 2 뒤(+Y), 3 왼쪽(-X), "top" 위."""
    if side == "top":
        return Matrix.Translation((0, 0, out))
    turn = Matrix.Rotation(side * math.pi / 2, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    return turn @ Matrix.Translation((0, up, out))


class Piece:
    def __init__(self, name, cells, sheet=1024.0, density=400.0, far=False):
        self.name, self.cells, self.sheet, self.density, self.far = name, cells, sheet, density, far
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("uv")
        self.color = self.bm.loops.layers.float_color.new("color")
        self.smooth = 40.0

    # --- 낱면 -------------------------------------------------------------------------------------------
    def face(self, points, pixels, color):
        """바깥에서 보아 반시계 방향의 점들과, 점마다의 시트 자리(픽셀)."""
        verts = [self.bm.verts.new(p) for p in points]
        face = self.bm.faces.new(verts)
        for loop, (x, y) in zip(face.loops, pixels):
            loop[self.uv].uv = (x / self.sheet, 1.0 - y / self.sheet)
            loop[self.color] = (*color, 1.0)
        return face

    def rect(self, frame, size, box, color, turn=False, at=(0.0, 0.0), flip=False):
        """frame의 xy 평면에 놓인 네모. box는 시트의 (x, y, 폭, 높이). turn이면 그림을 눕힌다."""
        w, h = size[0] / 2, size[1] / 2
        points = [frame @ Vector((at[0] + x, at[1] + y, 0)) for x, y in ((-w, -h), (w, -h), (w, h), (-w, h))]
        x, y, bw, bh = box
        if turn:
            pixels = [(x, y), (x, y + bh), (x + bw, y + bh), (x + bw, y)]
        else:
            pixels = [(x, y + bh), (x + bw, y + bh), (x + bw, y), (x, y)]
        if flip:
            pixels = [pixels[1], pixels[0], pixels[3], pixels[2]]
        return self.face(points, pixels, color)

    def patch(self, cell, size, start=None, inset=1.0, fit=True):
        """칸 안에서 size(m)만큼의 자리(픽셀). fit이면 짧은 쪽은 칸 높이에 맞춘다. start는 가로의 시작 몫(0~1)."""
        x, y, w, h = self.cells[cell]
        wide = min(size[0] * self.density, w - 2 * inset)
        tall = h - 2 * inset if fit else min(size[1] * self.density, h - 2 * inset)
        share = random.random() if start is None else start
        return (x + inset + (w - 2 * inset - wide) * share, y + inset + (h - 2 * inset - tall) * 0.5, wide, tall)

    # --- 부품 -------------------------------------------------------------------------------------------
    def bar(self, frame, size, cell, color, bevel=0.004, skip=(), start=None, ends=None, fit=True):
        """긴 막대(로컬 x가 길이, y가 높이, z가 두께 방향의 바깥). 네 옆면은 띠를 길이로 입힌다.
        skip은 만들지 않을 면: "back" "top" "bottom" "front" "ends". 먼 모습은 모서리를 깎지 않는다."""
        sx, sy, sz = (s / 2 for s in size)
        cut = 0.0 if self.far else min(bevel, min(size) * 0.3)
        box = self.patch(cell, (size[0], size[1]), start, fit=fit)
        faces = []
        rows = [("front", Matrix.Identity(4), sz, sy, size[1]), ("top", Matrix.Rotation(-math.pi / 2, 4, "X"), sy, sz, size[2]),
                ("back", Matrix.Rotation(math.pi, 4, "X"), sz, sy, size[1]), ("bottom", Matrix.Rotation(math.pi / 2, 4, "X"), sy, sz, size[2])]
        kept = [row for row in rows if row[0] not in skip]
        for name, turn, out, half, tall in kept:
            local = frame @ turn @ Matrix.Translation((0, 0, out))
            share = box
            if tall < size[1] * 0.75 and fit:
                share = (box[0], box[1] + box[3] * 0.12, box[2], max(box[3] * tall / size[1], 4.0))
            faces.append(self.rect(local, (size[0] - cut * 2, (half - cut) * 2), share, color))
        if cut > 0:
            names = [row[0] for row in rows]
            for index in range(4):
                a, b = rows[index], rows[(index + 1) % 4]
                if a[0] in skip or b[0] in skip:
                    continue
                pa = [frame @ a[1] @ Vector((x, a[3] - cut, a[2])) for x in (-sx + cut, sx - cut)]
                pb = [frame @ b[1] @ Vector((x, -(b[3] - cut), b[2])) for x in (-sx + cut, sx - cut)]
                y = box[1] + 1.5
                self.face([pa[0], pa[1], pb[1], pb[0]],
                          [(box[0], y + 2), (box[0] + box[2], y + 2), (box[0] + box[2], y), (box[0], y)], color)
        if "ends" not in skip:
            cell_end = ends or cell
            for side in (-1, 1):
                turn = Matrix.Rotation(side * math.pi / 2, 4, "Y")
                local = frame @ turn @ Matrix.Translation((0, 0, sx))
                area = self.patch(cell_end, (size[2], size[1]), None, 3.0, fit=ends is not None)
                self.rect(local, ((sz - cut) * 2, (sy - cut) * 2), area, color)
        return faces

    def board(self, frame, length, wide, thick, row, color, back=True, nails=True, edges=("top", "bottom"), bevel=0.0035):
        """널 한 장(로컬 x가 길이, y가 폭, z가 바깥). 그림은 양 끝에서 안쪽으로 잰 두 조각이라, 못과 갈라진 끝이
        늘 널의 끝에 온다."""
        x, y, w, h = self.cells[f"board_{row % 8}"]
        half = min(length * self.density, w) / 2
        lx, ly, out = length / 2, wide / 2, thick / 2
        cut = 0.0 if self.far else bevel
        margin = 0.0 if self.far else 3.0
        rows = (y + margin, h - margin * 2)
        base = frame @ Matrix.Translation((0, 0, out))
        for side in (-1, 1):
            inner = self.rect(base, (lx - cut, wide - cut * 2),
                              ((x + margin if side < 0 else x + w - half), rows[0], half - margin, rows[1]), color,
                              at=(side * (lx - cut) / 2, 0))
        if self.far:
            return inner
        u0, u1 = x + 6, x + 6 + min(length * self.density, w - 12)
        for sign, name in ((1, "top"), (-1, "bottom")):
            low = [frame @ Vector((sx * (lx - cut), sign * (ly - cut), out)) for sx in (-1, 1)]
            mid = [frame @ Vector((sx * lx, sign * ly, out - cut)) for sx in (-1, 1)]
            deep = [frame @ Vector((sx * lx, sign * ly, -out)) for sx in (-1, 1)]
            edge = rows[0] + (3 if sign > 0 else rows[1] - 6)
            order = (lambda a, b: [a[0], a[1], b[1], b[0]]) if sign > 0 else (lambda a, b: [a[1], a[0], b[0], b[1]])
            flat = [(u0, edge + 3), (u1, edge + 3), (u1, edge), (u0, edge)]
            if sign < 0:
                flat = [(u1, edge), (u0, edge), (u0, edge + 3), (u1, edge + 3)]
            self.face(order(low, mid), flat, [c * 1.08 for c in color])
            if name in edges:
                row_at = y + 12 + random.random() * 20
                tall = max(thick * self.density, 5)
                pixels = [(u0, row_at + tall), (u1, row_at + tall), (u1, row_at), (u0, row_at)]
                self.face(order(mid, deep), pixels, [c * 0.92 for c in color])
        ex, ey, ew, eh = self.cells["ends"]
        for sign in (-1, 1):
            pick = random.randrange(4)
            tall = min(wide / 0.24, 1.0) * 120
            points = [frame @ Vector((sign * lx, sy * (ly - cut), sz)) for sy, sz in ((-1, -out), (1, -out), (1, out - cut), (-1, out - cut))]
            deep = min(thick / 0.05, 1.0) * 40
            px = ex + pick * 128 + 4
            pixels = [(px, ey + 4 + deep), (px + tall, ey + 4 + deep), (px + tall, ey + 4), (px, ey + 4)]
            if sign < 0:
                points, pixels = points[::-1], pixels[::-1]
            self.face(points, pixels, [c * 0.9 for c in color])
        return inner

    def slab(self, frame, size, cell, color, bevel=0.004, skip=(), fit=False, boxes=None):
        """모서리를 깎은 상자(로컬 z가 바깥). 여섯 면에 같은 칸을 제 비율로 입힌다. skip은 "+x" 같은 면 이름."""
        cut = 0.0 if self.far else min(bevel, min(size) * 0.3)
        half = [s / 2 for s in size]
        made = {}
        for axis in range(3):
            for sign in (-1, 1):
                name = ("+" if sign > 0 else "-") + "xyz"[axis]
                if name in skip:
                    continue
                n = Vector([sign if k == axis else 0 for k in range(3)])
                u = Vector((0, sign, 0)) if axis == 0 else (Vector((-sign, 0, 0)) if axis == 1 else Vector((1, 0, 0)))
                v = n.cross(u)
                wide, tall = abs(u.dot(Vector(half))) * 2, abs(v.dot(Vector(half))) * 2
                box = boxes[name] if boxes and name in boxes else self.patch(cell, (max(wide, tall), min(wide, tall)), fit=fit)
                points = [frame @ (n * half[axis] + u * a * (wide / 2 - cut) + v * b * (tall / 2 - cut))
                          for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                x, y, bw, bh = box
                if wide >= tall or (boxes and name in boxes):
                    pixels = [(x, y + bh), (x + bw, y + bh), (x + bw, y), (x, y)]
                else:
                    pixels = [(x, y), (x, y + bh), (x + bw, y + bh), (x + bw, y)]
                made[name] = (points, pixels)
                self.face(points, pixels, color)
        if cut <= 0:
            return
        keys = [k for k in made]
        for i, a in enumerate(keys):
            for b in keys[i + 1:]:
                if a[1] == b[1]:
                    continue
                axes = ["xyz".index(a[1]), "xyz".index(b[1])]
                run = 3 - sum(axes)
                pts = []
                for name, own, other in ((a, axes[0], axes[1]), (b, axes[1], axes[0])):
                    sign_own = 1 if name[0] == "+" else -1
                    sign_other = 1 if (b if name == a else a)[0] == "+" else -1
                    for end in ((-1, 1) if name == a else (1, -1)):
                        p = [0, 0, 0]
                        p[own] = sign_own * half[own]
                        p[other] = sign_other * (half[other] - cut)
                        p[run] = end * (half[run] - cut)
                        pts.append(Vector(p))
                normal = (pts[1] - pts[0]).cross(pts[2] - pts[0])
                if normal.dot(pts[0] + pts[2]) < 0:
                    pts.reverse()
                x, y, bw, bh = self.patch(cell, (size[run], cut), 0.3)
                self.face([frame @ p for p in pts], [(x, y + 3), (x + bw, y + 3), (x + bw, y + 1), (x, y + 1)], [min(c * 1.06, 1) for c in color])

    def tube(self, points, radius, cell, color, sides=8, close=False, caps=True, wrap=None):
        """점들을 따라가는 관. wrap은 둘레가 칸 높이에서 차지하는 몫."""
        if self.far:
            sides = max(3, sides // 2)
        points = [Vector(p) for p in points]
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(points)
        rings, last_up = [], Vector((0, 0, 1))
        for i, point in enumerate(points):
            ahead = points[(i + 1) % len(points)] if close or i < len(points) - 1 else point
            behind = points[i - 1] if close or i > 0 else point
            way = (ahead - behind).normalized()
            side = way.cross(last_up)
            side = side.normalized() if side.length > 0.05 else way.orthogonal().normalized()
            top = side.cross(way).normalized()
            rings.append([point + (side * math.cos(2 * math.pi * k / sides) + top * math.sin(2 * math.pi * k / sides)) * radii[i]
                          for k in range(sides)])
        x, y, w, h = self.cells[cell]
        girth = min(2 * math.pi * max(radii) * self.density, h - 2) if wrap is None else (h - 2) * wrap
        along = random.random() * w * 0.4
        for i in range(len(points) if close else len(points) - 1):
            low, high = rings[i], rings[(i + 1) % len(points)]
            step = (points[(i + 1) % len(points)] - points[i]).length * self.density
            if along + step > w - 2:
                along = 0.0
            reach = min(step, w - 2)
            for k in range(sides):
                after = (k + 1) % sides
                v0, v1 = y + 1 + girth * k / sides, y + 1 + girth * (k + 1) / sides
                self.face([low[k], low[after], high[after], high[k]],
                          [(x + 1 + along, v0), (x + 1 + along, v1), (x + 1 + along + reach, v1), (x + 1 + along + reach, v0)], color)
            along += reach
        if caps and not close:
            for ring, reverse in ((rings[0], True), (rings[-1], False)):
                spots = [(x + 6 + 4 * math.cos(2 * math.pi * k / sides), y + h / 2 + 4 * math.sin(2 * math.pi * k / sides)) for k in range(sides)]
                self.face(list(reversed(ring)) if reverse else ring, list(reversed(spots)) if reverse else spots, color)

    def grid(self, rows, pixels, color, flip=False):
        """점의 격자(rows[r][c])에 면을 편다. pixels는 같은 모양의 시트 자리."""
        for r in range(len(rows) - 1):
            for c in range(len(rows[0]) - 1):
                loop = [(r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c)]
                if flip:
                    loop.reverse()
                points = [Vector(rows[i][j]) for i, j in loop]
                if (points[2] - points[0]).cross(points[3] - points[1]).length < 1e-9:
                    continue
                self.face(points, [pixels[i][j] for i, j in loop], color if not callable(color) else color(r, c))

    # --- 마무리 ------------------------------------------------------------------------------------------
    def finish(self, blockers=None, ground=True, reach=0.9, floor_ao=0.12):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0004)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for poly in mesh.polygons:
            poly.use_smooth = True
        mesh.set_sharp_from_angle(angle=math.radians(self.smooth if not self.far else 30))
        bpy.context.view_layer.objects.active = obj
        weighted = obj.modifiers.new("normals", "WEIGHTED_NORMAL")
        weighted.keep_sharp = True
        weighted.mode = "FACE_AREA"
        bpy.ops.object.modifier_apply(modifier="normals")
        mesh.materials.append(material())
        occlusion(mesh, blockers, ground, reach, floor_ao)
        mesh.calc_loop_triangles()
        size = [round(v, 3) for v in (obj.dimensions.x, obj.dimensions.z, obj.dimensions.y)]
        print(f"PROP {self.name} tris={len(mesh.loop_triangles)} size={size}")
        return obj


def occlusion(mesh, blockers=None, ground=True, reach=0.9, least=0.12):
    """꼭짓점마다 반구로 광선을 쏘아 막힌 정도를 정점 색 A에 적는다. 바닥(z = 0)도 가린다."""
    verts = [v.co.copy() for v in mesh.vertices]
    polys = [tuple(p.vertices) for p in mesh.polygons]
    solid, faces = list(verts), list(polys)
    for other in blockers or []:
        base = len(solid)
        solid += [v.co.copy() for v in other.data.vertices]
        faces += [tuple(base + i for i in p.vertices) for p in other.data.polygons]
    tree = BVHTree.FromPolygons(solid, faces)
    colors = mesh.color_attributes["color"]
    mesh.color_attributes.active_color_index = mesh.color_attributes.find("color")
    mesh.color_attributes.render_color_index = mesh.color_attributes.find("color")
    known = {}
    for poly in mesh.polygons:
        for index in poly.loop_indices:
            vertex = mesh.loops[index].vertex_index
            normal = mesh.corner_normals[index].vector
            key = (vertex, round(normal.x, 1), round(normal.y, 1), round(normal.z, 1))
            if key not in known:
                start = verts[vertex].lerp(poly.center, 0.08) + normal * 0.004
                turn = Vector((0, 0, 1)).rotation_difference(normal)
                seen = 0.0
                for ray in range(RAYS):
                    r = math.sqrt((ray + 0.5) / RAYS)
                    way = turn @ Vector((r * math.cos(ray * GOLDEN), r * math.sin(ray * GOLDEN), math.sqrt(max(0.0, 1 - r * r))))
                    hit = tree.ray_cast(start, way, reach)[3]
                    if ground and way.z < -0.02:
                        down = max(start.z, 0.0) / -way.z
                        hit = down if hit is None else min(hit, down)
                    seen += 1.0 if hit is None else min(hit / reach, 1.0) ** 0.6
                known[key] = least + (1.0 - least) * seen / RAYS
            color = colors.data[index].color
            colors.data[index].color = (color[0], color[1], color[2], known[key])


def material():
    mat = bpy.data.materials.get("kit")
    if mat is None:
        mat = bpy.data.materials.new("kit")
        mat.use_nodes = True
    return mat


def export(path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", export_yup=True, export_apply=True, export_animations=False,
        export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_tangents=False)
    if b'"COLOR_0"' not in open(path, "rb").read(900000):
        raise SystemExit(path + " has no vertex colours")
