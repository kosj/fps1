extends RefCounted
## Compound의 소품, 자국, 랜드마크(남쪽 첨탑과 북쪽 급수탑). game/world/props.gd의 decorate가 읽는다.
##
## 흙벽 집의 살: 벽 밖으로 나온 서까래 끝, 덧문, 차양, 벽걸이 양탄자, 깃발 줄, 경기장 밖의 야자수.
## 충돌은 없다. 벽에 바짝 붙거나 머리보다 높은 것만 두고, 좌판 위에는 얇은 것만 올려 엄폐물의 높이를
## 바꾸지 않는다. 남쪽 절반만 적고 북쪽은 180도 돌린 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Vehicles := preload("res://game/world/vehicles.gd")
const Kit := preload("res://maps/arena_kit.gd")
const Breeze := preload("res://game/world/breeze.gd")
const Drift := preload("res://game/world/drift.gd")
const Plumes := preload("res://game/world/plumes.gd")
const CompoundRooms := preload("res://maps/compound/compound_rooms.gd")

## 집마다 다른 회벽의 칠: [원래 재질, 구역, 보일 재질]. game/world/map_look.gd가 읽는다.
const PAINTS := [
	# 가구가 겉모습을 대신하는 상자들(compound_rooms.gd의 FURNITURE)
	["crate", AABB(Vector3(-4.0, 0.0, 1.4), Vector3(2.4, 1.4, 2.4)), ""],
	["barrels", AABB(Vector3(-7.9, 0.0, 3.9), Vector3(1.8, 1.2, 1.8)), ""],
	["crate", AABB(Vector3(12.8, 0.0, 16.8), Vector3(3.2, 1.4, 1.6)), ""],
	["crate", AABB(Vector3(6.4, 0.0, 10.6), Vector3(2.4, 1.4, 2.4)), ""],
	["plaster", AABB(Vector3(4.6, 0.0, 9.6), Vector3(14.8, 7.0, 9.8)), "plaster_lime"],
	["plaster", AABB(Vector3(-19.4, 0.0, 21.5), Vector3(10.0, 5.0, 5.4)), "plaster_lime"],
	["plaster", AABB(Vector3(-5.0, 0.0, 21.2), Vector3(11.4, 3.2, 6.6)), "plaster_ochre"],
]

const WOOD := Color(0.36, 0.25, 0.16)
const PALE_WOOD := Color(0.52, 0.40, 0.27)
const SHUTTER := Color(0.30, 0.44, 0.45)
const LIME := Color(0.84, 0.78, 0.66)
const TILE := Color(0.24, 0.42, 0.46)
const CLAY := Color(0.56, 0.34, 0.22)
const DARK := Color(0.10, 0.09, 0.09)
const STEEL := Color(0.42, 0.43, 0.43)
const RUST := Color(0.40, 0.25, 0.17)
const CREAM := Color(0.80, 0.72, 0.56)
const WINE := Color(0.42, 0.19, 0.17)
const OCHRE := Color(0.62, 0.45, 0.22)
const INDIGO := Color(0.22, 0.27, 0.38)
const TRUNK := Color(0.36, 0.28, 0.20)
const LEAF := Color(0.24, 0.31, 0.15)

