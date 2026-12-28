extends RefCounted
## Depot의 창고와 배차 사무실 안: 두 색으로 칠한 벽, 콘크리트 바닥과 노란 통로 선, 철골 기둥과 지붕 보, 형광등,
## 전선 홈통, 짐이 실린 선반. maps/depot/decor_depot.gd가 부른다. 보이기만 하고 충돌은 없다: 벽에서 25 cm
## 안쪽, 선반 상자의 겉 6 cm, 중이층에서 뛰어도 닿지 않는 지붕 밑에만 둔다.

const Rooms := preload("res://game/world/rooms.gd")
const Sculpt := preload("res://game/world/sculpt.gd")
const Marks := preload("res://game/world/container_marks.gd")

const HALL := AABB(Vector3(12.2, 0.0, 6.2), Vector3(17.4, 6.4, 19.6))
const OFFICE := AABB(Vector3(18.8, 0.0, 26.2), Vector3(11.2, 3.1, 6.6))
const HALF_ROOMS := [
	{"area": HALL, "walls": ["shed"], "low": "shed_dado", "belt": 1.35, "high": "shed_pale",
		"floor": "slab_floor"},
	{"area": OFFICE, "walls": ["wall", "shed"], "low": "office_dado", "belt": 1.1,
		"high": "office_pale", "floor": "slab_floor"},
]
## 방 안에 선 이 재질의 두꺼운 상자(벽은 0.4 m다)는 짐 선반으로 보이게 한다.
const RACK_KIND := "shed"
const RACK_THICK := 0.6
## 바닥의 노란 통로 선: [시작, 끝](x, z).
const LINES := [
	[Vector2(13.6, 10.8), Vector2(13.6, 25.4)], [Vector2(16.2, 17.4), Vector2(16.2, 25.4)],
	[Vector2(16.2, 11.4), Vector2(16.2, 11.0)], [Vector2(19.0, 6.4), Vector2(19.0, 25.4)],
	[Vector2(24.2, 6.4), Vector2(24.2, 25.4)], [Vector2(19.0, 25.4), Vector2(24.2, 25.4)],
]

const BLUE := Color(0.20, 0.31, 0.46)
const ORANGE := Color(0.72, 0.36, 0.13)
const FRAME := Color(0.30, 0.33, 0.35)
const GREY := Color(0.55, 0.57, 0.58)
const DARK := Color(0.12, 0.12, 0.13)
const SHEET := Color(0.34, 0.38, 0.41)
const WHITE := Color(0.82, 0.82, 0.78)
const TUBE := Color(2.4, 2.4, 2.2)
const RED := Color(0.62, 0.16, 0.12)
const YELLOW := Color(0.88, 0.68, 0.18, 0.85)
const CARTONS := [
	Color(0.62, 0.47, 0.31), Color(0.55, 0.41, 0.27), Color(0.68, 0.54, 0.37),
	Color(0.36, 0.42, 0.36), Color(0.44, 0.47, 0.50),
]


static func build(map: Node3D) -> void:
	var rooms: Array = HALF_ROOMS.duplicate()
	for room: Dictionary in HALF_ROOMS:
		var twin := room.duplicate()
		var area: AABB = room["area"]
		twin["area"] = AABB(Vector3(-area.end.x, area.position.y, -area.end.z), area.size)
		rooms.append(twin)
	Rooms.paint(map, rooms)
	var work := Sculpt.new()
	var paint := Marks.new()
	for turn: float in [0.0, PI]:
		var half := Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		work.at(half)
		_hall(work)
		_office(work)
		for line: Array in LINES:
			_line(paint, half, line[0], line[1])
	for rack: Array in racks(map.get("layout_boxes")):
		var size: Vector3 = rack[1]
		var turn := Basis.IDENTITY if size.x > size.z else Basis(Vector3.UP, PI * 0.5)
		work.at(Transform3D(turn, rack[0]))
		_rack(work, Vector3(maxf(size.x, size.z), size.y, minf(size.x, size.z)))
	work.finish(map, "RoomThings", 0.7)
	paint.finish(map)


## 배치 표에서 창고와 사무실 안의 선반 상자를 찾는다: [가운데, 크기].
static func racks(boxes: Array) -> Array:
	return boxes.filter(func(box: Array) -> bool:
		var size: Vector3 = box[1]
		var at: Vector3 = box[0]
		var twin := Vector3(-at.x, at.y, -at.z)
		var inside := false
		for area: AABB in [HALL, OFFICE]:
			inside = inside or area.has_point(at) or area.has_point(twin)
		return inside and box[2] == RACK_KIND and minf(size.x, size.z) > RACK_THICK)


