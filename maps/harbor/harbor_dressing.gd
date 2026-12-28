extends RefCounted
## Harbor 맵의 꾸밈(경기장 안의 계선주 말고는 충돌이 없다): 안벽의 노란 안전선과 물웅덩이, 경기장 밖의 부두 땅과
## 바다, 컨테이너 크레인, 정박한 화물선, 먼 곶의 방파제와 등대. 새 텍스처 없이 칠한 재질만 쓴다.

const Surfaces := preload("res://game/world/surfaces.gd")
const Dressing := preload("res://maps/dressing.gd")
## 경기장 벽 바깥의 부두 땅 끝(바다와 만나는 안벽)과 수면 높이.
const QUAY_EDGE := 48.0
const WATER_Y := -1.6
const LAND_LENGTH := 2400.0
const CRANE_RED := Color(0.62, 0.2, 0.11)
const CRANE_GREY := Color(0.72, 0.73, 0.74)
const IRON := Color(0.12, 0.13, 0.14)
## 화물선 갑판 위 컨테이너 색(녹, 파랑, 초록, 회색, 흰색, 주황).
const CARGO_COLORS := [
	Color(0.48, 0.2, 0.12), Color(0.15, 0.27, 0.48), Color(0.2, 0.36, 0.26),
	Color(0.45, 0.47, 0.49), Color(0.78, 0.78, 0.76), Color(0.72, 0.38, 0.12),
]

static var _materials := {}


## 경기장 안: 안벽 쪽 벽을 따라 노란 안전선, 바닥 곳곳의 물웅덩이(흐린 하늘을 비춘다).
static func add_quay_details(parent: Node3D, arena: Vector2) -> void:
	var paint := flat(Color(0.78, 0.66, 0.18), 0.8, 0.0)
	for sign_x: float in [-1.0, 1.0]:
		var line := BoxMesh.new()
		line.size = Vector3(0.18, 0.01, arena.y - 1.0)
		_add(parent, line, Vector3(sign_x * (arena.x * 0.5 - 0.7), 0.006, 0.0), paint, false)
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.06, 0.07, 0.08, 0.55)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.04
	wet.metallic = 0.0
	# 반쪽에 깔고 180도 돌린 자리에도 깐다(맵이 대칭이라).
	var spots := [
		[Vector3(-3.0, 0.0, 21.5), Vector2(2.6, 1.4)],
		[Vector3(3.4, 0.0, 15.2), Vector2(1.2, 2.0)],
		[Vector3(-22.6, 0.0, 16.6), Vector2(2.2, 1.2)],
		[Vector3(23.2, 0.0, 24.4), Vector2(1.8, 1.0)],
		[Vector3(-8.5, 0.0, 30.5), Vector2(1.8, 1.0)],
	]
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.004
	disc.radial_segments = 20
	var parts: Array = []
	for spot: Array in spots:
		var at: Vector3 = spot[0]
		var radii: Vector2 = spot[1]
		var spread := Basis.from_scale(Vector3(radii.x, 1.0, radii.y))
		for mirror: float in [1.0, -1.0]:
			var spot_at := Vector3(at.x * mirror, 0.008, at.z * mirror)
			parts.append([disc, Transform3D(spread, spot_at), Color.WHITE])
	_add(parent, merged(parts), Vector3.ZERO, wet, false)


## 경기장 안 안벽 쪽의 계선주: 버섯 모양 쇠기둥(충돌은 원기둥). 반쪽 자리와 180도 돌린 자리에 둔다.
static func add_bollards(parent: Node3D, half_spots: Array) -> void:
	var parts: Array = []
	for spot: Vector3 in half_spots:
		for at: Vector3 in [spot, Vector3(-spot.x, spot.y, -spot.z)]:
			var body := StaticBody3D.new()
			body.position = at
			parent.add_child(body)
			var shape := CylinderShape3D.new()
			shape.radius = 0.3
			shape.height = 0.9
			var collision := CollisionShape3D.new()
			collision.shape = shape
			collision.position.y = 0.45
			body.add_child(collision)
			_bollard_parts(parts, at)
			var foot := Vector3(0.6, 0.9, 0.6)
			Dressing.add_contact_shadow(parent, at + Vector3(0.0, 0.45, 0.0), foot)
	_add(parent, merged(parts), Vector3.ZERO, flat(IRON, 0.45, 0.5), true)