## 벽 밖으로 나온 서까래 끝: [시작, 끝, 바깥 방향, 개수].
const VIGAS := [
	[Vector3(-7.7, 2.74, 6.2), Vector3(7.7, 2.74, 6.2), Vector3.BACK, 17],
	[Vector3(-8.2, 2.74, 1.8), Vector3(-8.2, 2.74, 5.6), Vector3.LEFT, 5],
	[Vector3(8.2, 2.74, 1.8), Vector3(8.2, 2.74, 5.6), Vector3.RIGHT, 5],
	[Vector3(4.8, 2.74, 10.4), Vector3(4.8, 2.74, 18.6), Vector3.LEFT, 10],
	[Vector3(5.6, 2.74, 9.8), Vector3(18.4, 2.74, 9.8), Vector3.FORWARD, 14],
	[Vector3(5.6, 2.74, 19.2), Vector3(18.4, 2.74, 19.2), Vector3.BACK, 14],
	# 진영 앞줄의 집들
	[Vector3(-4.2, 2.74, 21.4), Vector3(5.6, 2.74, 21.4), Vector3.FORWARD, 11],
	[Vector3(-4.2, 2.74, 27.6), Vector3(5.6, 2.74, 27.6), Vector3.BACK, 11],
	[Vector3(-18.8, 3.9, 21.7), Vector3(-10.0, 3.9, 21.7), Vector3.FORWARD, 10],
	[Vector3(-18.8, 3.9, 26.7), Vector3(-10.0, 3.9, 26.7), Vector3.BACK, 10],
	[Vector3(10.9, 3.9, 22.5), Vector3(19.5, 3.9, 22.5), Vector3.FORWARD, 10],
	[Vector3(10.9, 3.9, 27.9), Vector3(19.5, 3.9, 27.9), Vector3.BACK, 10],
]
## 속이 찬 집의 닫힌 문과 덧문 닫은 창: [벽면의 가운데, 크기, 바라보는 각도(도), 문인지].
const FRONTS := [
	[Vector3(-16.6, 1.05, 21.7), Vector2(1.1, 2.1), 180.0, true],
	[Vector3(-18.2, 2.7, 21.7), Vector2(0.9, 1.1), 180.0, false],
	[Vector3(-14.4, 2.7, 21.7), Vector2(0.9, 1.1), 180.0, false],
	[Vector3(-11.6, 2.7, 21.7), Vector2(0.9, 1.1), 180.0, false],
	[Vector3(-9.6, 1.05, 25.4), Vector2(1.1, 2.1), 90.0, true],
	[Vector3(-19.2, 2.6, 23.2), Vector2(0.9, 1.1), -90.0, false],
	[Vector3(-17.6, 1.05, 26.7), Vector2(1.1, 2.1), 0.0, true],
	[Vector3(-15.8, 2.6, 26.7), Vector2(0.9, 1.1), 0.0, false],
	[Vector3(-12.6, 1.05, 29.3), Vector2(1.0, 2.1), 0.0, true],
	[Vector3(13.2, 1.05, 22.5), Vector2(1.1, 2.1), 180.0, true],
	[Vector3(11.6, 2.7, 22.5), Vector2(0.9, 1.1), 180.0, false],
	[Vector3(15.0, 2.7, 22.5), Vector2(0.9, 1.1), 180.0, false],
	[Vector3(18.6, 2.7, 22.5), Vector2(0.9, 1.1), 180.0, false],
	[Vector3(10.5, 2.6, 24.4), Vector2(0.9, 1.1), -90.0, false],
	[Vector3(19.9, 1.05, 24.0), Vector2(1.1, 2.1), 90.0, true],
	[Vector3(19.9, 2.6, 26.2), Vector2(0.9, 1.1), 90.0, false],
	[Vector3(17.0, 1.05, 27.9), Vector2(1.1, 2.1), 0.0, true],
	[Vector3(19.2, 1.6, 12.4), Vector2(0.9, 1.1), 90.0, false],
	[Vector3(19.2, 1.6, 15.6), Vector2(0.9, 1.1), 90.0, false],
	[Vector3(12.4, 1.8, 30.1), Vector2(0.9, 1.0), 0.0, false],
]
## 지붕 난간을 얹는 집: [윗면의 가운데, 크기(x, z)]. 올라설 수 없는 지붕이다(HALF_CLIPS).
const TOPS := [
	[Vector3(-14.4, 4.6, 24.2), Vector2(9.6, 5.0)], [Vector3(15.2, 4.6, 25.2), Vector2(9.4, 5.4)],
	[Vector3(-12.6, 3.4, 28.0), Vector2(4.0, 2.6)], [Vector3(12.4, 3.4, 29.0), Vector2(3.8, 2.2)],
	[Vector3(0.7, 3.2, 24.5), Vector2(11.4, 6.2)],
]
## 창과 문의 나무: [벽면의 가운데(y는 구멍 가운데), 구멍 크기, 바라보는 각도(도), 덧문이 있는지].
const OPENINGS := [
	[Vector3(2.0, 1.6, 6.2), Vector2(2.0, 1.2), 0.0, true],
	[Vector3(-4.0, 1.2, 6.2), Vector2(2.4, 2.4), 0.0, false],
	[Vector3(9.6, 1.6, 9.8), Vector2(2.0, 1.2), 180.0, true],
	[Vector3(15.2, 1.2, 9.8), Vector2(2.4, 2.4), 180.0, false],
	[Vector3(4.8, 1.2, 15.0), Vector2(2.4, 2.4), -90.0, false],
	[Vector3(10.6, 1.2, 19.2), Vector2(2.4, 2.4), 0.0, false],
	[Vector3(8.2, 1.2, 0.0), Vector2(2.2, 2.4), 90.0, false],
	[Vector3(-2.4, 1.2, 21.4), Vector2(2.4, 2.4), 180.0, false],
	[Vector3(3.7, 1.6, 21.4), Vector2(2.2, 1.2), 180.0, true],
	[Vector3(4.0, 1.2, 27.6), Vector2(2.4, 2.4), 0.0, false],
]
## 문 위의 차양: [벽면의 자리, 폭, 각도, 두 색].
const AWNINGS := [
	[Vector3(-4.0, 2.72, 6.2), 3.0, 0.0, WINE, CREAM],
	[Vector3(15.2, 2.72, 9.8), 3.0, 180.0, INDIGO, CREAM],
	[Vector3(10.6, 2.72, 19.2), 3.0, 0.0, OCHRE, CREAM],
	[Vector3(-2.4, 2.72, 21.4), 3.0, 180.0, TILE, CREAM],
	[Vector3(4.0, 2.72, 27.6), 3.0, 0.0, TILE, CREAM],
]
## 벽에 건 양탄자: [자리, 크기, 각도, 바탕색, 무늬색].
const RUGS := [
	[Vector3(-6.66, 1.6, 15.4), Vector2(1.7, 2.3), -90.0, WINE, OCHRE],
	[Vector3(-6.66, 1.6, 17.5), Vector2(1.5, 2.1), -90.0, INDIGO, CREAM],
	[Vector3(-19.94, 1.6, 15.2), Vector2(1.7, 2.2), 90.0, OCHRE, WINE],
	[Vector3(5.9, 1.55, 6.21), Vector2(1.4, 2.0), 0.0, INDIGO, OCHRE],
	[Vector3(4.79, 1.55, 18.0), Vector2(1.2, 2.0), -90.0, WINE, CREAM],
]
## 좌판(maps/compound/compound.gd의 나무 상자) 위에 까는 얇은 쟁반: [가운데, 좌판의 크기, (선택) 돌린 각도].
const STALLS := [
	[Vector3(-16.2, 1.1, 14.0), Vector2(3.0, 1.2)],
	[Vector3(-13.0, 1.1, 5.4), Vector2(3.0, 1.2)],
	[Vector3(-14.4, 1.1, 18.2), Vector2(1.2, 3.0), 20.0],
	[Vector3(-3.4, 1.1, 16.4), Vector2(1.2, 3.0)],
]
## 깃발 줄: 첨탑의 발코니와 급수탑의 난간에서 가운데 집 지붕의 장대와 마당 벽으로.
const FLAG_LINES := [
	[Vector3(-8.3, 8.6, 16.3), Vector3(-7.9, 6.4, 6.0)],
	[Vector3(-11.0, 8.6, 18.2), Vector3(-23.9, 4.3, 14.0)],
	[Vector3(8.2, 7.4, -16.0), Vector3(7.9, 6.4, -6.0)],
]
const PIGEON := Color(0.44, 0.45, 0.48)
## 마을 너머 멀리서 오르는 검은 연기.
const SMOKES := [Vector3(-92.0, 2.0, -64.0), Vector3(74.0, 2.0, 108.0)]
const PALMS := [
	[Vector3(-25.3, 0.0, 1.6), 9.5, 0.4], [Vector3(-25.4, 0.0, 21.8), 11.0, 2.2],
	[Vector3(25.4, 0.0, 6.0), 8.6, 4.0], [Vector3(25.5, 0.0, 30.6), 10.4, 5.4],
	[Vector3(-7.4, 0.0, 33.2), 9.0, 1.2],
]

