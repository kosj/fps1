extends RefCounted
## Depot의 소품, 바닥 자국, 랜드마크(노란 갠트리 크레인). game/world/props.gd의 decorate가 읽는다.
##
## 충돌은 없다. 그래서 소품은 벽과 상자에 바짝 붙은 얕은 것, 손이 닿지 않는 지붕과 컨테이너 위,
## 경기장 밖에만 둔다. 길에 서 있는 것처럼 보이는 가짜 엄폐물을 만들지 않는다.
## 남쪽 절반만 적고 북쪽은 180도 돌린 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Kit := preload("res://maps/arena_kit.gd")
const RailCars := preload("res://game/world/rail_cars.gd")
const DepotRooms := preload("res://maps/depot/depot_rooms.gd")
const Breeze := preload("res://game/world/breeze.gd")
const Plumes := preload("res://game/world/plumes.gd")

const YELLOW := Color(0.80, 0.60, 0.14)
const DARK := Color(0.13, 0.13, 0.14)
const GREY := Color(0.44, 0.46, 0.47)
const RUST := Color(0.34, 0.33, 0.32)
const GLASS := Color(0.10, 0.15, 0.18)
const DOOR := Color(0.40, 0.17, 0.14)
const RUST_RED := Color(0.36, 0.17, 0.12)
const BLUE_STEEL := Color(0.24, 0.29, 0.34)
const NIGHT := Color(0.10, 0.12, 0.14)
const RED := Color(0.62, 0.16, 0.12)
const FLAG := Color(0.12, 0.30, 0.36)
## 창고 지붕의 윗면 높이(depot.gd의 HOUSE_HEIGHT + 0.3)와, 담 너머 먼 창고들 뒤에서 연기가 오르는 자리.
const HOUSE_ROOF := 6.7
const STACKS := [Vector3(-78.0, 7.0, -70.0), Vector3(86.0, 7.0, 58.0)]

const GREEN := Color(0.62, 0.72, 0.62)
const BLUE := Color(0.62, 0.72, 0.86)
const SAND := Color(0.95, 0.88, 0.74)

