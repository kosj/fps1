extends RefCounted
## Depot의 소품, 바닥 자국, 랜드마크(노란 갠트리 크레인). game/world/props.gd의 decorate가 읽는다.
##
## 충돌은 없다. 그래서 소품은 벽과 상자에 바짝 붙은 얕은 것, 손이 닿지 않는 지붕과 컨테이너 위,
## 경기장 밖에만 둔다. 길에 서 있는 것처럼 보이는 가짜 엄폐물을 만들지 않는다.
## 남쪽 절반만 적고 북쪽은 180도 돌린 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Kit := preload("res://maps/arena_kit.gd")

const YELLOW := Color(0.80, 0.60, 0.14)
const DARK := Color(0.13, 0.13, 0.14)
const GREY := Color(0.44, 0.46, 0.47)
const RUST := Color(0.34, 0.33, 0.32)
const GLASS := Color(0.10, 0.15, 0.18)
const DOOR := Color(0.40, 0.17, 0.14)
const SHADE := Color(0.09, 0.09, 0.09)
const RED := Color(0.62, 0.16, 0.12)

const GREEN := Color(0.62, 0.72, 0.62)
const BLUE := Color(0.62, 0.72, 0.86)
const SAND := Color(0.95, 0.88, 0.74)

const HALF := [
	# 진영 뒷벽과 옆벽: 창고 뒷마당처럼 벽을 따라 붙인다
	["pallet_lean", Vector3(-5.6, 0.0, 39.98), 180.0],
	["pallet_lean", Vector3(-6.8, 0.0, 39.98), 180.0],
	["power_box", Vector3(7.2, 0.0, 39.75), 180.0],
	["wall_pipes", Vector3(8.6, 0.0, 39.98), 180.0],
	["wall_pipes", Vector3(-23.5, 0.0, 39.98), 180.0],
	["crates_small", Vector3(-21.2, 0.0, 39.98), 180.0],
	["gas_bottles", Vector3(23.6, 0.0, 39.7), 180.0],
	["hose_box", Vector3(17.4, 1.25, 39.98), 180.0],
	["boards_lean", Vector3(-29.98, 0.0, 34.4), 90.0],
	["tyre_lean", Vector3(29.98, 0.0, 37.6), -90.0],
	["tyre_lean", Vector3(29.98, 0.0, 36.8), -90.0],
	["wall_lamp", Vector3(-11.0, 2.9, 39.98), 180.0],
	["wall_lamp", Vector3(11.0, 2.9, 39.98), 180.0],
	["wall_lamp", Vector3(-29.98, 2.9, 24.0), 90.0],
	["wall_lamp", Vector3(-29.98, 2.9, 5.0), 90.0],
	# 컨테이너 위(손이 닿지 않는다)
	["cable_reel", Vector3(-14.0, 2.5, 36.7), 20.0],
	["tarp_pile", Vector3(14.5, 2.5, 37.2), 80.0, SAND],
	["pallet_stack", Vector3(5.0, 2.5, 21.2), 94.0],
	["pipe_stack", Vector3(-11.0, 5.0, 14.5), 90.0],
	["tarp_pile", Vector3(-11.0, 5.0, 21.6), 90.0, GREEN],
	["cartons", Vector3(-6.2, 2.5, 8.0), 12.0],
	["ladder", Vector3(-10.0, 0.0, 22.6), 90.0],
	# 철길 야적장
	["tyre_lean", Vector3(-29.98, 0.0, 20.0), 90.0],
	["boards_lean", Vector3(-29.98, 0.0, 14.8), 90.0],
	["power_box", Vector3(-29.75, 0.0, 26.6), 90.0],
	# 우리 창고 바깥벽: 서쪽 문 둘레와 남쪽
	["wall_lamp", Vector3(11.75, 3.0, 22.0), -90.0],
	["hose_box", Vector3(11.77, 1.25, 19.2), -90.0, Color(0.95, 0.5, 0.45)],
	["pallet_lean", Vector3(11.78, 0.0, 12.0), -90.0],
	["wall_pipes", Vector3(11.78, 0.0, 6.9), -90.0],
	["duct", Vector3(11.78, 4.2, 14.5), -90.0],
	["wall_lamp", Vector3(19.0, 3.4, 5.75), 180.0],
	["wall_lamp", Vector3(27.6, 3.4, 5.75), 180.0],
	["power_box", Vector3(23.6, 0.0, 5.75), 180.0],
	["gas_bottles", Vector3(13.2, 0.0, 5.7), 180.0],
	["wall_lamp", Vector3(15.5, 3.2, 26.25), 0.0],
	["wall_lamp", Vector3(26.9, 3.2, 26.25), 0.0],
	["pallet_lean", Vector3(20.2, 0.0, 26.22), 0.0],
	["crates_small", Vector3(22.2, 0.0, 26.22), 0.0],
	# 창고 안
	["hose_box", Vector3(29.55, 1.25, 16.4), -90.0, Color(0.95, 0.5, 0.45)],
	["wall_pipes", Vector3(29.58, 0.0, 9.0), -90.0],
	["boards_lean", Vector3(12.22, 0.0, 17.6), 90.0],
	["crates_small", Vector3(20.0, 0.0, 25.78), 180.0],
	["power_box", Vector3(23.4, 0.0, 25.75), 180.0],
	["cartons", Vector3(17.6, 2.5, 13.4), 88.0],
	["cartons", Vector3(17.6, 2.5, 15.9), 95.0],
	["ammo_case", Vector3(17.6, 2.5, 14.7), 85.0, GREEN],
	["cable_reel", Vector3(20.8, 2.5, 22.8), 70.0],
	# 창고 지붕
	["air_unit", Vector3(16.0, 6.7, 10.0), -90.0],
	["air_unit", Vector3(16.0, 6.7, 11.4), -90.0],
	["air_unit", Vector3(24.0, 6.7, 22.0), 0.0],
	["duct", Vector3(20.0, 6.75, 16.0), 0.0],
]