const CLOTH := Color(0.86, 0.80, 0.68)
const HALF := [
	["wall_lamp", Vector3(-1.2, 2.45, 6.22), 0.0],
	["wall_lamp", Vector3(4.78, 2.45, 13.2), -90.0],
	["wall_lamp", Vector3(12.8, 2.45, 9.78), 180.0],
	["wall_lamp", Vector3(-23.98, 2.8, 16.0), 90.0],
	["wall_lamp", Vector3(-3.0, 2.8, 31.98), 180.0],
	["wall_lamp", Vector3(12.0, 2.8, 31.98), 180.0],
	["power_box", Vector3(7.4, 0.0, 6.44), 0.0, Color(0.9, 0.85, 0.75)],
	["air_unit", Vector3(18.2, 1.9, 9.6), 180.0],
	["air_unit", Vector3(5.6, 1.9, 19.4), 0.0],
	["gas_bottles", Vector3(17.6, 0.0, 19.34), 0.0],
	["boards_lean", Vector3(7.0, 0.0, 19.22), 0.0],
	["boards_lean", Vector3(-23.98, 0.0, 7.8), 90.0],
	["crates_small", Vector3(14.6, 0.0, 19.22), 0.0],
	["crates_small", Vector3(-23.98, 0.0, 12.4), 90.0],
	["crates_small", Vector3(5.22, 0.0, 11.4), 90.0],
	["crates_small", Vector3(19.22, 0.0, 17.4), 90.0],
	["tyre_lean", Vector3(23.98, 0.0, 14.6), -90.0],
	["tyre_lean", Vector3(23.98, 0.0, 15.4), -90.0],
	["boards_lean", Vector3(23.98, 0.0, 19.6), -90.0],
	["pallet_lean", Vector3(-3.0, 0.0, 31.98), 180.0],
	["crates_small", Vector3(8.6, 0.0, 31.98), 180.0],
	["crates_small", Vector3(-22.6, 0.0, 31.98), 180.0],
	["gas_bottles", Vector3(18.2, 0.0, 31.7), 180.0],
	["ladder", Vector3(-23.98, 0.0, 22.6), 90.0],
	# 손이 닿지 않는 위쪽
	["air_unit", Vector3(12.0, 5.4, 15.4), 20.0],
]

