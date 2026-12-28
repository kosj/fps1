extends RefCounted
## Refinery 맵의 꾸밈(보이기만 하고 충돌은 없다): 배관 다리의 배관과 철골, 저장 탱크의 지붕·띠·사다리,
## 바닥의 노란 보행선과 기름 얼룩, 경기장 밖의 증류탑·플레어 스택·큰 탱크. 새 텍스처 없이 칠한 재질만 쓴다.
## 부재를 재질별로 메시 하나씩 합쳐 그리기 호출을 줄인다(휴대폰).

const Surfaces := preload("res://game/world/surfaces.gd")
const Dressing := preload("res://maps/dressing.gd")
const Outskirts := preload("res://maps/outskirts.gd")
const HarborDressing := preload("res://maps/harbor/harbor_dressing.gd")
const STEEL_YELLOW := Color(0.78, 0.6, 0.14)
const STEEL_GREY := Color(0.42, 0.43, 0.44)
## 배관 색: 회색, 녹슨 빨강, 보온재 은색, 초록, 노랑.
const PIPE_COLORS := [
	Color(0.5, 0.51, 0.52), Color(0.5, 0.2, 0.12), Color(0.8, 0.8, 0.78), Color(0.24, 0.38, 0.28),
	Color(0.76, 0.6, 0.16),
]
const PIPE_RADII := [0.2, 0.14, 0.26, 0.12, 0.17]
const TANK_ROOF := Color(0.52, 0.53, 0.54)
const TANK_BAND := Color(0.6, 0.61, 0.62)
const TANK_SEAM := Color(0.40, 0.38, 0.35)
const TANK_STRIPE := Color(0.27, 0.38, 0.45)
const FLAME := Color(1.0, 0.55, 0.15)
## 경기장 밖 큰 물체는 그림자를 드리우지 않는다(낮은 해에 긴 그림자가 경기장을 덮지 않게).
const FAR_HAZE := Color(0.74, 0.7, 0.64)


## 배관 묶음: 긴 쪽(x나 z)을 따라 누운 배관 다섯 줄, 기둥 자리(beams: 긴 쪽 중심으로부터의 거리)마다
## 가로 철골, 양옆의 세로 철골. center와 size는 충돌 상자와 같다.
static func add_pipe_rack(parent: Node3D, center: Vector3, size: Vector3, beams: Array) -> void:
	var along_x := size.x > size.z
	var length := size.x if along_x else size.z
	var width := size.z if along_x else size.x
	var long_dir := Vector3.RIGHT if along_x else Vector3.BACK
	var side_dir := Vector3.BACK if along_x else Vector3.RIGHT
	var bottom := center.y - size.y * 0.5
	var parts: Array = []
	# 가로 철골(기둥 위)과 양옆 세로 철골
	for offset: float in beams:
		var at := center + long_dir * offset
		at.y = bottom + 0.14
		_box(parts, at, _oriented(Vector3(0.28, 0.28, width + 0.2), not along_x), STEEL_YELLOW)
	for side: float in [-0.5, 0.5]:
		var at := center + side_dir * side * (width - 0.1)
		at.y = bottom + 0.12
		_box(parts, at, _oriented(Vector3(length, 0.24, 0.18), not along_x), STEEL_YELLOW)
	# 배관: 철골 위에 나란히 눕는다.
	var gap := width / float(PIPE_RADII.size())
	for index in PIPE_RADII.size():
		var radius: float = PIPE_RADII[index]
		var pipe := CylinderMesh.new()
		pipe.top_radius = radius
		pipe.bottom_radius = radius
		pipe.height = length + 0.4
		pipe.radial_segments = 10
		pipe.rings = 1
		var at := center + side_dir * (gap * (index + 0.5) - width * 0.5)
		at.y = bottom + 0.28 + radius
		var turn := Basis(Vector3.BACK, PI * 0.5) if along_x else Basis(Vector3.RIGHT, PI * 0.5)
		parts.append([pipe, Transform3D(turn, at), PIPE_COLORS[index]])
	_add(parent, HarborDressing.merged(parts), HarborDressing.painted(0.55, 0.35), true)


