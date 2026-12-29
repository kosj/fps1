"""총기 모델링 공구: 부품(돌출, 단면 돌출, 회전체, 구멍 뚫기), 재질, 텍스처 굽기, 아이콘/미리보기.

총마다 guns/<이름>.py의 build()가 이 공구로 부품을 쌓고, build_weapons.py가 굽고 내보낸다.
좌표: 총구가 +Y, 위가 +Z, 폭이 X (GLB로 내보내면 Godot에서 총구가 -Z, 위가 +Y).
원점은 방아쇠 위 총열 축 근처. 부품은 몸통(body), 탄창(mag), 움직이는 부품(action)으로 나눈다.

표면은 총 한 자루당 텍스처 세 장이다: 색, AO·러프니스·메탈릭, 노멀. 블렌더는 자리·법선·모서리·가림 같은 지도와
모서리를 1~2 mm 둥글린 노멀(Bevel 셰이더)만 굽고, 색과 결과 각인은 gun_paint.py가 그 위에 칠한다.
재질의 이름과 색도 gun_paint.py의 LOOK에 있다. 나사 구멍, 이음선, 미끄럼 홈 같은 잔 모양은 stamp()로 적어 두면
삼각형 없이 노멀과 색에 찍힌다(gun_stamps.py). 스치는 자리와 그을음은 zone()으로 적는다.

펼칠 때는 눈에 가까운 면일수록 텍스처를 크게 준다(_weights): 정조준하면 눈앞에 오는 리시버 뒤와 레일, 개머리판
위가 멀리 있는 총열보다 서너 배 촘촘하다. 다른 부품에 완전히 묻힌 면은 지운다(_drop_buried).
"""
import json
import math
import os

import bpy  # bmesh, mathutils보다 먼저 읽어야 한다(파이썬 모듈 bpy)
import bmesh
import numpy as np
from bpy_extras import mesh_utils
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import gun_paint


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    color, metallic, rough = gun_paint.LOOK[name][:3]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    return mat


