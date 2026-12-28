extends RefCounted
## Harbor의 소품, 자국, 랜드마크(통관 창고 지붕 위의 붉고 흰 관제탑). game/world/props.gd의 decorate가 읽는다.
##
## 부두의 살: 관제탑의 띠와 레이더, 구명환과 밧줄, 벽에 매단 타이어, 컨테이너 번호, 젖은 바닥.
## 충돌은 없다. 벽에 바짝 붙거나 손이 닿지 않는 위쪽에만 둔다.
## 남쪽 절반만 적고 북쪽은 180도 돌린 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")

const RED := Color(0.62, 0.17, 0.12)
const WHITE := Color(0.84, 0.84, 0.82)
const STEEL := Color(0.46, 0.49, 0.52)
const DARK := Color(0.12, 0.13, 0.15)
const ROPE := Color(0.56, 0.47, 0.32)
const LIFE := Color(0.74, 0.30, 0.12)
const GLOW := Color(1.0, 0.93, 0.74)

## 관제탑(maps/harbor/harbor.gd의 CENTER_OBJECTS): 기둥 3.4 m, 유리 방 5.6 m, 지붕 6.4 m.
const SHAFT := 1.7
const SHAFT_Y := Vector2(6.8, 12.4)
const ROOM := 2.8
const ROOM_Y := Vector2(12.4, 14.8)
const ROOF_TOP := 15.4
## 벽에 거는 구명환과 그 밑의 밧줄: [벽면의 자리, 바라보는 쪽].
const RINGS := [
	[Vector3(-29.88, 1.5, 12.6), Vector3.RIGHT], [Vector3(-29.88, 1.5, 25.6), Vector3.RIGHT],
	[Vector3(-8.22, 1.5, 5.2), Vector3.LEFT], [Vector3(29.88, 1.5, 22.6), Vector3.LEFT],
	[Vector3(-14.0, 1.5, 37.88), Vector3.FORWARD],
]
const COILS := [
	Vector3(-29.2, 0.0, 7.0), Vector3(-29.2, 0.0, 15.0), Vector3(-29.2, 0.0, 23.0),
	Vector3(29.2, 0.0, 19.0),
]