const FADED := Color(1.0, 1.0, 1.0, 0.8)
const EARTH := Color(0.80, 0.68, 0.50, 0.8)
const PEBBLE := Color(0.62, 0.52, 0.40, 0.9)
const HALF_MARKS := [
	["dirt", Vector3(-4.0, 0.0, 8.2), 20.0, Vector2(4.2, 4.2), EARTH],
	["dirt", Vector3(-14.6, 0.0, 10.8), 80.0, Vector2(5.0, 5.0), EARTH],
	["dirt", Vector3(0.6, 0.0, 15.0), 200.0, Vector2(3.6, 3.6), EARTH],
	["dirt", Vector3(-7.2, 0.0, 25.6), 90.0, Vector2(3.2, 3.0), EARTH],
	["gravel", Vector3(-18.0, 0.0, 6.4), 40.0, Vector2(2.6, 2.6), PEBBLE],
	["gravel", Vector3(-5.2, 0.0, 18.4), 160.0, Vector2(2.2, 2.2), PEBBLE],
	["gravel", Vector3(14.4, 0.0, 5.0), 10.0, Vector2(2.4, 2.4), PEBBLE],
	["gravel", Vector3(-20.8, 0.0, 17.6), 240.0, Vector2(2.4, 2.4), PEBBLE],
	["track", Vector3(-20.6, 0.0, 9.4), 6.0, Vector2(1.7, 5.0)],
	["track", Vector3(0.6, 0.0, 22.9), 88.0, Vector2(1.7, 5.4)],
	["track", Vector3(-19.4, 0.0, -1.0), 172.0, Vector2(1.7, 5.0)],
	["spill", Vector3(-11.2, 0.0, 10.4), 60.0, Vector2(2.6, 2.6)],
	["oil", Vector3(-20.6, 0.0, 5.4), 120.0, Vector2(1.5, 1.5)],
	["spill", Vector3(10.2, 0.012, 13.0), 10.0, Vector2(2.2, 2.2)],
	["drain", Vector3(3.6, 0.0, 11.0), 0.0, Vector2(0.7, 0.7)],
	["leak", Vector3(-13.0, 1.7, 21.69), 180.0, Vector2(2.0, 2.2), FADED, true],
	["leak", Vector3(6.6, 1.5, 9.79), 180.0, Vector2(2.0, 2.4), FADED, true],
	["streak", Vector3(13.4, 1.8, 19.21), 0.0, Vector2(1.8, 1.8), FADED, true],
	["posters", Vector3(-7.2, 1.5, 6.21), 0.0, Vector2(1.2, 1.2), FADED, true],
	["posters", Vector3(16.6, 1.5, 22.49), 180.0, Vector2(1.3, 1.3), FADED, true],
	["posters", Vector3(-9.59, 1.6, 23.4), 90.0, Vector2(1.3, 1.3), FADED, true],
	["posters", Vector3(-4.81, 1.6, 24.4), -90.0, Vector2(1.2, 1.2), FADED, true],
	["leak", Vector3(-23.92, 2.2, 19.4), 90.0, Vector2(2.4, 3.0), FADED, true],
]