## 경기장 밖의 부두 땅(남북으로 길게)과 그 양옆의 바다, 바다로 떨어지는 안벽 면.
static func add_sea_and_land(parent: Node3D) -> void:
	var land := PlaneMesh.new()
	land.size = Vector2(QUAY_EDGE * 2.0, LAND_LENGTH)
	_add(parent, land, Vector3(0.0, -0.02, 0.0), Surfaces.material("dock"), false)
	var sea := PlaneMesh.new()
	sea.size = Vector2(LAND_LENGTH, LAND_LENGTH)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.11, 0.16, 0.19)
	water.roughness = 0.1
	water.metallic = 0.15
	_add(parent, sea, Vector3(0.0, WATER_Y, 0.0), water, false)
	var face := flat(Color(0.34, 0.35, 0.36), 0.9, 0.0)
	for sign_x: float in [-1.0, 1.0]:
		var wall := BoxMesh.new()
		wall.size = Vector3(0.6, -WATER_Y + 0.5, LAND_LENGTH)
		_add(parent, wall, Vector3(sign_x * QUAY_EDGE, WATER_Y * 0.5 - 0.25, 0.0), face, false)
	# 경기장 벽 바깥의 노란 안전선과 계선주(안벽 끝).
	var paint := flat(Color(0.78, 0.66, 0.18), 0.8, 0.0)
	var posts: Array = []
	for sign_x: float in [-1.0, 1.0]:
		var line := BoxMesh.new()
		line.size = Vector3(0.25, 0.01, LAND_LENGTH)
		_add(parent, line, Vector3(sign_x * (QUAY_EDGE - 1.0), 0.0, 0.0), paint, false)
		# 경기장 앞뒤로 보이는 만큼만(그 너머는 안개에 묻힌다).
		for step in range(-5, 6):
			_bollard_parts(posts, Vector3(sign_x * (QUAY_EDGE - 1.6), 0.0, step * 14.0))
	_add(parent, merged(posts), Vector3.ZERO, flat(IRON, 0.5, 0.4), false)


## 컨테이너 크레인: 동쪽(배 쪽)은 붐을 바다 위로 뻗은 셋, 서쪽은 붐을 들어 올린 둘.
## 다리는 모두 경기장 벽(|x| = 30) 바깥에 선다(충돌이 없으므로 안에 서면 통과된다).
## 크레인 다섯 대의 부재를 메시 하나로 합쳐 그리기 호출을 줄인다(휴대폰).
static func add_cranes(parent: Node3D) -> void:
	var parts: Array = []
	for z: float in [-34.0, 2.0, 38.0]:
		_crane_parts(parts, Vector3(QUAY_EDGE - 8.0, 0.0, z), 1.0, false)
	for z: float in [-22.0, 26.0]:
		_crane_parts(parts, Vector3(-(QUAY_EDGE - 8.0), 0.0, z), -1.0, true)
	_add(parent, merged(parts), Vector3.ZERO, painted(0.6, 0.3), true)