const SEA := Color(0.62, 0.78, 0.86)
const HALF := [
	# 안벽 쪽 벽의 방현재 타이어와 배관
	["tyre_lean", Vector3(-29.98, 0.0, 10.6), 90.0],
	["tyre_lean", Vector3(-29.98, 0.0, 18.4), 90.0],
	["tyre_lean", Vector3(-29.98, 0.0, 19.2), 90.0],
	["power_box", Vector3(-29.76, 0.0, 3.6), 90.0, SEA],
	["boards_lean", Vector3(-29.98, 0.0, 28.2), 90.0],
	["wall_lamp", Vector3(-29.98, 3.2, 8.0), 90.0],
	["wall_lamp", Vector3(-29.98, 3.2, 20.0), 90.0],
	["wall_lamp", Vector3(29.98, 3.2, 14.0), -90.0],
	["wall_lamp", Vector3(29.98, 3.2, 25.0), -90.0],
	# 통관 창고의 바깥벽
	["wall_lamp", Vector3(-2.0, 3.0, 7.22), 0.0],
	["wall_lamp", Vector3(-8.22, 2.8, 2.8), -90.0],
	["air_unit", Vector3(-5.0, 2.6, 7.4), 0.0],
	["power_box", Vector3(1.0, 0.0, 7.24), 0.0, SEA],
	["wall_pipes", Vector3(2.4, 0.0, 7.22), 0.0],
	["pallet_lean", Vector3(-6.4, 0.0, 7.22), 0.0],
	["hose_box", Vector3(-8.22, 1.25, 0.8), -90.0, Color(0.95, 0.5, 0.45)],
	["gas_bottles", Vector3(8.36, 0.0, 6.2), 90.0],
	["crates_small", Vector3(8.24, 0.0, 1.6), 90.0],
	["duct", Vector3(8.22, 5.0, 3.0), 90.0],
	# 창고 안
	["boards_lean", Vector3(-7.78, 0.0, 1.0), 90.0],
	["crates_small", Vector3(2.2, 0.0, 6.78), 180.0],
	["cartons", Vector3(-7.4, 3.2, 5.4), 90.0],
	["hose_box", Vector3(7.78, 1.25, 5.6), -90.0, Color(0.95, 0.5, 0.45)],
	["power_box", Vector3(7.76, 0.0, 0.6), -90.0, SEA],
	# 진영
	["pallet_lean", Vector3(-3.2, 0.0, 37.98), 180.0],
	["pallet_lean", Vector3(-4.4, 0.0, 37.98), 180.0],
	["crates_small", Vector3(4.2, 0.0, 37.98), 180.0],
	["power_box", Vector3(12.8, 0.0, 37.76), 180.0, SEA],
	["wall_pipes", Vector3(20.6, 0.0, 37.98), 180.0],
	["wall_pipes", Vector3(-22.0, 0.0, 37.98), 180.0],
	["gas_bottles", Vector3(-19.6, 0.0, 37.7), 180.0],
	["wall_lamp", Vector3(-8.0, 3.0, 37.98), 180.0],
	["wall_lamp", Vector3(8.0, 3.0, 37.98), 180.0],
	["boards_lean", Vector3(24.6, 0.0, 37.98), 180.0],
	# 컨테이너 위
	["tarp_pile", Vector3(-10.0, 2.5, 35.3), 92.0, SEA],
	["cable_reel", Vector3(9.5, 2.5, 35.9), 30.0],
	["pipe_stack", Vector3(-13.0, 5.0, 17.5), 90.0],
	["tarp_pile", Vector3(-13.0, 5.0, 10.2), 90.0, SEA],
	["pallet_stack", Vector3(-23.9, 2.5, 8.2), 4.0],
	["pipe_stack", Vector3(20.0, 5.0, 20.4), 90.0],
	["cartons", Vector3(14.4, 5.0, 7.4), 80.0],
	["tarp_pile", Vector3(28.6, 2.5, 13.4), 90.0],
	["pipe_stack", Vector3(2.8, 2.5, 19.6), 90.0],
	# 창고 지붕
	["air_unit", Vector3(-5.6, 7.3, 4.6), 0.0],
	["air_unit", Vector3(-4.4, 7.3, 4.6), 0.0],
]

