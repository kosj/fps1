extends RefCounted
## 부두에 붙은 양머리 카페리의 겉모습. 걸어 다니는 부분(부두 쪽 절반)의 상자는 harbor.gd에 있고, 여기서는
## 그 위의 칠과 살, 그리고 경기장 벽 너머 바다 쪽 절반을 그린다. 충돌은 없다.
## 남쪽 절반만 짜고 북쪽은 z = 0에 비춘다(배의 앞뒤가 같다).

const Sculpt := preload("res://game/world/sculpt.gd")
const Kit := preload("res://maps/arena_kit.gd")
const Breeze := preload("res://game/world/breeze.gd")

const NAVY := Color(0.17, 0.23, 0.31)
const BOOT := Color(0.34, 0.15, 0.12)
const WHITE := Color(0.80, 0.80, 0.77)
const CREAM := Color(0.74, 0.70, 0.60)
const DECK := Color(0.27, 0.34, 0.33)
const GLASS := Color(0.08, 0.11, 0.14)
const STEEL := Color(0.45, 0.47, 0.49)
const DARK := Color(0.12, 0.13, 0.15)
const TYRE := Color(0.09, 0.09, 0.09)
const ROPE := Color(0.56, 0.47, 0.32)
const BOAT := Color(0.72, 0.38, 0.14)
const AMBER := Color(0.86, 0.66, 0.18)
const SIGNALS := [
	Color(0.62, 0.16, 0.12), Color(0.88, 0.87, 0.82), Color(0.84, 0.64, 0.16), Color(0.14, 0.26, 0.44),
]

## 뱃전의 바깥면(x), 바다 쪽 뱃전(x), 배의 끝(z), 난간벽 윗면, 갑판, 물 밑.
const SIDE := 16.8
const SEAWARD := 35.5
const STERN := 27.2
## 선교 위 돛대의 밑동.
const MAST := Vector3(30.2, 10.6, 0.0)
const RAIL := 4.25
const FLOOR := 3.2
const KEEL := -2.2


static func build(map: Node3D) -> void:
	var work := Sculpt.new()
	for place: Transform3D in map.call("twin_places"):
		work.at(place)
		_quay_side(work)
		_sea_side(work)
		_upper(work)
		_car_deck(work)
	work.at(Transform3D.IDENTITY)
	_mast(work)
	work.finish(map, "Ferry", 0.6)
	for z: float in [21.2, -21.2]:
		Kit.add_sign(map, Vector3(SIDE - 0.02, 3.62, z), -90.0, "MV HALCYON", 0.62, NAVY)


## 부두 쪽 뱃전: 난간 손잡이, 흰 띠, 방현재와 매단 타이어, 계선줄, 현창 테.
static func _quay_side(work: Sculpt) -> void:
	for part: Vector2 in [Vector2(1.2, 13.2), Vector2(15.6, STERN)]:
		var middle := (part.x + part.y) * 0.5
		var long := part.y - part.x
		work.box(Vector3(17.0, RAIL + 0.05, middle), Vector3(0.56, 0.1, long), WHITE)
		work.box(Vector3(SIDE, FLOOR - 0.02, middle), Vector3(0.05, 0.12, long), WHITE)
	for part: Vector2 in [Vector2(0.0, 7.0), Vector2(11.0, STERN)]:
		var middle := (part.x + part.y) * 0.5
		var long := part.y - part.x
		work.box(Vector3(SIDE - 0.02, 0.62, middle), Vector3(0.1, 0.26, long), DARK)
		work.box(Vector3(SIDE - 0.01, 0.12, middle), Vector3(0.05, 0.24, long), BOOT)
	for z: float in [6.2, 12.2, 17.4, 20.2, 23.2, 26.4]:
		work.ring(Vector3(SIDE - 0.12, 0.98, z), Vector3.LEFT, 0.33, 0.11, TYRE)
		work.tube(Vector3(SIDE - 0.06, 1.3, z), Vector3(SIDE - 0.02, RAIL, z), 0.018, ROPE, -1.0, 5)
	# 옆문(차에서 내린 사람이 드나드는 문)의 테
	for z: float in [7.0, 11.0]:
		work.box(Vector3(SIDE - 0.02, 1.35, z), Vector3(0.08, 2.7, 0.14), AMBER)
	work.box(Vector3(SIDE - 0.02, 2.72, 9.0), Vector3(0.08, 0.14, 4.14), AMBER)
	# 계선줄: 뱃전 위의 구멍에서 부두의 기둥으로
	for line: Array in [[11.9, 14.0], [11.9, 6.4], [24.6, 26.6], [24.6, 18.8]]:
		var post := Vector3(16.3, 0.74, float(line[0]))
		var hole := Vector3(SIDE - 0.03, 2.95, float(line[1]))
		var sag := (post + hole) * 0.5 - Vector3.UP * 0.35
		work.tube(post, sag, 0.03, ROPE, -1.0, 5)
		work.tube(sag, hole, 0.03, ROPE, -1.0, 5)
		work.box(hole, Vector3(0.06, 0.3, 0.44), DARK)
	for turn in 3:
		for z: float in [11.9, 24.6]:
			work.ring(Vector3(16.3, 0.5 + turn * 0.07, z), Vector3.UP, 0.29, 0.03, ROPE)


