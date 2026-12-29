extends RefCounted
## Outpost의 소품, 자국, 랜드마크(광장의 무전탑). game/world/props.gd의 decorate가 읽는다.
##
## 겨울 기지의 살: 무전탑의 가새와 접시, 군용 트럭, 통나무 끝, 처마 고드름, 굴뚝, 벽 밑에 쌓인 눈.
## 충돌은 없다. 벽에 바짝 붙거나 머리보다 높은 것만 둔다. 눈더미는 정강이보다 낮다.
## 남쪽 절반만 적고 북쪽은 180도 돌린 것이다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Vehicles := preload("res://game/world/vehicles.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const Kit := preload("res://maps/arena_kit.gd")
const Snow := preload("res://maps/outpost/outpost_snow.gd")
const Furniture := preload("res://game/world/furniture.gd")
const Rooms := preload("res://game/world/rooms.gd")
const Breeze := preload("res://game/world/breeze.gd")
const Drift := preload("res://game/world/drift.gd")
const Plumes := preload("res://game/world/plumes.gd")

const STEEL := Color(0.45, 0.47, 0.50)
const DARK := Color(0.12, 0.13, 0.15)
const RED := Color(0.60, 0.15, 0.12)
const WHITE := Color(0.84, 0.85, 0.86)
const OLIVE := Color(0.30, 0.33, 0.24)
const CANVAS := Color(0.40, 0.41, 0.32)
const ICE := Color(0.78, 0.87, 0.94)
const BARK := Color(0.30, 0.23, 0.18)
const CUT := Color(0.66, 0.52, 0.36)
const BRICK := Color(0.42, 0.30, 0.26)