static func build(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var work := Sculpt.new()
	# 바람에 움직이는 것은 따로 모은다: 깃발 줄, 차양과 좌판의 천 자락, 담 너머의 야자수, 하늘의 새.
	var breeze := Breeze.new()
	for turn: float in [0.0, PI]:
		var half := Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		work.at(half)
		breeze.at(half)
		_walls(work, breeze)
		_market(work, breeze)
		for palm: Array in PALMS:
			_palm(breeze, palm[0], palm[1], palm[2])
		Vehicles.truck(work, Vector3(2.5, 0.0, 13.6), Vector3(2.0, 2.5, 3.4), SHUTTER, CREAM)
		work.at(half * Transform3D(Basis(Vector3.UP, deg_to_rad(-14.0)), Vector3(-22.2, 0.0, 4.6)))
		Vehicles.truck(work, Vector3.ZERO, Vector3(2.2, 2.5, 4.0), OCHRE, CREAM.darkened(0.2))
	CompoundRooms.build(map)
	work.at(Transform3D.IDENTITY)
	breeze.at(Transform3D.IDENTITY)
	_minaret(work, Vector3(-9.6, 0.0, 17.6))
	_water_tower(work, Vector3(9.6, 0.0, -17.6))
	for line: Array in FLAG_LINES:
		var from: Vector3 = line[0]
		var to: Vector3 = line[1]
		breeze.pennants(from, to, from.distance_to(to) * 0.07, 0.75, [WINE, CREAM, INDIGO, OCHRE])
	breeze.birds(Vector3(6.0, 27.0, -4.0), 20.0, 6, PIGEON)
	work.finish(map, "Village", 0.85)
	breeze.finish(map)
	Drift.dust(map, Color(1.0, 0.90, 0.74))
	var plumes := Plumes.new()
	for smoke: Vector3 in SMOKES:
		plumes.smoke(smoke, Vector2(1.6, 12.0), 44.0, 26.0, Color(0.30, 0.27, 0.25, 0.55), 14)
	plumes.finish(map)
	Kit.add_sign(map, Vector3(9.6, 9.2, -14.92), 0.0, "WADI WATER", 0.8, Color(0.16, 0.30, 0.31))
	Kit.add_sign(map, Vector3(9.6, 9.2, -20.28), 180.0, "WADI WATER", 0.8, Color(0.16, 0.30, 0.31))


## 벽면의 자리와 각도에서, 가로(x)와 앞(z)을 갖는 자세.
static func _facing(yaw: float) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(yaw))


static func _walls(work: Sculpt, breeze: Breeze) -> void:
	for row: Array in VIGAS:
		var count: int = row[3]
		for index in count:
			var from: Vector3 = (row[0] as Vector3).lerp(row[1], float(index) / (count - 1))
			var reach := 0.24 + 0.07 * float((index * 7) % 3)
			work.tube(from, from + (row[2] as Vector3) * reach, 0.075, WOOD, 0.07, 6)
	for hole: Array in OPENINGS:
		var spot: Vector3 = hole[0]
		var size: Vector2 = hole[1]
		var turn := _facing(hole[2])
		var top := size.y * 0.5
		work.box(
			spot + turn * Vector3(0.0, top + 0.09, 0.03), Vector3(size.x + 0.5, 0.18, 0.14), WOOD, turn
		)
		if not hole[3]:
			continue
		work.box(
			spot + turn * Vector3(0.0, -top - 0.05, 0.05), Vector3(size.x + 0.3, 0.1, 0.18),
			PALE_WOOD, turn
		)
		for side: float in [-1.0, 1.0]:
			var x := side * (size.x * 0.5 + 0.3)
			work.box(
				spot + turn * Vector3(x, 0.0, 0.03), Vector3(0.52, size.y, 0.05), SHUTTER, turn
			)
			for slat in 6:
				work.box(
					spot + turn * Vector3(x, -top + 0.16 + slat * 0.18, 0.065),
					Vector3(0.4, 0.09, 0.03), SHUTTER.darkened(0.18), turn
				)
	for front: Array in FRONTS:
		_front(work, front)
	for top: Array in TOPS:
		var size: Vector2 = top[1]
		for side: float in [-1.0, 1.0]:
			var along := Vector3(0.0, 0.17, side * (size.y * 0.5 - 0.1))
			var across := Vector3(side * (size.x * 0.5 - 0.1), 0.17, 0.0)
			work.box((top[0] as Vector3) + along, Vector3(size.x + 0.08, 0.34, 0.28), LIME)
			work.box((top[0] as Vector3) + across, Vector3(0.28, 0.34, size.y + 0.08), LIME)
	for awning: Array in AWNINGS:
		_awning(work, breeze, awning)
	for rug: Array in RUGS:
		_rug(work, rug)