## 저장 탱크 하나의 모양: 흰 칠 몸통(Surfaces "tank"), 낮은 원뿔 지붕, 띠 둘, 옆면의 사다리, 콘크리트 받침.
static func add_tank(parent: Node3D, base: Vector3, radius: float, height: float) -> void:
	var body := CylinderMesh.new()
	body.top_radius = radius
	body.bottom_radius = radius
	body.height = height
	body.radial_segments = 28
	body.rings = 1
	var shell := MeshInstance3D.new()
	shell.mesh = body
	shell.material_override = Surfaces.material("tank")
	shell.position = base + Vector3.UP * height * 0.5
	parent.add_child(shell)
	var parts: Array = []
	var roof := CylinderMesh.new()
	roof.top_radius = radius * 0.12
	roof.bottom_radius = radius + 0.08
	roof.height = radius * 0.35
	roof.radial_segments = 28
	roof.rings = 1
	var roof_at := base + Vector3.UP * (height + radius * 0.175)
	parts.append([roof, Transform3D(Basis.IDENTITY, roof_at), TANK_ROOF])
	for level: float in [0.34, 0.68]:
		var band := CylinderMesh.new()
		band.top_radius = radius + 0.04
		band.bottom_radius = radius + 0.04
		band.height = 0.16
		band.radial_segments = 28
		band.rings = 1
		var band_at := base + Vector3.UP * height * level
		parts.append([band, Transform3D(Basis.IDENTITY, band_at), TANK_BAND])
	# 철판을 이어 붙인 세로 이음매(단마다 어긋난다)와 위쪽의 바랜 청회색 띠.
	for course in 3:
		for seam in 7:
			var turn := Basis(Vector3.UP, TAU * (seam + course * 0.4) / 7.0)
			var weld := BoxMesh.new()
			weld.size = Vector3(0.07, height * 0.32, 0.05)
			var spot := base + Vector3.UP * height * (0.17 + 0.34 * course)
			parts.append([weld, Transform3D(turn, spot + turn.z * (radius - 0.01)), TANK_SEAM])
	var stripe := CylinderMesh.new()
	stripe.top_radius = radius + 0.02
	stripe.bottom_radius = radius + 0.02
	stripe.height = height * 0.13
	stripe.radial_segments = 28
	stripe.rings = 1
	parts.append([
		stripe, Transform3D(Basis.IDENTITY, base + Vector3.UP * height * 0.88), TANK_STRIPE
	])
	var plinth := CylinderMesh.new()
	plinth.top_radius = radius + 0.25
	plinth.bottom_radius = radius + 0.3
	plinth.height = 0.2
	plinth.radial_segments = 28
	plinth.rings = 1
	var plinth_at := Transform3D(Basis.IDENTITY, base + Vector3.UP * 0.1)
	parts.append([plinth, plinth_at, Color(0.55, 0.54, 0.52)])
	# 경기장 가운데(원점)를 바라보는 쪽 옆면의 사다리: 두 기둥과 가로대.
	var outward := Vector3(-base.x, 0.0, -base.z).normalized()
	var across := outward.cross(Vector3.UP)
	var foot := base + outward * (radius + 0.12)
	for side: float in [-0.25, 0.25]:
		var rail := foot + across * side + Vector3.UP * (height * 0.5 + 0.5)
		_box(parts, rail, Vector3(0.05, height + 1.0, 0.05), STEEL_GREY)
	var rung := 0.4
	while rung < height:
		var at := foot + Vector3.UP * rung
		var rung_size := Vector3(absf(across.x) * 0.5 + 0.04, 0.04, absf(across.z) * 0.5 + 0.04)
		_box(parts, at, rung_size, STEEL_GREY)
		rung += 0.35
	_add(parent, HarborDressing.merged(parts), HarborDressing.painted(0.6, 0.3), true)