## 막사(남서쪽)의 처마: maps/outpost/outpost.gd의 CABIN_* 값.
const EAVE_Y := 5.3
const EAVE_X := 6.2
const EAVE_Z := 6.7
const CABIN := Vector3(-18.5, 0.0, 12.0)
## 장작더미가 된 나무 상자: [가운데, 크기].
## 막사의 굴뚝이 선 자리(지붕 위로만 나온다).
const CHIMNEY := Vector3(-14.18, -0.9, 15.9)
## 가구가 겉모습을 대신하는 막사 안의 상자: 이층 침상(궤짝)과 난로(드럼통). maps/outpost/outpost.gd의 상자다.
const PAINTS := [
	["crate", AABB(Vector3(-20.4, 0.0, 14.8), Vector3(2.4, 1.4, 2.4)), ""],
	["barrels", AABB(Vector3(-15.5, 0.0, 15.3), Vector3(1.8, 1.2, 1.8)), ""],
]
const BUNK := [Vector3(-19.2, 0.0, 16.0), Vector3(2.0, 1.2, 2.0)]
const STOVE := [Vector3(-14.6, 0.0, 16.2), Vector3(1.4, 1.0, 1.4)]
const SHELF := [Vector3(-17.0, 0.0, 10.6), Vector3(2.8, 2.5, 0.6)]
## 벽에 붙은 것: [벽면의 바닥, 바라보는 각도(도), 폭(0.64 m 단위), 모포 색의 번호].
const WALL_BUNKS := [
	[Vector3(-18.6, 0.0, 6.2), 0.0, 3, 1], [Vector3(-15.0, 0.0, 6.2), 0.0, 3, 2],
]
const COATS := [Vector3(-21.4, 0.0, 17.8), 180.0, 2]
## 막사 안쪽의 바닥. 문턱에만 눈이 쓸려 들어와 있다: [가운데, 크기].
const CABIN_FLOOR := AABB(Vector3(-23.8, 0.0, 6.2), Vector3(10.6, 5.0, 11.6))
const TRACKED := [
	[Vector3(-18.6, 0.0, 17.7), Vector3(1.15, 0.045, 0.9)],
	[Vector3(-18.1, 0.0, 16.9), Vector3(0.5, 0.03, 0.4)],
	[Vector3(-13.3, 0.0, 13.3), Vector3(0.95, 0.045, 1.1)],
	[Vector3(-14.3, 0.0, 13.8), Vector3(0.45, 0.03, 0.4)],
	[Vector3(-21.3, 0.0, 6.4), Vector3(1.1, 0.045, 0.85)],
	[Vector3(-21.7, 0.0, 7.3), Vector3(0.42, 0.03, 0.4)],
]
const WOOLS := [Color(0.30, 0.33, 0.26), Color(0.40, 0.20, 0.17), Color(0.34, 0.37, 0.42)]
## 남쪽 봉화대의 불통(outpost_towers.gd의 fire_beacon)과, 무전탑 단 위에서 도는 레이더의 자리.
const BEACON := Vector3(26.0, 10.65, 9.0)
const SCANNER := Vector3(1.5, 8.25, -1.5)
const LOGS := [
	[Vector3(-3.6, 0.9, 11.6), Vector3(3.0, 1.8, 1.2)],
	[Vector3(-26.0, 0.9, 2.2), Vector3(1.2, 1.8, 3.0)],
]
## 벽 밑의 눈더미: [가운데, 반지름(가로, 높이, 세로)].
const DRIFTS := [
	[Vector3(-27.6, 0.0, 26.0), Vector3(0.9, 0.34, 2.2)],
	[Vector3(-14.0, 0.0, 35.7), Vector3(3.4, 0.36, 1.0)],
	[Vector3(-1.6, 0.0, 35.8), Vector3(2.6, 0.32, 0.8)],
	[Vector3(-19.0, 0.0, 28.4), Vector3(2.4, 0.28, 0.6)],
	[Vector3(-8.0, 0.0, 27.8), Vector3(2.6, 0.3, 0.7)],
	[Vector3(5.2, 0.0, 22.6), Vector3(1.8, 0.28, 0.6)],
	[Vector3(-6.4, 0.0, 23.0), Vector3(2.8, 0.3, 0.7)],
	[Vector3(-20.0, 0.0, 23.6), Vector3(2.4, 0.26, 0.6)],
	[Vector3(-24.4, 0.0, 16.6), Vector3(0.6, 0.26, 1.5)],
	[Vector3(-12.6, 0.0, 16.4), Vector3(0.6, 0.26, 1.3)],
	[Vector3(-15.0, 0.0, 18.5), Vector3(1.5, 0.26, 0.6)],
	[Vector3(-27.6, 0.0, 5.4), Vector3(0.8, 0.3, 1.8)],
	[Vector3(11.7, 0.0, 15.6), Vector3(0.6, 0.3, 1.8)],
	[Vector3(-9.2, 0.0, 15.4), Vector3(0.7, 0.22, 1.6)],
	[Vector3(14.6, 0.0, 4.6), Vector3(2.0, 0.3, 0.6)],
	[Vector3(26.4, 0.0, 4.6), Vector3(1.5, 0.32, 0.7)],
	[Vector3(15.2, 0.0, 20.6), Vector3(0.7, 0.3, 2.4)],
]