## 창고: 벽의 기둥, 지붕 보와 도리, 형광등, 벽의 전선 홈통과 배전함, 중이층 밑의 보.
static func _hall(work: Sculpt) -> void:
	var from := HALL.position
	var to := HALL.end
	for z: float in [6.9, 11.7, 16.6, 20.1, 25.3]:
		_girder(work, Vector3(from.x, 6.24, z), Vector3(to.x, 6.24, z), 0.26)
		for x: float in [from.x + 0.07, to.x - 0.07]:
			# 창(z 13 ~ 16)과 문(z 7.8 ~ 10.2, 20.6 ~ 23.4)을 비켜 선 기둥
			work.box(Vector3(x, 3.1, z), Vector3(0.14, 6.2, 0.04), FRAME)
			for lip: float in [-0.09, 0.09]:
				work.box(Vector3(x, 3.1, z + lip), Vector3(0.14, 6.2, 0.025), FRAME)
	for x: float in [14.6, 18.0, 21.4, 24.8, 28.2]:
		work.box(Vector3(x, 6.34, 16.0), Vector3(0.08, 0.1, 19.4), FRAME)
	for index in 6:
		var spot := Vector3([17.0, 23.6][index % 2], 5.98, [9.3, 14.2, 19.6][floori(index * 0.5)])
		work.box(spot, Vector3(0.24, 0.05, 1.5), GREY)
		for side: float in [-0.06, 0.06]:
			work.box(spot + Vector3(side, -0.04, 0.0), Vector3(0.045, 0.04, 1.42), TUBE)
		for end: float in [-0.6, 0.6]:
			work.beam(spot + Vector3(0, 0, end), Vector3(spot.x, 6.4, spot.z + end), 0.015, DARK)
	# 벽을 두르는 전선 홈통
	for x: float in [from.x + 0.06, to.x - 0.06]:
		work.box(Vector3(x, 5.55, 16.0), Vector3(0.12, 0.06, 19.2), GREY)
	work.box(Vector3(20.9, 5.55, to.z - 0.06), Vector3(17.2, 0.06, 0.12), GREY)
	for spot: Vector3 in [
		Vector3(29.52, 1.5, 21.6), Vector3(29.52, 1.5, 22.3), Vector3(12.28, 1.5, 11.8)
	]:
		var side := -1.0 if spot.x > 20.0 else 1.0
		work.box(spot, Vector3(0.16, 0.62, 0.46), GREY)
		work.box(spot + Vector3(side * 0.085, 0.0, 0.0), Vector3(0.012, 0.54, 0.38), WHITE)
		work.box(spot + Vector3(side * 0.1, 0.05, 0.12), Vector3(0.03, 0.1, 0.03), RED)
		work.tube(spot + Vector3.UP * 0.3, Vector3(spot.x, 5.5, spot.z), 0.02, GREY, -1.0, 6)
	# 중이층 밑: 갑판을 받치는 보와 등
	for x: float in [13.4, 15.2, 17.0, 18.8, 20.6, 22.4, 24.2]:
		work.box(Vector3(x, 2.9, 8.3), Vector3(0.1, 0.1, 4.1), FRAME)
	for z: float in [6.8, 8.6, 10.4, 12.2, 14.0, 15.8, 17.6]:
		work.box(Vector3(27.1, 2.9, z), Vector3(5.0, 0.1, 0.1), FRAME)
	for spot: Vector3 in [Vector3(16.1, 2.9, 8.3), Vector3(21.5, 2.9, 8.3), Vector3(27.0, 2.9, 13.1)]:
		work.box(spot, Vector3(1.2, 0.05, 0.2), GREY)
		work.box(spot + Vector3.DOWN * 0.03, Vector3(1.1, 0.03, 0.1), TUBE)


## 두 벽 사이의 I형 보: 위아래 날개와 가는 몸.
static func _girder(work: Sculpt, from: Vector3, to: Vector3, tall: float) -> void:
	var middle := (from + to) * 0.5
	var long := from.distance_to(to)
	work.box(middle, Vector3(long, tall, 0.03), FRAME)
	for side: float in [-1.0, 1.0]:
		var flange := middle + Vector3.UP * side * (tall * 0.5 - 0.015)
		work.box(flange, Vector3(long, 0.03, 0.17), FRAME)


## 배차 사무실: 천장의 등, 벽의 칠판과 시계, 서류 선반.
static func _office(work: Sculpt) -> void:
	for x: float in [21.4, 26.6]:
		work.box(Vector3(x, 3.06, 29.6), Vector3(0.6, 0.07, 1.3), GREY)
		work.box(Vector3(x, 3.02, 29.6), Vector3(0.48, 0.02, 1.18), TUBE)
	# 배차판: 흰 바탕에 색 쪽지
	var board := Vector3(25.4, 1.75, 32.78)
	work.box(board, Vector3(2.3, 1.15, 0.04), FRAME)
	work.box(board, Vector3(2.2, 1.05, 0.05), WHITE)
	for index in 14:
		var spot := board + Vector3(-0.95 + (index % 7) * 0.31, 0.24 - floorf(index / 7.0) * 0.42, 0.0)
		var note: Color = [WHITE.darkened(0.25), ORANGE, BLUE, CARTONS[2]][(index * 5) % 4]
		work.box(spot, Vector3(0.22, 0.28, 0.062), note)
	work.tube(Vector3(28.0, 2.35, 32.8), Vector3(28.0, 2.35, 32.75), 0.17, DARK, -1.0, 16)
	work.tube(Vector3(28.0, 2.35, 32.8), Vector3(28.0, 2.35, 32.745), 0.15, WHITE, -1.0, 16)
	work.box(Vector3(28.0, 2.40, 32.742), Vector3(0.014, 0.11, 0.01), DARK)
	work.box(Vector3(28.04, 2.35, 32.742), Vector3(0.08, 0.014, 0.01), DARK)
	for y: float in [1.45, 1.9]:
		work.box(Vector3(18.92, y, 30.9), Vector3(0.24, 0.03, 1.7), GREY)
		for index in 8:
			var tall := 0.24 + 0.05 * float((index * 7) % 3)
			var file := Vector3(18.92, y + 0.015 + tall * 0.5, 30.2 + index * 0.2)
			var color: Color = [BLUE, CARTONS[0], RED, FRAME, CARTONS[4]][(index * 3) % 5]
			work.box(file, Vector3(0.2, tall, 0.13), color)


