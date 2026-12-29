extends RefCounted
## Harbor의 소품, 자국, 랜드마크(카페리와 터미널 지붕 위의 관제탑). game/world/props.gd의 decorate가 읽는다.
##
## 부두의 살: 관제탑의 띠와 레이더, 구명환과 밧줄, 벽에 매단 타이어, 컨테이너 번호, 젖은 바닥.
## 충돌은 없다. 벽에 바짝 붙거나 손이 닿지 않는 위쪽에만 둔다.
## 남쪽 절반만 적고 북쪽은 z = 0에 비춘 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Vehicles := preload("res://game/world/vehicles.gd")
const Ferry := preload("res://maps/harbor/harbor_ferry.gd")
const Kit := preload("res://maps/arena_kit.gd")
const Breeze := preload("res://game/world/breeze.gd")
const Plumes := preload("res://game/world/plumes.gd")
const HarborDressing := preload("res://maps/harbor/harbor_dressing.gd")

## 적 색과 헷갈리지 않게 녹슨 갈색에 가까운 붉은 칠이다.
const RED := Color(0.40, 0.20, 0.15)
const WHITE := Color(0.84, 0.84, 0.82)
const STEEL := Color(0.46, 0.49, 0.52)
const DARK := Color(0.12, 0.13, 0.15)
const ROPE := Color(0.56, 0.47, 0.32)
const LIFE := Color(0.74, 0.30, 0.12)
const GLOW := Color(1.0, 0.93, 0.74)
const SEA_FLAG := Color(0.10, 0.34, 0.42)

## 관제탑(maps/harbor/harbor.gd의 CENTER_OBJECTS): 기둥 3.4 m, 유리 방 5.6 m, 지붕 6.4 m.
const TOWER := Vector3(-17.0, 0.0, 0.0)
const SHAFT := 1.7
const SHAFT_Y := Vector2(6.8, 12.4)
const ROOM := 2.8
const ROOM_Y := Vector2(12.4, 14.8)
const ROOF_TOP := 15.4
## 벽에 거는 구명환과 그 밑의 밧줄: [벽면의 자리, 바라보는 쪽].
const RINGS := [
	[Vector3(-29.96, 1.5, 11.6), Vector3.RIGHT], [Vector3(-29.96, 1.5, 25.6), Vector3.RIGHT],
	[Vector3(-8.78, 1.5, 7.6), Vector3.RIGHT], [Vector3(17.22, 1.5, 12.6), Vector3.RIGHT],
	[Vector3(-14.0, 1.5, 37.96), Vector3.FORWARD],
]
const COILS := [
	Vector3(-29.4, 0.0, 11.6), Vector3(-29.4, 0.0, 25.6), Vector3(17.6, 0.0, 12.6),
	Vector3(17.7, 3.2, 14.9), Vector3(28.9, 3.2, 26.2),
]
## 트럭: [자리, 도는 각도(도), 차체, 덮개, 천 덮개인지].
const TRUCKS := [
	[Vector3(20.2, 0.0, 15.8), 0.0, Color(0.55, 0.52, 0.44), Color(0.42, 0.45, 0.46), false],
	[Vector3(24.8, 0.0, 21.0), 180.0, Color(0.20, 0.30, 0.34), Color(0.50, 0.47, 0.38), true],
	[Vector3(-24.4, 0.0, 21.0), 194.0, Color(0.48, 0.42, 0.26), Color(0.60, 0.60, 0.57), false],
]
const TRUCK := Vector3(2.4, 2.6, 5.4)
## 창고 상자의 문과 창: [벽면의 자리(바닥), 바라보는 각도(도), 폭, 높이, 바닥에서 띄운 높이].
const DOORS := [
	[Vector3(-7.9, 0.0, 26.4), 180.0, 1.1, 2.1, 0.0], [Vector3(-6.2, 0.0, 26.4), 180.0, 1.4, 0.9, 1.2],
	[Vector3(-9.6, 0.0, 26.4), 180.0, 1.4, 0.9, 1.2], [Vector3(-7.9, 0.0, 30.4), 0.0, 3.6, 0.9, 1.2],
	[Vector3(-26.8, 0.0, 34.4), 180.0, 3.4, 3.2, 0.0],
	[Vector3(-23.0, 0.0, 36.2), 90.0, 1.1, 2.1, 0.0],
	[Vector3(26.4, 0.0, 35.6), -90.0, 1.1, 2.1, 0.0], [Vector3(26.4, 0.0, 33.8), -90.0, 1.2, 0.9, 1.2],
]