const ARMY := Color(0.66, 0.72, 0.58)
const HALF := [
	["wall_lamp", Vector3(-18.5, 3.0, 18.22), 0.0],
	["wall_lamp", Vector3(-12.78, 2.9, 13.4), 90.0],
	["wall_lamp", Vector3(-21.3, 2.9, 5.78), 180.0],
	["wall_lamp", Vector3(-4.0, 3.0, 35.98), 180.0],
	["wall_lamp", Vector3(10.0, 3.0, 35.98), 180.0],
	["power_box", Vector3(-17.0, 0.0, 5.58), 180.0, ARMY],
	["gas_bottles", Vector3(-15.2, 0.0, 18.36), 0.0],
	["boards_lean", Vector3(-21.8, 0.0, 18.24), 0.0],
	["pallet_lean", Vector3(-13.6, 0.0, 5.76), 180.0],
	["crates_small", Vector3(-18.6, 0.0, 5.74), 180.0],
	["wall_pipes", Vector3(-24.22, 0.0, 7.2), -90.0],
	["ladder", Vector3(-24.22, 0.0, 15.2), -90.0],
	# 막사 안
	["crates_small", Vector3(-23.76, 0.0, 17.0), 90.0],
	["boards_lean", Vector3(-13.24, 0.0, 11.4), -90.0],
	["ammo_case", Vector3(-17.4, 2.5, 10.6), 8.0, ARMY],
	["paint_cans", Vector3(-16.4, 2.5, 10.6), 0.0],
	["cartons", Vector3(-13.6, 2.6, 8.4), -90.0],
	["ammo_case", Vector3(-23.4, 2.6, 7.0), 90.0, ARMY],
	["hose_box", Vector3(-16.0, 1.25, 17.76), 180.0, Color(0.95, 0.5, 0.45)],
	# 진영
	["pallet_lean", Vector3(-15.0, 0.0, 35.98), 180.0],
	["crates_small", Vector3(-12.6, 0.0, 35.98), 180.0],
	["power_box", Vector3(-6.0, 0.0, 35.76), 180.0, ARMY],
	["boards_lean", Vector3(23.4, 2.6, 35.98), 180.0],
	["crates_small", Vector3(17.4, 2.6, 35.98), 180.0],
	["gas_bottles", Vector3(27.72, 2.6, 28.4), -90.0],
	["gas_bottles", Vector3(-27.72, 0.0, 28.9), 90.0],
	["tyre_lean", Vector3(27.98, 2.6, 31.4), -90.0],
	["tyre_lean", Vector3(27.98, 2.6, 30.6), -90.0],
	# 언덕 위와 옆
	["sandbags", Vector3(12.78, 2.6, 15.6), 90.0],
	["sandbags", Vector3(12.78, 2.6, 7.4), 90.0],
	["sandbags", Vector3(26.0, 2.6, 5.78), 0.0],
	["boards_lean", Vector3(16.78, 2.6, 11.0), -90.0],
	# 상자 위(손이 닿지 않는다)
	["tarp_pile", Vector3(-25.2, 2.5, 9.4), 90.0, ARMY],
	["cartons", Vector3(1.0, 2.5, 19.2), 6.0],
	["jerrycan", Vector3(-0.3, 2.5, 19.4), 40.0, ARMY],
	["jerrycan", Vector3(-0.65, 2.5, 19.1), 80.0, ARMY],
]

const SLUSH := Color(0.52, 0.50, 0.50, 0.75)
const MUD := Color(0.62, 0.52, 0.44, 0.85)
const HALF_MARKS := [
	["track", Vector3(-6.6, 0.0, 21.4), 14.0, Vector2(2.2, 6.0), MUD],
	["track", Vector3(-9.6, 0.0, 11.0), -12.0, Vector2(2.2, 6.0), MUD],
	["track", Vector3(1.0, 0.0, 21.6), 8.0, Vector2(2.0, 5.4), MUD],
	["track", Vector3(-8.4, 0.0, 29.4), 84.0, Vector2(2.0, 5.6), MUD],
	["track", Vector3(-10.6, 0.0, 1.4), 70.0, Vector2(2.0, 5.6), MUD],
	["dirt", Vector3(-18.5, 0.0, 20.2), 10.0, Vector2(4.6, 4.0), MUD],
	["dirt", Vector3(-11.2, 0.0, 13.6), 80.0, Vector2(3.6, 3.6), MUD],
	["dirt", Vector3(-21.0, 0.0, 4.6), 200.0, Vector2(3.6, 3.0), MUD],
	["dirt", Vector3(1.6, 0.0, 4.6), 130.0, Vector2(4.4, 4.4), MUD],
	["dirt", Vector3(-12.6, 0.0, 26.0), 90.0, Vector2(4.0, 2.8), MUD],
	["spill", Vector3(3.2, 0.0, 5.2), 40.0, Vector2(2.6, 2.6), SLUSH],
	["spill", Vector3(-5.6, 0.0, 18.4), 100.0, Vector2(2.6, 2.6), SLUSH],
	["oil", Vector3(4.6, 0.0, 1.8), 220.0, Vector2(1.5, 1.5)],
	["oil", Vector3(-7.4, 0.0, 19.4), 0.0, Vector2(1.4, 1.4)],
	["gravel", Vector3(10.6, 0.0, 14.8), 30.0, Vector2(2.4, 2.4)],
	["gravel", Vector3(-24.6, 0.0, 22.4), 90.0, Vector2(2.4, 2.4)],
	["gravel", Vector3(15.0, 0.0, 22.8), 190.0, Vector2(2.4, 2.4)],
	["posters", Vector3(-24.21, 1.6, 16.9), -90.0, Vector2(1.2, 1.2), Color.WHITE, true],
	["posters", Vector3(-12.79, 1.7, 17.55), 90.0, Vector2(1.1, 1.1), Color.WHITE, true],
	["leak", Vector3(-27.94, 2.4, 13.0), 90.0, Vector2(2.6, 3.2), Color(1, 1, 1, 0.8), true],
]