class Gun:
    """부품을 그룹(body/mag/action)별로 모았다가 마지막에 합친다.
    mag_ext는 확장 탄창(게임이 부착물로 고르면 mag 메시와 바꿔 낀다). 다른 이름도 그룹이 된다.
    hinges에 이름을 넣은 그룹은 그 점이 노드의 원점이 된다(접이식 조준기처럼 게임이 돌리는 부품)."""

    def __init__(self, name):
        self.name = name
        self.parts = {"body": [], "mag": [], "action": []}
        self.muzzle = Vector((0, 0.7, 0))
        self.cutters = []
        self.hinges = {}
        self.labels = []
        # 칠하기에 넘기는 것(gun_paint.paint): 찍을 모양, 닳음·그을음 자리, 총마다 다른 재질의 색, 나뭇결.
        self.stamps = []
        self.zones = []
        self.looks = {}
        self.grain = {}
        # 눈의 자리(정조준, 허리에서)와 그만큼의 무게: 가까운 면에 텍스처를 크게 준다.
        self.eyes = [((0.0, -0.2, 0.0825), 1.6), ((-0.17, -0.3, 0.17), 1.0)]

    def stamp(self, kind, side, at, **spec):
        """면에 작은 모양을 찍는다(gun_stamps.py의 KINDS). at은 그 면의 좌표, plane은 면의 높이."""
        self.stamps.append({"kind": kind, "side": side, "at": list(at), **spec})

    def zone(self, kind, at, r, k=1.0):
        """닳음(rub), 그을음(soot), 열(heat)의 자리. at의 None인 축은 재지 않는다."""
        self.zones.append({"kind": kind, "at": list(at), "r": r, "k": k})

    def _finish(self, bm, mat, group, bevel, smooth=False, segments=0):
        mesh = bpy.data.meshes.new("part")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new("part", mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.data.materials.append(material(mat))
        if bevel > 0:
            mod = obj.modifiers.new("bevel", "BEVEL")
            mod.width = bevel
            # 큰 모서리는 여러 번 깎아 둥글게, 작은 모서리는 한 번. 나머지는 노멀 맵이 둥글린다.
            if segments <= 0:
                segments = 3 if bevel >= 0.003 else (2 if bevel >= 0.0015 else 1)
            mod.segments = segments
            mod.limit_method = "ANGLE"
            mod.angle_limit = math.radians(40)
            mod.harden_normals = False
            mod.miter_outer = "MITER_ARC"
        obj["smooth"] = smooth
        self.parts.setdefault(group, []).append(obj)
        return obj

    def profile(self, pts, width, mat, group="body", x=0.0, bevel=0.0015, segments=0):
        """옆모습 다각형 (y, z)을 폭 방향으로 돌출한다."""
        bm = bmesh.new()
        half = width / 2
        left = [bm.verts.new((x - half, y, z)) for y, z in pts]
        right = [bm.verts.new((x + half, y, z)) for y, z in pts]
        bm.faces.new(left)
        bm.faces.new(list(reversed(right)))
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((left[j], left[i], right[i], right[j]))
        return self._finish(bm, mat, group, bevel, segments=segments)

    def box(self, y0, y1, z0, z1, width, mat, group="body", x=0.0, bevel=0.0012):
        return self.profile([(y0, z0), (y1, z0), (y1, z1), (y0, z1)], width, mat, group, x, bevel)

    def tube(self, y0, y1, radius, mat, group="body", z=0.0, x=0.0, seg=16, r1=None, bevel=0.0):
        """Y축 방향 원통. r1을 주면 끝이 다른 굵기(원뿔대)."""
        bm = bmesh.new()
        r1 = radius if r1 is None else r1
        a, b = [], []
        for i in range(seg):
            t = 2 * math.pi * i / seg
            c, s = math.cos(t), math.sin(t)
            a.append(bm.verts.new((x + c * radius, y0, z + s * radius)))
            b.append(bm.verts.new((x + c * r1, y1, z + s * r1)))
        bm.faces.new(list(reversed(a)))
        bm.faces.new(b)
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))
        return self._finish(bm, mat, group, bevel, smooth=True)

    def pin(self, y, z, radius, width, mat="steel", group="body", seg=10):
        """X축 방향 핀/버튼(좌우로 관통)."""
        bm = bmesh.new()
        a, b = [], []
        for i in range(seg):
            t = 2 * math.pi * i / seg
            c, s = math.cos(t), math.sin(t)
            a.append(bm.verts.new((-width / 2, y + c * radius, z + s * radius)))
            b.append(bm.verts.new((width / 2, y + c * radius, z + s * radius)))
        bm.faces.new(a)
        bm.faces.new(list(reversed(b)))
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[j], a[i], b[i], b[j]))
        return self._finish(bm, mat, group, 0.0, smooth=True)

    def prism(self, y0, y1, section, mat, group="body", bevel=0.0015, segments=0, smooth=False):
        """단면 다각형 [(x, z), ...]을 Y축 방향(y0 → y1)으로 돌출한다(총열 덮개, 레일 바닥 같은 것)."""
        bm = bmesh.new()
        a = [bm.verts.new((x, y0, z)) for x, z in section]
        b = [bm.verts.new((x, y1, z)) for x, z in section]
        bm.faces.new(list(reversed(a)))
        bm.faces.new(b)
        n = len(section)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
        return self._finish(bm, mat, group, bevel, smooth=smooth, segments=segments)

    def lathe(self, points, mat, group="body", seg=24, axis="y", center=(0.0, 0.0, 0.0),
              smooth=True, bevel=0.0, closed=False):
        """(축 방향 위치, 반지름) 점들을 축 둘레로 돌린 회전체. axis는 "y"(총열 방향),
        "x"(옆으로 관통) 또는 "z"(위아래). 반지름 0인 끝점은 막힌 꼭지가 된다. center는 축이 지나는 점.
        closed면 마지막 점을 첫 점에 이어 고리(가운데가 뚫린 링)를 만든다."""
        bm = bmesh.new()
        cx, cy, cz = center
        rings = []
        for along, radius in points:
            ring = []
            for i in range(seg):
                t = 2 * math.pi * i / seg
                c, s = math.cos(t) * radius, math.sin(t) * radius
                if axis == "y":
                    ring.append(bm.verts.new((cx + c, cy + along, cz + s)))
                elif axis == "z":
                    ring.append(bm.verts.new((cx + c, cy + s, cz + along)))
                else:
                    ring.append(bm.verts.new((cx + along, cy + c, cz + s)))
            rings.append(ring)
        count = len(rings) if closed else len(rings) - 1
        for k in range(count):
            nxt = (k + 1) % len(rings)
            for i in range(seg):
                j = (i + 1) % seg
                bm.faces.new((rings[k][i], rings[k][j], rings[nxt][j], rings[nxt][i]))
        if not closed:
            if points[0][1] > 0:
                bm.faces.new(list(reversed(rings[0])))
            if points[-1][1] > 0:
                bm.faces.new(rings[-1])
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        return self._finish(bm, mat, group, bevel, smooth=smooth)

    def loft(self, stations, mat, group="body", seg=20, bevel=0.0, x=0.0, smooth=True):
        """둥근 단면을 차례로 이은 몸통(손잡이, 개머리판, 나무 덮개). 칸마다 (한쪽 끝 (y, z), 다른 쪽 끝 (y, z),
        폭의 절반, 네모진 정도[, 쏠림]): 두 끝을 지름으로 하는 초타원이다. 네모진 정도 2는 타원, 4는 둥근 네모.
        쏠림이 +면 첫째 끝 쪽이 도톰하다. 양 끝은 막는다."""
        bm = bmesh.new()
        rings = []
        for first, second, half, power, *rest in stations:
            lean = rest[0] if rest else 0.0
            cy, cz = (first[0] + second[0]) / 2, (first[1] + second[1]) / 2
            uy, uz = (first[0] - second[0]) / 2, (first[1] - second[1]) / 2
            ring = []
            for i in range(seg):
                t = 2.0 * math.pi * i / seg
                c, s = math.cos(t), math.sin(t)
                u = math.copysign(abs(c) ** (2.0 / power), c)
                v = math.copysign(abs(s) ** (2.0 / power), s) * (1.0 + lean * u)
                ring.append(bm.verts.new((x + v * half, cy + u * uy, cz + u * uz)))
            rings.append(ring)
        bm.faces.new(rings[0])
        bm.faces.new(list(reversed(rings[-1])))
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                j = (i + 1) % seg
                bm.faces.new((a[j], a[i], b[i], b[j]))
        return self._finish(bm, mat, group, bevel, smooth=smooth)

    def screw(self, y, z, x, radius=0.0028, axis="x", mat="steel", group="body", slot=True,
              drive="hex", worn=0.4):
        """옆면의 나사(slot)나 핀 머리. x는 면의 위치(+면 바깥쪽으로 솟는다). 머리는 낮은 원판이고, 육각 구멍이나
        송곳 자국은 노멀 맵에 찍는다."""
        out = 1.0 if x >= 0 else -1.0
        pts = [(0.0, radius), (0.0008, radius), (0.0012, radius * 0.86), (0.0012, 0.0)]
        if axis == "x":
            head = self.lathe([(x + out * p, r) for p, r in pts], mat, group, seg=12, axis="x",
                              center=(0.0, y, z))
            self.stamp("screw" if slot else "pin", "r" if out > 0 else "l", (y, z), r=radius * 0.90,
                       plane=x + out * 0.0012, drive=drive, worn=worn, tolerance=0.0009,
                       turn=(y * 97.0 + z * 53.0) % 1.0)
            return head
        return self.lathe([(z + p, r) for p, r in pts], mat, group, seg=12, axis="y",
                          center=(x, y, 0.0))

    def label(self, text, y, z, x, width, height, ink="etch", mat="metal", group="body", bold=False):
        """옆면에 각인을 찍는다: 면(x, 부호가 어느 쪽인지)에서 0.15 mm 뜬 얇은 판이고, 글자는 gun_paint.py가
        그린다. (y, z)는 가운데. "[bullet]", "[bars]", "[ring]"은 그림이다. mat은 바탕 재질."""
        side = 1.0 if x > 0.0 else -1.0
        out = x + side * 0.00015
        bm = bmesh.new()
        corners = [(out, y + side * a * width / 2, z + b * height / 2)
                   for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        bm.faces.new([bm.verts.new(corner) for corner in corners])
        obj = self._finish(bm, mat, group, 0.0)
        # 판 하나는 바깥을 저절로 알 수 없다(+X쪽에서 볼 때 총구 쪽이 오른쪽이다).
        if obj.data.polygons[0].normal.x * side < 0.0:
            obj.data.flip_normals()
        self.labels.append({"text": text, "corner": list(corners[0]), "right": [0.0, side, 0.0],
                            "up": [0.0, 0.0, 1.0], "size": [width, height], "ink": ink,
                            "bold": bold})
        obj["label"] = len(self.labels)
        return obj

    # --- 구멍 뚫기(불리언). 자르개는 부품에 들어가지 않고 build()에서 지운다.

    def _cutter(self, bm):
        mesh = bpy.data.meshes.new("cutter")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new("cutter", mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.hide_render = True
        obj.display_type = "WIRE"
        self.cutters.append(obj)
        return obj

    def cutter_box(self, y0, y1, z0, z1, x0, x1):
        # 왼쪽(side * x)이면 x0 > x1이 되어 상자가 뒤집히고, 뒤집힌 상자는 아무것도 파내지 못한다.
        x0, x1 = min(x0, x1), max(x0, x1)
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((x0 if v.co.x < 0 else x1, y0 if v.co.y < 0 else y1,
                           z0 if v.co.z < 0 else z1))
        return self._cutter(bm)

    def cutter_poly(self, pts, x0, x1):
        """옆모습 다각형 (y, z)을 x0에서 x1까지 돌출한 자르개(비스듬히 깎을 때)."""
        bm = bmesh.new()
        a = [bm.verts.new((x0, y, z)) for y, z in pts]
        b = [bm.verts.new((x1, y, z)) for y, z in pts]
        bm.faces.new(a)
        bm.faces.new(list(reversed(b)))
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            bm.faces.new((a[j], a[i], b[i], b[j]))
        return self._cutter(bm)

    def cutter_slot(self, y0, y1, z, half_height, x0, x1, seg=8, axis="x"):
        """관통하는 둥근 끝 홈(M-LOK 구멍 같은 것): y0~y1 길이, 폭 2*half_height.
        axis가 "x"면 옆으로(z가 홈 가운데 높이, x0~x1 깊이), "z"면 위아래로(z 자리에 홈 가운데
        x, x0~x1이 높이 범위)."""
        bm = bmesh.new()
        outline = []
        r = half_height
        for i in range(seg + 1):
            t = -math.pi / 2 + math.pi * i / seg
            outline.append((y1 - r + math.cos(t) * r, z + math.sin(t) * r))
        for i in range(seg + 1):
            t = math.pi / 2 + math.pi * i / seg
            outline.append((y0 + r + math.cos(t) * r, z + math.sin(t) * r))
        if axis == "x":
            a = [bm.verts.new((x0, py, pz)) for py, pz in outline]
            b = [bm.verts.new((x1, py, pz)) for py, pz in outline]
        else:
            a = [bm.verts.new((pz, py, x0)) for py, pz in outline]
            b = [bm.verts.new((pz, py, x1)) for py, pz in outline]
        bm.faces.new(a)
        bm.faces.new(list(reversed(b)))
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[j], a[i], b[i], b[j]))
        return self._cutter(bm)

    def cutter_cylinder(self, y, z, radius, x0, x1, seg=16):
        """옆으로 관통하는 둥근 구멍."""
        bm = bmesh.new()
        a, b = [], []
        for i in range(seg):
            t = 2 * math.pi * i / seg
            a.append(bm.verts.new((x0, y + math.cos(t) * radius, z + math.sin(t) * radius)))
            b.append(bm.verts.new((x1, y + math.cos(t) * radius, z + math.sin(t) * radius)))
        bm.faces.new(a)
        bm.faces.new(list(reversed(b)))
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[j], a[i], b[i], b[j]))
        return self._cutter(bm)

    def cut(self, obj, cutters):
        """obj에서 cutters를 파낸다. 모서리 깎기(bevel)보다 먼저 적용되게 맨 앞에 둔다."""
        for cutter in cutters:
            mod = obj.modifiers.new("cut", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.solver = "EXACT"
            mod.object = cutter
            with bpy.context.temp_override(object=obj, active_object=obj):
                bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
        return obj

    def plan(self, pts, z0, z1, mat, group="body", bevel=0.0012, segments=0):
        """위에서 본 다각형 [(x, y), ...]을 z0에서 z1까지 돌출한다(장전 손잡이 같은 납작한 부품)."""
        bm = bmesh.new()
        a = [bm.verts.new((x, y, z0)) for x, y in pts]
        b = [bm.verts.new((x, y, z1)) for x, y in pts]
        bm.faces.new(list(reversed(a)))
        bm.faces.new(b)
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            bm.faces.new((a[i], a[j], b[j], b[i]))
        return self._finish(bm, mat, group, bevel, segments=segments)

    def rail(self, y0, y1, z, width=0.0212, mat="metal", group="body"):
        """피카티니 레일(MIL-STD-1913의 단면): 옆이 45도로 나왔다 들어가고, 폭 5.2 mm 깊이 3 mm의 홈이 10 mm
        간격으로 지난다. 윗면은 z + 0.0085."""
        half, neck, top = width / 2, width / 2 - 0.00274, z + 0.0085
        base = self.prism(y0, y1, [(-neck, z), (neck, z), (neck, z + 0.0028), (half, z + 0.0055),
                                   (-half, z + 0.0055), (-neck, z + 0.0028)], mat, group, bevel=0.0)
        base["tone"] = 0.35
        y = y0 + 0.0002
        while y + 0.0046 < y1:
            tooth = self.prism(y, y + 0.0048, [(-half, z + 0.0054), (half, z + 0.0054), (half, z + 0.0059),
                                               (neck, top), (-neck, top), (-half, z + 0.0059)],
                               mat, group, bevel=0.0005, segments=1)
            tooth["tone"] = 0.5
            y += 0.01
        # 끼웠다 뺀 자국: 이빨의 윗모서리가 고르게 닳는다.
        self.zone("rub", (0.0, None, top + 0.0005), 0.0125, 0.50)

    def _drop_buried(self, objs):
        """같은 그룹의 다른 부품 속에 완전히 묻힌 면을 지운다. 삼각형과 텍스처를 보이는 면에 쓴다."""
        bpy.context.view_layer.update()
        solids = []
        for obj in objs:
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            bm.transform(obj.matrix_world)
            closed = all(edge.is_manifold for edge in bm.edges) and len(bm.faces) > 3
            if closed and not obj.get("label"):
                points = [v.co for v in bm.verts]
                low = Vector((min(p[i] for p in points) for i in range(3)))
                high = Vector((max(p[i] for p in points) for i in range(3)))
                solids.append((obj, BVHTree.FromBMesh(bm), low, high))
            bm.free()
        gone = 0
        for obj in objs:
            if obj.get("label"):
                continue
            others = [solid for solid in solids if solid[0] is not obj]
            bm = bmesh.new()
            bm.from_mesh(obj.data)
            turn = obj.matrix_world.to_3x3()
            dead = []
            for face in bm.faces:
                middle, out = obj.matrix_world @ face.calc_center_median(), (turn @ face.normal).normalized()
                spots = [middle] + [middle.lerp(obj.matrix_world @ v.co, 0.93) for v in face.verts]
                spots += [spots[1 + i].lerp(spots[1 + (i + 1) % len(face.verts)], 0.5)
                          for i in range(len(face.verts))]
                if all(_inside(spot + out * 0.00025, others) for spot in spots):
                    dead.append(face)
            gone += len(dead)
            if len(dead) < len(bm.faces):
                bmesh.ops.delete(bm, geom=dead, context="FACES")
                bm.to_mesh(obj.data)
            bm.free()
        return gone

    def build(self):
        result = {}
        gone = 0
        for group, objs in self.parts.items():
            if not objs:
                continue
            for obj in objs:
                bpy.ops.object.select_all(action="DESELECT")
                obj.select_set(True)
                bpy.context.view_layer.objects.active = obj
                own = next((m for m in obj.data.materials if m is not None), None)
                if own is None:
                    raise ValueError(f"{self.name}: {obj.name} ({group}) has no material")
                for mod in list(obj.modifiers):
                    bpy.ops.object.modifier_apply(modifier=mod.name)
                # 재질이 없는 자르개가 빈 재질 칸을 남길 수 있다. 부품 하나의 재질은 늘 하나다.
                obj.data.materials.clear()
                obj.data.materials.append(own)
                obj.data.polygons.foreach_set("material_index", [0] * len(obj.data.polygons))
                # 부품의 꼬리표: 재질 번호, 부품마다 다른 톤, 각인 번호(gun_paint.py가 읽는다).
                tag = (gun_paint.NAMES.index(own.name) / 64.0, _tone(obj, own.name),
                       obj.get("label", 0) / 64.0, 1.0)
                layer = obj.data.color_attributes.new(name="tag", type="FLOAT_COLOR", domain="CORNER")
                layer.data.foreach_set("color", tag * len(obj.data.loops))
                angle = math.radians(60 if obj["smooth"] else 32)
                bpy.ops.object.shade_smooth_by_angle(angle=angle)
            gone += self._drop_buried(objs)
            bpy.ops.object.select_all(action="DESELECT")
            for obj in objs:
                obj.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            joined = bpy.context.view_layer.objects.active
            joined.name = group
            joined.data.name = f"{self.name}_{group}"
            mod = joined.modifiers.new("weighted", "WEIGHTED_NORMAL")
            mod.keep_sharp = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
            if group in self.hinges:
                hinge = Vector(self.hinges[group])
                joined.data.transform(Matrix.Translation(-hinge))
                joined.location = hinge
            result[group] = joined
        for cutter in self.cutters:
            bpy.data.objects.remove(cutter)
        self.cutters = []
        root = bpy.data.objects.new(self.name, None)
        root["paint"] = json.dumps({"labels": self.labels, "stamps": self.stamps, "zones": self.zones,
                                    "looks": self.looks, "grain": self.grain})
        root["eyes"] = json.dumps(self.eyes)
        print("BURIED", self.name, gone, flush=True)
        bpy.context.scene.collection.objects.link(root)
        for obj in result.values():
            obj.parent = root
        muzzle = bpy.data.objects.new("muzzle", None)
        muzzle.location = self.muzzle
        muzzle.parent = root
        bpy.context.scene.collection.objects.link(muzzle)
        return root


## 구워서 칠하는 크기. 게임이 쓰는 크기(OUTPUT)의 두 배로 칠하고 넷을 하나로 줄인다: 표본의 흔들림이 고르게
## 섞이고 글자와 닳은 모서리가 매끈해진다.
OUTPUT = int(os.environ.get("SIZE", "1024"))
BIG = OUTPUT * 2
## 확장 탄창처럼 늘 보이지는 않는 그룹. 다른 부품에 그늘을 드리우지 않고 미리보기와 아이콘에서 빠진다.
SPARE = ("mag_ext", "loader")
## 노멀 맵에서 모서리를 둥글리는 반지름과, 닳은 자리를 찾는 모서리의 폭(m).
EDGE_ROUND = 0.0013
EDGE_WORN = 0.0024
## 각인과 조준점의 UV를 이만큼 크게 잡는다.
FINE = {"label": 2.6, "glow": 3.0}


def _inside(point, solids):
    """점이 어느 부품 속에 있는지: 두 방향으로 쏜 광선이 모두 홀수 번 만나면 속이다."""
    for _obj, tree, low, high in solids:
        if not all(low[i] < point[i] < high[i] for i in range(3)):
            continue
        odd = True
        for way in (Vector((0.31, 0.87, 0.38)).normalized(), Vector((-0.52, -0.33, 0.79)).normalized()):
            start, hits = point.copy(), 0
            while hits < 64:
                found = tree.ray_cast(start, way)
                if found[0] is None:
                    break
                hits += 1
                start = found[0] + way * 1e-5
            if hits % 2 == 0:
                odd = False
                break
        if odd:
            return True
    return False


def _tone(obj, mat):
    """부품마다 조금씩 다른 톤(0~1). 자리로 정하므로 다시 만들어도 같다. 각인 판은 바탕과 같은 가운데 값."""
    if obj.get("label") or obj.get("tone") is not None:
        return obj.get("tone", 0.5)
    box = [sum(corner[i] for corner in obj.bound_box) / 8.0 for i in (1, 2)]
    return (math.sin(box[0] * 127.1 + box[1] * 311.7 + len(mat)) * 43758.5453) % 1.0


def spread(root, gap=0.12):
    """한 파일에 여러 부품(부착물)을 담을 때: 원점에 겹쳐 만든 그룹들을 X로 gap씩 떨어뜨린다.
    구울 때 AO가 서로를 가리지 않게 하려는 것이고, 내보내기 전에 gather로 되돌린다."""
    for index, obj in enumerate(o for o in root.children if o.type == "MESH"):
        offset = Vector((gap * index, 0.0, 0.0))
        obj.data.transform(Matrix.Translation(offset))
        obj["offset"] = offset


def gather(root):
    """spread로 떨어뜨린 그룹을 원점(각 부품의 기준점)으로 되돌린다. 총은 아무것도 안 한다."""
    for obj in root.children:
        if obj.type == "MESH" and "offset" in obj:
            obj.data.transform(Matrix.Translation(-Vector(obj["offset"])))
            del obj["offset"]


def _bake_hidden(baking, other):
    """구울 때 숨길 그룹: 확장 탄창은 늘 달린 것이 아니므로 다른 부품에 그늘(AO)을 드리우지 않고,
    확장 탄창을 구울 때는 같은 자리에 겹친 기본 탄창을 숨긴다."""
    if baking.name == "mag_ext":
        return other.name == "mag"
    return other.name in SPARE and other != baking


def shown(root):
    """미리보기·아이콘에 보일 메시(확장 탄창은 빼고 기본 탄창으로 그린다)."""
    meshes = [o for o in root.children if o.type == "MESH"]
    for obj in meshes:
        obj.hide_render = obj.name in SPARE
    return [o for o in meshes if not o.hide_render]


def texture(root, name, work):
    """부품 전체를 한 UV에 펼치고, 구운 지도 위에 재질을 칠해(gun_paint.py) 재질 하나로 바꾼다.
    구운 지도는 work에 남긴다. 거기서 다시 칠하기만 하려면 repaint()를 쓴다."""
    meshes = [o for o in root.children if o.type == "MESH"]
    _unwrap(meshes, json.loads(root["eyes"]))
    _densities(meshes)
    maps = _bake(meshes, name)
    _keep(os.path.join(work, name + "_maps.npz"), maps)
    with open(os.path.join(work, name + "_paint.json"), "w", encoding="utf-8") as file:
        file.write(root["paint"])
    for obj in meshes:
        obj.data.materials.clear()
        for layer in ("tag", "density"):
            obj.data.attributes.remove(obj.data.attributes[layer])
    gather(root)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, name + ".blend"))
    dress(meshes, name, maps, json.loads(root["paint"]))