## 경기장 벽 너머: 바다 쪽 갑판과 뱃전, 둥글린 배 끝, 차가 오르내리는 램프.
static func _sea_side(work: Sculpt) -> void:
	var wide := SEAWARD - 31.0
	var middle := 31.0 + wide * 0.5
	work.box(Vector3(middle, 4.3, STERN * 0.5), Vector3(wide, 0.3, STERN), DECK)
	work.box(Vector3(SEAWARD, (RAIL + 1.2 + KEEL) * 0.5, STERN * 0.5 - 1.6),
		Vector3(0.4, RAIL + 1.2 - KEEL, STERN - 3.2), NAVY)
	work.box(Vector3(SEAWARD + 0.03, -1.1, STERN * 0.5 - 1.6), Vector3(0.4, 1.0, STERN - 3.2), BOOT)
	work.box(Vector3(SEAWARD, RAIL + 1.25, STERN * 0.5 - 1.6), Vector3(0.6, 0.1, STERN - 3.2), WHITE)
	# 끝의 모따기
	work.beam(
		Vector3(SEAWARD, 1.6, STERN - 3.3), Vector3(SEAWARD - 3.6, 1.6, STERN - 0.1), 0.4, NAVY, 7.6
	)
	work.box(Vector3(31.2, 1.6, STERN - 0.1), Vector3(2.0, 7.6, 0.4), NAVY)
	# 구명정 둘과 매다는 팔
	for z: float in [9.4, 16.8]:
		var hull := Vector3(SEAWARD - 0.7, 6.9, z)
		work.box(hull, Vector3(1.7, 0.7, 5.0), BOAT)
		work.box(hull - Vector3.UP * 0.5, Vector3(1.0, 0.5, 4.0), BOAT.darkened(0.25))
		work.box(hull + Vector3.UP * 0.62, Vector3(1.4, 0.6, 3.6), WHITE)
		for end: float in [-1.0, 1.0]:
			work.box(hull + Vector3(0, 0.05, end * 2.75), Vector3(0.9, 0.55, 0.6), BOAT)
			var arm := Vector3(SEAWARD - 2.1, 4.4, z + end * 1.8)
			work.beam(arm, arm + Vector3(0.0, 3.6, 0.0), 0.16, WHITE)
			work.beam(arm + Vector3(0.0, 3.6, 0.0), arm + Vector3(1.4, 4.0, 0.0), 0.16, WHITE)
			work.beam(arm + Vector3(1.4, 4.0, 0.0), arm + Vector3(1.4, 2.9, 0.0), 0.05, DARK)
	# 올려 접은 차량 램프: 배 끝의 문 위에 비스듬히 서 있다
	for x: float in [20.0, 25.0]:
		work.beam(Vector3(x, 6.3, STERN), Vector3(x, 5.0, STERN + 0.05), 0.12, DARK)
		work.box(Vector3(x, 1.4, STERN + 0.04), Vector3(0.18, 2.8, 0.1), AMBER)
	work.box(Vector3(22.5, 2.86, STERN + 0.04), Vector3(5.2, 0.14, 0.1), AMBER)
	work.box(Vector3(23.4, 6.44, STERN - 0.2), Vector3(13.4, 0.1, 0.56), NAVY)
	for z: float in [STERN + 0.03]:
		for x: float in [18.4, 27.6]:
			work.tube(Vector3(x, 5.3, z), Vector3(x, 5.3, z + 0.08), 0.3, DARK, -1.0, 12)
			work.tube(Vector3(x, 5.3, z), Vector3(x, 5.3, z + 0.1), 0.2, CREAM, -1.0, 12)


