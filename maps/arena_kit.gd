extends RefCounted
## 경기장 부품: 충돌 상자, 원기둥, 계단과 비탈, 난간, 보이지 않는 막이, 벽 글자, 진영 색 띠.
## 충돌과 모양을 함께 만든다. 배치 목록은 arena_base.gd가 갖고 있고, 여기는 하나씩 짓는 일만 한다.
##
## 사람이 지나는 곳의 치수(player.gd, move_math.gd와 맞춘 값):
## - 넘을 수 있는 턱 1.5 m까지, 앉으면 가려지는 엄폐물 1.0~1.2 m, 서도 가려지는 벽 2.2 m부터
## - 문 2.4 x 2.4 m, 계단 경사 33도까지(달려 내려가도 발이 뜨지 않는다), 갑판 아래 머리 공간 2.4 m부터

const Settings := preload("res://game/core/settings.gd")
const Dressing := preload("res://maps/dressing.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const MapLook := preload("res://game/world/map_look.gd")
const Turned := preload("res://maps/turned.gd")
const FONT := preload("res://game/ui/fonts/Anton-Regular.ttf")
## 충돌층: 구조물(사람, 총알, 시야가 모두 막힌다)과 사람 막이(사람만 막는다).
const WORLD_LAYER := 1
const CLIP_LAYER := 8
const RAIL_HEIGHT := 0.95
const RAIL_GAP := 1.6
const RAIL_COLOR := Color(0.58, 0.48, 0.24)
const STEP_RISE := 0.2
const BAND_HEIGHT := 0.55
## 미니맵과 시야 계산용으로 비탈을 나누는 조각 수.
const RAMP_SLICES := 5
const SHADOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// UV2는 사각형 안쪽(물체 발자국)이 차지하는 비율(가로, 세로).
uniform float strength = 0.5;
varying flat vec2 inner;
void vertex() {
	inner = UV2;
}
void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	vec2 d = max(p - inner, vec2(0.0)) / max(vec2(1.0) - inner, vec2(0.001));
	float fall = 1.0 - clamp(length(d), 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = fall * fall * strength;
}
"""

static var _materials := {}


## 모양 없는 상자 충돌. yaw는 비스듬히 놓는 각도(도).
static func add_solid(parent: Node3D, center: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return _add_body(parent, center, shape, WORLD_LAYER, yaw)


## 사람만 막는 보이지 않는 상자(총알, 수류탄, 시야는 지나간다).
static func add_clip(parent: Node3D, center: Vector3, size: Vector3, yaw := 0.0) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return _add_body(parent, center, shape, CLIP_LAYER, yaw)


static func add_round_solid(
	parent: Node3D, center: Vector3, radius: float, height: float
) -> StaticBody3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	return _add_body(parent, center, shape, WORLD_LAYER)


## 박공지붕의 충돌(Dressing.add_gable_roof와 같은 자리와 크기를 준다).
static func add_gable_solid(
	parent: Node3D, top: Vector3, footprint: Vector2, height: float
) -> StaticBody3D:
	var half := Vector3(footprint.x * 0.5, 0.0, footprint.y * 0.5)
	var points := PackedVector3Array()
	for x: float in [-half.x, half.x]:
		for z: float in [-half.z, half.z]:
			points.append(Vector3(x, 0.0, z))
	if footprint.x >= footprint.y:
		points.append_array([Vector3(-half.x, height, 0.0), Vector3(half.x, height, 0.0)])
	else:
		points.append_array([Vector3(0.0, height, -half.z), Vector3(0.0, height, half.z)])
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return _add_body(parent, top, shape, WORLD_LAYER)


## 계단("steps") 또는 비탈("slope"). low와 high는 양 끝 가운데의 발 높이, 충돌은 쐐기 하나다.
## 돌려주는 값은 배치 목록에 넣을 상자들(비탈을 토막 낸 것, 종류는 "ramp").
static func add_ramp(
	parent: Node3D, low: Vector3, high: Vector3, width: float, material: Material, style: String
) -> Array:
	var run := Vector3(high.x - low.x, 0.0, high.z - low.z)
	var along := run.normalized()
	var side := Vector3(-along.z, 0.0, along.x) * width * 0.5
	var foot := Vector3(high.x, low.y, high.z)
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		low - side, low + side, high - side, high + side, foot - side, foot + side,
	])
	_add_body(parent, Vector3.ZERO, shape, WORLD_LAYER)
	var count := RAMP_SLICES
	var boxes: Array = []
	var rise := high.y - low.y
	if style == "steps":
		count = maxi(roundi(rise / STEP_RISE), 1)
		for step in count:
			boxes.append(_slice(low, run, along, width, rise, step, count))
		add_box_batch(parent, boxes, material)
	elif material != null:
		_add_wedge(parent, low, high, foot, side, material)
	var slices: Array = []
	for step in RAMP_SLICES:
		slices.append(_slice(low, run, along, width, rise, step, RAMP_SLICES) + ["ramp"])
	return slices


## 비탈을 count토막 낸 것 중 step번째 상자 [중심, 크기]. 윗면이 그 토막의 가운데 높이다.
static func _slice(
	low: Vector3, run: Vector3, along: Vector3, width: float, rise: float, step: int, count: int
) -> Array:
	var depth := run.length() / count
	var top := rise * (step + 0.5) / count
	var center := low + run * ((step + 0.5) / count) + Vector3.UP * top * 0.5
	var size := Vector3(depth, top, width) if absf(along.x) > 0.5 else Vector3(width, top, depth)
	return [center, size]


static func _add_wedge(
	parent: Node3D, low: Vector3, high: Vector3, foot: Vector3, side: Vector3, material: Material
) -> void:
	var a := low - side
	var b := low + side
	var c := high + side
	var d := high - side
	var e := foot - side
	var f := foot + side
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for triangle: Array in [[a, c, b], [a, d, c], [b, c, f], [a, e, d], [e, f, c], [e, c, d]]:
		var first: Vector3 = triangle[0]
		var normal := (triangle[2] - first as Vector3).cross(triangle[1] - first)
		for corner: Vector3 in triangle:
			tool.set_normal(normal.normalized())
			tool.set_uv(Vector2(corner.x, corner.z))
			tool.add_vertex(corner)
	tool.generate_tangents()
	_add_mesh(parent, tool.commit(), material)


## 난간: 기둥과 가로대. 사람만 막는다.
static func add_rail(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var run := to - from
	var length := run.length()
	var along := run / length
	var center := (from + to) * 0.5
	var flat_x := absf(along.x) > 0.5
	var size := Vector3(length, RAIL_HEIGHT, 0.08) if flat_x else Vector3(0.08, RAIL_HEIGHT, length)
	add_clip(parent, center + Vector3.UP * RAIL_HEIGHT * 0.5, size)
	var boxes: Array = []
	for height: float in [RAIL_HEIGHT - 0.03, RAIL_HEIGHT * 0.52]:
		var bar := Vector3(length, 0.06, 0.06) if flat_x else Vector3(0.06, 0.06, length)
		boxes.append([center + Vector3.UP * height, bar])
	var posts := maxi(roundi(length / RAIL_GAP), 1)
	for index in posts + 1:
		var at := from + run * (float(index) / posts) + Vector3.UP * RAIL_HEIGHT * 0.5
		boxes.append([at, Vector3(0.06, RAIL_HEIGHT, 0.06)])
	add_box_batch(parent, boxes, Surfaces.flat(RAIL_COLOR, 0.55, 0.0))


## 벽에 붙인 색 판과 큰 글자. yaw는 글자가 바라보는 방향(도, 0이 +z).
static func add_sign(
	parent: Node3D, at: Vector3, yaw: float, text: String, height: float, color: Color
) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation_degrees.y = yaw
	parent.add_child(holder)
	var label := Label3D.new()
	label.font = FONT
	label.text = text
	label.font_size = 128
	label.pixel_size = height / 128.0
	label.outline_size = 0
	label.modulate = letter_color(color)
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.position = Vector3(0.0, 0.0, 0.05)
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(label)
	var width := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, 128).x
	var plate := Vector3(width * label.pixel_size + height * 0.5, height * 1.35, 0.06)
	add_box_batch(holder, [[Vector3.ZERO, plate]], side_material(color))


## 판 위의 글자색: 밝은 판(남쪽의 노랑)에는 검은 글자를 쓴다. 흰 글자는 1.2:1이라 멀리서 읽히지 않는다.
static func letter_color(plate: Color) -> Color:
	return Color(0.07, 0.07, 0.08) if plate.get_luminance() > 0.55 else Color(0.95, 0.94, 0.9)


## 진영 색 띠: 자기 쪽 뒷벽 전체와, 옆벽의 진영 쪽 구간(색으로 어느 쪽인지 안다).
static func add_side_band(
	parent: Node3D, size: Vector2, wall_height: float, side: float, color: Color
) -> void:
	var y := wall_height - BAND_HEIGHT * 0.5 - 0.15
	var depth := size.y * 0.5 - 6.0
	var boxes := [
		[Vector3(0.0, y, side * (size.y * 0.5 - 0.02)), Vector3(size.x, BAND_HEIGHT, 0.06)],
	]
	for wall: float in [-1.0, 1.0]:
		boxes.append([
			Vector3(wall * (size.x * 0.5 - 0.02), y, side * (6.0 + depth * 0.5)),
			Vector3(0.06, BAND_HEIGHT, depth),
		])
	add_box_batch(parent, boxes, side_material(color))


## 진영 색을 칠한 재질. 기둥, 문틀 같은 표시에도 같은 것을 쓴다.
static func side_material(color: Color) -> Material:
	return Surfaces.flat(color, 0.75, 0.0)


## 같은 재질의 상자들을 한 메시로 묶어 그린다. 각 항목은 [중심, 크기, (선택) 각도(도)].
## 상자 목록을 함께 달아 두면 game/world/map_look.gd가 모서리를 깎고 구역별로 다시 묶는다.
static func add_box_batch(parent: Node3D, boxes: Array, material: Material) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box: Array in boxes:
		var mesh := BoxMesh.new()
		mesh.size = box[1]
		tool.append_from(mesh, 0, Turned.place_of(box))
	var instance := _add_mesh(parent, tool.commit(), material)
	instance.set_meta(MapLook.BOXES_META, boxes)
	return instance


static func add_cylinder(
	parent: Node3D, base: Vector3, radius: float, height: float, material: Material
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	var instance := _add_mesh(parent, mesh, material)
	instance.position = base + Vector3.UP * height * 0.5
	return instance


## 반구 지붕(표지물의 꼭대기).
static func add_dome(
	parent: Node3D, base: Vector3, radius: float, material: Material
) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius
	mesh.is_hemisphere = true
	mesh.radial_segments = 24
	mesh.rings = 8
	var instance := _add_mesh(parent, mesh, material)
	instance.position = base
	return instance


## 바닥에 닿은 구조물들의 접지 그림자를 한 메시로 깐다. 각 항목은 [중심, 크기, (선택) 각도(도)].
static func add_contact_shadows(parent: Node3D, items: Array) -> void:
	var low := Settings.low_graphics()
	var margin := Dressing.LOW_CONTACT_MARGIN if low else Dressing.CONTACT_MARGIN
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for item: Array in items:
		var center: Vector3 = item[0]
		var size: Vector3 = item[1]
		if center.y - size.y * 0.5 > 0.05 or size.y < 0.15:
			continue
		var inner := Vector2(size.x, size.z)
		var outer := inner + Vector2.ONE * margin * 2.0
		var turn := Turned.basis_of(item)
		for corner: Vector2 in [
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
		]:
			var spot := (corner - Vector2.ONE * 0.5) * outer
			tool.set_uv(corner)
			tool.set_uv2(inner / outer)
			var at := center + turn * Vector3(spot.x, 0.0, spot.y)
			tool.add_vertex(Vector3(at.x, 0.012, at.z))
	if not _materials.has("shadow"):
		var shader := Shader.new()
		shader.code = SHADOW_SHADER
		_materials["shadow"] = ShaderMaterial.new()
		_materials["shadow"].shader = shader
	var material: ShaderMaterial = _materials["shadow"]
	material.set_shader_parameter("strength",
		Dressing.LOW_CONTACT_STRENGTH if low else Dressing.CONTACT_STRENGTH)
	var instance := _add_mesh(parent, tool.commit(), material)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.add_to_group(MapLook.CONTACT_GROUP)


static func _add_body(
	parent: Node3D, at: Vector3, shape: Shape3D, layer: int, yaw := 0.0
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = at
	body.rotation_degrees.y = yaw
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body


static func _add_mesh(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	parent.add_child(instance)
	return instance