## 짐 선반: 상자의 겉에 붙인 기둥, 가로대, 칸마다의 짐. 긴 쪽이 x인 자리에서 그린다.
static func _rack(work: Sculpt, size: Vector3) -> void:
	var long := size.x
	var deep := size.z
	var bays := maxi(roundi(long / 2.2), 1)
	var scale := size.y / 2.5
	var levels := [-1.17 * scale, -0.42 * scale, 0.40 * scale, 1.21 * scale]
	for side: float in [-1.0, 1.0]:
		var turn := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		var z := deep * 0.5
		work.face(turn * Vector3(0, 0, z + 0.004), Vector2(long, size.y), DARK, turn)
		for bay in bays + 1:
			var x := (float(bay) / bays - 0.5) * (long - 0.06)
			work.box(turn * Vector3(x, 0, z + 0.022), Vector3(0.08, size.y, 0.05), BLUE, turn)
		for y: float in levels:
			work.box(turn * Vector3(0, y, z + 0.02), Vector3(long - 0.1, 0.1, 0.045), ORANGE, turn)
		for bay in bays:
			for level in 3:
				var floor_at: float = levels[level] + 0.05
				var left := (float(bay) / bays - 0.5) * (long - 0.06) + 0.08
				_load(work, turn, Vector3(left, floor_at, z), [long / bays - 0.2, bay * 3 + level])
		# 짧은 끝: 철판과 가새
		var end := Basis(Vector3.UP, side * PI * 0.5)
		work.face(end * Vector3(0, 0, long * 0.5 + 0.004), Vector2(deep, size.y), SHEET, end)
		for post: float in [-1.0, 1.0]:
			var leg := end * Vector3(post * (deep * 0.5 - 0.04), 0, long * 0.5 + 0.02)
			work.box(leg, Vector3(0.08, size.y, 0.045), BLUE, end)
		for step in 4:
			var y := (step * 0.25 - 0.48) * size.y
			var tilt := 1.0 if step % 2 == 0 else -1.0
			work.beam(
				end * Vector3(-tilt * 0.42, y, long * 0.5 + 0.015),
				end * Vector3(tilt * 0.42, y + size.y * 0.24, long * 0.5 + 0.015), 0.035, BLUE
			)


## 선반 한 칸의 짐: 크기가 다른 상자들을 왼쪽부터 채운다. look은 [칸의 폭, 고를 수]다.
static func _load(work: Sculpt, turn: Basis, at: Vector3, look: Array) -> void:
	var x := at.x
	var index: int = look[1]
	while x < at.x + float(look[0]) - 0.3:
		var wide := minf(0.42 + 0.13 * float((index * 5) % 4), at.x + float(look[0]) - x)
		var tall := 0.34 + 0.08 * float((index * 3) % 4)
		var color: Color = CARTONS[(index * 7) % CARTONS.size()]
		var push := 0.008 * float(index % 3)
		var spot := Vector3(x + wide * 0.5, at.y + tall * 0.5, at.z + push)
		work.box(turn * spot, Vector3(wide - 0.03, tall, 0.036), color, turn)
		# 테이프와 딱지
		var tape := spot + Vector3(0, 0, 0.019)
		work.face(turn * tape, Vector2(wide - 0.03, 0.05), color.lightened(0.18), turn)
		if index % 2 == 0:
			var tag := tape + Vector3(wide * 0.22, -tall * 0.24, 0.002)
			work.face(turn * tag, Vector2(0.13, 0.09), WHITE, turn)
		x += wide
		index += 1


static func _line(paint: Marks, half: Transform3D, from: Vector2, to: Vector2) -> void:
	var long := from.distance_to(to)
	var along := Vector3(to.x - from.x, 0.0, to.y - from.y).normalized()
	var turn := Basis(Vector3.UP.cross(along), along, Vector3.UP)
	var count := maxi(roundi(long / 0.9), 1)
	for index in count:
		var middle := from.lerp(to, (index + 0.5) / count)
		var place := half * Transform3D(turn, Vector3(middle.x, 0.0, middle.y))
		paint.patch(place, Vector2(0.09, long / count), YELLOW)