## 갑판실과 선교, 굴뚝. 상자는 harbor.gd의 CENTER_OBJECTS다.
static func _upper(work: Sculpt) -> void:
	# 갑판실(x 28.4, 높이 3.2 ~ 6.2)의 문과 창
	work.box(Vector3(28.38, 4.2, 2.6), Vector3(0.05, 2.0, 0.9), DARK)
	work.box(Vector3(28.36, 4.2, 2.6), Vector3(0.05, 1.86, 0.76), CREAM)
	work.ring(Vector3(28.33, 4.75, 2.6), Vector3.LEFT, 0.15, 0.03, STEEL)
	work.pane(Vector3(28.37, 5.0, 0.7), Vector3(0.05, 0.7, 1.2), GLASS)
	work.box(Vector3(30.0, 6.2, 4.05), Vector3(4.0, 0.12, 0.2), NAVY)
	# 선교(x 25.8 ~ 33.4, 높이 6.2 ~ 9.2): 둘러친 창과 창살, 옆으로 내민 날개, 난간
	work.pane(Vector3(25.78, 8.1, 2.7), Vector3(0.06, 1.0, 5.3), GLASS)
	work.pane(Vector3(29.6, 8.1, 5.52), Vector3(7.4, 1.0, 0.06), GLASS)
	for index in 6:
		work.box(Vector3(25.76, 8.1, index * 1.08), Vector3(0.1, 1.0, 0.1), WHITE)
		work.box(Vector3(26.0 + index * 1.45, 8.1, 5.54), Vector3(0.1, 1.0, 0.1), WHITE)
	work.box(Vector3(25.76, 6.75, 2.75), Vector3(0.05, 0.5, 5.5), NAVY)
	work.box(Vector3(29.6, 6.75, 5.54), Vector3(7.6, 0.5, 0.05), NAVY)
	work.box(Vector3(29.4, 9.26, 2.8), Vector3(8.6, 0.14, 6.2), WHITE)
	for x: float in [25.3, 27.4, 29.5, 31.6, 33.6]:
		work.beam(Vector3(x, 9.3, 5.8), Vector3(x, 10.2, 5.8), 0.05, STEEL)
	for y: float in [9.75, 10.2]:
		work.beam(Vector3(25.3, y, 5.8), Vector3(33.6, y, 5.8), 0.045, STEEL)
		work.beam(Vector3(25.3, y, 0.0), Vector3(25.3, y, 5.8), 0.045, STEEL)
	# 바다 쪽 객실: 벽 너머의 긴 선실과 창 줄
	work.box(Vector3(33.0, 6.0, 11.4), Vector3(2.4, 3.2, 12.0), WHITE)
	work.box(Vector3(33.0, 7.7, 11.4), Vector3(2.8, 0.14, 12.4), NAVY)
	for index in 7:
		work.pane(Vector3(31.78, 6.3, 6.4 + index * 1.66), Vector3(0.05, 0.8, 1.0), GLASS)
	# 굴뚝: 남색 띠와 검은 머리
	var funnel := Vector3(32.8, 7.7, 9.4)
	work.box(funnel + Vector3(0, 2.4, 0), Vector3(1.9, 4.8, 3.0), CREAM)
	work.box(funnel + Vector3(0, 3.3, 0), Vector3(1.96, 1.1, 3.06), NAVY)
	work.box(funnel + Vector3(0, 4.9, 0), Vector3(2.0, 0.5, 3.1), DARK)
	for z: float in [-0.8, 0.0, 0.8]:
		work.tube(funnel + Vector3(0, 5.1, z), funnel + Vector3(0, 5.7, z), 0.2, DARK, -1.0, 8)
	# 갑판 위 등과 통풍통
	for spot: Vector3 in [Vector3(28.9, FLOOR, 24.6), Vector3(18.0, FLOOR, 25.6)]:
		work.tube(spot, spot + Vector3.UP * 1.3, 0.16, WHITE, -1.0, 10)
		work.tube(
			spot + Vector3(0, 1.3, 0), spot + Vector3(-0.2, 1.62, 0), 0.17, WHITE, 0.3, 12
		)
		work.tube(spot + Vector3(-0.2, 1.62, 0), spot + Vector3(-0.23, 1.66, 0), 0.26, BOOT, -1.0, 12)
	# 화물창 턱의 노란 테
	for box: Array in [
		[Vector3(20.6, 4.22, 4.65), Vector3(2.44, 0.06, 0.34)],
		[Vector3(25.4, 4.22, 4.65), Vector3(2.44, 0.06, 0.34)],
		[Vector3(19.45, 4.22, 3.0), Vector3(0.34, 0.06, 3.04)],
		[Vector3(26.55, 4.22, 3.4), Vector3(0.34, 0.06, 2.24)],
	]:
		work.box(box[0], box[1], AMBER)
	# 선교 불빛을 받치는 돛대 옆 신호등
	work.tube(Vector3(26.4, 9.33, 4.8), Vector3(26.4, 10.1, 4.8), 0.05, STEEL, -1.0, 6)
	work.box(Vector3(26.4, 10.2, 4.8), Vector3(0.3, 0.26, 0.3), DARK)


