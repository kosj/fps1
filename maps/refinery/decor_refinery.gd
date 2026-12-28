extends RefCounted
## Refinery의 소품, 자국, 랜드마크(거점 B의 쌍둥이 증류탑). game/world/props.gd의 decorate가 읽는다.
##
## 정유 공장의 살: 증류탑의 난간 발판과 둘을 잇는 배관, 탱크 번호, 벽을 따라가는 관, 콘크리트의 금과 기름.
## 충돌은 없다. 벽에 바짝 붙거나 손이 닿지 않는 위쪽에만 둔다.
## 남쪽 절반만 적고 북쪽은 180도 돌린 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Kit := preload("res://maps/arena_kit.gd")

const STEEL := Color(0.50, 0.51, 0.51)
const YELLOW := Color(0.74, 0.56, 0.16)
const PIPE := Color(0.62, 0.61, 0.58)
const RUST := Color(0.44, 0.28, 0.18)
const DARK := Color(0.13, 0.13, 0.14)
const RED := Color(0.62, 0.17, 0.12)
const WHITE := Color(0.82, 0.81, 0.77)

## 증류탑(maps/refinery/refinery.gd의 HALF_ROUNDS): 자리, 반지름, 높이.
const COLUMN := Vector3(-3.4, 0.0, 3.4)
const RADIUS := 1.3
const TALL := 18.0
## 발판이 있는 높이.
const DECKS := [10.5, 15.0]

const HEAT := Color(0.92, 0.84, 0.70)
const HALF := [
	# 펌프실과 조종실의 바깥벽
	["wall_lamp", Vector3(10.78, 2.75, 12.9), -90.0],
	["wall_lamp", Vector3(17.2, 2.75, 7.78), 180.0],
	["wall_lamp", Vector3(27.22, 2.75, 14.4), 90.0],
	["wall_lamp", Vector3(17.4, 2.75, 22.22), 0.0],
	["wall_lamp", Vector3(14.0, 5.85, 7.78), 180.0],
	["hose_box", Vector3(10.78, 1.25, 8.9), -90.0, Color(0.95, 0.5, 0.45)],
	["wall_pipes", Vector3(10.78, 0.0, 13.6), -90.0],
	["power_box", Vector3(10.76, 0.0, 20.6), -90.0, HEAT],
	["wall_pipes", Vector3(12.4, 0.0, 7.78), 180.0],
	["gas_bottles", Vector3(24.6, 0.0, 7.66), 180.0],
	["power_box", Vector3(27.24, 0.0, 17.2), 90.0, HEAT],
	["pallet_lean", Vector3(27.24, 0.0, 19.6), 90.0],
	["wall_pipes", Vector3(27.22, 0.0, 9.6), 90.0],
	["boards_lean", Vector3(13.0, 0.0, 22.24), 0.0],
	["crates_small", Vector3(21.6, 0.0, 22.24), 0.0],
	["duct", Vector3(14.0, 4.6, 22.22), 0.0],
	["air_unit", Vector3(12.4, 4.6, 22.4), 0.0],
	# 펌프실 안
	["power_box", Vector3(20.6, 0.0, 21.74), 180.0, HEAT],
	["crates_small", Vector3(11.24, 0.0, 20.8), 90.0],
	["boards_lean", Vector3(26.78, 0.0, 19.0), -90.0],
	["hose_box", Vector3(12.2, 1.25, 21.78), 180.0, Color(0.95, 0.5, 0.45)],
	["pallet_lean", Vector3(19.18, 0.0, 12.6), -90.0],
	# 조종실 안과 옥상
	["cartons", Vector3(12.0, 3.2, 21.4), 0.0],
	["power_box", Vector3(18.76, 3.2, 18.4), -90.0, HEAT],
	["air_unit", Vector3(13.2, 6.45, 12.0), -90.0],
	["air_unit", Vector3(13.2, 6.45, 13.4), -90.0],
	["duct", Vector3(16.6, 6.5, 17.0), 90.0],
	["air_unit", Vector3(22.4, 6.1, 18.0), 0.0],
	# 진영
	["wall_pipes", Vector3(-4.4, 0.0, 39.98), 180.0],
	["wall_pipes", Vector3(16.4, 0.0, 39.98), 180.0],
	["power_box", Vector3(5.0, 0.0, 39.76), 180.0, HEAT],
	["pallet_lean", Vector3(-15.0, 0.0, 39.98), 180.0],
	["crates_small", Vector3(-17.0, 0.0, 39.98), 180.0],
	["gas_bottles", Vector3(24.0, 0.0, 39.7), 180.0],
	["tyre_lean", Vector3(31.98, 0.0, 36.0), -90.0],
	["tyre_lean", Vector3(31.98, 0.0, 35.2), -90.0],
	["wall_lamp", Vector3(-10.0, 3.0, 39.98), 180.0],
	["wall_lamp", Vector3(10.0, 3.0, 39.98), 180.0],
	["wall_lamp", Vector3(-31.98, 3.0, 14.0), 90.0],
	["wall_lamp", Vector3(-31.98, 3.0, 26.0), 90.0],
	["wall_pipes", Vector3(-31.98, 0.0, 8.0), 90.0],
	["boards_lean", Vector3(-31.98, 0.0, 22.6), 90.0],
	["pallet_lean", Vector3(-31.98, 0.0, 2.0), 90.0],
	# 상자 위
	["tarp_pile", Vector3(-9.6, 2.5, 37.4), 88.0, HEAT],
	["pipe_stack", Vector3(9.6, 2.5, 37.6), 92.0],
	["pipe_stack", Vector3(4.6, 2.5, 17.6), 90.0],
	["tarp_pile", Vector3(-5.6, 2.5, 20.4), 90.0, HEAT],
	["cable_reel", Vector3(-24.2, 2.5, 8.0), 20.0],
	["cartons", Vector3(-1.6, 2.5, 11.6), 10.0],
	["drum", Vector3(26.8, 2.5, 3.4), 0.0, Color(0.55, 0.62, 0.70)],
	["drum", Vector3(26.1, 2.5, 3.5), 40.0, Color(0.70, 0.52, 0.34)],
]