## 경기장 바닥: 양쪽 가장자리 길과 하역장 둘레의 노란 보행선. 기름과 자국은 decor_refinery.gd에 있다.
static func add_ground_details(parent: Node3D, arena: Vector2) -> void:
	var paint := HarborDressing.flat(Color(0.8, 0.66, 0.16), 0.8, 0.0)
	var lines: Array = [
		# [중심, 크기(x, z)] 절반. 180도 돌린 자리에도 깐다.
		[Vector3(arena.x * 0.5 - 1.0, 0.0, 15.0), Vector2(0.15, 14.0)],
		[Vector3(19.0, 0.0, 7.2), Vector2(16.4, 0.15)],
		[Vector3(19.0, 0.0, 22.8), Vector2(16.4, 0.15)],
		[Vector3(-4.0, 0.0, 32.4), Vector2(12.0, 0.15)],
	]
	for line: Array in lines:
		var at: Vector3 = line[0]
		var extent: Vector2 = line[1]
		for spot: Vector3 in [at, Vector3(-at.x, 0.0, -at.z)]:
			var strip := BoxMesh.new()
			strip.size = Vector3(extent.x, 0.01, extent.y)
			_add_at(parent, strip, spot + Vector3.UP * 0.006, paint, false)


## 경기장 밖: 지평선까지의 아스팔트 땅, 남북의 증류탑 무리, 동서의 큰 저장 탱크, 북서쪽의 플레어 스택,
## 멀리 아지랑이 낀 언덕. 모두 그림자를 드리우지 않는다.
static func add_backdrop(parent: Node3D, arena: Vector2) -> void:
	Dressing.add_far_ground(parent, "plant_yard")
	var parts: Array = []
	var edge := arena.y * 0.5
	# 증류탑: [자리, 반지름, 높이]. 남북 두 무리(180도 돌린 짝).
	var columns := [
		[Vector3(-18.0, 0.0, edge + 22.0), 2.4, 34.0],
		[Vector3(-10.0, 0.0, edge + 30.0), 1.8, 26.0],
		[Vector3(8.0, 0.0, edge + 24.0), 3.0, 40.0],
		[Vector3(20.0, 0.0, edge + 34.0), 2.0, 30.0],
	]
	for column: Array in columns:
		var at: Vector3 = column[0]
		for spot: Vector3 in [at, Vector3(-at.x, 0.0, -at.z)]:
			_column_parts(parts, spot, column[1], column[2])
	# 동서 담 너머의 큰 저장 탱크
	var tanks := [
		[Vector3(arena.x * 0.5 + 18.0, 0.0, -14.0), 11.0, 12.0],
		[Vector3(arena.x * 0.5 + 20.0, 0.0, 18.0), 9.0, 10.0],
		[Vector3(arena.x * 0.5 + 44.0, 0.0, 2.0), 12.0, 14.0],
	]
	for tank: Array in tanks:
		var at: Vector3 = tank[0]
		for spot: Vector3 in [at, Vector3(-at.x, 0.0, -at.z)]:
			_far_tank_parts(parts, spot, tank[1], tank[2])
	_add(parent, HarborDressing.merged(parts), HarborDressing.painted(0.7, 0.2, true), false)
	var avoid := [
		[Vector3(0.0, 0.0, edge + 28.0), Vector3(60.0, 9.0, 34.0)],
		[Vector3(0.0, 0.0, -edge - 28.0), Vector3(60.0, 9.0, 34.0)],
		[Vector3(arena.x * 0.5 + 28.0, 0.0, 0.0), Vector3(60.0, 9.0, 60.0)],
		[Vector3(-arena.x * 0.5 - 28.0, 0.0, 0.0), Vector3(60.0, 9.0, 60.0)],
	]
	var works := {"tank": 12, "shed": 14, "mast": 8, "stack": 8, "scrub": 50}
	Outskirts.add(parent, works, arena * 0.5, 190.0, avoid)
	_add_flare(parent, Vector3(-arena.x * 0.5 - 30.0, 0.0, edge + 40.0))
	Dressing.add_mountains(
		parent, 760.0, 70.0, Color(0.44, 0.4, 0.36).lerp(FAR_HAZE, 0.5),
		Color(0.56, 0.5, 0.44).lerp(FAR_HAZE, 0.45)
	)