## 크레인 하나. base는 다리 네 개의 가운데 바닥, sea는 바다 쪽(+1 동쪽, -1 서쪽), raised면 붐을 세운다.
static func _crane_parts(parts: Array, base: Vector3, sea: float, raised: bool) -> void:
	var gauge := 14.0
	var depth := 14.0
	var height := 34.0
	for leg_x: float in [-0.5, 0.5]:
		for leg_z: float in [-0.5, 0.5]:
			var at := base + Vector3(leg_x * gauge, height * 0.5, leg_z * depth)
			_box(parts, at, Vector3(1.4, height, 1.4), CRANE_RED)
		# 다리 사이의 가로대(아래와 중간).
		for y: float in [6.0, 20.0]:
			_box(parts, base + Vector3(leg_x * gauge, y, 0.0), Vector3(1.0, 1.0, depth), CRANE_RED)
	var portal := Vector3(gauge + 3.0, 3.0, depth + 1.4)
	_box(parts, base + Vector3(0.0, height + 1.5, 0.0), portal, CRANE_RED)
	var house := base + Vector3(-sea * 2.0, height + 5.2, 0.0)
	_box(parts, house, Vector3(9.0, 4.5, 7.0), CRANE_GREY)
	var top := base + Vector3(0.0, height + 3.6, 0.0)
	if raised:
		# 들어 올린 붐: 바다 쪽 다리 위에서 70도로 선다.
		var pivot := top + Vector3(sea * gauge * 0.5, 0.0, 0.0)
		var angle := deg_to_rad(70.0)
		var tilt := Vector3(sea * cos(angle), sin(angle), 0.0)
		var boom := BoxMesh.new()
		boom.size = Vector3(48.0, 2.2, 2.6)
		var place := Transform3D(Basis(Vector3.BACK, sea * angle), pivot + tilt * 24.0)
		parts.append([boom, place, CRANE_RED])
	else:
		# 바다 위로 뻗은 붐과 육지 쪽 뒷붐, 붐 위를 달리는 트롤리, 붐을 잡아 주는 꼭대기 틀.
		_box(parts, top + Vector3(sea * 24.0, 0.0, 0.0), Vector3(78.0, 2.2, 2.6), CRANE_RED)
		_box(parts, top + Vector3(sea * 34.0, -2.2, 0.0), Vector3(4.0, 2.4, 4.0), CRANE_GREY)
		_box(parts, top + Vector3(sea * 4.0, 6.0, 0.0), Vector3(1.2, 12.0, 1.2), CRANE_RED)


## 정박한 화물선: 검푸른 선체와 붉은 흘수선, 선미의 흰 선교, 갑판 위에 줄줄이 쌓인 컨테이너.
## 배 전체를 메시 하나로 합친다.
static func add_ship(parent: Node3D, center: Vector3) -> void:
	var length := 170.0
	var beam := 30.0
	var deck := 9.0
	var hull_color := Color(0.1, 0.13, 0.18)
	var parts: Array = []
	var hull_height := deck - WATER_Y + 3.0
	var hull_y := (deck + WATER_Y - 3.0) * 0.5
	_box(parts, center + Vector3(0.0, hull_y, 0.0), Vector3(beam, hull_height, length), hull_color)
	var band := Vector3(beam + 0.2, 1.6, length + 0.2)
	_box(parts, center + Vector3(0.0, WATER_Y + 0.6, 0.0), band, Color(0.5, 0.14, 0.1))
	# 뱃머리: 꼭짓점이 위로 선 삼각기둥을 눕혀 꼭짓점이 +z(앞)를 보게 한다.
	var bow := PrismMesh.new()
	bow.size = Vector3(beam, 22.0, hull_height)
	var bow_at := center + Vector3(0.0, hull_y, length * 0.5 + 11.0)
	parts.append([bow, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), bow_at), hull_color])
	var stern := center + Vector3(0.0, deck + 8.0, -length * 0.5 + 10.0)
	_box(parts, stern, Vector3(beam - 2.0, 16.0, 12.0), Color(0.86, 0.87, 0.86))
	var windows := Vector3(beam - 1.6, 1.4, 12.4)
	_box(parts, stern + Vector3(0.0, 5.5, 0.0), windows, Color(0.06, 0.08, 0.1))
	_box(parts, stern + Vector3(0.0, 12.5, -2.0), Vector3(5.0, 9.0, 6.0), CRANE_RED)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for bay in 9:
		for column in 4:
			var tiers := rng.randi_range(2, 5)
			var color: Color = CARGO_COLORS[rng.randi_range(0, CARGO_COLORS.size() - 1)]
			var at := center + Vector3(
				(column - 1.5) * beam / 4.0, deck + tiers * 1.3, -length * 0.5 + 30.0 + bay * 14.0
			)
			_box(parts, at, Vector3(beam / 4.0 - 0.4, tiers * 2.6, 12.0), color)
	_add(parent, merged(parts), Vector3.ZERO, painted(0.7, 0.2), true)