const SEA := Color(0.62, 0.78, 0.86)
const HALF := [
	# 서쪽 바깥벽
	["tyre_lean", Vector3(-29.98, 0.0, 17.6), 90.0],
	["tyre_lean", Vector3(-29.98, 0.0, 18.4), 90.0],
	["tyre_lean", Vector3(-29.98, 0.0, 27.6), 90.0],
	["power_box", Vector3(-29.76, 0.0, 7.4), 90.0, SEA],
	["boards_lean", Vector3(-29.98, 0.0, 29.4), 90.0],
	["wall_lamp", Vector3(-29.98, 3.2, 9.0), 90.0],
	["wall_lamp", Vector3(-29.98, 3.2, 21.0), 90.0],
	# 터미널의 바깥벽: 남쪽(앞마당), 동쪽(부두), 서쪽 길
	["wall_lamp", Vector3(-19.6, 5.7, 9.22), 0.0],
	["wall_lamp", Vector3(-12.1, 2.8, 9.22), 0.0],
	["air_unit", Vector3(-14.4, 4.7, 9.42), 0.0],
	["power_box", Vector3(-9.8, 0.0, 9.44), 0.0, SEA],
	["wall_pipes", Vector3(-14.2, 0.0, 9.22), 0.0],
	["wall_lamp", Vector3(-8.78, 2.8, 4.2), 90.0],
	["wall_pipes", Vector3(-8.78, 0.0, 6.2), 90.0],
	["crates_small", Vector3(-8.78, 0.0, 8.2), 90.0],
	["duct", Vector3(-25.22, 4.9, 7.0), -90.0],
	["gas_bottles", Vector3(-25.46, 0.0, 6.4), -90.0],
	["wall_lamp", Vector3(-25.22, 2.8, 2.8), -90.0],
	# 터미널 안
	["boards_lean", Vector3(-24.78, 0.0, 6.6), 90.0],
	["crates_small", Vector3(-9.24, 0.0, 6.6), -90.0],
	["hose_box", Vector3(-24.78, 1.25, 4.8), 90.0, Color(0.95, 0.5, 0.45)],
	["cartons", Vector3(-24.4, 3.2, 8.0), 90.0],
	# 진영
	["pallet_lean", Vector3(-15.6, 0.0, 37.98), 180.0],
	["pallet_lean", Vector3(-16.8, 0.0, 37.98), 180.0],
	["crates_small", Vector3(4.2, 0.0, 37.98), 180.0],
	["power_box", Vector3(12.8, 0.0, 37.76), 180.0, SEA],
	["wall_pipes", Vector3(20.6, 0.0, 37.98), 180.0],
	["wall_pipes", Vector3(-20.4, 0.0, 37.98), 180.0],
	["gas_bottles", Vector3(-18.6, 0.0, 37.7), 180.0],
	["wall_lamp", Vector3(-10.0, 3.0, 37.98), 180.0],
	["wall_lamp", Vector3(8.0, 3.0, 37.98), 180.0],
	["boards_lean", Vector3(24.6, 0.0, 37.98), 180.0],
	# 차량 갑판
	["hose_box", Vector3(17.22, 1.25, 19.0), 90.0, Color(0.95, 0.5, 0.45)],
	["tyre_lean", Vector3(17.22, 0.0, 20.2), 90.0],
	["boards_lean", Vector3(29.8, 0.0, 18.0), -90.0],
	["wall_lamp", Vector3(29.82, 2.3, 24.0), -90.0],
	["crates_small", Vector3(17.22, 0.0, 24.6), 90.0],
	# 컨테이너 위(손이 닿지 않는다)
	["tarp_pile", Vector3(-12.6, 2.6, 33.0), 2.0, SEA],
	["cable_reel", Vector3(13.0, 2.6, 32.6), 30.0],
	["pipe_stack", Vector3(7.8, 5.2, 14.6), 90.0],
	["tarp_pile", Vector3(7.8, 5.2, 20.4), 90.0, SEA],
	["pallet_stack", Vector3(-4.8, 2.6, 13.8), 4.0],
	["pipe_stack", Vector3(1.8, 5.2, 20.0), 90.0],
	["cartons", Vector3(-11.0, 2.6, 19.0), 80.0],
	["tarp_pile", Vector3(-28.8, 2.5, 4.6), 90.0],
	["pallet_stack", Vector3(-22.0, 5.2, 28.4), 2.0],
	["cable_reel", Vector3(2.6, 5.2, 28.4), 70.0],
	# 터미널 지붕
	["air_unit", Vector3(-7.9, 3.4, 28.4), 0.0],
	["air_unit", Vector3(-6.5, 3.4, 28.4), 0.0],
]