const OLD_WHITE := Color(0.92, 0.91, 0.88, 0.7)
const OLD_YELLOW := Color(0.92, 0.72, 0.22, 0.8)
const HALF_MARKS := [
	["oil", Vector3(4.0, 0.0, 4.6), 30.0, Vector2(2.4, 2.4)],
	["oil", Vector3(-12.0, 0.0, 9.6), 90.0, Vector2(2.0, 2.0)],
	["puddle", Vector3(-20.4, 0.0, 16.0), 10.0, Vector2(4.0, 2.6)],
	["puddle", Vector3(8.6, 0.0, 13.4), 200.0, Vector2(4.4, 3.0)],
	["puddle", Vector3(-9.0, 0.0, 27.0), 110.0, Vector2(4.2, 2.8)],
	["oil", Vector3(14.2, 0.0, 19.8), 200.0, Vector2(1.9, 1.9)],
	["spill", Vector3(-6.0, 0.0, 30.6), 60.0, Vector2(2.8, 2.4)],
	["spill", Vector3(15.6, 0.0, 16.6), 0.0, Vector2(2.6, 2.6)],
	["oil", Vector3(-7.6, 0.0, 5.2), 140.0, Vector2(2.0, 2.0)],
	["track", Vector3(9.6, 0.0, 21.0), 6.0, Vector2(2.1, 5.8)],
	["skid", Vector3(-2.0, 0.0, 26.0), 72.0, Vector2(1.8, 4.6)],
	["track", Vector3(-26.8, 0.0, 26.8), 84.0, Vector2(2.1, 5.6)],
	["skid", Vector3(-10.8, 0.0, 21.4), 12.0, Vector2(1.8, 4.6)],
	["track", Vector3(22.0, 0.0, 26.0), 86.0, Vector2(2.1, 5.6)],
	["crack", Vector3(2.0, 0.0, 14.6), 20.0, Vector2(3.0, 3.0)],
	["crack", Vector3(-17.4, 0.0, 6.0), 110.0, Vector2(2.8, 2.8)],
	["crack", Vector3(-24.0, 0.0, 11.0), 260.0, Vector2(2.8, 2.8)],
	["drain", Vector3(-4.0, 0.0, 14.6), 0.0, Vector2(0.8, 0.8)],
	["drain", Vector3(-18.0, 0.0, 26.0), 90.0, Vector2(0.8, 0.8)],
	["manhole", Vector3(8.0, 0.0, 5.8), 0.0, Vector2(1.0, 1.0)],
	["manhole", Vector3(-28.0, 0.0, 8.0), 0.0, Vector2(1.0, 1.0)],
	["hatch", Vector3(9.4, 0.0, 17.4), 0.0, Vector2(2.6, 3.8), OLD_YELLOW],
	["hatch", Vector3(17.2, 0.0, 6.4), 0.0, Vector2(2.6, 2.2), OLD_YELLOW],
	["arrow", Vector3(0.8, 0.0, 27.4), 0.0, Vector2(1.6, 2.4), OLD_WHITE],
	["number", Vector3(-24.4, 0.0, 17.0), 40.0, Vector2(2.6, 2.6), OLD_WHITE],
	# 벽과 상자
	["streak", Vector3(10.79, 5.2, 14.9), -90.0, Vector2(2.4, 1.8), Color(1, 1, 1, 0.7), true],
	["streak", Vector3(16.8, 5.0, 7.79), 180.0, Vector2(2.4, 2.0), Color(1, 1, 1, 0.7), true],
	["leak", Vector3(25.4, 1.5, 7.79), 180.0, Vector2(2.4, 2.8), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(27.21, 1.5, 11.6), 90.0, Vector2(2.4, 2.8), Color(1, 1, 1, 0.8), true],
	["posters", Vector3(-6.0, 1.6, 28.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["posters", Vector3(22.0, 1.6, 28.69), 180.0, Vector2(1.3, 1.3), Color.WHITE, true],
	["leak", Vector3(-21.0, 1.9, 29.31), 0.0, Vector2(2.6, 2.4), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(7.4, 1.9, 29.31), 0.0, Vector2(2.6, 2.4), Color(1, 1, 1, 0.8), true],
	["streak", Vector3(-31.94, 2.6, 18.0), 90.0, Vector2(2.8, 2.6), Color(1, 1, 1, 0.8), true],
	["leak", Vector3(-31.94, 2.4, 5.4), 90.0, Vector2(2.6, 3.4), Color(1, 1, 1, 0.8), true],
	["number", Vector3(4.6, 1.5, 19.62), 0.0, Vector2(1.2, 1.2), OLD_WHITE, true],
	["letter", Vector3(-5.6, 1.5, 22.62), 0.0, Vector2(1.2, 1.2), OLD_WHITE, true],
]


static func build(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var work := Sculpt.new()
	for turn: float in [0.0, PI]:
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		_column(work)
		_pipe_runs(work)
	work.at(Transform3D.IDENTITY)
	_crossover(work)
	work.finish(map, "TwinTowers", 0.6)
	for turn: float in [0.0, 180.0]:
		var out := Basis(Vector3.UP, deg_to_rad(turn)) * (COLUMN + Vector3(0.0, 12.9, RADIUS + 0.12))
		Kit.add_sign(map, out, turn, "07", 1.5, Color(0.14, 0.16, 0.18))


## 증류탑 하나: 둘레 발판의 난간, 옆으로 내려오는 굵은 관, 사다리와 둥근 울, 꼭대기의 관과 등.
static func _column(work: Sculpt) -> void:
	var up := Vector3.UP
	for deck: float in DECKS:
		var edge := RADIUS + 0.76
		for index in 12:
			var turn := Basis(up, TAU * index / 12.0)
			var foot := COLUMN + up * (deck + 0.12) + turn * Vector3(0.0, 0.0, edge)
			work.beam(foot, foot + up * 1.0, 0.05, YELLOW)
			for y: float in [0.55, 1.0]:
				work.box(foot + up * y, Vector3(1.1, 0.045, 0.045), YELLOW, turn)
			if index % 2 == 0:
				work.beam(
					COLUMN + up * (deck - 0.9) + turn * Vector3(0, 0, RADIUS),
					COLUMN + up * (deck - 0.12) + turn * Vector3(0, 0, edge - 0.08), 0.09, STEEL
				)
	for ring: float in [0.5, 3.0, 5.6, 6.9, 9.2, 13.4, 17.4]:
		work.tube(COLUMN + up * ring, COLUMN + up * (ring + 0.16), RADIUS + 0.05, STEEL, -1.0, 24)
	# 바깥쪽(진영과 옆 마당을 보는 쪽)으로 내려오는 관
	var side := COLUMN + Vector3(-RADIUS - 0.24, 0.0, 0.2)
	work.tube(side + up * 0.2, side + up * 16.6, 0.2, PIPE, -1.0, 10)
	work.tube(side + up * 16.6, COLUMN + up * 17.4, 0.2, PIPE, -1.0, 10)
	for y: float in [3.4, 6.2, 9.4, 12.6, 15.4]:
		work.tube(side + up * y, side + up * (y + 0.12), 0.27, RUST, -1.0, 10)
		work.beam(side + up * y, COLUMN + up * y, 0.08, STEEL)
	# 사다리: 4 m 위부터
	for x: float in [-0.22, 0.22]:
		var rail := COLUMN + Vector3(x, 0.0, RADIUS + 0.2)
		work.beam(rail + up * 3.4, rail + up * 10.6, 0.045, YELLOW)
	for step in 20:
		var rung := COLUMN + Vector3(0.0, 3.6 + step * 0.35, RADIUS + 0.2)
		work.beam(rung - Vector3.RIGHT * 0.22, rung + Vector3.RIGHT * 0.22, 0.035, YELLOW)
	# 꼭대기: 둥근 지붕 위로 뻗은 배기관과 붉은 등
	work.tube(COLUMN + up * TALL, COLUMN + up * 21.6, 0.3, PIPE, 0.24, 10)
	work.tube(COLUMN + up * 21.6, COLUMN + up * 21.8, 0.34, RED, -1.0, 10)
	work.tube(
		COLUMN + Vector3(0.7, 18.6, 0), COLUMN + Vector3(0.7, 22.8, 0), 0.05, WHITE, 0.03, 6
	)
	work.tube(
		COLUMN + Vector3(0.7, 22.8, 0), COLUMN + Vector3(0.7, 23.05, 0), 0.13, Color(0.95, 0.24, 0.16),
		0.1, 8
	)


## 두 탑을 잇는 굵은 관 둘과 그 사이의 가새: 어디서 봐도 쌍둥이로 읽힌다.
static func _crossover(work: Sculpt) -> void:
	var twin := Vector3(-COLUMN.x, 0.0, -COLUMN.z)
	var up := Vector3.UP
	for level: Array in [[12.0, 0.26, PIPE], [12.9, 0.18, RUST], [16.4, 0.3, PIPE]]:
		var lift := up * float(level[0])
		work.tube(COLUMN + lift, twin + lift, level[1], level[2], -1.0, 12)
	work.beam(COLUMN + up * 11.5, twin + up * 11.5, 0.16, YELLOW, 0.26)
	var steps := 6
	for index in steps:
		var from := COLUMN.lerp(twin, (index + 0.6) / (steps + 0.2))
		work.beam(from + up * 11.5, from + up * 12.7, 0.08, YELLOW)
	for index in 3:
		var valve := COLUMN.lerp(twin, 0.3 + index * 0.2) + up * 16.4
		work.tube(valve, valve + up * 0.6, 0.06, STEEL, -1.0, 6)
		work.ring(valve + up * 0.62, up, 0.24, 0.04, RED)


## 벽을 따라가는 관: 조종실 위쪽 띠와 진영 뒷벽.
static func _pipe_runs(work: Sculpt) -> void:
	for run: Array in [
		[Vector3(10.64, 3.02, 8.0), Vector3(10.64, 3.02, 22.0), 0.1, PIPE],
		[Vector3(10.6, 6.05, 7.9), Vector3(10.6, 6.05, 22.1), 0.12, RUST],
		[Vector3(-31.8, 3.75, 2.0), Vector3(-31.8, 3.75, 38.0), 0.1, PIPE],
		[Vector3(-31.8, 3.5, 2.0), Vector3(-31.8, 3.5, 38.0), 0.07, RUST],
	]:
		var from: Vector3 = run[0]
		var to: Vector3 = run[1]
		work.tube(from, to, run[2], run[3], -1.0, 8)
		for index in 7:
			var spot := from.lerp(to, (index + 0.5) / 7.0)
			work.box(spot, Vector3(0.3, 0.3, 0.08), DARK)
