"""총기 모델링 공구: 부품(돌출, 단면 돌출, 회전체, 구멍 뚫기), 재질, 텍스처 굽기, 아이콘/미리보기.

총마다 guns/<이름>.py의 build()가 이 공구로 부품을 쌓고, build_weapons.py가 굽고 내보낸다.
좌표: 총구가 +Y, 위가 +Z, 폭이 X (GLB로 내보내면 Godot에서 총구가 -Z, 위가 +Y).
원점은 방아쇠 위 총열 축 근처. 부품은 몸통(body), 탄창(mag), 움직이는 부품(action)으로 나눈다.

표면은 총 한 자루당 텍스처 세 장으로 굽는다: 색, AO·러프니스·메탈릭, 노멀.
노멀 맵에는 모든 모서리를 1~2 mm 둥글린 결(Bevel 셰이더)과 재질마다 다른 잔결
(폴리머 오돌토돌함, 손잡이 점각, 금속 도장 결, 너링)을 담는다. 1인칭에서 가까이 볼 때
모서리가 빛을 받아 반짝이고 면이 밋밋하지 않게 하는 것이 목적이다.
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

MATERIALS = {
    "metal": ((0.15, 0.155, 0.165), 0.45, 0.4),
    "steel": ((0.34, 0.35, 0.37), 0.7, 0.3),
    "polymer": ((0.065, 0.067, 0.07), 0.0, 0.55),
    "rubber": ((0.02, 0.02, 0.02), 0.0, 0.9),
    "olive": ((0.16, 0.19, 0.11), 0.0, 0.7),
    "tan": ((0.42, 0.34, 0.22), 0.0, 0.7),
    "glass": ((0.02, 0.05, 0.08), 0.6, 0.08),
    "brass": ((0.75, 0.55, 0.2), 1.0, 0.3),
    # 탄두의 구리(경기관총 탄띠).
    "copper": ((0.62, 0.3, 0.17), 1.0, 0.35),
    # 손잡이·앞손잡이의 점각(스티플링) 폴리머와 노브·장전 손잡이의 너링 강철.
    "grip": ((0.06, 0.062, 0.065), 0.0, 0.7),
    "knurl": ((0.3, 0.31, 0.33), 0.7, 0.4),
    # 산탄 탄피의 빨간 플라스틱.
    "shell": ((0.32, 0.035, 0.03), 0.0, 0.45),
    # 소음기의 무광 세라코트 도장.
    "can": ((0.075, 0.077, 0.08), 0.3, 0.72),
    # 조준경 몸통의 아노다이징 알루미늄(덮개 테가 얇아 모서리 마모를 약하게 한다).
    "optic": ((0.1, 0.104, 0.11), 0.5, 0.5),
    # 리볼버 손잡이의 호두나무.
    "wood": ((0.2, 0.085, 0.036), 0.0, 0.42),
    # 가늠쇠 끝에 찍은 흰 점(어두운 벽 앞에서도 끝이 보인다).
    "mark": ((0.86, 0.85, 0.76), 0.0, 0.6),
}


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    color, metallic, rough = MATERIALS[name]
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

    def screw(self, y, z, x, radius=0.0028, axis="x", mat="steel", group="body", slot=True):
        """옆면의 나사·핀 머리(돔). x는 면의 위치(+면 바깥쪽으로 솟는다). 홈은 노멀 맵 대신 작은 홈 상자."""
        out = 1.0 if x >= 0 else -1.0
        pts = [(0.0, radius), (0.0007, radius), (0.0013, radius * 0.75), (0.0017, 0.0)]
        if axis == "x":
            head = self.lathe([(x + out * p, r) for p, r in pts], mat, group, seg=12, axis="x",
                              center=(0.0, y, z))
        else:
            head = self.lathe([(z + p, r) for p, r in pts], mat, group, seg=12, axis="y",
                              center=(x, y, 0.0))
        if slot and axis == "x":
            cutter = self.cutter_box(y - radius, y + radius, z - 0.00035, z + 0.00035,
                                     x + out * 0.0011, x + out * 0.003)
            self.cut(head, [cutter])
        return head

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
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((x0 if v.co.x < 0 else x1, y0 if v.co.y < 0 else y1,
                           z0 if v.co.z < 0 else z1))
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

    def rail(self, y0, y1, z, width=0.021, mat="metal", group="body"):
        """피카티니 레일: 비스듬한 옆면의 바닥(단면 돌출) 위에 이빨을 10 mm 간격으로 늘어놓는다.
        윗면은 z + 0.0085."""
        half = width / 2
        self.prism(y0, y1, [(-half * 0.7, z), (half * 0.7, z), (half * 0.7, z + 0.0015),
                            (half, z + 0.003), (half * 0.86, z + 0.0045),
                            (-half * 0.86, z + 0.0045), (-half, z + 0.003),
                            (-half * 0.7, z + 0.0015)], mat, group, bevel=0.0)
        y = y0 + 0.003
        while y + 0.0055 < y1:
            self.prism(y, y + 0.0048, [(-half, z + 0.0045), (half, z + 0.0045),
                                        (half * 0.93, z + 0.0085), (-half * 0.93, z + 0.0085)],
                       mat, group, bevel=0.0006, segments=1)
            y += 0.01

    def build(self):
        result = {}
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
                angle = math.radians(60 if obj["smooth"] else 32)
                bpy.ops.object.shade_smooth_by_angle(angle=angle)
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
        bpy.context.scene.collection.objects.link(root)
        for obj in result.values():
            obj.parent = root
        muzzle = bpy.data.objects.new("muzzle", None)
        muzzle.location = self.muzzle
        muzzle.parent = root
        bpy.context.scene.collection.objects.link(muzzle)
        return root


## 1인칭에서 가까이 보이므로 2K. 게임은 1K나 512로 줄여 읽으므로(.import의 size_limit) SIZE=1024로 구워도
## 화면은 같고 네 배 빠르다. 웹 묶음 크기는 build_site가 재는 WEBSIZE로 확인한다.
TEXTURE_SIZE = int(os.environ.get("SIZE", "2048"))
## 작게 구우면 줄이면서 고르게 섞일 화소가 없으므로 표본을 늘린다.
SAMPLES = 8 if TEXTURE_SIZE >= 2048 else 14
## 재질별 마모 색: 금속은 밝은 쇠가 드러나고, 폴리머·고무는 허옇게 닳는다.
WEAR = {
    "metal": ((0.55, 0.55, 0.56), 1.0), "steel": ((0.7, 0.7, 0.72), 0.6),
    "polymer": ((0.2, 0.2, 0.2), 0.7), "rubber": ((0.12, 0.12, 0.12), 0.4),
    "olive": ((0.35, 0.36, 0.3), 0.8), "tan": ((0.6, 0.55, 0.45), 0.8),
    "glass": ((0.02, 0.05, 0.08), 0.0), "brass": ((0.9, 0.75, 0.4), 0.5),
    "copper": ((0.8, 0.5, 0.35), 0.4),
    "grip": ((0.17, 0.17, 0.17), 0.6), "knurl": ((0.75, 0.75, 0.77), 0.7),
    "shell": ((0.5, 0.2, 0.18), 0.5), "can": ((0.42, 0.42, 0.43), 0.8),
    "optic": ((0.5, 0.5, 0.52), 0.3), "mark": ((0.86, 0.85, 0.76), 0.0),
    "wood": ((0.36, 0.2, 0.1), 0.5),
}
## 노멀 맵 잔결: [무늬, 크기(1 m당 반복), 세기]. 무늬는 noise(오돌토돌), stipple(점각),
## brushed(한 방향 결), knurl(마름모 너링), none.
MICRO = {
    "metal": ("noise", 1400.0, 0.015), "steel": ("brushed", 600.0, 0.03),
    "polymer": ("noise", 900.0, 0.09), "rubber": ("noise", 350.0, 0.12),
    "olive": ("noise", 900.0, 0.09), "tan": ("noise", 900.0, 0.09),
    "glass": ("none", 1.0, 0.0), "brass": ("none", 1.0, 0.0),
    "copper": ("none", 1.0, 0.0),
    "grip": ("stipple", 650.0, 0.45), "knurl": ("knurl", 900.0, 0.5),
    "shell": ("noise", 500.0, 0.05), "can": ("noise", 1100.0, 0.06),
    "optic": ("noise", 1600.0, 0.012), "mark": ("none", 1.0, 0.0),
    "wood": ("brushed", 260.0, 0.1),
}
## 확장 탄창처럼 늘 보이지는 않는 그룹. 다른 부품에 그늘을 드리우지 않고 미리보기와 아이콘에서 빠진다.
SPARE = ("mag_ext", "loader")
## 노멀 맵에서 모서리를 둥글리는 반지름(m).
EDGE_ROUND = 0.0013


def bake_material(name, mode, image):
    """구울 값을 그대로 내보내는(emission) 재질. mode는 albedo 또는 orm."""
    color, metallic, rough = MATERIALS[name]
    wear_color, wear_amount = WEAR[name]
    mat = bpy.data.materials.new(f"bake_{mode}_{name}")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(emit.outputs[0], out.inputs[0])

    # 모서리 찾기: 둥글린 노멀(Bevel)과 실제 노멀이 어긋나는 곳이 모서리다.
    # (Pointiness는 정점 기준이라 면이 큰 로우폴리에서는 면 전체가 모서리로 잡힌다.)
    geometry = nt.nodes.new("ShaderNodeNewGeometry")
    rounded = nt.nodes.new("ShaderNodeBevel")
    rounded.samples = 8
    rounded.inputs["Radius"].default_value = 0.004
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(rounded.outputs["Normal"], dot.inputs[0])
    nt.links.new(geometry.outputs["Normal"], dot.inputs[1])
    edge = nt.nodes.new("ShaderNodeMapRange")
    edge.inputs["From Min"].default_value = 0.995
    edge.inputs["From Max"].default_value = 0.9
    edge.clamp = True
    nt.links.new(dot.outputs["Value"], edge.inputs["Value"])
    scratch = nt.nodes.new("ShaderNodeTexNoise")
    scratch.inputs["Scale"].default_value = 140.0
    scratch.inputs["Detail"].default_value = 6.0
    breakup = nt.nodes.new("ShaderNodeValToRGB")
    breakup.color_ramp.elements[0].position = 0.42
    breakup.color_ramp.elements[1].position = 0.62
    nt.links.new(scratch.outputs["Fac"], breakup.inputs[0])
    wear = nt.nodes.new("ShaderNodeMath")
    wear.operation = "MULTIPLY"
    nt.links.new(edge.outputs[0], wear.inputs[0])
    nt.links.new(breakup.outputs[0], wear.inputs[1])
    wear_scaled = nt.nodes.new("ShaderNodeMath")
    wear_scaled.operation = "MULTIPLY"
    wear_scaled.inputs[1].default_value = wear_amount
    nt.links.new(wear.outputs[0], wear_scaled.inputs[0])

    blotch = nt.nodes.new("ShaderNodeTexNoise")
    blotch.inputs["Scale"].default_value = 18.0
    blotch.inputs["Detail"].default_value = 4.0
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.025
    ao.samples = 16

    if mode == "albedo":
        tone = nt.nodes.new("ShaderNodeMapRange")
        tone.inputs["To Min"].default_value = 0.78
        tone.inputs["To Max"].default_value = 1.22
        nt.links.new(blotch.outputs["Fac"], tone.inputs["Value"])
        base = nt.nodes.new("ShaderNodeMixRGB")
        base.blend_type = "MULTIPLY"
        base.inputs[0].default_value = 1.0
        base.inputs[1].default_value = (*color, 1.0)
        nt.links.new(tone.outputs[0], base.inputs[2])
        worn = nt.nodes.new("ShaderNodeMixRGB")
        worn.inputs[2].default_value = (*wear_color, 1.0)
        nt.links.new(wear_scaled.outputs[0], worn.inputs[0])
        nt.links.new(base.outputs[0], worn.inputs[1])
        shade = nt.nodes.new("ShaderNodeMapRange")
        shade.inputs["To Min"].default_value = 0.45
        nt.links.new(ao.outputs["AO"], shade.inputs["Value"])
        final = nt.nodes.new("ShaderNodeMixRGB")
        final.blend_type = "MULTIPLY"
        final.inputs[0].default_value = 1.0
        nt.links.new(worn.outputs[0], final.inputs[1])
        nt.links.new(shade.outputs[0], final.inputs[2])
        nt.links.new(final.outputs[0], emit.inputs["Color"])
    else:
        # R: AO, G: 러프니스(마모된 곳은 매끈하게, 얼룩으로 조금 흔든다), B: 메탈릭
        rough_var = nt.nodes.new("ShaderNodeMapRange")
        rough_var.inputs["To Min"].default_value = max(rough - 0.12, 0.05)
        rough_var.inputs["To Max"].default_value = min(rough + 0.15, 1.0)
        nt.links.new(blotch.outputs["Fac"], rough_var.inputs["Value"])
        rough_worn = nt.nodes.new("ShaderNodeMixRGB")
        rough_worn.inputs[2].default_value = (0.3, 0.3, 0.3, 1.0)
        nt.links.new(wear_scaled.outputs[0], rough_worn.inputs[0])
        nt.links.new(rough_var.outputs[0], rough_worn.inputs[1])
        metal_worn = nt.nodes.new("ShaderNodeMixRGB")
        metal_worn.inputs[1].default_value = (metallic,) * 3 + (1.0,)
        target = 1.0 if name in ("metal", "steel", "brass", "copper") else metallic
        metal_worn.inputs[2].default_value = (target,) * 3 + (1.0,)
        nt.links.new(wear_scaled.outputs[0], metal_worn.inputs[0])
        combine = nt.nodes.new("ShaderNodeCombineColor")
        nt.links.new(ao.outputs["AO"], combine.inputs[0])
        nt.links.new(rough_worn.outputs[0], combine.inputs[1])
        nt.links.new(metal_worn.outputs[0], combine.inputs[2])
        nt.links.new(combine.outputs[0], emit.inputs["Color"])

    target_node = nt.nodes.new("ShaderNodeTexImage")
    target_node.image = image
    nt.nodes.active = target_node
    return mat


def normal_material(name):
    """모서리를 둥글린 노멀(Bevel)에 재질별 잔결(Bump)을 얹은 재질. NORMAL로 구운다."""
    kind, scale, strength = MICRO[name]
    mat = bpy.data.materials.new(f"bake_normal_{name}")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    rounded = nt.nodes.new("ShaderNodeBevel")
    rounded.samples = 24
    rounded.inputs["Radius"].default_value = EDGE_ROUND
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    bump.inputs["Distance"].default_value = 0.0004
    nt.links.new(rounded.outputs["Normal"], bump.inputs["Normal"])
    coords = nt.nodes.new("ShaderNodeTexCoord")
    height = None
    if kind in ("noise", "brushed"):
        mapping = nt.nodes.new("ShaderNodeMapping")
        if kind == "brushed":
            mapping.inputs["Scale"].default_value = (scale, scale * 0.04, scale)
        else:
            mapping.inputs["Scale"].default_value = (scale, scale, scale)
        nt.links.new(coords.outputs["Object"], mapping.inputs["Vector"])
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Detail"].default_value = 3.0
        nt.links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
        height = noise.outputs["Fac"]
    elif kind == "stipple":
        voronoi = nt.nodes.new("ShaderNodeTexVoronoi")
        voronoi.feature = "F1"
        voronoi.inputs["Scale"].default_value = scale
        voronoi.inputs["Randomness"].default_value = 0.9
        nt.links.new(coords.outputs["Object"], voronoi.inputs["Vector"])
        height = voronoi.outputs["Distance"]
    elif kind == "knurl":
        # 두 방향 사선 물결을 곱해 마름모 돌기를 만든다.
        waves = []
        for angle in (45.0, -45.0):
            mapping = nt.nodes.new("ShaderNodeMapping")
            mapping.inputs["Rotation"].default_value = (0.0, 0.0, math.radians(angle))
            nt.links.new(coords.outputs["Object"], mapping.inputs["Vector"])
            wave = nt.nodes.new("ShaderNodeTexWave")
            wave.wave_profile = "TRI"
            wave.inputs["Scale"].default_value = scale
            nt.links.new(mapping.outputs["Vector"], wave.inputs["Vector"])
            waves.append(wave)
        product = nt.nodes.new("ShaderNodeMath")
        product.operation = "MULTIPLY"
        nt.links.new(waves[0].outputs["Color"], product.inputs[0])
        nt.links.new(waves[1].outputs["Color"], product.inputs[1])
        height = product.outputs["Value"]
    if height is not None:
        nt.links.new(height, bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    else:
        nt.links.new(rounded.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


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


def texture(root, name):
    """부품 전체를 한 UV에 펼치고 절차적 재질을 텍스처로 구운 뒤, 구운 재질 하나로 바꾼다."""
    meshes = [o for o in root.children if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.003)
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.render.bake.margin = max(TEXTURE_SIZE // 256, 4)
    scene.render.bake.use_selected_to_active = False
    scene.render.bake.use_clear = False
    images = {}
    originals = {obj: [slot.material.name for slot in obj.material_slots] for obj in meshes}
    for mode in ("albedo", "orm", "normal"):
        image = bpy.data.images.new(f"{name}_{mode}", TEXTURE_SIZE, TEXTURE_SIZE, alpha=False)
        image.colorspace_settings.name = "sRGB" if mode == "albedo" else "Non-Color"
        if mode == "normal":
            image.generated_color = (0.5, 0.5, 1.0, 1.0)
        images[mode] = image
        made = {}
        for obj in meshes:
            for index, original in enumerate(originals[obj]):
                if original not in made:
                    if mode == "normal":
                        made[original] = normal_material(original)
                        target = made[original].node_tree.nodes.new("ShaderNodeTexImage")
                        target.image = image
                        made[original].node_tree.nodes.active = target
                    else:
                        made[original] = bake_material(original, mode, image)
                obj.material_slots[index].material = made[original]
        for obj in meshes:
            bpy.ops.object.select_all(action="DESELECT")
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            for other in meshes:
                other.hide_render = _bake_hidden(obj, other)
            if mode == "normal":
                # 둥근 모서리 노멀은 표본마다 흔들리므로 표본을 늘려 고르게 한다.
                scene.cycles.samples = SAMPLES * 2
                bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
                scene.cycles.samples = SAMPLES
            else:
                bpy.ops.object.bake(type="EMIT")
        for obj in meshes:
            obj.hide_render = False
        image.pack()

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
        for poly in obj.data.polygons:
            poly.material_index = 0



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