const HALF := [
	# 진영 뒷벽과 옆벽: 창고 뒷마당처럼 벽을 따라 붙인다
	["pallet_lean", Vector3(-5.6, 0.0, 39.98), 180.0],
	["pallet_lean", Vector3(-6.8, 0.0, 39.98), 180.0],
	["power_box", Vector3(7.2, 0.0, 39.75), 180.0],
	["wall_pipes", Vector3(8.6, 0.0, 39.98), 180.0],
	["wall_pipes", Vector3(-19.4, 0.0, 39.98), 180.0],
	["yard/ammo_pile", Vector3(-17.4, 0.0, 39.98), 180.0],
	["gas_bottles", Vector3(21.6, 0.0, 39.7), 180.0],
	["hose_box", Vector3(17.4, 1.25, 39.98), 180.0],
	["boards_lean", Vector3(-29.98, 0.0, 34.4), 90.0],
	["tyre_lean", Vector3(25.68, 0.0, 37.79), 225.0],
	["tyre_lean", Vector3(26.25, 0.0, 37.23), 225.0],
	["wall_lamp", Vector3(26.74, 3.2, 36.74), 225.0],
	["wall_pipes", Vector3(28.4, 0.0, 35.08), 225.0],
	["wall_lamp", Vector3(-11.0, 2.9, 39.98), 180.0],
	["wall_lamp", Vector3(11.0, 2.9, 39.98), 180.0],
	["wall_lamp", Vector3(-29.98, 2.9, 24.0), 90.0],
	["wall_lamp", Vector3(-29.98, 2.9, 5.0), 90.0],
	# 컨테이너 위(손이 닿지 않는다)
	["cable_reel", Vector3(-14.4, 2.6, 34.4), 20.0],
	["yard/tarp_load", Vector3(2.0, 2.6, 34.6), 4.0, SAND],
	["pallet_stack", Vector3(5.0, 2.5, 21.2), 94.0],
	["pipe_stack", Vector3(-11.0, 5.0, 14.5), 90.0],
	["yard/tarp_load", Vector3(-11.0, 5.0, 21.6), 90.0, GREEN],
	["cartons", Vector3(-4.6, 2.5, 8.1), 32.0],
	["ladder", Vector3(-21.98, 0.0, 38.4), 90.0],
	# 철길 야적장
	["tyre_lean", Vector3(-29.98, 0.0, 20.0), 90.0],
	["boards_lean", Vector3(-29.98, 0.0, 14.8), 90.0],
	["power_box", Vector3(-29.75, 0.0, 30.6), 90.0],
	# 우리 창고 바깥벽: 서쪽 문 둘레와 남쪽
	["wall_lamp", Vector3(11.75, 3.0, 22.0), -90.0],
	["hose_box", Vector3(11.77, 1.25, 19.2), -90.0, Color(0.95, 0.5, 0.45)],
	["pallet_lean", Vector3(11.78, 0.0, 12.0), -90.0],
	["wall_pipes", Vector3(11.78, 0.0, 6.9), -90.0],
	["duct", Vector3(11.78, 4.2, 14.5), -90.0],
	["wall_lamp", Vector3(19.0, 3.4, 5.75), 180.0],
	["wall_lamp", Vector3(27.6, 3.4, 5.75), 180.0],
	["power_box", Vector3(16.0, 0.0, 5.55), 180.0],
	["gas_bottles", Vector3(13.2, 0.0, 5.62), 180.0],
	["wall_lamp", Vector3(15.5, 3.2, 26.25), 0.0],
	# 배차 사무실 안팎
	["wall_lamp", Vector3(21.4, 2.7, 33.22), 0.0],
	["pallet_lean", Vector3(27.4, 0.0, 33.24), 0.0],
	["gas_bottles", Vector3(18.36, 0.0, 31.6), -90.0],
	["yard/rubble_heap", Vector3(23.4, 0.0, 26.24), 0.0],
	["hose_box", Vector3(29.94, 1.25, 28.6), -90.0, Color(0.95, 0.5, 0.45)],
	# 창고 안
	["hose_box", Vector3(29.55, 1.25, 16.4), -90.0, Color(0.95, 0.5, 0.45)],
	["wall_pipes", Vector3(29.58, 0.0, 9.0), -90.0],
	["boards_lean", Vector3(12.22, 0.0, 17.6), 90.0],
	["crates_small", Vector3(20.0, 0.0, 25.78), 180.0],
	["power_box", Vector3(23.4, 0.0, 25.58), 180.0],
	["cartons", Vector3(17.6, 2.5, 13.4), 88.0],
	["cartons", Vector3(17.6, 2.5, 15.9), 95.0],
	["ammo_case", Vector3(17.6, 2.5, 14.7), 85.0, GREEN],
	["cable_reel", Vector3(20.8, 2.5, 22.8), 70.0],
	# 창고 지붕
	["air_unit", Vector3(16.0, 6.7, 10.0), -90.0],
	["air_unit", Vector3(16.0, 6.7, 11.4), -90.0],
	["air_unit", Vector3(24.0, 6.7, 22.0), 0.0],
	["air_unit", Vector3(20.0, 6.7, 16.0), 90.0],
]