## 닫힌 나무 문이나 덧문 닫은 창. 벽에서 6 cm 안쪽으로만 나온다.
static func _front(work: Sculpt, item: Array) -> void:
	var spot: Vector3 = item[0]
	var size: Vector2 = item[1]
	var turn := _facing(item[2])
	var color := WOOD.lightened(0.06) if item[3] else SHUTTER
	work.box(spot, Vector3(size.x + 0.2, size.y + 0.1, 0.05), LIME.darkened(0.12), turn)
	work.box(spot, Vector3(size.x, size.y, 0.07), DARK, turn)
	for side: float in [-1.0, 1.0]:
		var leaf := spot + turn * Vector3(side * size.x * 0.25, 0.0, 0.0)
		work.box(leaf, Vector3(size.x * 0.5 - 0.03, size.y - 0.04, 0.09), color, turn)
		for level: float in [-0.32, 0.32]:
			var bar := leaf + turn * Vector3(0.0, level * size.y, 0.0)
			work.box(bar, Vector3(size.x * 0.5 - 0.08, 0.09, 0.12), color.darkened(0.2), turn)
	var lintel := spot + turn * Vector3(0.0, size.y * 0.5 + 0.1, 0.02)
	work.box(lintel, Vector3(size.x + 0.5, 0.14, 0.12), WOOD, turn)
	if not item[3]:
		var sill := spot + turn * Vector3(0.0, -size.y * 0.5 - 0.06, 0.04)
		work.box(sill, Vector3(size.x + 0.3, 0.09, 0.16), LIME, turn)


## 문 위의 줄무늬 차양: 기운 천과 쇠막대 둘, 앞에서 나풀거리는 자락. 머리 위(2.4 m)에 걸린다.
static func _awning(work: Sculpt, breeze: Breeze, item: Array) -> void:
	var turn := _facing(item[2])
	var tilt := turn * Basis(Vector3.RIGHT, 0.32)
	var spot: Vector3 = item[0]
	var width: float = item[1]
	var stripes := 9
	var step := width / stripes
	for index in stripes:
		var x := -width * 0.5 + step * (index + 0.5)
		var color: Color = item[3] if index % 2 == 0 else item[4]
		work.box(spot + turn * Vector3(x, -0.02, 0.42), Vector3(step, 0.03, 0.9), color, tilt)
	breeze.valance(
		spot + turn * Vector3(-width * 0.5, -0.15, 0.86), spot + turn * Vector3(width * 0.5, -0.15, 0.86),
		0.2, stripes, [item[3], item[4]]
	)
	for side: float in [-1.0, 1.0]:
		var x := side * (width * 0.5 - 0.04)
		work.beam(
			spot + turn * Vector3(x, -0.4, 0.02), spot + turn * Vector3(x, -0.17, 0.82), 0.03, STEEL
		)


static func _rug(work: Sculpt, item: Array) -> void:
	var turn := _facing(item[2])
	var spot: Vector3 = item[0]
	var size: Vector2 = item[1]
	var base: Color = item[3]
	var trim: Color = item[4]
	work.tube(
		spot + turn * Vector3(-size.x * 0.55, size.y * 0.5, 0.05),
		spot + turn * Vector3(size.x * 0.55, size.y * 0.5, 0.05), 0.03, WOOD, -1.0, 6
	)
	work.box(spot + turn * Vector3(0, 0, 0.015), Vector3(size.x, size.y, 0.03), trim, turn)
	work.box(
		spot + turn * Vector3(0, 0, 0.02), Vector3(size.x * 0.84, size.y * 0.88, 0.032), base, turn
	)
	for index in 3:
		var y := size.y * (index - 1) * 0.27
		var diamond := turn * Basis(Vector3.BACK, PI * 0.25)
		work.box(spot + turn * Vector3(0, y, 0.026), Vector3(0.34, 0.34, 0.03), trim, diamond)
		work.box(spot + turn * Vector3(0, y, 0.03), Vector3(0.18, 0.18, 0.03), base, diamond)