const OLD_WHITE := Color(0.92, 0.91, 0.88, 0.7)
const OLD_YELLOW := Color(0.92, 0.74, 0.24, 0.8)
const HALF_MARKS := [
	["puddle", Vector3(-3.0, 0.0, 22.4), 20.0, Vector2(6.0, 4.0)],
	["puddle", Vector3(3.4, 0.0, 15.2), 100.0, Vector2(4.6, 3.4)],
	["puddle", Vector3(-22.6, 0.0, 16.8), 200.0, Vector2(5.4, 3.6)],
	["puddle", Vector3(23.2, 0.0, 24.4), 80.0, Vector2(4.4, 3.2)],
	["puddle", Vector3(-8.5, 0.0, 32.4), 150.0, Vector2(4.8, 3.2)],
	["puddle", Vector3(-26.0, 0.0, 11.6), 300.0, Vector2(4.0, 3.0)],
	["puddle", Vector3(25.8, 0.0, 9.0), 240.0, Vector2(4.2, 3.2)],
	["puddle", Vector3(-18.8, 0.0, 5.4), 40.0, Vector2(3.6, 3.0)],
	["track", Vector3(-9.8, 0.0, 24.6), 78.0, Vector2(2.1, 5.6)],
	["skid", Vector3(16.6, 0.0, 24.8), 100.0, Vector2(1.8, 4.6)],
	["track", Vector3(-16.4, 0.0, 12.6), 6.0, Vector2(2.1, 5.6)],
	["skid", Vector3(16.8, 0.0, 6.6), 20.0, Vector2(1.7, 4.4)],
	["oil", Vector3(-10.2, 0.0, 9.0), 30.0, Vector2(1.7, 1.7)],
	["oil", Vector3(22.0, 0.0, 14.0), 190.0, Vector2(1.6, 1.6)],
	["oil", Vector3(-3.4, 0.0, 0.8), 80.0, Vector2(1.5, 1.5)],
	["crack", Vector3(6.6, 0.0, 22.0), 40.0, Vector2(3.0, 3.0)],
	["crack", Vector3(-24.0, 0.0, 22.6), 170.0, Vector2(2.8, 2.8)],
	["drain", Vector3(-6.0, 0.0, 10.4), 0.0, Vector2(0.8, 0.8)],
	["drain", Vector3(-16.6, 0.0, 22.2), 90.0, Vector2(0.8, 0.8)],
	["manhole", Vector3(17.4, 0.0, 12.0), 0.0, Vector2(1.0, 1.0)],
	["manhole", Vector3(4.0, 0.0, 28.6), 0.0, Vector2(1.0, 1.0)],
	["hatch", Vector3(-2.0, 0.0, 8.6), 0.0, Vector2(4.2, 2.2), OLD_YELLOW],
	["hatch", Vector3(-9.6, 0.0, 2.8), 0.0, Vector2(2.0, 2.6), OLD_YELLOW],
	["arrow", Vector3(-10.4, 0.0, 28.6), 0.0, Vector2(1.6, 2.4), OLD_WHITE],
	["number", Vector3(-20.8, 0.0, 11.6), 90.0, Vector2(2.6, 2.6), OLD_WHITE],
	# 컨테이너와 벽의 번호, 녹물
	["number", Vector3(-11.98, 3.8, 10.0), 90.0, Vector2(1.5, 1.5), OLD_WHITE, true],
	["number", Vector3(-14.02, 3.8, 17.5), -90.0, Vector2(1.5, 1.5), OLD_WHITE, true],
	["number", Vector3(2.8, 1.5, 21.62), 0.0, Vector2(1.2, 1.2), OLD_WHITE, true],
	["letter", Vector3(-6.0, 1.4, 12.17), 0.0, Vector2(1.2, 1.2), OLD_WHITE, true],
	["number", Vector3(18.98, 3.8, 20.4), -90.0, Vector2(1.5, 1.5), OLD_WHITE, true],
	["streak", Vector3(-29.94, 2.6, 14.2), 90.0, Vector2(2.8, 2.6), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(-29.94, 2.4, 5.6), 90.0, Vector2(2.6, 3.4), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(29.94, 2.4, 20.0), -90.0, Vector2(2.6, 3.4), Color(1, 1, 1, 0.8), true],
	["streak", Vector3(-3.4, 4.6, 7.21), 0.0, Vector2(2.4, 2.2), Color(1, 1, 1, 0.7), true],
	["streak", Vector3(-8.21, 4.6, 5.2), -90.0, Vector2(2.0, 2.0), Color(1, 1, 1, 0.7), true],
	["posters", Vector3(-7.0, 1.6, 26.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["posters", Vector3(20.0, 1.6, 26.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["leak", Vector3(8.4, 1.9, 27.31), 0.0, Vector2(2.4, 2.4), Color(1, 1, 1, 0.8), true],
]


static func build(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var work := Sculpt.new()
	for turn: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		_tower_side(work)
	for turn: float in [0.0, PI]:
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		for ring: Array in RINGS:
			_life_ring(work, ring[0], ring[1])
		for coil: Vector3 in COILS:
			for layer in 3:
				work.ring(
					coil + Vector3(0.0, 0.05 + layer * 0.08, 0.0), Vector3.UP, 0.32 - layer * 0.03, 0.045, ROPE
				)
	work.at(Transform3D.IDENTITY)
	_tower_top(work)
	work.finish(map, "ControlTower", 0.6)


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


## 지붕 위: 돌림대에 얹은 레이더, 안테나, 붉은 등.
static func _tower_top(work: Sculpt) -> void:
	var up := Vector3.UP
	work.lattice(up * ROOF_TOP, up * 19.4, Vector2(1.3, 0.6), 0.09, WHITE, 5)
	work.box(up * 19.5, Vector3(0.9, 0.2, 0.9), STEEL)
	work.box(up * 19.95, Vector3(4.2, 0.55, 0.3), RED, Basis(up, 0.5))
	work.box(
		up * 19.95 + Basis(up, 0.5) * Vector3(0, 0, 0.17), Vector3(4.0, 0.4, 0.06), WHITE, Basis(up, 0.5)
	)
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