## 차량 갑판: 천장의 늑골과 배관, 벽의 늑골. 머리 위 2.7 m보다 아래로는 내려오지 않는다.
static func _car_deck(work: Sculpt) -> void:
	for index in 9:
		var z := 5.4 + index * 2.6
		work.box(Vector3(23.4, 2.86, z), Vector3(12.4, 0.18, 0.12), NAVY)
		for x: float in [17.24, 29.8]:
			if x < 20.0 and z > 6.8 and z < 11.2:
				continue
			work.box(Vector3(x, 1.45, z), Vector3(0.09, 2.8, 0.14), NAVY.lightened(0.08))
	for x: float in [18.6, 18.9, 27.9]:
		work.tube(Vector3(x, 2.84, 4.9), Vector3(x, 2.84, 26.8), 0.055, CREAM, -1.0, 6)
	for z: float in [8.0, 13.2, 18.4, 23.6]:
		work.box(Vector3(22.4, 2.76, z), Vector3(1.3, 0.06, 0.2), Color(1.0, 0.92, 0.74))


## 선교 위의 레이더 돛대.
static func _mast(work: Sculpt) -> void:
	var foot := MAST
	work.lattice(foot, foot + Vector3.UP * 6.5, Vector2(1.5, 0.5), 0.12, WHITE, 6)
	for y: float in [3.4, 5.2]:
		work.beam(foot + Vector3(0, y, -2.4), foot + Vector3(0, y, 2.4), 0.1, WHITE)
	work.tube(foot + Vector3.UP * 6.8, foot + Vector3.UP * 9.0, 0.05, WHITE, 0.02, 6)
	work.dome(Vector3(28.6, 10.6, 1.8), 0.6, WHITE)
	work.dome(Vector3(28.6, 10.6, -1.8), 0.45, WHITE)


## 움직이는 것: 돛대의 레이더 막대 둘과, 돛대에서 배의 양 끝까지 맨 신호기 줄.
static func stir(breeze: Breeze) -> void:
	breeze.work.box(MAST + Vector3(-0.9, 3.8, 0), Vector3(0.3, 0.3, 3.0), CREAM)
	breeze.spin(MAST + Vector3(-0.9, 3.8, 0), 2.4)
	breeze.work.box(MAST + Vector3(0, 6.7, 0), Vector3(0.24, 0.24, 2.2), CREAM)
	breeze.spin(MAST, -1.8)
	for end: float in [-1.0, 1.0]:
		var stern := Vector3(24.0, 6.5, end * (STERN - 0.3))
		breeze.pennants(MAST + Vector3.UP * 6.3, stern, 1.1, 0.95, SIGNALS)
