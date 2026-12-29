extends RefCounted
## 공습하는 제트기의 모습 하나(그리기 호출 둘: 동체와 배기 불꽃). 동체는 단면을 이어 붙이고 날개는 두께가 있는
## 판이다. 앞이 -Z, 길이 약 15 m. 빠르게 지나가므로 옆모습과 그늘만 또렷하면 된다.

## 동체의 단면: [앞뒤 자리, 가운데 높이, 절반 너비, 절반 높이, 네모난 정도(1 둥글다, 3 네모지다)].
const BODY := [
	[-7.6, -0.10, 0.02, 0.02, 1.0], [-6.6, -0.05, 0.24, 0.22, 1.0], [-5.2, 0.02, 0.46, 0.42, 1.0],
	[-3.9, 0.08, 0.58, 0.55, 1.2], [-2.9, 0.06, 0.98, 0.58, 2.2], [-1.0, 0.0, 1.28, 0.62, 3.0],
	[2.0, 0.0, 1.30, 0.60, 3.0], [4.6, 0.02, 1.12, 0.52, 2.6], [6.0, 0.02, 1.02, 0.46, 2.4],
	[6.05, 0.02, 0.86, 0.36, 2.0],
]
const CANOPY := [
	[-5.3, 0.36, 0.05, 0.03, 1.0], [-4.6, 0.52, 0.30, 0.28, 1.0], [-3.7, 0.58, 0.34, 0.36, 1.0],
	[-2.6, 0.52, 0.30, 0.24, 1.0], [-1.4, 0.48, 0.10, 0.10, 1.0],
]
## 날개와 꼬리: [뿌리 앞, 뿌리 뒤, 끝 앞, 끝 뒤] 자리와 뿌리의 두께(m).
const PLATES := [
	[Vector3(1.0, 0.05, -1.6), Vector3(1.0, 0.05, 3.6),
		Vector3(4.9, -0.05, 1.7), Vector3(4.9, -0.05, 3.1), 0.20],
	[Vector3(0.9, 0.0, 4.2), Vector3(0.9, 0.0, 6.3),
		Vector3(3.0, -0.1, 5.9), Vector3(3.0, -0.1, 7.0), 0.12],
	[Vector3(0.75, 0.4, 3.2), Vector3(0.75, 0.4, 5.6),
		Vector3(1.35, 2.5, 5.0), Vector3(1.35, 2.5, 6.0), 0.10],
	[Vector3(0.5, 0.1, -4.2), Vector3(0.9, 0.05, -1.6),
		Vector3(1.15, 0.05, -2.1), Vector3(1.3, 0.05, -1.5), 0.08],
]
const SIDES := 14
const PAINT := Color(0.34, 0.37, 0.40)
const BELLY := Color(0.46, 0.49, 0.52)
const GLASS := Color(0.05, 0.06, 0.07)

static var _mesh: ArrayMesh
static var _paint: StandardMaterial3D
static var _burner: StandardMaterial3D


static func build() -> Node3D:
	if _mesh == null:
		_make()
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _mesh
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	return root


static func _make() -> void:
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.metallic = 0.25
	_paint.roughness = 0.5
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_burner = StandardMaterial3D.new()
	_burner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_burner.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_burner.cull_mode = BaseMaterial3D.CULL_DISABLED
	_burner.vertex_color_use_as_albedo = true
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(tool, BODY, PAINT, BELLY)
	_loft(tool, CANOPY, GLASS, GLASS)
	for plate: Array in PLATES:
		for side: float in [-1.0, 1.0]:
			_plate(tool, plate, side)
	tool.generate_normals()
	tool.set_material(_paint)
	_mesh = tool.commit()
	# 두 배기구에서 뒤로 뻗는 불꽃.
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-0.45, 0.45]:
		for turn in 6:
			var at := Vector3(side, 0.02, 6.05)
			var out := Vector3.RIGHT.rotated(Vector3.BACK, turn * PI / 6.0) * 0.34
			for corner: Array in [[out, 1.0], [-out, 1.0], [Vector3.BACK * 3.6, 0.0]]:
				tool.set_color(Color(0.42, 0.24, 0.12) * float(corner[1]))
				tool.add_vertex(at + (corner[0] as Vector3))
	tool.set_material(_burner)
	tool.commit(_mesh)


static func _loft(tool: SurfaceTool, rows: Array, top: Color, under: Color) -> void:
	tool.set_smooth_group(0)
	for index in rows.size() - 1:
		for side in SIDES:
			for corner: Vector2i in [
				Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)
			]:
				var row: Array = rows[index + corner.x]
				var turn := TAU * (side + corner.y) / SIDES
				var flat := Vector2(cos(turn), sin(turn))
				var bend := 1.0 / float(row[4])
				var spot := Vector2(
					signf(flat.x) * pow(absf(flat.x), bend), signf(flat.y) * pow(absf(flat.y), bend))
				tool.set_color(top if flat.y > -0.1 else under)
				tool.add_vertex(Vector3(
					spot.x * float(row[2]), float(row[1]) + spot.y * float(row[3]), row[0]))


## 가운데가 두껍고 앞뒤 끝이 얇은 판. side는 왼쪽(-1)이나 오른쪽(1).
static func _plate(tool: SurfaceTool, plate: Array, side: float) -> void:
	tool.set_smooth_group(-1)
	var turned: Array[Vector3] = []
	for corner in 4:
		var at: Vector3 = plate[corner]
		turned.append(Vector3(at.x * side, at.y, at.z))
	var across := (turned[2] - turned[0]).cross(turned[1] - turned[0]).normalized()
	var root := turned[0].lerp(turned[1], 0.4)
	var tip := turned[2].lerp(turned[3], 0.4)
	for face: float in [-1.0, 1.0]:
		var thick := across * face * float(plate[4]) * 0.5
		tool.set_color(PAINT if thick.y > 0.0 or absf(across.y) < 0.5 else BELLY)
		for quad: Array in [
			[turned[0], turned[2], tip + thick * 0.4, root + thick],
			[root + thick, tip + thick * 0.4, turned[3], turned[1]],
		]:
			for corner: int in [0, 1, 2, 0, 2, 3]:
				tool.add_vertex(quad[corner])
