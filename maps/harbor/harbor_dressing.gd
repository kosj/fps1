extends RefCounted
## Harbor 맵의 꾸밈(충돌이 없다): 부두의 노란 안전선, 경기장 밖의 부두 땅과 바다, 컨테이너 크레인, 앞바다의
## 화물선, 먼 곶의 방파제와 등대. 새 텍스처 없이 칠한 재질만 쓴다. 바다는 동쪽(카페리 너머)에만 있다.

const Surfaces := preload("res://game/world/surfaces.gd")
const Dressing := preload("res://maps/dressing.gd")
const Sculpt := preload("res://game/world/sculpt.gd")
const Breeze := preload("res://game/world/breeze.gd")
## 부두 땅의 동쪽 끝(바다와 만나는 안벽), 땅의 너비, 수면 높이.
const QUAY_EDGE := 31.0
const LAND_WIDTH := 900.0
const WATER_Y := -1.6
const LAND_LENGTH := 2400.0
## 비바람에 삭은 짙은 붉은 칠: 바탕, 빛 받는 판, 그늘진 복판. 안개가 붉은색을 분홍으로 띄우므로 어둡게 둔다.
const CRANE_RED := Color(0.32, 0.125, 0.085)
const CRANE_LIT := Color(0.44, 0.18, 0.11)
const CRANE_SHADE := Color(0.15, 0.09, 0.075)
const CRANE_YELLOW := Color(0.66, 0.50, 0.16)
## 크레인 다리 사이의 폭, 다리 위 끝의 높이, 들어 올린 붐의 각도.
const CRANE_SPAN := 14.0
const CRANE_TOP := 34.0
const BOOM_LIFT := deg_to_rad(70.0)
## 가까운 크레인이 선 z(남북으로 하나씩)와, 그 크레인 안에서 내린 붐에 달린 트롤리의 자리.
const CRANE_NEAR := 58.0
const TROLLEY := Vector3(CRANE_SPAN * 0.5 + 20.0, CRANE_TOP + 1.0, 0.0)
const CRANE_GREY := Color(0.72, 0.73, 0.74)
const IRON := Color(0.12, 0.13, 0.14)
## 화물선 갑판 위 컨테이너 색(녹, 파랑, 초록, 회색, 흰색, 주황).
const CARGO_COLORS := [
	Color(0.48, 0.2, 0.12), Color(0.15, 0.27, 0.48), Color(0.2, 0.36, 0.26),
	Color(0.45, 0.47, 0.49), Color(0.78, 0.78, 0.76), Color(0.72, 0.38, 0.12),
]


## 경기장 안: 배 옆을 따라 난 노란 안전선과 차량 문으로 이끄는 흰 차선.
static func add_ground_lines(map: Node3D) -> void:
	var yellow := flat(Color(0.78, 0.66, 0.18), 0.8, 0.0)
	var white := flat(Color(0.66, 0.66, 0.63), 0.85, 0.0)
	var edge := BoxMesh.new()
	edge.size = Vector3(0.16, 0.01, 54.0)
	_add(map, edge, Vector3(15.9, 0.006, 0.0), yellow, false)
	var dash := BoxMesh.new()
	dash.size = Vector3(0.14, 0.01, 1.6)
	for x: float in [20.2, 22.5, 24.8]:
		for z: float in [28.2, 14.0, 18.0, 22.0]:
			for at: Vector3 in [Vector3(x, 0.006, z), map.call("mirror", Vector3(x, 0.006, z))]:
				_add(map, dash, at, white, false)


## 배를 묶는 버섯 모양 쇠기둥(충돌은 맵의 원기둥이 맡는다).
static func add_bollard(parent: Node3D, at: Vector3) -> void:
	var parts: Array = []
	_bollard_parts(parts, at)
	_add(parent, merged(parts), Vector3.ZERO, painted(0.5, 0.4), true)