def _keep(path, maps):
    """구운 지도를 눌러 담는다(한 자루에 수십 MB). 자리는 0.1 mm까지 있어야 해서 32비트로, 나머지는 16비트로 둔다."""
    wide = {"edge": 1, "shade": 1}
    out = {kind: data.astype(np.float32 if kind in ("place", "texels") else np.float16)[..., :wide.get(kind, 4)]
           if data.ndim == 3 else data.astype(np.float32) for kind, data in maps.items()}
    np.savez_compressed(path, **out)


def _kept(path):
    return {kind: data.astype(np.float32) for kind, data in np.load(path).items()}


def repaint(name, work, fresh=None):
    """앞서 구운 지도로 색만 다시 칠한다(몇 초). 총의 뿌리를 돌려준다. fresh는 새로 지은 총의 칠할 거리."""
    bpy.ops.wm.open_mainfile(filepath=os.path.join(work, name + ".blend"))
    root = bpy.data.objects[name]
    maps = _kept(os.path.join(work, name + "_maps.npz"))
    # 찍을 모양과 닳는 자리는 지금의 코드에서 다시 읽는다(모델을 새로 짓지 않고 표면만 고칠 수 있다).
    with open(os.path.join(work, name + "_paint.json"), encoding="utf-8") as file:
        spec = json.load(file)
    dress([o for o in root.children if o.type == "MESH"], name, maps, fresh or spec)
    return root