const OLD_WHITE := Color(0.92, 0.90, 0.84, 0.75)
const OLD_YELLOW := Color(0.94, 0.74, 0.20, 0.8)
const HALF_MARKS := [
	# 지게차와 트럭이 다닌 길
	["track", Vector3(-8.0, 0.0, 24.8), 74.0, Vector2(2.0, 5.0)],
	["skid", Vector3(8.2, 0.0, 20.0), 12.0, Vector2(1.7, 4.4)],
	["skid", Vector3(2.4, 0.0, 26.2), 66.0, Vector2(1.7, 4.0)],
	["track", Vector3(-15.4, 0.0, 19.0), 8.0, Vector2(1.9, 5.2)],
	["track", Vector3(9.6, 0.0, 33.0), 78.0, Vector2(2.0, 5.0)],
	["skid", Vector3(-19.4, 0.0, 34.2), 40.0, Vector2(1.7, 4.2)],
	# 기름과 물
	["oil", Vector3(-4.0, 0.0, 24.2), 40.0, Vector2(1.9, 1.9)],
	["oil", Vector3(8.6, 0.0, 3.6), 110.0, Vector2(1.5, 1.5)],
	["spill", Vector3(-19.0, 0.0, 9.6), 20.0, Vector2(2.4, 2.4)],
	["oil", Vector3(-21.6, 0.0, 15.2), 200.0, Vector2(1.7, 1.7)],
	["spill", Vector3(24.4, 0.0, 14.0), 70.0, Vector2(2.6, 2.6)],
	["oil", Vector3(15.8, 0.0, 22.2), 10.0, Vector2(1.5, 1.5)],
	["spill", Vector3(-6.6, 0.0, 34.0), 150.0, Vector2(2.8, 2.8)],
	["dirt", Vector3(-28.6, 0.0, 28.0), 0.0, Vector2(3.4, 3.4), Color(0.7, 0.62, 0.5, 0.8)],
	["gravel", Vector3(-27.4, 0.0, 23.4), 80.0, Vector2(2.2, 2.2)],
	["gravel", Vector3(9.6, 0.0, 26.8), 10.0, Vector2(2.0, 2.0)],
	["gravel", Vector3(-9.2, 0.0, 11.0), 200.0, Vector2(2.0, 2.0)],
	["crack", Vector3(-6.0, 0.0, 17.0), 30.0, Vector2(3.0, 3.0)],
	["crack", Vector3(9.8, 0.0, 8.4), 160.0, Vector2(2.6, 2.6)],
	# 배수구와 맨홀
	["drain", Vector3(-8.2, 0.0, 20.2), 0.0, Vector2(0.8, 0.8)],
	["manhole", Vector3(3.0, 0.0, 17.4), 0.0, Vector2(1.0, 1.0)],
	["manhole", Vector3(-14.4, 0.0, 26.0), 30.0, Vector2(1.0, 1.0)],
	["drain", Vector3(19.0, 0.0, 34.6), 90.0, Vector2(0.8, 0.8)],
	# 바닥에 칠한 표시: 창고 문 앞의 비움 구역, 크레인 다리의 위험 구역, 방향
	["hatch", Vector3(10.0, 0.0, 22.0), 0.0, Vector2(2.4, 2.6), OLD_YELLOW],
	["hatch", Vector3(19.0, 0.0, 4.2), 0.0, Vector2(3.6, 2.4), OLD_YELLOW],
	["hatch", Vector3(9.0, 0.0, 6.2), 0.0, Vector2(2.4, 1.6), OLD_YELLOW],
	["hatch", Vector3(-9.0, 0.0, 6.2), 0.0, Vector2(2.4, 1.6), OLD_YELLOW],
	["arrow", Vector3(-5.4, 0.0, 27.4), 0.0, Vector2(1.6, 2.4), OLD_WHITE],
	["arrow", Vector3(10.4, 0.0, 23.4), -90.0, Vector2(1.6, 2.4), OLD_WHITE],
	# 벽: 녹물, 물자국, 벽보
	["streak", Vector3(-21.99, 3.4, 38.4), 90.0, Vector2(2.4, 1.8), Color(1, 1, 1, 0.8), true],
	["posters", Vector3(19.4, 1.6, 33.21), 0.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["posters", Vector3(-28.6, 1.7, 36.79), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["streak", Vector3(-29.94, 2.6, 17.6), 90.0, Vector2(2.6, 2.0), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(-29.94, 2.4, 2.6), 90.0, Vector2(2.2, 3.0), Color(1, 1, 1, 0.8), true],
	["streak", Vector3(11.79, 5.2, 13.4), -90.0, Vector2(2.6, 2.0), Color(1, 1, 1, 0.7), true],
	["leak", Vector3(18.4, 1.9, 39.94), 180.0, Vector2(2.4, 3.0), Color(1, 1, 1, 0.8), true],
	["posters", Vector3(15.2, 1.7, 39.94), 180.0, Vector2(1.4, 1.4), Color.WHITE, true],
]


static func build(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var work := Sculpt.new()
	for turn: float in [0.0, PI]:
		var half := Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		work.at(half)
		_gantry_half(work)
		_rail_yard(work, half)
	work.at(Transform3D.IDENTITY)
	_hoist(work)
	work.finish(map, "Gantry")
	DepotRooms.build(map)
	# 두 진영에서 읽히는 이름판. 크레인의 보에 붙는다.
	Kit.add_sign(map, Vector3(-3.6, 9.6, 5.0), 0.0, "EASTLINE FREIGHT", 0.62, NIGHT)
	Kit.add_sign(map, Vector3(3.6, 9.6, -5.0), 180.0, "EASTLINE FREIGHT", 0.62, NIGHT)
	_stir(map)


## 움직이는 것: 크레인 보에 늘어진 쇠사슬과 갈고리, 보 위의 깃발, 창고 지붕의 환기통, 새, 먼 굴뚝의 연기.
static func _stir(map: Node3D) -> void:
	var breeze := Breeze.new()
	for turn: float in [0.0, PI]:
		breeze.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		# 사람 머리(고가 통로 위 4.9 m)보다 높은 곳까지만 늘어진다.
		var hook := Vector3(-4.6, 9.2, 4.6)
		breeze.work.box(hook + Vector3.DOWN * 0.75, Vector3(0.06, 1.5, 0.06), DARK)
		breeze.work.box(hook + Vector3.DOWN * 1.65, Vector3(0.34, 0.36, 0.24), YELLOW)
		breeze.work.ring(hook + Vector3.DOWN * 1.98, Vector3.BACK, 0.13, 0.035, DARK)
		breeze.swing(hook, 0.09, 1.7, turn)
		var pole := Vector3(-9.2, 10.0, 4.6)
		breeze.work.tube(pole, pole + Vector3.UP * 2.6, 0.04, GREY, 0.03, 6)
		breeze.still()
		breeze.flag(pole + Vector3.UP * 2.55, Vector2(1.7, 1.0), [FLAG, SAND, FLAG])
		for z: float in [11.0, 21.0]:
			breeze.ventilator(Vector3(12.8, HOUSE_ROOF, z), 0.42, 3.2 + z * 0.07)
	breeze.at(Transform3D.IDENTITY)
	breeze.birds(Vector3(4.0, 30.0, 0.0), 24.0, 5, Breeze.CROW)
	breeze.finish(map)
	var plumes := Plumes.new()
	for stack: Vector3 in STACKS:
		plumes.smoke(stack, Vector2(1.4, 9.0), 26.0, 20.0, Color(0.66, 0.66, 0.68, 0.5))
	plumes.finish(map)


## 크레인 다리 두 개(x = 9, -9)와 보 하나: 위험 띠, 받침, 가새, 사다리, 운전실, 조명.
static func _gantry_half(work: Sculpt) -> void:
	for x: float in [-9.0, 9.0]:
		var side := signf(x)
		for band in 6:
			work.box(
				Vector3(x, 0.35 + band * 0.3, 4.6), Vector3(0.72, 0.3, 0.72),
				DARK if band % 2 == 0 else YELLOW
			)
		work.box(Vector3(x, 0.1, 4.6), Vector3(0.74, 0.2, 0.74), GREY)
		work.beam(Vector3(x, 7.4, 4.6), Vector3(x - side * 2.2, 9.25, 4.6), 0.3, YELLOW)
		work.beam(Vector3(x, 7.4, 4.6), Vector3(x, 9.3, 2.4), 0.3, YELLOW)
		# 다리와 다리를 잇는 옆보(앞뒤 두 짝이 가운데에서 만난다)
		work.beam(Vector3(x, 9.6, 4.6), Vector3(x, 9.6, 0.0), 0.5, YELLOW, 0.7)
		# 보 위의 난간과 경고등
		work.tube(Vector3(x, 10.05, 4.6), Vector3(x, 10.5, 4.6), 0.12, RED, 0.09, 8)
	for x: float in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		work.beam(Vector3(x, 10.0, 4.85), Vector3(x, 10.95, 4.85), 0.06, GREY)
	work.beam(Vector3(-9.4, 10.95, 4.85), Vector3(9.4, 10.95, 4.85), 0.06, GREY)
	work.beam(Vector3(-9.4, 10.5, 4.85), Vector3(9.4, 10.5, 4.85), 0.05, GREY)
	# 보 밑의 작업등
	for x: float in [-6.0, 6.0]:
		work.box(Vector3(x, 9.02, 4.6), Vector3(0.7, 0.2, 0.4), DARK)
		work.box(Vector3(x, 8.9, 4.6), Vector3(0.58, 0.05, 0.3), Color(1.0, 0.96, 0.82))
	# 운전실: 동쪽 다리 안쪽에 매달린다
	work.box(Vector3(6.6, 7.95, 4.6), Vector3(1.7, 0.22, 1.7), YELLOW)
	work.pane(Vector3(6.6, 7.15, 4.6), Vector3(1.6, 1.4, 1.6), GLASS)
	work.box(Vector3(6.6, 6.35, 4.6), Vector3(1.7, 0.34, 1.7), YELLOW)
	for x: float in [5.82, 7.38]:
		for z: float in [3.82, 5.38]:
			work.box(Vector3(x, 7.2, z), Vector3(0.12, 1.6, 0.12), YELLOW)
	work.box(Vector3(6.6, 8.6, 4.6), Vector3(0.5, 1.2, 0.5), DARK)
	# 다리에 붙은 사다리
	for x: float in [-0.2, 0.2]:
		work.beam(Vector3(9.0 + x, 2.2, 5.02), Vector3(9.0 + x, 9.2, 5.02), 0.05, GREY)
	for step in 20:
		work.beam(
			Vector3(8.8, 2.4 + step * 0.34, 5.02), Vector3(9.2, 2.4 + step * 0.34, 5.02), 0.035, GREY
		)


## 매달린 컨테이너의 쇠줄, 도르래 틀, 감개.
static func _hoist(work: Sculpt) -> void:
	for x: float in [-0.8, 0.8]:
		for z: float in [-1.6, 1.6]:
			work.tube(Vector3(x * 0.6, 9.2, z * 0.5), Vector3(x, 8.5, z), 0.035, DARK, -1.0, 6)
	work.box(Vector3(0.0, 8.56, 0.0), Vector3(2.0, 0.16, 4.0), YELLOW)
	work.box(Vector3(0.0, 10.0, 0.0), Vector3(1.9, 0.7, 2.6), GREY)
	work.tube(Vector3(-0.8, 10.4, 0.0), Vector3(0.8, 10.4, 0.0), 0.46, DARK, -1.0, 14)
	work.box(Vector3(0.0, 10.95, 0.0), Vector3(2.1, 0.12, 2.8), YELLOW)
	for z: float in [-4.0, 4.0]:
		work.beam(Vector3(-1.4, 9.75, z), Vector3(-1.4, 9.75, 0.0), 0.18, DARK)
		work.beam(Vector3(1.4, 9.75, z), Vector3(1.4, 9.75, 0.0), 0.18, DARK)


## 철길과 그 위의 차들. 상자(maps/depot/depot.gd)의 겉에 붙는다. half는 그 절반이 놓이는 자리다.
## 야적장의 선로(x = -24.5)는 기관고 문까지, 진영 앞의 선로(z = 30)는 벽에서 배차 사무실까지 이어진다.
static func _rail_yard(work: Sculpt, half: Transform3D) -> void:
	work.at(half * Transform3D(Basis.IDENTITY, Vector3(-24.5, 0.0, 0.0)))
	RailCars.track(work, 0.4, 36.8)
	work.at(half * Transform3D(Basis.IDENTITY, Vector3(-24.5, 0.0, 17.5)))
	RailCars.boxcar(work, Vector3(3.0, 3.2, 9.0), 1.0, RUST)
	work.at(half * Transform3D(Basis.IDENTITY, Vector3(-24.5, 0.0, 6.5)))
	RailCars.flatcar(work, Vector3(3.0, 1.2, 7.0), RUST_RED)
	# 진영 앞의 열차: 차의 길이(z축)를 x축으로 눕힌다. 차의 -x 옆이 남쪽, +x 옆이 북쪽이 된다.
	var along := Basis(Vector3.UP, PI * 0.5)
	work.at(half * Transform3D(along, Vector3(0.0, 0.0, 30.0)))
	RailCars.track(work, -30.0, 18.4)
	work.at(half * Transform3D(along, Vector3(-20.5, 0.0, 30.0)))
	RailCars.boxcar(work, Vector3(3.0, 3.7, 11.0), 1.1, RUST)
	work.at(half * Transform3D(along, Vector3(-5.5, 0.0, 30.0)))
	RailCars.boxcar(work, Vector3(3.0, 3.7, 12.0), 1.1, BLUE_STEEL, {
		1.0: [-4.1, -1.5], -1.0: [1.2, 3.8],
	})
	work.at(half * Transform3D(along, Vector3(7.9, 0.0, 30.0)))
	RailCars.engine(work, Vector3(3.0, 3.9, 7.8))
	work.at(half)
	# 기관고: 북쪽 면의 큰 문(철길이 들어간다), 처마, 지붕의 환기통
	work.box(Vector3(-24.5, 1.95, 36.78), Vector3(3.7, 3.9, 0.06), DARK)
	for leaf: float in [-0.9, 0.9]:
		work.box(Vector3(-24.5 + leaf, 1.9, 36.75), Vector3(1.72, 3.7, 0.06), DOOR)
		for y: float in [0.5, 1.9, 3.3]:
			work.box(Vector3(-24.5 + leaf, y, 36.72), Vector3(1.72, 0.1, 0.05), DARK)
	work.box(Vector3(-24.5, 4.0, 36.68), Vector3(4.2, 0.16, 0.2), DARK)
	work.box(Vector3(-26.0, 4.66, 38.4), Vector3(8.3, 0.16, 3.5), GREY)
	for x: float in [-28.0, -24.0]:
		work.stub(Vector3(x, 4.7, 38.4), Vector3(x, 5.4, 38.4), 0.28, GREY, -1.0, 10)
		work.tube(Vector3(x, 5.4, 38.4), Vector3(x, 5.6, 38.4), 0.4, DARK, 0.1, 10)