## 증류탑 하나: 흰 회색 몸통, 층마다 노란 둘레 발판, 꼭대기 배관.
static func _column_parts(parts: Array, base: Vector3, radius: float, height: float) -> void:
	_cylinder(parts, base + Vector3.UP * height * 0.5, radius, height, Color(0.76, 0.76, 0.74))
	var level := 8.0
	while level < height - 2.0:
		_cylinder(parts, base + Vector3.UP * level, radius + 0.9, 0.3, STEEL_YELLOW)
		level += 9.0
	_cylinder(parts, base + Vector3.UP * (height + 2.0), 0.5, 4.0, STEEL_GREY)


## 멀리 있는 큰 저장 탱크: 몸통, 지붕, 아래쪽 녹 띠.
static func _far_tank_parts(parts: Array, base: Vector3, radius: float, height: float) -> void:
	_cylinder(parts, base + Vector3.UP * height * 0.5, radius, height, Color(0.84, 0.83, 0.8))
	_cylinder(parts, base + Vector3.UP * (height + 0.6), radius * 0.9, 1.2, TANK_ROOF)
	_cylinder(parts, base + Vector3.UP * 0.8, radius + 0.05, 1.6, Color(0.5, 0.36, 0.26))


## 플레어 스택: 가는 굴뚝과 꼭대기의 불꽃(빛을 받지 않는 주황 원뿔 두 겹).
static func _add_flare(parent: Node3D, base: Vector3) -> void:
	var parts: Array = []
	_cylinder(parts, base + Vector3.UP * 30.0, 0.9, 60.0, Color(0.6, 0.58, 0.55))
	_cylinder(parts, base + Vector3.UP * 60.5, 1.2, 1.0, Color(0.7, 0.18, 0.12))
	_add(parent, HarborDressing.merged(parts), HarborDressing.painted(0.7, 0.2, true), false)
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.albedo_color = FLAME
	fire.disable_fog = true
	var outer := CylinderMesh.new()
	outer.top_radius = 0.1
	outer.bottom_radius = 2.4
	outer.height = 10.0
	outer.radial_segments = 12
	_add_at(parent, outer, base + Vector3.UP * 66.0, fire, false)
	var core := StandardMaterial3D.new()
	core.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.albedo_color = Color(1.0, 0.9, 0.55)
	core.disable_fog = true
	var inner := CylinderMesh.new()
	inner.top_radius = 0.05
	inner.bottom_radius = 1.3
	inner.height = 5.5
	inner.radial_segments = 10
	_add_at(parent, inner, base + Vector3.UP * 63.6, core, false)


static func _cylinder(
	parts: Array, at: Vector3, radius: float, height: float, color: Color
) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 1
	parts.append([mesh, Transform3D(Basis.IDENTITY, at), color])


## 크기의 x와 z를 바꾼다(긴 쪽이 x인 부재를 z로 돌릴 때).
static func _oriented(size: Vector3, swap: bool) -> Vector3:
	return Vector3(size.z, size.y, size.x) if swap else size


static func _box(parts: Array, at: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	parts.append([box, Transform3D(Basis.IDENTITY, at), color])


## 합친 메시(이미 제자리 좌표)를 붙인다.
static func _add(parent: Node3D, mesh: Mesh, material: Material, shadow: bool) -> void:
	_add_at(parent, mesh, Vector3.ZERO, material, shadow)


static func _add_at(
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