## 경기장 밖의 부두 땅(서쪽으로 넓게)과 동쪽 바다, 바다로 떨어지는 안벽 면, 안벽 끝의 계선주.
static func add_sea_and_land(parent: Node3D) -> void:
	var land := PlaneMesh.new()
	land.size = Vector2(LAND_WIDTH, LAND_LENGTH)
	var middle := QUAY_EDGE - LAND_WIDTH * 0.5
	_add(parent, land, Vector3(middle, -0.02, 0.0), Surfaces.material("dock"), false)
	var sea := PlaneMesh.new()
	sea.size = Vector2(LAND_LENGTH, LAND_LENGTH)
	var spot := Vector3(QUAY_EDGE + LAND_LENGTH * 0.5, WATER_Y, 0.0)
	_add(parent, sea, spot, Surfaces.sea(QUAY_EDGE + 0.3), false)
	var face := flat(Color(0.34, 0.35, 0.36), 0.9, 0.0)
	var wall := BoxMesh.new()
	wall.size = Vector3(0.6, -WATER_Y + 0.5, LAND_LENGTH)
	_add(parent, wall, Vector3(QUAY_EDGE, WATER_Y * 0.5 - 0.25, 0.0), face, false)
	var line := BoxMesh.new()
	line.size = Vector3(0.25, 0.01, LAND_LENGTH)
	var paint := flat(Color(0.78, 0.66, 0.18), 0.8, 0.0)
	_add(parent, line, Vector3(QUAY_EDGE - 2.4, 0.0, 0.0), paint, false)
	var posts: Array = []
	for side: float in [-1.0, 1.0]:
		# 경기장 앞뒤로 보이는 만큼만(그 너머는 안개에 묻힌다).
		for step in 5:
			_bollard_parts(posts, Vector3(QUAY_EDGE - 1.2, 0.0, side * (44.0 + step * 14.0)))
	_add(parent, merged(posts), Vector3.ZERO, flat(IRON, 0.5, 0.4), false)


## 컨테이너 크레인: 경기장 남북의 안벽에 둘씩. 가까운 것은 붐을 바다 위로 뻗고, 먼 것은 붐을 들었다.
## 다리는 모두 경기장 벽 바깥에 선다(충돌이 없으므로 안에 서면 통과된다).
## 한쪽의 두 대씩 메시 하나로 합친다. 넷을 다 합치면 등 뒤의 두 대(13.6k 삼각형)까지 늘 그린다.
static func add_cranes(parent: Node3D) -> void:
	for side: float in [-1.0, 1.0]:
		var work := Sculpt.new()
		for far: bool in [false, true]:
			var z := side * (96.0 if far else CRANE_NEAR)
			work.at(Transform3D(Basis.IDENTITY, Vector3(QUAY_EDGE - 9.0, 0.0, z)))
			_crane(work, far)
		work.finish(parent, "CranesNorth" if side < 0.0 else "CranesSouth", 0.7, true)


## 크레인 하나(가운데 바닥이 원점, +x가 바다 쪽). raised면 붐을 세운다. 하늘을 등지고 서므로 부재마다
## 밝은 날개판과 어두운 복판을 나눠, 흐린 날에도 모서리와 두께가 보이게 한다.
static func _crane(work: Sculpt, raised: bool) -> void:
	var reach := CRANE_SPAN * 0.5
	for x: float in [-reach, reach]:
		for z: float in [-reach, reach]:
			_girder(work, Vector3(x, 1.4, z), Vector3(x, CRANE_TOP, z), 1.5)
			# 바퀴 틀과 다리의 이음판.
			work.box(Vector3(x, 0.7, z), Vector3(1.7, 1.4, 3.6), CRANE_SHADE)
			for y: float in [6.0, 13.0, 20.0, 27.0]:
				work.box(Vector3(x, y, z), Vector3(1.8, 0.9, 1.8), CRANE_LIT)
		_girder(work, Vector3(x, 6.0, -reach), Vector3(x, 6.0, reach), 1.1)
		_girder(work, Vector3(x, 20.0, -reach), Vector3(x, 20.0, reach), 1.1)
		# 두 다리 사이의 X자 가새.
		for z: float in [-reach, reach]:
			work.beam(Vector3(x, 7.0, z), Vector3(x, 19.4, -z), 0.45, CRANE_RED)
	for z: float in [-reach, reach]:
		_girder(work, Vector3(-reach, 20.0, z), Vector3(reach, 20.0, z), 1.1)
		work.beam(Vector3(-reach, 20.6, z), Vector3(reach, CRANE_TOP - 0.6, z), 0.45, CRANE_RED)
		work.beam(Vector3(reach, 20.6, z), Vector3(-reach, CRANE_TOP - 0.6, z), 0.45, CRANE_RED)
		_girder(work, Vector3(-reach - 1.0, CRANE_TOP, z), Vector3(reach + 1.0, CRANE_TOP, z), 1.7)
	for x: float in [-reach, 0.0, reach]:
		_girder(work, Vector3(x, CRANE_TOP, -reach), Vector3(x, CRANE_TOP, reach), 1.3)
	# 기계실: 창 띠, 지붕, 둘레의 점검 통로.
	var house := Vector3(-3.0, CRANE_TOP + 4.4, 0.0)
	work.box(house, Vector3(9.0, 4.2, 6.4), CRANE_GREY)
	work.box(house + Vector3.UP * 0.7, Vector3(9.1, 1.0, 6.5), Color(0.10, 0.13, 0.16))
	work.box(house + Vector3.UP * 2.25, Vector3(9.6, 0.3, 7.0), CRANE_SHADE)
	work.box(house + Vector3.DOWN * 2.2, Vector3(11.4, 0.25, 8.8), CRANE_SHADE)
	for z: float in [-4.3, 4.3]:
		work.beam(house + Vector3(-5.6, -1.0, z), house + Vector3(5.6, -1.0, z), 0.12, CRANE_YELLOW)
		for step in 5:
			var foot := house + Vector3(-5.6 + step * 2.8, -2.1, z)
			work.beam(foot, foot + Vector3.UP * 1.1, 0.12, CRANE_YELLOW)
	# 바다 쪽 다리를 오르는 사다리탑.
	work.lattice(
		Vector3(-reach - 1.7, 0.0, reach), Vector3(-reach - 1.7, CRANE_TOP, reach),
		Vector2(1.5, 1.5), 0.16, CRANE_GREY, 9
	)
	_boom(work, raised)