## 장터: 좌판의 얇은 쟁반과 옆면에 늘어뜨린 천, 벽가의 항아리, 깃발 줄.
static func _market(work: Sculpt, breeze: Breeze) -> void:
	var goods := [OCHRE, CLAY, Color(0.36, 0.42, 0.22), CREAM, WINE]
	for stall: Array in STALLS:
		var size: Vector2 = stall[1]
		var turn := Basis(Vector3.UP, deg_to_rad(stall[2] if stall.size() > 2 else 0.0))
		var place := Transform3D(turn, stall[0])
		var long := size.x > size.y
		for index in 4:
			var along := (index - 1.5) * 0.7
			var spot := place * (Vector3(along, 0.03, 0.0) if long else Vector3(0.0, 0.03, along))
			var tray := Vector3(0.6, 0.06, 0.9) if long else Vector3(0.9, 0.06, 0.6)
			work.box(spot, tray, PALE_WOOD, turn)
			var filling := tray * Vector3(0.88, 1.0, 0.9)
			work.box(spot + Vector3.UP * 0.02, filling, goods[(index * 2) % 5], turn)
		for side: float in [-1.0, 1.0]:
			var out := side * ((size.y if long else size.x) * 0.5 + 0.03)
			var from := Vector3(-side * 1.45, 0.01, out) if long else Vector3(out, 0.01, side * 1.45)
			var to := Vector3(-from.x, 0.01, out) if long else Vector3(out, 0.01, -from.z)
			var tint: Color = [WINE, INDIGO, OCHRE][int(absf(place.origin.z)) % 3]
			breeze.valance(place * from, place * to, 0.42, 5, [tint, tint.darkened(0.12)], 0.02)
	for pot: Array in [
		[Vector3(-7.0, 0.0, 13.3), 0.24], [Vector3(-6.95, 0.0, 13.85), 0.18],
		[Vector3(-0.4, 0.0, 6.5), 0.22], [Vector3(0.1, 0.0, 6.45), 0.16],
		[Vector3(4.5, 0.0, 12.9), 0.22], [Vector3(-23.6, 0.0, 9.0), 0.26],
		[Vector3(17.2, 0.0, 9.5), 0.22],
	]:
		_pot(work, pot[0], pot[1])


static func _pot(work: Sculpt, at: Vector3, radius: float) -> void:
	var up := Vector3.UP * radius
	work.tube(at, at + up * 0.9, radius * 0.62, CLAY, radius, 10)
	work.tube(at + up * 0.9, at + up * 1.8, radius, CLAY, radius * 0.5, 10)
	work.tube(at + up * 1.8, at + up * 2.1, radius * 0.5, CLAY.darkened(0.15), radius * 0.62, 10)


## 첨탑: 흰 회벽 띠와 푸른 타일 띠, 난간을 두른 발코니, 높은 첨두. 급수탑과 짝을 이루는 남쪽 표지다.
## 몸통의 반지름과 높이는 maps/compound/compound.gd의 _show_round와 같다.
static func _minaret(work: Sculpt, base: Vector3) -> void:
	var up := Vector3.UP
	for band: Array in [[2.6, 0.3, LIME], [2.9, 0.42, TILE], [3.32, 0.3, LIME], [6.6, 0.24, TILE],
			[7.1, 0.5, LIME]]:
		var from := base + up * float(band[0])
		work.tube(from, from + up * float(band[1]), 1.36, band[2], -1.0, 20)
	for index in 8:
		var turn := Basis(up, TAU * index / 8.0)
		work.box(base + turn * Vector3(0, 5.0, 1.3), Vector3(0.34, 1.3, 0.08), DARK, turn)
		work.box(base + turn * Vector3(0, 5.72, 1.31), Vector3(0.5, 0.14, 0.1), LIME, turn)
		work.box(base + turn * Vector3(0, 10.1, 0.88), Vector3(0.34, 1.7, 0.08), DARK, turn)
		# 발코니 난간과 받침
		work.box(base + turn * Vector3(0, 8.95, 1.82), Vector3(1.46, 0.09, 0.09), LIME, turn)
		work.box(base + turn * Vector3(0.0, 8.76, 1.82), Vector3(0.08, 0.36, 0.08), LIME, turn)
		work.box(base + turn * Vector3(0.45, 8.76, 1.8), Vector3(0.08, 0.36, 0.08), LIME, turn)
		work.box(base + turn * Vector3(-0.45, 8.76, 1.8), Vector3(0.08, 0.36, 0.08), LIME, turn)
		work.beam(
			base + turn * Vector3(0, 7.3, 1.3), base + turn * Vector3(0, 8.05, 1.8), 0.12, WOOD
		)
	work.tube(base + up * 11.5, base + up * 12.0, 1.2, TILE, 1.25, 20)
	# 둥근 지붕(진영 색) 위로 뻗은 첨두: 멀리서도 가운데 집 너머로 보인다.
	work.tube(base + up * 12.9, base + up * 17.6, 0.24, LIME, 0.05, 10)
	for ball: Array in [[13.7, 0.36], [14.5, 0.27], [15.2, 0.2]]:
		var spot := base + up * float(ball[0])
		work.dome(spot, ball[1], OCHRE, up, 12)
		work.dome(spot, ball[1], OCHRE, -up, 12)
	work.beam(Vector3(-7.9, 4.2, 6.0), Vector3(-7.9, 6.6, 6.0), 0.07, WOOD)