const OLD_WHITE := Color(0.92, 0.90, 0.84, 0.75)
const OLD_YELLOW := Color(0.94, 0.74, 0.20, 0.8)
const HALF_MARKS := [
	# 지게차와 트럭이 다닌 길
	["track", Vector3(-8.0, 0.0, 24.8), 74.0, Vector2(2.0, 5.0)],
	["skid", Vector3(8.8, 0.0, 17.2), 12.0, Vector2(1.7, 4.4)],
	["skid", Vector3(2.4, 0.0, 26.2), 66.0, Vector2(1.7, 4.0)],
	["track", Vector3(-15.4, 0.0, 19.0), 8.0, Vector2(1.9, 5.2)],
	["track", Vector3(9.6, 0.0, 33.0), 78.0, Vector2(2.0, 5.0)],
	["skid", Vector3(-19.4, 0.0, 34.2), 40.0, Vector2(1.7, 4.2)],
	# 기름과 물
	["oil", Vector3(-4.0, 0.0, 24.2), 40.0, Vector2(1.9, 1.9)],
	["oil", Vector3(8.6, 0.0, 3.6), 110.0, Vector2(1.5, 1.5)],
	["spill", Vector3(-20.6, 0.0, 10.6), 20.0, Vector2(2.4, 2.4)],
	["oil", Vector3(-21.6, 0.0, 15.2), 200.0, Vector2(1.7, 1.7)],
	["spill", Vector3(24.4, 0.0, 14.0), 70.0, Vector2(2.6, 2.6)],
	["oil", Vector3(15.8, 0.0, 22.2), 10.0, Vector2(1.5, 1.5)],
	["spill", Vector3(-3.0, 0.0, 34.4), 150.0, Vector2(2.8, 2.8)],
	["dirt", Vector3(-28.6, 0.0, 28.0), 0.0, Vector2(3.4, 3.4), Color(0.7, 0.62, 0.5, 0.8)],
	["gravel", Vector3(-27.4, 0.0, 23.4), 80.0, Vector2(2.2, 2.2)],
	["gravel", Vector3(11.0, 0.0, 25.2), 10.0, Vector2(2.0, 2.0)],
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
	["hatch", Vector3(9.0, 0.0, 4.6), 0.0, Vector2(2.0, 2.0), OLD_YELLOW],
	["hatch", Vector3(-9.0, 0.0, 4.6), 0.0, Vector2(2.0, 2.0), OLD_YELLOW],
	["arrow", Vector3(-5.4, 0.0, 27.4), 0.0, Vector2(1.6, 2.4), OLD_WHITE],
	["number", Vector3(6.6, 0.0, 25.0), 0.0, Vector2(2.6, 2.6), OLD_WHITE],
	# 벽: 녹물, 물자국, 벽보
	["streak", Vector3(-20.4, 2.2, 29.31), 0.0, Vector2(2.4, 1.5), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(-10.0, 1.9, 29.31), 0.0, Vector2(2.0, 2.2), Color(1, 1, 1, 0.8), true],
	["posters", Vector3(1.4, 1.6, 28.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["posters", Vector3(-24.0, 1.6, 28.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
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
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		_gantry_half(work)
		_rail_yard(work)
	work.at(Transform3D.IDENTITY)
	_hoist(work)
	work.finish(map, "Gantry")
	# 두 진영에서 읽히는 이름판. 크레인의 보에 붙는다.
	Kit.add_sign(map, Vector3(-3.6, 9.6, 5.0), 0.0, "DEPOT 07", 0.72, Color(0.10, 0.12, 0.14))
	Kit.add_sign(map, Vector3(3.6, 9.6, -5.0), 180.0, "DEPOT 07", 0.72, Color(0.10, 0.12, 0.14))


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
	work.box(Vector3(6.6, 7.15, 4.6), Vector3(1.6, 1.4, 1.6), GLASS)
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


## 철길과 화차의 살: 바퀴, 갈비대, 문, 완충기. 화차 상자(maps/depot/depot.gd)의 겉에 붙는다.
static func _rail_yard(work: Sculpt) -> void:
	for x: float in [-25.22, -23.78]:
		work.box(Vector3(x, 0.02, 14.6), Vector3(0.09, 0.04, 28.0), Color(0.40, 0.33, 0.28))
	for sleeper in 40:
		work.box(
			Vector3(-24.5, 0.008, 1.0 + sleeper * 0.7), Vector3(2.3, 0.016, 0.24),
			Color(0.20, 0.17, 0.15)
		)
	# 차체 밑의 그늘: 상자가 바닥에 붙어 보이지 않게 바퀴 사이를 어둡게 두른다
	for body: Array in [[17.5, 9.0, 0.7], [6.5, 7.0, 0.62]]:
		var high: float = body[2]
		var under := Vector3(3.03, high, float(body[1]) + 0.03)
		work.box(Vector3(-24.5, high * 0.5, float(body[0])), under, SHADE)
	# 유개화차: x -26 ~ -23, y 0 ~ 3.2, z 13 ~ 22
	for side: float in [-1.0, 1.0]:
		var face := -24.5 + side * 1.5
		for rib in 9:
			work.box(
				Vector3(face + side * 0.03, 1.95, 13.4 + rib * 1.025), Vector3(0.07, 2.3, 0.1), RUST
			)
		work.box(Vector3(face + side * 0.05, 0.78, 17.5), Vector3(0.1, 0.18, 9.0), DARK)
		work.box(Vector3(face + side * 0.05, 1.98, 17.5), Vector3(0.08, 2.2, 2.0), DOOR)
		work.box(Vector3(face + side * 0.1, 3.08, 17.5), Vector3(0.1, 0.08, 4.2), DARK)
		work.box(Vector3(face + side * 0.1, 1.7, 18.3), Vector3(0.05, 0.5, 0.06), GREY)
		for z: float in [14.3, 15.5, 19.5, 20.7]:
			work.tube(
				Vector3(face - side * 0.05, 0.36, z), Vector3(face + side * 0.06, 0.36, z), 0.36, DARK
			)
			work.tube(
				Vector3(face, 0.36, z), Vector3(face + side * 0.08, 0.36, z), 0.12, GREY, -1.0, 8
			)
	# 평판화차: y 0 ~ 1.2, z 3 ~ 10
	for side: float in [-1.0, 1.0]:
		var face := -24.5 + side * 1.5
		work.box(Vector3(face + side * 0.05, 0.98, 6.5), Vector3(0.1, 0.3, 7.0), RUST)
		for z: float in [4.0, 5.2, 7.8, 9.0]:
			work.tube(
				Vector3(face - side * 0.05, 0.36, z), Vector3(face + side * 0.06, 0.36, z), 0.36, DARK
			)
			work.tube(
				Vector3(face, 0.36, z), Vector3(face + side * 0.08, 0.36, z), 0.12, GREY, -1.0, 8
			)
		for stake in 5:
			work.box(
				Vector3(face + side * 0.11, 0.98, 3.6 + stake * 1.45), Vector3(0.06, 0.24, 0.1), DARK
			)
	for z: float in [2.95, 10.05, 12.95, 22.05]:
		for x: float in [-25.2, -23.8]:
			var out := -1.0 if z in [2.95, 12.95] else 1.0
			work.tube(Vector3(x, 0.8, z), Vector3(x, 0.8, z + out * 0.22), 0.06, DARK, -1.0, 8)
			work.tube(Vector3(x, 0.8, z + out * 0.22), Vector3(x, 0.8, z + out * 0.27), 0.16, DARK)