## 붐: 격자로 짠 두 줄기, 붐을 잡는 꼭대기 틀과 쇠줄. 내린 붐에는 트롤리와 매달린 틀이 있다.
static func _boom(work: Sculpt, raised: bool) -> void:
	var pivot := Vector3(CRANE_SPAN * 0.5, CRANE_TOP + 2.6, 0.0)
	var peak := Vector3(CRANE_SPAN * 0.5 - 2.0, CRANE_TOP + 17.0, 0.0)
	var way := Vector3(cos(BOOM_LIFT), sin(BOOM_LIFT), 0.0) if raised else Vector3.RIGHT
	var tip := pivot + way * 44.0
	var tail := Vector3(-CRANE_SPAN * 0.5 - 13.0, pivot.y, 0.0)
	for z: float in [-1.7, 1.7]:
		var side := Vector3(0.0, 0.0, z)
		work.lattice(pivot + side, tip + side, Vector2(1.7, 1.3), 0.4, CRANE_RED, 14)
		work.lattice(pivot + side, tail + side, Vector2(1.7, 1.5), 0.4, CRANE_RED, 9)
		work.beam(Vector3(pivot.x, pivot.y, z * 2.2), peak, 0.75, CRANE_RED)
		work.beam(Vector3(pivot.x - 11.0, pivot.y, z * 2.2), peak, 0.6, CRANE_RED)
		work.beam(peak + side * 0.3, pivot + way * (24.0 if raised else 22.0) + side, 0.16, CRANE_SHADE)
		work.beam(peak + side * 0.3, tip + side, 0.16, CRANE_SHADE)
		work.beam(peak + side * 0.3, tail + side, 0.16, CRANE_SHADE)
	# 붐 끝의 흰색과 붉은색 띠.
	for band in 3:
		work.box(
			tip - way * (0.9 + band * 1.8), Vector3(1.8, 2.0, 5.4),
			CRANE_GREY if band % 2 == 0 else CRANE_LIT, Basis(Vector3.BACK, way.angle_to(Vector3.RIGHT))
		)
	work.box(peak, Vector3(2.2, 1.0, 2.4), CRANE_SHADE)
	if raised:
		return
	work.box(TROLLEY, Vector3(4.6, 1.4, 5.0), CRANE_SHADE)
	work.box(TROLLEY + Vector3(3.6, -1.6, 0.0), Vector3(2.0, 2.2, 2.2), CRANE_GREY)