## 급수탑: 벽돌 몸통 위의 통에 쇠테와 난간, 내려오는 관, 사다리, 안테나.
static func _water_tower(work: Sculpt, base: Vector3) -> void:
	var up := Vector3.UP
	for level: float in [7.3, 8.3, 10.1, 11.1]:
		work.tube(base + up * level, base + up * (level + 0.12), 2.64, STEEL, -1.0, 24)
	work.tube(base + up * 6.9, base + up * 7.15, 1.4, STEEL, 2.9, 20)
	for index in 12:
		var turn := Basis(up, TAU * index / 12.0)
		work.beam(
			base + turn * Vector3(0, 7.15, 2.85), base + turn * Vector3(0, 8.05, 2.85), 0.05, STEEL
		)
		work.box(base + turn * Vector3(0, 8.05, 2.85), Vector3(1.52, 0.05, 0.05), STEEL, turn)
		work.box(base + turn * Vector3(0, 7.6, 2.85), Vector3(1.52, 0.04, 0.04), STEEL, turn)
		work.box(base + turn * Vector3(0, 7.18, 2.75), Vector3(1.46, 0.06, 0.4), RUST, turn)
	for index in 6:
		var turn := Basis(up, TAU * index / 6.0)
		work.beam(
			base + turn * Vector3(0, 5.2, 1.3), base + turn * Vector3(0, 6.95, 2.6), 0.14, RUST
		)
	for band: float in [0.5, 2.4, 4.6]:
		work.tube(base + up * band, base + up * (band + 0.14), 1.35, STEEL, -1.0, 20)
	work.tube(base + Vector3(-1.1, 0.0, 1.0), base + Vector3(-1.1, 7.0, 1.0), 0.13, RUST, -1.0, 8)
	for x: float in [-0.2, 0.2]:
		work.beam(base + Vector3(x, 2.6, 1.45), base + Vector3(x, 7.2, 1.45), 0.05, STEEL)
	for step in 14:
		var y := 2.8 + step * 0.32
		work.beam(base + Vector3(-0.2, y, 1.45), base + Vector3(0.2, y, 1.45), 0.035, STEEL)
	work.lattice(
		base + up * 13.6, base + up * 17.8, Vector2(0.6, 0.2), 0.06, STEEL, 6
	)
	work.tube(base + up * 17.8, base + up * 18.1, 0.12, Color(0.7, 0.16, 0.12), 0.1, 8)
	work.beam(Vector3(7.9, 4.2, -6.0), Vector3(7.9, 6.6, -6.0), 0.07, WOOD)


## 경기장 밖의 야자수. 담 너머로 바람에 흔들리는 잎이 보인다.
static func _palm(breeze: Breeze, at: Vector3, height: float, turn: float) -> void:
	var work := breeze.work
	var lean := Vector3(cos(turn), 0.0, sin(turn)) * height * 0.13
	var last := at
	for index in range(1, 6):
		var share := index / 5.0
		var spot := at + lean * share * share + Vector3.UP * height * share
		work.tube(last, spot, 0.24 - share * 0.06, TRUNK, 0.22 - share * 0.07, 7)
		last = spot
	for index in 11:
		var angle := turn + index * TAU / 11.0
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var lift := 0.55 if index % 2 == 0 else 0.15
		var from := last
		for part in 4:
			var to := from + (out + Vector3.UP * lift).normalized() * 0.85
			var width := 0.62 - part * 0.13
			var along := (to - from).normalized()
			var across := along.cross(Vector3.UP).normalized()
			work.face(
				(from + to) * 0.5, Vector2(width, from.distance_to(to)), LEAF.lightened(0.05 * part),
				Basis(across, along, across.cross(along))
			)
			from = to
			lift -= 0.55
	breeze.tree(at, 0.3, turn)