const OLD_WHITE := Color(0.92, 0.91, 0.88, 0.7)
const OLD_YELLOW := Color(0.92, 0.74, 0.24, 0.8)
const HALF_MARKS := [
	["puddle", Vector3(-2.6, 0.0, 24.6), 20.0, Vector2(5.0, 3.0)],
	["puddle", Vector3(3.8, 0.0, 14.2), 100.0, Vector2(4.6, 3.0)],
	["puddle", Vector3(-22.4, 0.0, 16.8), 200.0, Vector2(4.4, 2.6)],
	["puddle", Vector3(12.8, 0.0, 18.4), 80.0, Vector2(4.4, 3.2)],
	["puddle", Vector3(-6.4, 0.0, 35.4), 150.0, Vector2(4.8, 3.2)],
	["puddle", Vector3(-27.4, 0.0, 12.0), 300.0, Vector2(3.6, 2.8)],
	["puddle", Vector3(11.6, 0.0, 4.6), 240.0, Vector2(4.2, 3.2)],
	["puddle", Vector3(-13.6, 0.0, 12.4), 40.0, Vector2(3.6, 3.0)],
	["track", Vector3(-15.2, 0.0, 22.6), 78.0, Vector2(2.1, 5.6)],
	["skid", Vector3(12.4, 0.0, 25.6), 100.0, Vector2(1.8, 4.6)],
	["track", Vector3(-24.2, 0.0, 14.4), 6.0, Vector2(2.1, 5.6)],
	["skid", Vector3(11.6, 0.0, 11.4), 20.0, Vector2(1.7, 4.4)],
	["track", Vector3(22.6, 0.0, 24.6), 2.0, Vector2(2.0, 4.6)],
	["oil", Vector3(-7.4, 0.0, 10.0), 30.0, Vector2(1.7, 1.7)],
	["oil", Vector3(22.6, 0.0, 12.0), 190.0, Vector2(1.6, 1.6)],
	["oil", Vector3(-16.8, 0.0, 5.4), 80.0, Vector2(1.5, 1.5)],
	["crack", Vector3(4.6, 0.0, 23.0), 40.0, Vector2(3.0, 3.0)],
	["crack", Vector3(-20.0, 0.0, 23.4), 170.0, Vector2(2.8, 2.8)],
	["drain", Vector3(-7.2, 0.0, 17.4), 0.0, Vector2(0.8, 0.8)],
	["drain", Vector3(13.8, 0.0, 12.0), 90.0, Vector2(0.8, 0.8)],
	["manhole", Vector3(-1.4, 0.0, 17.4), 0.0, Vector2(1.0, 1.0)],
	["manhole", Vector3(0.6, 0.0, 34.6), 0.0, Vector2(1.0, 1.0)],
	["hatch", Vector3(-22.9, 0.0, 10.8), 0.0, Vector2(2.8, 2.4), OLD_YELLOW],
	["hatch", Vector3(15.6, 0.0, 9.0), 0.0, Vector2(2.0, 3.6), OLD_YELLOW],
	["hatch", Vector3(-7.4, 0.0, 4.2), 0.0, Vector2(2.2, 2.4), OLD_YELLOW],
	["arrow", Vector3(-12.6, 0.0, 28.6), 0.0, Vector2(1.6, 2.4), OLD_WHITE],
	["arrow", Vector3(22.5, 0.0, 28.8), 0.0, Vector2(1.6, 2.4), OLD_WHITE],
	# 벽과 컨테이너의 글자, 녹물
	["number", Vector3(-7.8, 0.0, 22.4), 90.0, Vector2(2.4, 2.4), OLD_WHITE],
	["streak", Vector3(-29.96, 2.6, 14.2), 90.0, Vector2(2.8, 2.6), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(-29.96, 2.4, 23.4), 90.0, Vector2(2.6, 3.4), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(-3.0, 2.2, 37.96), 180.0, Vector2(2.6, 3.4), Color(1, 1, 1, 0.8), true],
	["streak", Vector3(-17.0, 4.6, 9.21), 0.0, Vector2(2.4, 2.2), Color(1, 1, 1, 0.7), true],
	["streak", Vector3(-8.79, 4.6, 7.9), 90.0, Vector2(1.6, 2.0), Color(1, 1, 1, 0.7), true],
	["streak", Vector3(16.79, 2.0, 25.2), -90.0, Vector2(2.4, 2.0), Color(1, 1, 1, 0.8), true],
	["posters", Vector3(-27.6, 1.6, 31.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["posters", Vector3(-4.89, 1.6, 28.4), 90.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["leak", Vector3(23.4, 1.7, 30.89), 180.0, Vector2(2.4, 2.4), Color(1, 1, 1, 0.8), true],
]


static func build(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Ferry.build(map)
	var work := Sculpt.new()
	for turn: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		work.at(Transform3D(Basis(Vector3.UP, turn), TOWER))
		_tower_side(work)
	for place: Transform3D in map.call("twin_places"):
		work.at(place)
		for ring: Array in RINGS:
			_life_ring(work, ring[0], ring[1])
		for coil: Vector3 in COILS:
			for layer in 3:
				var at := coil + Vector3(0.0, 0.05 + layer * 0.08, 0.0)
				work.ring(at, Vector3.UP, 0.32 - layer * 0.03, 0.045, ROPE)
		for door: Array in DOORS:
			work.at(place * Transform3D(Basis(Vector3.UP, deg_to_rad(door[1])), door[0]))
			_door(work, Vector2(door[2], door[3]), door[4])
		for truck: Array in TRUCKS:
			work.at(place * Transform3D(Basis(Vector3.UP, deg_to_rad(truck[1])), truck[0]))
			Vehicles.truck(work, Vector3.ZERO, TRUCK, truck[2], truck[3], truck[4])
	work.at(Transform3D(Basis.IDENTITY, TOWER))
	_tower_top(work)
	work.finish(map, "ControlTower", 0.6)
	_stir(map)


## 움직이는 것: 도는 레이더 셋, 깃발, 돛대의 신호기 줄, 크레인에 매달린 틀, 갈매기, 뱃고동 굴뚝의 옅은 연기.
static func _stir(map: Node3D) -> void:
	var breeze := Breeze.new()
	var up := Vector3.UP
	breeze.at(Transform3D(Basis.IDENTITY, TOWER))
	breeze.work.box(up * 19.95, Vector3(4.2, 0.55, 0.3), RED)
	breeze.work.box(up * 19.95 + Vector3(0, 0, 0.17), Vector3(4.0, 0.4, 0.06), WHITE)
	breeze.spin(Vector3.ZERO, 1.5)
	breeze.flag(Vector3(2.4, 18.9, 2.4), Vector2(1.9, 1.1), [SEA_FLAG, WHITE, SEA_FLAG])
	breeze.at(Transform3D.IDENTITY)
	Ferry.stir(breeze)
	HarborDressing.hang_spreaders(breeze)
	breeze.birds(Vector3(24.0, 30.0, -8.0), 26.0, 7)
	breeze.birds(Vector3(-30.0, 36.0, 30.0), 30.0, 4)
	breeze.finish(map)
	var plumes := Plumes.new()
	for z: float in [-9.4, 9.4]:
		plumes.smoke(Vector3(32.8, 13.5, z), Vector2(0.35, 2.6), 9.0, 8.0, Color(0.40, 0.40, 0.42, 0.34))
	var ship := Vector3(118.0, 27.0, -45.0)
	plumes.smoke(ship, Vector2(2.0, 13.0), 34.0, 22.0, Color(0.3, 0.3, 0.32, 0.5))
	plumes.finish(map)


## 창고 벽의 문(바닥에 닿은 것)이나 창(띄운 것). 앞이 +z다.
static func _door(work: Sculpt, size: Vector2, lift: float) -> void:
	var middle := Vector3(0.0, lift + size.y * 0.5, 0.0)
	work.box(middle, Vector3(size.x + 0.16, size.y + 0.16, 0.06), WHITE.darkened(0.35))
	if lift > 0.0:
		work.pane(middle, Vector3(size.x, size.y, 0.08), Color(0.07, 0.10, 0.13))
		work.box(middle, Vector3(0.06, size.y, 0.1), WHITE.darkened(0.35))
		var sill := middle - Vector3.UP * size.y * 0.56
		work.box(sill, Vector3(size.x + 0.3, 0.07, 0.2), WHITE.darkened(0.2))
		return
	work.box(middle, Vector3(size.x, size.y, 0.08), Color(0.22, 0.28, 0.30))
	for bar in int(size.y / 0.42):
		work.box(Vector3(0, 0.3 + bar * 0.42, 0.02), Vector3(size.x, 0.04, 0.08), DARK)
	work.box(Vector3(size.x * 0.38, 1.05, 0.05), Vector3(0.05, 0.2, 0.06), STEEL)


## 관제탑의 한 면: 기둥의 붉고 흰 띠, 받침, 창살, 둘레 발판과 난간.
static func _tower_side(work: Sculpt) -> void:
	var tall := (SHAFT_Y.y - SHAFT_Y.x) / 5.0
	for band in 5:
		var y := SHAFT_Y.x + tall * (band + 0.5)
		work.box(
			Vector3(0.0, y, SHAFT + 0.015), Vector3(SHAFT * 2.0 + 0.06, tall, 0.05),
			RED if band % 2 == 0 else WHITE
		)
	work.box(Vector3(0.0, 9.6, SHAFT + 0.04), Vector3(0.5, 0.9, 0.05), DARK)
	work.beam(Vector3(-1.2, 11.0, SHAFT), Vector3(-1.2, 12.3, ROOM - 0.1), 0.16, STEEL)
	work.beam(Vector3(1.2, 11.0, SHAFT), Vector3(1.2, 12.3, ROOM - 0.1), 0.16, STEEL)
	# 유리 방: 아래위 띠와 창살, 안쪽의 불빛
	var room := ROOM_Y.y - ROOM_Y.x
	work.box(
		Vector3(0.0, ROOM_Y.x + 0.3, ROOM + 0.015), Vector3(ROOM * 2.0 + 0.06, 0.6, 0.05), WHITE
	)
	work.box(
		Vector3(0.0, ROOM_Y.y - 0.2, ROOM + 0.015), Vector3(ROOM * 2.0 + 0.06, 0.4, 0.05), WHITE
	)
	work.box(Vector3(0.0, ROOM_Y.y - 0.46, ROOM + 0.01), Vector3(ROOM * 1.9, 0.1, 0.03), GLOW)
	for index in 5:
		var x := (index - 2) * ROOM * 0.5
		work.box(
			Vector3(x, ROOM_Y.x + room * 0.5, ROOM + 0.02), Vector3(0.09, room, 0.07), WHITE.darkened(0.2)
		)
	# 방 밑의 둘레 발판과 난간
	var edge := ROOM + 0.75
	work.box(Vector3(0.0, 12.34, ROOM + 0.4), Vector3(edge * 2.0, 0.1, 0.8), STEEL)
	for index in 6:
		var x := (index / 5.0 - 0.5) * edge * 2.0
		work.beam(Vector3(x, 12.4, edge), Vector3(x, 13.35, edge), 0.05, STEEL)
	for y: float in [12.9, 13.35]:
		work.beam(Vector3(-edge, y, edge), Vector3(edge, y, edge), 0.05, STEEL)
	# 지붕의 붉은 테두리
	work.box(Vector3(0.0, 15.1, 3.22), Vector3(6.5, 0.64, 0.05), RED)


## 지붕 위: 레이더의 돌림대(도는 막대는 _stir), 안테나, 붉은 등.
static func _tower_top(work: Sculpt) -> void:
	var up := Vector3.UP
	work.lattice(up * ROOF_TOP, up * 19.4, Vector2(1.3, 0.6), 0.09, WHITE, 5)
	work.box(up * 19.5, Vector3(0.9, 0.2, 0.9), STEEL)
	for spot: Vector3 in [Vector3(2.4, 0, 2.4), Vector3(-2.4, 0, -2.4), Vector3(2.4, 0, -2.4)]:
		work.tube(spot + up * ROOF_TOP, spot + up * 19.0, 0.05, WHITE, 0.02, 6)
	work.tube(up * 20.2, up * 21.8, 0.06, WHITE, 0.03, 6)
	work.tube(up * 21.8, up * 22.05, 0.13, Color(0.95, 0.24, 0.16), 0.1, 8)
	work.tube(Vector3(-2.2, ROOF_TOP, 2.2), Vector3(-2.2, 16.2, 2.2), 0.08, STEEL, -1.0, 8)
	work.dome(Vector3(-2.2, 16.2, 2.2), 0.55, WHITE)
	work.dome(Vector3(-2.2, 16.2, 2.2), 0.55, WHITE, Vector3.DOWN)


static func _life_ring(work: Sculpt, at: Vector3, way: Vector3) -> void:
	work.box(
		at + way * 0.02, Vector3(0.95, 0.95, 0.95) * (Vector3.ONE - way.abs()) + way.abs() * 0.04, WHITE
	)
	work.ring(at + way * 0.09, way, 0.3, 0.07, LIFE, WHITE)