def _weights(obj, eyes):
    """UV 조각마다 텍스처를 얼마나 크게 줄지: 눈에서 가깝고 눈을 마주 보는 면일수록 크다."""
    mesh = obj.data
    turn = obj.matrix_world
    shift = Vector(obj.get("offset", (0.0, 0.0, 0.0)))
    out = []
    for island in mesh_utils.mesh_linked_uv_islands(mesh):
        area = sum(mesh.polygons[i].area for i in island) or 1e-12
        best = 0.0
        for index in island:
            poly = mesh.polygons[index]
            middle = turn @ poly.center - shift
            value = 0.0
            for eye, gain in eyes:
                way = Vector(eye) - middle
                away = max(way.length, 0.10)
                facing = max(poly.normal.dot(way) / max(way.length, 1e-6), 0.0)
                value = max(value, gain * (0.30 + 0.70 * facing) / away)
            best += value * poly.area
        out.append((island, best / area))
    return out


def _unwrap(meshes, eyes):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")
    for obj in meshes:
        uv = obj.data.uv_layers.active.data
        for island, weight in _weights(obj, eyes):
            grow = min(max((weight / 2.6) ** 0.62, 0.62), 1.75)
            loops = [i for index in island for i in obj.data.polygons[index].loop_indices]
            middle = sum((uv[i].uv for i in loops), Vector((0, 0))) / len(loops)
            for i in loops:
                uv[i].uv = middle + (uv[i].uv - middle) * grow
    glowing = [gun_paint.NAMES.index(kind) for kind in gun_paint.GLOWING]
    for obj in meshes:
        tags = _face_values(obj, "tag")
        kinds, labels = np.rint(tags[:, 0] * 64.0), np.rint(tags[:, 2] * 64.0)
        uv = obj.data.uv_layers.active.data
        for poly in obj.data.polygons:
            grow = FINE["label"] if labels[poly.index] > 0 else (
                FINE["glow"] if kinds[poly.index] in glowing else 1.0)
            if grow == 1.0:
                continue
            middle = sum((uv[i].uv for i in poly.loop_indices), Vector((0, 0))) / poly.loop_total
            for i in poly.loop_indices:
                uv[i].uv = middle + (uv[i].uv - middle) * grow
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def _face_values(obj, name):
    """면마다의 값(첫 모서리의 값). tag는 (N, 4)."""
    mesh = obj.data
    data = np.empty(len(mesh.loops) * 4, np.float32)
    mesh.attributes[name].data.foreach_get("color", data)
    first = np.empty(len(mesh.polygons), np.int32)
    mesh.polygons.foreach_get("loop_start", first)
    return data.reshape(-1, 4)[first]