## 서쪽 먼 곶: 낮은 방파제와 끝의 흰 등대, 그리고 만을 둘러싼 흐린 언덕.
static func add_far_shore(parent: Node3D) -> void:
	var stone := flat(Color(0.4, 0.41, 0.42), 0.9, 0.0)
	var mole := BoxMesh.new()
	mole.size = Vector3(10.0, 3.0, 160.0)
	_add(parent, mole, Vector3(-170.0, -0.4, 40.0), stone, false)
	var tower := CylinderMesh.new()
	tower.top_radius = 2.2
	tower.bottom_radius = 3.0
	tower.height = 20.0
	var white := flat(Color(0.88, 0.88, 0.86), 0.6, 0.0)
	_add(parent, tower, Vector3(-170.0, 11.0, 120.0), white, false)
	var lamp := CylinderMesh.new()
	lamp.top_radius = 2.6
	lamp.bottom_radius = 2.6
	lamp.height = 4.0
	_add(parent, lamp, Vector3(-170.0, 23.0, 120.0), flat(Color(0.62, 0.14, 0.1), 0.6, 0.0), false)
	var haze := Color(0.6, 0.63, 0.67)
	Dressing.add_mountains(
		parent, 760.0, 120.0, Color(0.24, 0.28, 0.27).lerp(haze, 0.55),
		Color(0.36, 0.4, 0.4).lerp(haze, 0.5)
	)


## 여러 도형을 정점 색으로 칠한 메시 하나로 합친다(그리기 호출이 하나로 준다).
## parts의 각 항목은 [도형(PrimitiveMesh), 자리와 회전(Transform3D), 색].
static func merged(parts: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part: Array in parts:
		var shape: PrimitiveMesh = part[0]
		var place: Transform3D = part[1]
		var arrays := shape.get_mesh_arrays()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		tool.set_color(part[2])
		for index in indices:
			tool.set_normal(place.basis * normals[index])
			tool.add_vertex(place * vertices[index])
	return tool.commit()


## merged로 합친 메시의 재질: 정점 색을 바탕색으로 쓴다(색은 flat처럼 sRGB 값).
static func painted(roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	material.metallic = metallic
	return material


## 텍스처 없는 칠한 재질(같은 값이면 하나를 함께 쓴다).
static func flat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var key := "%s/%.2f/%.2f" % [color.to_html(), roughness, metallic]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = roughness
		material.metallic = metallic
		_materials[key] = material
	return _materials[key]


static func _box(parts: Array, at: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	parts.append([box, Transform3D(Basis.IDENTITY, at), color])


static func _bollard_parts(parts: Array, at: Vector3) -> void:
	var stem := _bollard_mesh(0.22, 0.26, 0.72)
	var cap := _bollard_mesh(0.34, 0.3, 0.16)
	parts.append([stem, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.36, 0.0)), IRON])
	parts.append([cap, Transform3D(Basis.IDENTITY, at + Vector3(0.0, 0.8, 0.0)), IRON])


static func _bollard_mesh(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 16
	return mesh


static func _add(
	parent: Node3D, mesh: Mesh, at: Vector3, material: Material, shadow: bool
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	if not shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance
