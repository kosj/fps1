extends RefCounted
## Compound의 집들이 상자로 보이지 않게 하는 마감: 벽 밑의 벽돌 굽, 난간 벽의 갓돌, 문과 창의 테두리,
## 방 안의 두 색 칠과 벽돌 바닥, 천장의 들보, 깔개, 선반, 전선과 빗물 홈통. maps/compound/decor_compound.gd가
## 부른다. 보이기만 하고 충돌은 없다: 벽에서 25 cm 안쪽, 바닥에서 2 cm 안쪽, 머리 위에만 둔다.

const Kit := preload("res://maps/arena_kit.gd")
const Rooms := preload("res://game/world/rooms.gd")
const Sculpt := preload("res://game/world/sculpt.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const Furniture := preload("res://game/world/furniture.gd")
const Masonry := preload("res://game/world/masonry.gd")
const Turned := preload("res://maps/turned.gd")

const WALLS := ["plaster"]
const CEILING := 2.95
## 방 안의 칠. 가운데 집은 하나뿐이고 나머지 둘은 북쪽에도 짝이 있다.
const CENTER_ROOM := {
	"area": AABB(Vector3(-7.8, 0.0, -5.8), Vector3(15.6, CEILING, 11.6)), "walls": WALLS,
	"low": "plaster_teal", "belt": 1.12, "high": "plaster_lime", "floor": "paving",
}
const HALF_ROOMS := [
	{"area": AABB(Vector3(5.2, 0.0, 10.2), Vector3(13.6, CEILING, 8.6)), "walls": WALLS,
		"low": "plaster_ochre", "belt": 0.95, "high": "plaster_lime", "floor": "paving"},
	{"area": AABB(Vector3(-4.4, 0.0, 21.8), Vector3(10.2, CEILING, 5.4)), "walls": WALLS,
		"low": "plaster_teal", "belt": 1.3, "high": "plaster_lime", "floor": "paving"},
]
const PLINTH := 0.38
## 지붕판의 바깥 둘레(x, z에서 본 사각형): 판의 옆면을 회벽 테로 두르고 윗면은 볕에 바랜 골판이다.
const HALF_ROOFS := [Rect2(4.8, 9.8, 14.4, 9.4), Rect2(-5.0, 21.4, 11.4, 6.2)]
const CENTER_ROOFS := [Rect2(-8.25, -6.3, 16.5, 12.6)]
const ROOF_TOP := 3.2
## 지붕 테의 높이와 두께(m). 지붕 바닥보다 KERB만큼 솟는다.
const RIM := Vector2(0.34, 0.08)
const KERB := 0.035
## 골판 한 장의 길이(m).
const SHEET := 1.9
## 문과 창: [바깥 벽면의 구멍 가운데, 구멍 크기, 바라보는 각도(도), 문인지]. 벽 두께는 0.4 m다.
const HOLES := [
	[Vector3(2.0, 1.6, 6.2), Vector2(2.0, 1.2), 0.0, false],
	[Vector3(-4.0, 1.2, 6.2), Vector2(2.4, 2.4), 0.0, true],
	[Vector3(9.6, 1.6, 9.8), Vector2(2.0, 1.2), 180.0, false],
	[Vector3(15.2, 1.2, 9.8), Vector2(2.4, 2.4), 180.0, true],
	[Vector3(4.8, 1.2, 15.0), Vector2(2.4, 2.4), -90.0, true],
	[Vector3(10.6, 1.2, 19.2), Vector2(2.4, 2.4), 0.0, true],
	[Vector3(8.2, 1.2, 0.0), Vector2(2.4, 2.4), 90.0, true],
	[Vector3(-2.4, 1.2, 21.4), Vector2(2.4, 2.4), 180.0, true],
	[Vector3(3.7, 1.6, 21.4), Vector2(2.2, 1.2), 180.0, false],
	[Vector3(4.0, 1.2, 27.6), Vector2(2.4, 2.4), 0.0, true],
]
const THICK := 0.4

const WOOD := Color(0.36, 0.25, 0.16)
const PALE_WOOD := Color(0.52, 0.40, 0.27)
const DARK := Color(0.10, 0.09, 0.09)
const STEEL := Color(0.42, 0.43, 0.43)
const BRASS := Color(0.62, 0.48, 0.22)
const GLOW := Color(1.3, 1.16, 0.86)
const SILL := Color(0.62, 0.55, 0.44)
const CREAM := Color(0.80, 0.72, 0.56)
const WINE := Color(0.42, 0.19, 0.17)
const OCHRE := Color(0.62, 0.45, 0.22)
const INDIGO := Color(0.22, 0.27, 0.38)
const OLIVE := Color(0.36, 0.42, 0.22)
const CLAY := Color(0.56, 0.34, 0.22)
const GOODS := [CLAY, OCHRE, INDIGO, CREAM, OLIVE]

## 들보: [시작, 끝]. 천장에 붙는다(높이는 CEILING).
const BEAMS := [
	[Vector2(-6.5, 0.0), Vector2(-6.5, 5.8)], [Vector2(-5.0, 0.0), Vector2(-5.0, 5.8)],
	[Vector2(-3.5, 0.0), Vector2(-3.5, 5.8)], [Vector2(-2.06, 0.0), Vector2(-2.06, 5.8)],
	[Vector2(6.5, 0.0), Vector2(6.5, 5.8)], [Vector2(5.0, 0.0), Vector2(5.0, 5.8)],
	[Vector2(3.5, 0.0), Vector2(3.5, 5.8)], [Vector2(2.06, 0.0), Vector2(2.06, 5.8)],
	[Vector2(-2.0, 1.66), Vector2(2.0, 1.66)], [Vector2(0.0, 1.7), Vector2(0.0, 5.8)],
	[Vector2(6.8, 10.2), Vector2(6.8, 18.8)], [Vector2(8.4, 10.2), Vector2(8.4, 18.8)],
	[Vector2(10.0, 10.2), Vector2(10.0, 18.8)], [Vector2(11.6, 10.2), Vector2(11.6, 18.8)],
	[Vector2(13.2, 10.2), Vector2(13.2, 18.8)], [Vector2(14.8, 10.2), Vector2(14.8, 18.8)],
	[Vector2(-3.0, 21.8), Vector2(-3.0, 27.2)], [Vector2(-1.5, 21.8), Vector2(-1.5, 27.2)],
	[Vector2(0.0, 21.8), Vector2(0.0, 27.2)], [Vector2(3.0, 21.8), Vector2(3.0, 27.2)],
	[Vector2(4.5, 21.8), Vector2(4.5, 27.2)],
]
## 천장에 매단 등: 방 안의 불빛(maps/compound/compound.gd)이 있는 자리.
const LAMPS := [
	Vector3(-5.0, 2.5, 0.0), Vector3(11.4, 2.5, 14.5), Vector3(-1.6, 2.5, 24.2),
	Vector3(3.6, 2.5, 24.6),
]
## 방바닥의 깔개: [가운데, 크기, 도는 각도(도), 바탕색, 무늬색].
const MATS := [
	[Vector3(-5.4, 0.0, 3.0), Vector2(2.2, 3.2), 4.0, WINE, OCHRE],
	[Vector3(5.9, 0.0, 1.6), Vector2(1.8, 2.8), -8.0, INDIGO, CREAM],
	[Vector3(9.4, 0.0, 15.4), Vector2(2.4, 3.6), 88.0, INDIGO, OCHRE],
	[Vector3(15.0, 0.0, 14.2), Vector2(1.8, 2.8), 12.0, WINE, CREAM],
	[Vector3(-2.6, 0.0, 23.6), Vector2(1.7, 2.6), 86.0, OCHRE, WINE],
	[Vector3(3.8, 0.0, 24.4), Vector2(1.7, 2.6), 3.0, INDIGO, CREAM],
]
## 벽 선반: [벽면의 자리(선반 윗면), 길이, 바라보는 각도(도)].
const SHELVES := [
	[Vector3(7.8, 1.52, 4.0), 1.8, -90.0], [Vector3(7.8, 1.98, 4.0), 1.8, -90.0],
	[Vector3(-6.9, 1.6, 5.8), 1.3, 180.0], [Vector3(-7.8, 1.6, 3.9), 1.8, 90.0],
	[Vector3(5.2, 1.5, 11.7), 1.6, 90.0], [Vector3(5.2, 1.96, 11.7), 1.6, 90.0],
	[Vector3(7.0, 1.6, 18.8), 1.8, 180.0], [Vector3(15.6, 1.6, 18.8), 2.0, 180.0],
	[Vector3(12.4, 1.6, 10.2), 1.8, 0.0],
	[Vector3(-4.4, 1.35, 24.4), 2.8, 90.0], [Vector3(-4.4, 1.82, 24.4), 2.8, 90.0],
	[Vector3(5.8, 1.35, 25.4), 2.0, -90.0], [Vector3(5.8, 1.82, 25.4), 2.0, -90.0],
	[Vector3(0.6, 1.6, 27.2), 2.2, 180.0],
]
## 벽에 기댄 자루와 항아리: [벽면의 자리, 바라보는 각도(도), 개수].
const SACKS := [
	[Vector3(-7.8, 0.0, 2.2), 90.0, 3], [Vector3(6.8, 0.0, 5.8), 180.0, 3],
	[Vector3(5.2, 0.0, 17.9), 90.0, 3], [Vector3(-4.4, 0.0, 22.7), 90.0, 3],
	[Vector3(5.8, 0.0, 23.0), -90.0, 4], [Vector3(13.4, 0.0, 9.8), 180.0, 2],
	[Vector3(-12.2, 0.0, 21.7), 180.0, 3], [Vector3(16.4, 0.0, 22.5), 180.0, 3],
]
## 맵의 상자(maps/compound/compound.gd)를 대신하는 가구: [상자의 바닥 가운데, 크기, 무엇인지].
const FURNITURE := [
	[Vector3(-2.8, 0.0, 2.6), Vector3(2.0, 1.2, 2.0), "counter"],
	[Vector3(-7.0, 0.0, 4.8), Vector3(1.4, 1.0, 1.4), "oven"],
	[Vector3(14.4, 0.0, 17.6), Vector3(3.0, 1.2, 1.2), "counter"],
	[Vector3(7.6, 0.0, 11.8), Vector3(2.0, 1.2, 2.0), "bunk"],
]
## 벽을 따라 놓은 방석: [벽면의 바닥, 바라보는 각도(도), 개수].
const CUSHIONS := [
	[Vector3(-0.9, 0.0, 5.8), 180.0, 4], [Vector3(12.3, 0.0, 10.2), 0.0, 4],
	[Vector3(-7.8, 0.0, -3.4), 90.0, 4], [Vector3(1.8, 0.0, 27.2), 180.0, 2],
]
## 집과 집 사이의 전선: [한쪽 끝, 다른 쪽 끝, 늘어짐]. 모두 지붕 위나 머리 위다.
const WIRES := [
	[Vector3(5.4, 5.3, 18.9), Vector3(-10.0, 5.0, 21.9), 0.5],
	[Vector3(5.4, 5.2, 18.9), Vector3(-9.0, 6.6, 17.2), 0.4],
	[Vector3(18.9, 5.3, 18.9), Vector3(19.0, 5.0, 22.7), 0.25],
	[Vector3(8.0, 4.1, 6.0), Vector3(11.0, 4.1, 10.0), 0.2],
	[Vector3(-19.0, 5.0, 26.0), Vector3(-23.9, 4.1, 26.0), 0.2],
	[Vector3(6.2, 3.5, 24.6), Vector3(10.6, 4.9, 24.6), 0.25],
]
## 벽을 타고 내려오는 홈통: [벽면의 자리(윗끝), 바라보는 각도(도)].
const SPOUTS := [
	[Vector3(-7.4, 3.0, 6.2), 0.0], [Vector3(8.2, 3.0, 5.4), 90.0],
	[Vector3(4.8, 3.0, 18.7), -90.0], [Vector3(18.7, 3.0, 9.8), 180.0],
	[Vector3(-10.1, 4.5, 21.7), 180.0], [Vector3(19.4, 4.5, 22.5), 180.0],
	[Vector3(-4.8, 3.0, 27.0), -90.0], [Vector3(6.2, 3.0, 22.2), 90.0],
]


static func build(map: Node3D) -> void:
	var rooms: Array = [CENTER_ROOM] + HALF_ROOMS
	for room: Dictionary in HALF_ROOMS:
		var twin := room.duplicate()
		var area: AABB = room["area"]
		twin["area"] = AABB(Vector3(-area.end.x, area.position.y, -area.end.z), area.size)
		rooms.append(twin)
	Rooms.paint(map, rooms)
	_trim(map)
	_roofs(map)
	var work := Sculpt.new()
	for turn: float in [0.0, PI]:
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		_ceilings(work)
		for mat: Array in MATS:
			_mat(work, mat)
		for index in SHELVES.size():
			_shelf(work, SHELVES[index], index)
		for row: Array in SACKS:
			_sacks(work, row)
		for item: Array in FURNITURE:
			_furnish(work, turn, item)
		for row: Array in CUSHIONS:
			var way := Basis(Vector3.UP, turn + deg_to_rad(row[1]))
			work.at(Transform3D(way, Basis(Vector3.UP, turn) * (row[0] as Vector3)))
			Furniture.cushions(work, row[2], [WINE, OCHRE, INDIGO])
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		for wire: Array in WIRES:
			_wire(work, wire[0], wire[1], wire[2])
		for spout: Array in SPOUTS:
			_spout(work, spout[0], float(spout[1]))
	work.finish(map, "RoomThings", 0.85)


## 벽 밑의 벽돌 굽, 난간 벽의 갓돌, 구멍의 테두리. 맵과 같은 재질의 상자라 맵의 상자와 한 메시로 합쳐진다.
static func _trim(map: Node3D) -> void:
	var bricks := []
	var limes := []
	for box: Array in map.get("layout_boxes"):
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		if not str(box[2]) in WALLS:
			continue
		var foot := center.y - size.y * 0.5
		var thin := minf(size.x, size.z)
		# 0.5 m 담은 game/world/fittings.gd가 굽과 갓돌을 달았다.
		if foot < 0.05 and (thin < 0.45 or thin > 1.0):
			var base := Vector3(center.x, PLINTH * 0.5, center.z)
			bricks.append([base, Vector3(size.x + 0.05, PLINTH, size.z + 0.05)])
		elif foot > 3.0 and thin < 0.45:
			var top := Vector3(center.x, foot + size.y - 0.02, center.z)
			limes.append_array(Masonry.coping(
				[top, Vector3(size.x + 0.1, 0.10, size.z + 0.1), Turned.yaw_of(box)]))
		elif foot < 0.05 and size.y > 4.0 and thin > 1.0:
			_crown(limes, center + Vector3.UP * size.y * 0.5, size)
	for turn: float in [0.0, PI]:
		for hole: Array in HOLES:
			_hole(limes, Basis(Vector3.UP, turn), hole)
	Kit.add_box_batch(map, bricks, Surfaces.material("brick"))
	Kit.add_box_batch(map, limes, Surfaces.material("plaster_lime"))


## 속이 찬 집의 지붕 둘레: 낮은 난간 턱과 그 위의 갓돌.
static func _crown(into: Array, top: Vector3, size: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		for long_x: bool in [true, false]:
			var out := Vector3(0, 0, side) if long_x else Vector3(side, 0, 0)
			var along := Vector3(size.x, 0, 0) if long_x else Vector3(0, 0, size.z - 0.6)
			var row := along + out.abs() * 0.34 + Vector3.UP * 0.12
			var spot := top + out * (size * 0.5 - Vector3.ONE * 0.13) + Vector3.UP * 0.05
			into.append_array(Masonry.coping([spot, row, 0.0]))


## 지붕: 윗면은 볕에 바랜 골판이고 판과 판이 겹친 자리마다 턱이 있다. 판의 옆면은 회벽 테로 가린다.
static func _roofs(map: Node3D) -> void:
	var rims := []
	var spreads := []
	var laps := []
	for box: Array in map.get("layout_boxes"):
		if str(box[2]) != "roof":
			continue
		var size: Vector3 = box[1]
		var corner: Vector3 = box[0] - size * 0.5
		spreads.append({"area": AABB(Vector3(corner.x, ROOF_TOP, corner.z), size), "walls": [],
			"floor": "roof_sheet"})
		var count := floori(size.z / SHEET)
		for index in range(1, count):
			var at := Vector3(box[0].x, ROOF_TOP + 0.006, corner.z + size.z * index / count)
			laps.append([at, Vector3(size.x - 0.1, 0.022, 0.09)])
	Rooms.paint(map, spreads)
	var plots := CENTER_ROOFS.duplicate()
	for plot: Rect2 in HALF_ROOFS:
		plots.append_array([plot, Rect2(-plot.end, plot.size)])
	for plot: Rect2 in plots:
		var middle := plot.get_center()
		var y := ROOF_TOP + KERB - RIM.x * 0.5
		for side: float in [-1.0, 1.0]:
			var out := plot.size * 0.5 + Vector2.ONE * (RIM.y * 0.5 - 0.005)
			rims.append([Vector3(middle.x, y, middle.y + side * out.y),
				Vector3(plot.size.x + RIM.y * 2.0, RIM.x, RIM.y)])
			rims.append([Vector3(middle.x + side * out.x, y, middle.y),
				Vector3(RIM.y, RIM.x, plot.size.y)])
	Kit.add_box_batch(map, rims, Surfaces.material("plaster_lime"))
	Kit.add_box_batch(map, laps, Surfaces.material("roof"))


## 구멍 하나의 테두리: 바깥은 양옆, 안쪽은 양옆과 위. 창에는 안쪽에도 턱이 있다.
static func _hole(into: Array, twin: Basis, hole: Array) -> void:
	var turn := twin * Basis(Vector3.UP, deg_to_rad(float(hole[2])))
	var spot := twin * (hole[0] as Vector3)
	var size: Vector2 = hole[1]
	var door: bool = hole[3]
	var parts := []
	for z: float in [0.0, -THICK]:
		for side: float in [-1.0, 1.0]:
			var x := side * (size.x * 0.5 + 0.075)
			parts.append([Vector3(x, 0.0, z), Vector3(0.15, size.y, 0.07)])
	parts.append([Vector3(0.0, size.y * 0.5 + 0.08, -THICK), Vector3(size.x + 0.36, 0.16, 0.08)])
	if not door:
		var sill := Vector3(0.0, -size.y * 0.5 - 0.045, -THICK - 0.04)
		parts.append([sill, Vector3(size.x + 0.4, 0.09, 0.16)])
	for part: Array in parts:
		into.append([spot + turn * (part[0] as Vector3), (turn * (part[1] as Vector3)).abs()])


static func _ceilings(work: Sculpt) -> void:
	for beam: Array in BEAMS:
		var from: Vector2 = beam[0]
		var to: Vector2 = beam[1]
		var middle := (from + to) * 0.5
		var size := Vector3(absf(to.x - from.x), 0.1, absf(to.y - from.y))
		size.x = maxf(size.x, 0.13)
		size.z = maxf(size.z, 0.13)
		work.box(Vector3(middle.x, CEILING - 0.05, middle.y), size, WOOD)
	for lamp: Vector3 in LAMPS:
		var top := Vector3(lamp.x, CEILING, lamp.z)
		work.tube(lamp + Vector3.UP * 0.12, top, 0.008, DARK, -1.0, 5)
		work.tube(lamp, lamp + Vector3.UP * 0.13, 0.17, BRASS, 0.035, 12)
		work.dome(lamp + Vector3.DOWN * 0.005, 0.055, GLOW, Vector3.DOWN, 8, 3)
	# 문턱: 벽돌 바닥과 흙바닥이 만나는 자리
	for hole: Array in HOLES:
		if hole[3]:
			var turn := Basis(Vector3.UP, deg_to_rad(float(hole[2])))
			var spot: Vector3 = hole[0]
			var at := Vector3(spot.x, 0.0, spot.z) + turn * Vector3(0.0, 0.0, -THICK * 0.5)
			work.box(at, Vector3((hole[1] as Vector2).x, 0.036, THICK + 0.1), SILL, turn)


static func _furnish(work: Sculpt, turn: float, item: Array) -> void:
	work.at(Transform3D(Basis(Vector3.UP, turn), Basis(Vector3.UP, turn) * (item[0] as Vector3)))
	match item[2]:
		"counter":
			Furniture.counter(work, item[1], WINE)
		"oven":
			Furniture.oven(work, item[1])
		"bunk":
			Furniture.bunk(work, item[1], [INDIGO, OCHRE])
	work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))


static func _mat(work: Sculpt, item: Array) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(float(item[2])))
	var spot: Vector3 = item[0]
	var size: Vector2 = item[1]
	var base: Color = item[3]
	var trim: Color = item[4]
	work.box(spot, Vector3(size.x, 0.024, size.y), trim, turn)
	work.box(spot, Vector3(size.x * 0.9, 0.028, size.y * 0.93), base, turn)
	work.box(spot, Vector3(size.x * 0.76, 0.032, size.y * 0.82), trim.darkened(0.25), turn)
	work.box(spot, Vector3(size.x * 0.72, 0.036, size.y * 0.79), base.lightened(0.05), turn)
	for index in 3:
		var at := spot + turn * Vector3(0.0, 0.0, (index - 1) * size.y * 0.25)
		var diamond := turn * Basis(Vector3.UP, PI * 0.25)
		var wide := size.x * 0.26
		work.box(at, Vector3(wide, 0.040, wide), trim, diamond)
		work.box(at, Vector3(wide * 0.55, 0.044, wide * 0.55), base, diamond)
	for end: float in [-1.0, 1.0]:
		var hem := spot + turn * Vector3(0.0, 0.0, end * (size.y * 0.5 + 0.04))
		work.box(hem, Vector3(size.x * 0.96, 0.014, 0.09), CREAM, turn)


## 선반과 그 위의 물건: 항아리, 상자, 깡통. 벽에서 23 cm 나온다.
static func _shelf(work: Sculpt, item: Array, pick: int) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(float(item[2])))
	var spot: Vector3 = item[0]
	var long: float = item[1]
	work.box(spot + turn * Vector3(0, -0.015, 0.115), Vector3(long, 0.03, 0.23), PALE_WOOD, turn)
	for side: float in [-1.0, 1.0]:
		var foot := spot + turn * Vector3(side * long * 0.36, -0.2, 0.02)
		work.beam(foot, spot + turn * Vector3(side * long * 0.36, -0.03, 0.2), 0.03, WOOD)
	var x := -long * 0.5 + 0.14
	var index := pick
	while x < long * 0.5 - 0.1:
		var at := spot + turn * Vector3(x, 0.0, 0.12)
		var color: Color = GOODS[(index * 3) % GOODS.size()]
		match index % 4:
			0:
				work.tube(at, at + Vector3.UP * 0.12, 0.05, color, 0.085, 7)
				work.tube(at + Vector3.UP * 0.12, at + Vector3.UP * 0.21, 0.085, color, 0.045, 7)
				x += 0.24
			1:
				work.box(at + Vector3.UP * 0.09, Vector3(0.2, 0.18, 0.15), color.darkened(0.1), turn)
				x += 0.29
			2:
				for step in 2:
					var can := at + turn * Vector3(step * 0.12, 0.0, 0.0)
					work.tube(can, can + Vector3.UP * 0.14, 0.05, color.lerp(STEEL, 0.4), -1.0, 7)
				x += 0.33
			_:
				work.box(at + Vector3.UP * 0.04, Vector3(0.26, 0.08, 0.16), color, turn)
				work.box(at + Vector3.UP * 0.11, Vector3(0.22, 0.06, 0.14), GOODS[index % 5], turn)
				x += 0.34
		index += 1