static func build(map: Node3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var work := Sculpt.new()
	var snow := Sculpt.new()
	for turn: float in [0.0, PI]:
		var place := Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		work.at(place)
		_cabin(work)
		_cabin_things(work, place)
		for pile: Array in LOGS:
			_logs(work, pile[0], pile[1])
		work.at(place * Transform3D(Basis(Vector3.UP, deg_to_rad(-16.0)), Vector3(-7.6, 0.0, 15.8)))
		Vehicles.truck(work, Vector3.ZERO, Vector3(2.4, 2.6, 5.4), OLIVE, CANVAS)
		for drift: Array in DRIFTS + TRACKED:
			snow.at(place * Transform3D(Basis.from_scale(drift[1]), drift[0]))
			snow.dome(Vector3.ZERO, 1.0, Color.WHITE, Vector3.UP, 12)
	work.at(Transform3D.IDENTITY)
	_mast(work)
	_signals(work)
	Rooms.paint(map, [CABIN_FLOOR, AABB(-CABIN_FLOOR.end * Vector3(1, 0, 1), CABIN_FLOOR.size)].map(
		func(area: AABB) -> Dictionary: return {"area": area, "walls": [], "floor": "plank_floor"}))
	work.finish(map, "RadioMast", 0.6)
	Snow.add(map)
	snow.finish(map, "Drifts", 0.9, false, Surfaces.material("roof_snow"))
	for turn: float in [0.0, 180.0]:
		var out := Basis(Vector3.UP, deg_to_rad(turn)) * Vector3(0.0, 7.3, 2.0)
		Kit.add_sign(map, out, turn, "SUMMIT RELAY", 0.62, Color(0.13, 0.16, 0.18))
	_stir(map)


## 움직이는 것: 흩날리는 눈, 막사 굴뚝의 연기와 봉화대의 불, 무전탑의 깃발과 바람 자루, 도는 접시, 까마귀.
static func _stir(map: Node3D) -> void:
	Drift.snow(map)
	var plumes := Plumes.new()
	for turn: float in [0.0, PI]:
		var top := Basis(Vector3.UP, turn) * (CHIMNEY + Vector3.UP * 9.0)
		plumes.smoke(top, Vector2(0.3, 2.4), 8.0, 7.0, Color(0.62, 0.62, 0.64, 0.45))
	plumes.flame(BEACON, 0.42, 1.2)
	plumes.smoke(BEACON + Vector3.UP * 1.2, Vector2(0.4, 3.0), 10.0, 7.0, Color(0.3, 0.3, 0.31, 0.4))
	plumes.finish(map)
	var breeze := Breeze.new()
	breeze.flag(Vector3(1.5, 12.4, 1.5), Vector2(1.7, 1.0), [RED, WHITE, RED, WHITE])
	breeze.sock(Vector3(-1.5, 12.45, -1.5), 1.7)
	breeze.work.at(Transform3D(Basis(Vector3.RIGHT, -0.35), SCANNER + Vector3.UP * 0.45))
	breeze.work.box(Vector3.ZERO, Vector3(2.0, 0.6, 0.08), WHITE)
	breeze.work.box(Vector3(0.0, 0.0, 0.09), Vector3(1.7, 0.4, 0.1), STEEL)
	breeze.work.at(Transform3D.IDENTITY)
	breeze.work.tube(SCANNER, SCANNER + Vector3.UP * 0.4, 0.1, STEEL, -1.0, 6)
	breeze.spin(SCANNER, 1.7)
	breeze.birds(Vector3(-6.0, 32.0, -10.0), 24.0, 5, Breeze.CROW)
	breeze.finish(map)


## 무전탑: 다리의 가새, 단의 난간, 기둥을 감싼 붉고 흰 격자, 접시와 안테나, 당김줄.
static func _mast(work: Sculpt) -> void:
	for turn: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		work.at(Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO))
		work.beam(Vector3(-1.7, 4.5, 1.72), Vector3(1.7, 7.9, 1.72), 0.09, STEEL)
		work.beam(Vector3(1.7, 4.5, 1.72), Vector3(-1.7, 7.9, 1.72), 0.09, STEEL)
		for x: float in [-1.85, -0.62, 0.62, 1.85]:
			work.beam(Vector3(x, 8.2, 1.88), Vector3(x, 9.2, 1.88), 0.05, STEEL)
		for y: float in [8.7, 9.2]:
			work.beam(Vector3(-1.9, y, 1.88), Vector3(1.9, y, 1.88), 0.05, STEEL)
		work.beam(Vector3(-1.9, 8.25, 1.9), Vector3(1.9, 8.25, 1.9), 0.12, RED)
		# 가운데 기둥(1 x 1 m)에 두르는 붉고 흰 띠
		for band in 6:
			work.box(
				Vector3(0.0, 9.0 + band * 1.45, 0.51), Vector3(1.06, 0.72, 0.05),
				RED if band % 2 == 0 else WHITE
			)
		work.beam(Vector3(0.0, 16.4, 0.4), Vector3(9.5, 4.4, 27.6), 0.03, DARK)
	work.at(Transform3D.IDENTITY)
	work.lattice(Vector3(0, 17.0, 0), Vector3(0, 23.0, 0), Vector2(0.8, 0.3), 0.07, RED, 8)
	work.tube(Vector3(0, 23.0, 0), Vector3(0, 26.0, 0), 0.05, WHITE, 0.03, 6)
	work.tube(Vector3(0, 23.0, 0), Vector3(0, 23.3, 0), 0.16, Color(0.95, 0.22, 0.14), 0.12, 8)