## 내린 붐의 트롤리에 매달려 바람에 천천히 흔들리는 쇠줄과 컨테이너 틀. 남북의 가까운 크레인에 하나씩이다.
static func hang_spreaders(breeze: Breeze) -> void:
	for side: float in [-1.0, 1.0]:
		breeze.at(Transform3D(Basis.IDENTITY, Vector3(QUAY_EDGE - 9.0, 0.0, side * CRANE_NEAR)))
		for x: float in [-1.6, 1.6]:
			for z: float in [-1.8, 1.8]:
				var top := TROLLEY + Vector3(x, 0.0, z)
				breeze.work.beam(top, top + Vector3.DOWN * 9.0, 0.1, CRANE_SHADE)
		breeze.work.box(TROLLEY + Vector3.DOWN * 9.2, Vector3(2.4, 0.5, 12.0), CRANE_YELLOW)
		breeze.swing(TROLLEY, 0.055, 0.85, 0.3 + side * 0.2)


## I자 형강: 어두운 복판 양옆에 밝은 날개판. 텍스처 없이도 두께와 모서리가 보인다.
static func _girder(work: Sculpt, from: Vector3, to: Vector3, wide: float) -> void:
	var along := (to - from).normalized()
	var side := Vector3.RIGHT if absf(along.x) < 0.5 else Vector3.BACK
	work.beam(from, to, wide * 0.72, CRANE_SHADE)
	for way: float in [-0.44, 0.44]:
		var shift := side * wide * way
		var size := (along * from.distance_to(to)).abs()
		var across := along.cross(side).abs()
		work.box(
			(from + to) * 0.5 + shift, size + side.abs() * wide * 0.16 + across * wide,
			CRANE_RED if way < 0.0 else CRANE_LIT
		)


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
			var picked := rng.randi_range(0, CARGO_COLORS.size() - 1)
			var at := center + Vector3(
				(column - 1.5) * beam / 4.0, deck, -length * 0.5 + 30.0 + bay * 14.0
			)
			var wide := beam / 4.0 - 0.4
			# 부두에서 보이는 바깥 줄만 컨테이너 하나하나로 나눈다.
			if column != 0:
				_box(
					parts, at + Vector3.UP * tiers * 1.3, Vector3(wide, tiers * 2.6, 12.0),
					CARGO_COLORS[picked]
				)
				continue
			for tier in tiers:
				var color: Color = CARGO_COLORS[(picked + tier * 2 + int(tier > 2)) % CARGO_COLORS.size()]
				var shift := 0.12 * float((bay * 3 + tier * 5) % 4) - 0.18
				_box(
					parts, at + Vector3(shift, tier * 2.6 + 1.27, 0.0), Vector3(wide, 2.5, 12.0),
					color.darkened(0.07 * float((bay + tier) % 3))
				)
	_add(parent, merged(parts), Vector3.ZERO, painted(0.7, 0.2, true), true)


## 동쪽 먼 곶: 낮은 방파제와 끝의 흰 등대, 그리고 만을 둘러싼 흐린 언덕.
static func add_far_shore(parent: Node3D) -> void:
	var stone := flat(Color(0.4, 0.41, 0.42), 0.9, 0.0)
	var mole := BoxMesh.new()
	mole.size = Vector3(10.0, 3.0, 160.0)
	_add(parent, mole, Vector3(230.0, -0.4, -60.0), stone, false)
	var tower := CylinderMesh.new()
	tower.top_radius = 2.2
	tower.bottom_radius = 3.0
	tower.height = 20.0
	var white := flat(Color(0.88, 0.88, 0.86), 0.6, 0.0)
	_add(parent, tower, Vector3(230.0, 11.0, -140.0), white, false)
	var lamp := CylinderMesh.new()
	lamp.top_radius = 2.6
	lamp.bottom_radius = 2.6
	lamp.height = 4.0
	_add(parent, lamp, Vector3(230.0, 23.0, -140.0), flat(Color(0.62, 0.14, 0.1), 0.6, 0.0), false)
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


## merged로 합친 메시의 재질: 정점 색을 바탕색으로 쓴다(색은 flat처럼 sRGB 값). far면 경기장 밖 배경.
static func painted(roughness: float, _metallic: float, far := false) -> Material:
	return Surfaces.painted(roughness, 0.0, far)


## 텍스처 없는 칠한 재질(같은 값이면 하나를 함께 쓴다).
static func flat(color: Color, roughness: float, _metallic: float) -> Material:
	return Surfaces.flat(color, roughness, 0.0)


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