## 벽에 기댄 곡물 자루들. 무릎 높이라 뒤에 숨을 수 없다.
static func _sacks(work: Sculpt, row: Array) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(float(row[1])))
	for index in int(row[2]):
		var high := 0.40 + 0.06 * float((index * 5) % 3)
		var foot: Vector3 = (row[0] as Vector3) + turn * Vector3(index * 0.4, 0.0, 0.19)
		var color := CREAM.darkened(0.14 + 0.1 * float(index % 2))
		var top := foot + turn * Vector3(0.0, high, -0.04)
		work.tube(foot, foot.lerp(top, 0.35), 0.15, color, 0.18, 8)
		work.tube(foot.lerp(top, 0.35), foot.lerp(top, 0.8), 0.18, color, 0.13, 8)
		work.tube(foot.lerp(top, 0.8), top, 0.09, color.darkened(0.1), 0.13, 8)
		work.dome(foot.lerp(top, 0.97), 0.11, GOODS[(index + 1) % 5], Vector3.UP, 8, 3)


static func _wire(work: Sculpt, from: Vector3, to: Vector3, sag: float) -> void:
	var last := from
	for index in range(1, 9):
		var share := index / 8.0
		var spot := from.lerp(to, share) + Vector3.DOWN * sag * 4.0 * share * (1.0 - share)
		work.beam(last, spot, 0.014, DARK)
		last = spot
	for end: Vector3 in [from, to]:
		work.box(end, Vector3(0.07, 0.11, 0.07), STEEL)


static func _spout(work: Sculpt, top: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var out := turn * Vector3(0.0, 0.0, 0.05)
	var foot := Vector3(top.x, 0.12, top.z)
	work.tube(foot + out, top + out, 0.04, STEEL.darkened(0.15), -1.0, 8)
	work.tube(foot + out, foot + out * 3.0 + Vector3.DOWN * 0.07, 0.04, STEEL.darkened(0.15), -1.0, 8)
	work.box(top + out * 1.2 + Vector3.UP * 0.07, Vector3(0.2, 0.16, 0.12), STEEL, turn)
	for share: float in [0.15, 0.55, 0.9]:
		work.box(foot.lerp(top, share) + out * 0.7, Vector3(0.13, 0.03, 0.08), DARK, turn)