## 탑에 단 접시 넷과 막대 안테나.
static func _signals(work: Sculpt) -> void:
	for dish: Array in [
		[Vector3(0.0, 13.8, 0.6), Vector3(0.2, 0.05, 1.0), 1.0],
		[Vector3(0.0, 11.4, -0.6), Vector3(-0.3, 0.1, -1.0), 0.9],
		[Vector3(0.6, 12.4, 0.0), Vector3(1.0, 0.0, 0.25), 0.7],
		[Vector3(-0.6, 15.2, 0.0), Vector3(-1.0, 0.0, -0.1), 0.75],
	]:
		var way: Vector3 = (dish[1] as Vector3).normalized()
		var hub: Vector3 = (dish[0] as Vector3) + way * 0.35
		var size: float = dish[2]
		work.tube(dish[0], hub, 0.07, STEEL, -1.0, 6)
		work.tube(hub, hub + way * 0.12, size * 0.35, WHITE, size * 0.8, 16)
		work.tube(hub + way * 0.12, hub + way * 0.3, size * 0.8, WHITE, size, 16)
		work.tube(hub + way * 0.3, hub + way * 0.75, 0.03, DARK, 0.02, 6)
	for spot: Vector3 in [Vector3(1.5, 8.25, 1.5), Vector3(-1.5, 8.25, -1.5)]:
		work.tube(spot, spot + Vector3.UP * 4.2, 0.04, WHITE, 0.02, 6)