def _densities(meshes):
    """면마다 1 m에 든 화소의 수(노멀 맵에 결을 더할 때 기울기를 재는 데 쓴다)."""
    for obj in meshes:
        mesh = obj.data
        uv = mesh.uv_layers.active.data
        layer = mesh.attributes.new("density", "FLOAT", "FACE")
        for poly in mesh.polygons:
            corners = [uv[i].uv for i in poly.loop_indices]
            flat = 0.0
            for a, b in zip(corners, corners[1:] + corners[:1]):
                flat += a.x * b.y - a.y * b.x
            layer.data[poly.index].value = math.sqrt(
                abs(flat) * 0.5 / max(poly.area, 1e-12)) * BIG / 1000.0


def _bake(meshes, name):
    """자리, 꼬리표(재질·톤·각인), 화소 밀도, 모서리, 가림, 둥글린 노멀을 굽는다. 위가 0행인 배열이다."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 0
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.use_clear = False
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    emit = nt.nodes.new("ShaderNodeEmission")
    target = nt.nodes.new("ShaderNodeTexImage")
    nt.nodes.active = target
    geometry = nt.nodes.new("ShaderNodeNewGeometry")
    tag = nt.nodes.new("ShaderNodeAttribute")
    tag.attribute_name = "tag"
    density = nt.nodes.new("ShaderNodeAttribute")
    density.attribute_name = "density"
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.025
    ao.samples = 14
    # 모서리: 둥글린 노멀과 실제 노멀이 어긋나는 곳. (Pointiness는 면이 큰 모델에서 면 전체를 모서리로 잡는다.)
    rounded = nt.nodes.new("ShaderNodeBevel")
    rounded.samples = 8
    rounded.inputs["Radius"].default_value = EDGE_WORN
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(rounded.outputs["Normal"], dot.inputs[0])
    nt.links.new(geometry.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.998
    edge.inputs["From Max"].default_value = 0.88
    edge.clamp = True
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    soft = nt.nodes.new("ShaderNodeBevel")
    soft.samples = 8
    soft.inputs["Radius"].default_value = EDGE_ROUND
    nt.links.new(soft.outputs["Normal"], bsdf.inputs["Normal"])
    for obj in meshes:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
        obj.data.polygons.foreach_set("material_index", [0] * len(obj.data.polygons))
    maps = {}
    plan = (("place", geometry.outputs["Position"], 1), ("facing", geometry.outputs["Normal"], 1),
            ("tag", tag.outputs["Color"], 1),
            ("texels", density.outputs["Fac"], 1), ("edge", edge.outputs[0], 1),
            ("shade", ao.outputs["AO"], 1), ("normal", None, 2))
    for kind, socket, samples in plan:
        image = bpy.data.images.new(f"{name}_{kind}", BIG, BIG, alpha=True, float_buffer=True)
        image.colorspace_settings.name = "Non-Color"
        image.pixels.foreach_set(np.zeros(BIG * BIG * 4, np.float32))
        target.image = image
        scene.cycles.samples = samples
        if socket is not None:
            nt.links.new(socket, emit.inputs["Color"])
            nt.links.new(emit.outputs[0], out.inputs["Surface"])
        else:
            nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
        for obj in meshes:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            for other in meshes:
                other.hide_render = _bake_hidden(obj, other)
            if socket is not None:
                bpy.ops.object.bake(type="EMIT", margin=0)
            else:
                bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=0)
        data = np.empty(BIG * BIG * 4, np.float32)
        image.pixels.foreach_get(data)
        maps[kind] = data.reshape(BIG, BIG, 4)[::-1].copy()
        bpy.data.images.remove(image)
        print("BAKE", name, kind, flush=True)
    for obj in meshes:
        obj.hide_render = False
    maps["texels"] = maps["texels"][:, :, 0] * 1000.0
    return maps


def dress(meshes, name, maps, spec):
    """칠한 그림 세 장으로 재질을 만들어 모든 부품에 입힌다."""
    pictures = gun_paint.paint(maps, spec, OUTPUT)
    images = {}
    for mode, picture in pictures.items():
        image = bpy.data.images.new(f"{name}_{mode}", OUTPUT, OUTPUT, alpha=False)
        image.colorspace_settings.name = "sRGB" if mode == "albedo" else "Non-Color"
        pixels = np.ones((OUTPUT, OUTPUT, 4), np.float32)
        pixels[:, :, :3] = picture[::-1].astype(np.float32) / 255.0
        image.pixels.foreach_set(pixels.ravel())
        image.pack()
        images[mode] = image
    final = bpy.data.materials.new(name)
    final.use_nodes = True
    nt = final.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    albedo = nt.nodes.new("ShaderNodeTexImage")
    albedo.image = images["albedo"]
    orm = nt.nodes.new("ShaderNodeTexImage")
    orm.image = images["orm"]
    split = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(albedo.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(orm.outputs["Color"], split.inputs[0])
    nt.links.new(split.outputs[1], bsdf.inputs["Roughness"])
    nt.links.new(split.outputs[2], bsdf.inputs["Metallic"])
    normal_image = nt.nodes.new("ShaderNodeTexImage")
    normal_image.image = images["normal"]
    normal_map = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(normal_image.outputs["Color"], normal_map.inputs["Color"])
    nt.links.new(normal_map.outputs["Normal"], bsdf.inputs["Normal"])
    for obj in meshes:
        obj.data.materials.clear()
        obj.data.materials.append(final)
        obj.data.polygons.foreach_set("material_index", [0] * len(obj.data.polygons))


def triangles(root):
    total = 0
    for obj in root.children:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            total += len(obj.data.loop_triangles)
    return total


def slim(root, limit=24000):
    """삼각형이 한도를 넘으면 가장 큰 부품에서 티 나지 않는 변(구멍을 뚫으며 생긴 납작한 조각)부터 합친다."""
    over = triangles(root) - limit
    if over <= 0:
        return
    body = max((o for o in root.children if o.type == "MESH"), key=lambda o: len(o.data.loop_triangles))
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    less = body.modifiers.new("less", "DECIMATE")
    less.ratio = 1.0 - (over + 60) / len(body.data.loop_triangles)
    bpy.ops.object.modifier_apply(modifier=less.name)
    weigh = body.modifiers.new("weighted", "WEIGHTED_NORMAL")
    weigh.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=weigh.name)
    print("SLIM", root.name, over, "->", triangles(root))


def icon(root, path):
    """무기 선택 화면용 옆모습: 오른쪽 옆면을 직교 카메라로, 배경은 투명하게."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 512
    scene.render.resolution_y = 224
    scene.render.film_transparent = True
    scene.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("icon_world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.6, 0.62, 0.66, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
    scene.world = world
    pts = [o.matrix_world @ Vector(c) for o in shown(root) for c in o.bound_box]
    lo = Vector((min(p[i] for p in pts) for i in range(3)))
    hi = Vector((max(p[i] for p in pts) for i in range(3)))
    center = (lo + hi) / 2
    cam_data = bpy.data.cameras.new("icon_cam")
    cam_data.type = "ORTHO"
    # 총마다 그림을 꽉 채운다(가로 길이와 세로 높이 중 더 빡빡한 쪽에 맞춘다).
    aspect = scene.render.resolution_x / scene.render.resolution_y
    cam_data.ortho_scale = max(hi.y - lo.y, (hi.z - lo.z) * aspect) * 1.08
    cam = bpy.data.objects.new("icon_cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = center + Vector((1.0, 0.0, 0.0))
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    for rot, energy in (((40, 0, 80), 3.5), ((70, 0, -100), 1.2)):
        light = bpy.data.objects.new("icon_sun", bpy.data.lights.new("icon_sun", "SUN"))
        light.data.energy = energy
        light.rotation_euler = tuple(math.radians(r) for r in rot)
        scene.collection.objects.link(light)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def preview(root, path):
    """확인용 렌더 세 장: 오른쪽 앞 3/4, 플레이어 눈높이(왼쪽 뒤 위), 리시버 오른쪽 가까이."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.cycles.device = "CPU"
    scene.render.resolution_x = 1200
    scene.render.resolution_y = 620
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.45, 0.5, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scene.world = world
    pts = [o.matrix_world @ Vector(c) for o in shown(root) for c in o.bound_box]
    lo = Vector((min(p[i] for p in pts) for i in range(3)))
    hi = Vector((max(p[i] for p in pts) for i in range(3)))
    center = (lo + hi) / 2
    size = (hi - lo).length
    cam_data = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for rot, energy in (((50, 0, 100), 4.0), ((60, 0, -60), 1.5)):
        light = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        light.data.energy = energy
        light.rotation_euler = tuple(math.radians(r) for r in rot)
        scene.collection.objects.link(light)
    shots = [
        ("", 85, center + Vector((1.0, 0.35, 0.3)).normalized() * size * 2.1, center),
        ("_eye", 40, Vector((-0.09, lo.y - 0.12, 0.13)), Vector((0.02, center.y + 0.1, 0.0))),
        ("_close", 60, Vector((0.32, -0.02, 0.06)), Vector((0.0, 0.03, -0.01))),
    ]
    for suffix, lens, where, target in shots:
        cam_data.lens = lens
        cam.location = where
        cam.rotation_euler = (target - where).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = path.replace(".png", suffix + ".png")
        bpy.ops.render.render(write_still=True)