## 막사: 처마 고드름, 돌 굴뚝, 박공의 들보.
static func _cabin(work: Sculpt) -> void:
	for side: float in [-1.0, 1.0]:
		for index in 26:
			var z := CABIN.z - EAVE_Z + 0.3 + index * 0.5
			var size := 0.12 + 0.34 * absf(sin(index * 2.17 + side))
			var root := Vector3(CABIN.x + side * EAVE_X, EAVE_Y + 0.02, z)
			work.tube(root, root + Vector3.DOWN * size, 0.045, ICE, 0.006, 5)
		var edge := CABIN.x + side * (EAVE_X - 0.02)
		work.box(
			Vector3(edge, EAVE_Y - 0.05, CABIN.z), Vector3(0.08, 0.16, EAVE_Z * 2.0), BARK
		)
		var gable := CABIN.z + side * (EAVE_Z - 0.03)
		for slope: float in [-1.0, 1.0]:
			work.beam(
				Vector3(CABIN.x + slope * EAVE_X, EAVE_Y, gable), Vector3(CABIN.x, EAVE_Y + 2.6, gable),
				0.14, BARK, 0.22
			)
	var chimney := CHIMNEY
	work.box(chimney + Vector3.UP * 7.0, Vector3(0.9, 2.8, 0.9), BRICK)
	work.box(chimney + Vector3.UP * 8.45, Vector3(1.1, 0.2, 1.1), BRICK.darkened(0.2))
	work.tube(chimney + Vector3.UP * 8.5, chimney + Vector3.UP * 9.0, 0.2, DARK, -1.0, 8)


## 막사 안: 이층 침상, 난로, 칸막이에 짜 넣은 선반, 북쪽 벽에 접어 올린 침대, 외투, 매단 등.
static func _cabin_things(work: Sculpt, place: Transform3D) -> void:
	work.at(place.translated_local(BUNK[0]))
	Furniture.bunk(work, BUNK[1], WOOLS)
	# 난로는 연통이 벽 쪽 구석으로 가게 돌려 놓는다.
	work.at(place.translated_local(STOVE[0]))
	Furniture.stove(work, STOVE[1], EAVE_Y)
	work.at(place.translated_local(SHELF[0]))
	Furniture.shelving(work, SHELF[1])
	for bunk: Array in WALL_BUNKS:
		work.at(place * Transform3D(Basis(Vector3.UP, deg_to_rad(bunk[1])), bunk[0]))
		Furniture.wall_bunk(work, WOOLS[bunk[3]])
	work.at(place * Transform3D(Basis(Vector3.UP, deg_to_rad(COATS[1])), COATS[0]))
	Furniture.coats(work, [WOOLS[0], OLIVE, WOOLS[2]])
	work.at(place.translated_local(Vector3(-18.5, 4.2, 13.0)))
	Furniture.lamp(work, 1.05)
	work.at(place)


## 나무 상자의 두 긴 면에 통나무 끝을 박아 장작더미로 보이게 한다.
static func _logs(work: Sculpt, center: Vector3, size: Vector3) -> void:
	var long := size.x > size.z
	var width := size.x if long else size.z
	var deep := (size.z if long else size.x) * 0.5
	var columns := 8
	var rows := 5
	for side: float in [-1.0, 1.0]:
		for row in rows:
			var shift := 0.5 if row % 2 == 0 else 0.9
			for column in columns - row % 2:
				var along := (column + shift) * width / columns - width * 0.5
				var y := (row + 0.5) * size.y / rows - size.y * 0.5
				var out := deep + 0.03 + 0.03 * absf(sin(column * 3.1 + row * 1.7))
				var from := Vector3(along, y, side * (deep - 0.02))
				var to := Vector3(along, y, side * out)
				if not long:
					from = Vector3(from.z, from.y, from.x)
					to = Vector3(to.z, to.y, to.x)
				var fresh := CUT.darkened(0.12 * absf(sin(column * 1.3 + row * 2.9)))
				work.tube(center + from, center + to, 0.175, fresh, 0.165, 7)
