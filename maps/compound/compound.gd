extends "res://maps/arena_base.gd"
## 두 번째 맵 "Compound". 해 질 녘의 흙벽 주택 단지. 다섯 맵 중 가장 작고, 지붕에서 지붕으로 이어지는
## 근접전 맵이다. 남쪽에는 첨탑, 북쪽에는 급수탑이 서 있어 어디서나 방향을 안다.
##
## 크기 48 x 64 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 장터 마당(거점 A). 좌판과 우물, 무너진 담 사이의 중거리 싸움.
## - 가운데: 골목을 지나 가운데 집(거점 B). 문, 창, 천장 구멍으로 드나드는 근접전.
## - 오른쪽: 우리 집을 지나거나 옆 골목으로 돌아 상대 장터(거점 C)로 나간다.
## 높은 자리(3.2 m): 가운데 집 지붕과 두 집의 지붕이 널빤지 다리로 이어진다.
## - 오르는 길은 반쪽마다 둘: 집 옆 골목의 계단과 가운데 집 벽의 계단.
## - 맞서는 자리: 지붕끼리 서로 보이고, 천장 구멍으로 B 안에서 지붕을 올려다본다. 난간 벽은 허리 높이다.
## 생존에서 지키기 좋은 곳은 가운데 집 지붕이다.

const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/compound/compound_nav.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v), 조명 고도(도).
const SKY := preload("res://maps/sky/compound_sky.jpg")
const SKY_SUN := Vector2(0.6377, 0.4590)
const SKY_ENERGY := 1.0
const SUN_ELEVATION := 26.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_desert.ogg")
const AMBIENCE_VOLUME_DB := -24.0
const ARENA := Vector2(48.0, 64.0)
const BOUNDARY_HEIGHT := 4.0
const WALL := "plaster"
const BRICK := "brick"
const WOOD := "planks"
const ROOF := "roof"
## 지붕 바닥 높이, 방 높이, 지붕 난간 벽의 윗면.
const FLOOR := 3.2
const ROOM := 2.95
const PARAPET := FLOOR + 1.0
const TOWER_HEIGHT := 13.0

## 경기장 밖의 집들(보이기만 하고 충돌은 없다). [중심, 크기].
const BACKDROP := [
	[Vector3(-33.0, 3.5, -14.0), Vector3(14.0, 7.0, 20.0)],
	[Vector3(-32.0, 2.5, 12.0), Vector3(12.0, 5.0, 16.0)],
	[Vector3(-34.0, 4.5, 30.0), Vector3(16.0, 9.0, 12.0)],
	[Vector3(33.0, 3.0, 18.0), Vector3(14.0, 6.0, 22.0)],
	[Vector3(32.0, 4.5, -10.0), Vector3(12.0, 9.0, 18.0)],
	[Vector3(34.0, 2.5, -30.0), Vector3(16.0, 5.0, 12.0)],
	[Vector3(-10.0, 3.0, -41.0), Vector3(22.0, 6.0, 14.0)],
	[Vector3(16.0, 4.5, -42.0), Vector3(18.0, 9.0, 16.0)],
	[Vector3(8.0, 3.0, 41.0), Vector3(24.0, 6.0, 14.0)],
	[Vector3(-18.0, 4.5, 42.0), Vector3(18.0, 9.0, 16.0)],
]

const HALF_OBJECTS := [
	# 진영 앞 담(z = 21.5)과 틈 뒤의 가림막(z = 24.8)
	[Vector3(-17.0, 1.5, 21.5), Vector3(7.0, 3.0, 0.6), BRICK],
	[Vector3(-6.0, 1.5, 21.5), Vector3(8.0, 3.0, 0.6), BRICK],
	[Vector3(5.5, 1.5, 21.5), Vector3(7.0, 3.0, 0.6), BRICK],
	[Vector3(16.5, 1.5, 21.5), Vector3(8.0, 3.0, 0.6), BRICK],
	[Vector3(-21.75, 1.5, 24.8), Vector3(4.5, 3.0, 0.6), BRICK],
	[Vector3(-11.75, 1.5, 24.8), Vector3(6.5, 3.0, 0.6), BRICK],
	[Vector3(0.0, 1.5, 24.8), Vector3(7.0, 3.0, 0.6), BRICK],
	[Vector3(10.75, 1.5, 24.8), Vector3(6.5, 3.0, 0.6), BRICK],
	[Vector3(21.75, 1.5, 24.8), Vector3(4.5, 3.0, 0.6), BRICK],
	# 진영 안을 나누는 낮은 것들
	[Vector3(-7.0, 1.25, 29.8), Vector3(0.6, 2.5, 4.0), WALL],
	[Vector3(7.0, 1.25, 29.8), Vector3(0.6, 2.5, 4.0), WALL],
	[Vector3(-16.0, 0.6, 28.4), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(16.0, 0.6, 28.4), Vector3(3.0, 1.2, 1.2), "crate"],
	# 장터 마당(거점 A): 무너진 담, 좌판, 옆길을 가르는 담
	[Vector3(-17.4, 1.4, 7.6), Vector3(4.0, 2.8, 0.5), WALL],
	[Vector3(-16.2, 0.55, 14.0), Vector3(3.0, 1.1, 1.2), WOOD],
	[Vector3(-13.0, 0.55, 5.4), Vector3(3.0, 1.1, 1.2), WOOD],
	[Vector3(-20.2, 1.5, 14.8), Vector3(0.5, 3.0, 5.0), WALL],
	[Vector3(-14.4, 0.55, 18.2), Vector3(1.2, 1.1, 3.0), WOOD],
	# 옆길을 막아선 짐수레와 상자
	[Vector3(-22.4, 1.25, 4.6), Vector3(2.2, 2.5, 4.0), "shed"],
	[Vector3(-22.6, 0.6, 18.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-16.6, 0.6, 1.2), Vector3(2.0, 1.2, 2.0), "crate"],
	# 마당과 골목 사이의 담. 틈: z 8.8 ~ 13.
	[Vector3(-6.4, 1.5, 16.0), Vector3(0.5, 3.0, 6.0), WALL],
	[Vector3(-6.4, 1.5, 20.4), Vector3(0.5, 3.0, 1.8), WALL],
	# 가운데 골목
	[Vector3(-3.4, 0.55, 16.4), Vector3(1.2, 1.1, 3.0), WOOD],
	[Vector3(1.6, 1.25, 13.4), Vector3(2.0, 2.5, 3.4), "shed"],
	[Vector3(3.4, 0.6, 18.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-1.4, 0.5, 9.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 동쪽 마당(상대 장터의 끝)과 옆 골목
	[Vector3(14.0, 1.4, 3.8), Vector3(3.0, 2.8, 0.5), WALL],
	[Vector3(19.0, 0.6, 5.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(23.0, 0.5, 9.0), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 가운데 집 안: 칸막이와 상자
	[Vector3(3.6, 1.45, 2.8), Vector3(0.4, 2.9, 2.4), WALL],
	[Vector3(-2.8, 0.6, 2.6), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-7.0, 0.5, 4.8), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 가운데 집 지붕의 난간 벽(허리 높이). 틈: 널빤지 다리, 남쪽 문 위, 서쪽 계단참.
	[Vector3(-6.2, FLOOR + 0.5, 6.1), Vector3(4.2, 1.0, 0.3), WALL],
	[Vector3(1.4, FLOOR + 0.5, 6.1), Vector3(7.2, 1.0, 0.3), WALL],
	[Vector3(-8.1, FLOOR + 0.5, 3.75), Vector3(0.3, 1.0, 4.7), WALL],
	[Vector3(8.1, FLOOR + 0.5, 3.0), Vector3(0.3, 1.0, 6.2), WALL],
	[Vector3(4.6, FLOOR + 0.6, 1.4), Vector3(2.0, 1.2, 2.0), "crate"],
	# 가운데 집 서쪽 계단참
	[Vector3(-9.3, FLOOR - 0.125, 0.0), Vector3(2.2, 0.25, 2.8), WOOD],
	# 우리 집 지붕의 난간 벽. 진영 쪽(남쪽)은 키보다 높아 진영을 내려다볼 수 없다.
	[Vector3(12.0, FLOOR + 1.15, 18.9), Vector3(14.2, 2.3, 0.3), WALL],
	[Vector3(5.1, FLOOR + 0.5, 15.9), Vector3(0.3, 1.0, 5.8), WALL],
	[Vector3(5.1, FLOOR + 0.5, 10.8), Vector3(0.3, 1.0, 1.6), WALL],
	[Vector3(11.0, FLOOR + 0.5, 10.1), Vector3(6.8, 1.0, 0.3), WALL],
	[Vector3(17.9, FLOOR + 0.5, 10.1), Vector3(2.4, 1.0, 0.3), WALL],
	[Vector3(18.9, FLOOR + 0.5, 16.0), Vector3(0.3, 1.0, 5.8), WALL],
	[Vector3(12.6, FLOOR + 1.1, 15.2), Vector3(2.4, 2.2, 1.6), WALL],
	[Vector3(8.4, FLOOR + 0.55, 13.4), Vector3(3.0, 1.1, 1.2), WOOD],
	# 우리 집 옆 계단참과 가운데 집으로 가는 널빤지 다리
	[Vector3(20.2, FLOOR - 0.125, 11.7), Vector3(2.4, 0.25, 2.4), WOOD],
	[Vector3(6.3, FLOOR - 0.125, 8.0), Vector3(2.2, 0.25, 4.2), WOOD],
	# 우리 집 안: 칸막이와 짐
	[Vector3(12.6, 1.45, 12.0), Vector3(0.4, 2.9, 3.6), WALL],
	[Vector3(12.6, 1.45, 18.0), Vector3(0.4, 2.9, 1.6), WALL],
	[Vector3(16.2, 0.6, 17.4), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(7.6, 0.6, 11.8), Vector3(2.0, 1.2, 2.0), "crate"],
]
## 가운데 집 지붕: 천장 구멍(x -2 ~ 2, z -1.6 ~ 1.6)을 둘러싼 네 조각.
const CENTER_OBJECTS := [
	[Vector3(0.0, 3.075, 3.95), Vector3(16.5, 0.25, 4.7), ROOF],
	[Vector3(0.0, 3.075, -3.95), Vector3(16.5, 0.25, 4.7), ROOF],
	[Vector3(-5.125, 3.075, 0.0), Vector3(6.25, 0.25, 3.2), ROOF],
	[Vector3(5.125, 3.075, 0.0), Vector3(6.25, 0.25, 3.2), ROOF],
]
## 남쪽은 첨탑, 북쪽은 급수탑(충돌은 같고 모양만 다르다. _show_round가 그린다). 낮은 것은 우물.
const HALF_ROUNDS := [
	[Vector3(-9.6, 0.0, 17.6), 1.3, TOWER_HEIGHT, "minaret", "water_tower"],
	[Vector3(-12.2, 0.0, 9.6), 1.1, 1.0, "stone"],
]
const HALF_RAMPS := [
	[Vector3(20.2, 0.0, 18.2), Vector3(20.2, FLOOR, 12.9), 2.0, WOOD, "steps"],
	[Vector3(-9.3, 0.0, 6.7), Vector3(-9.3, FLOOR, 1.4), 2.0, WOOD, "steps"],
]
const HALF_RAILS := [
	[Vector3(21.35, FLOOR, 10.5), Vector3(21.35, FLOOR, 12.9)],
	[Vector3(19.0, FLOOR, 10.5), Vector3(21.35, FLOOR, 10.5)],
	[Vector3(5.2, FLOOR, 6.2), Vector3(5.2, FLOOR, 10.0)],
	[Vector3(7.4, FLOOR, 6.2), Vector3(7.4, FLOOR, 10.0)],
	[Vector3(-10.4, FLOOR, -1.4), Vector3(-10.4, FLOOR, 1.4)],
	# 천장 구멍 둘레. 남쪽의 서쪽 절반(x -2 ~ 0)은 B로 뛰어내리는 틈이다.
	[Vector3(0.0, FLOOR, 1.6), Vector3(2.0, FLOOR, 1.6)],
	[Vector3(2.0, FLOOR, -1.6), Vector3(2.0, FLOOR, 1.6)],
]
const HALF_SIGNS := [
	[Vector3(-23.9, 2.2, 10.0), 90.0, "A", "C", 1.8],
	[Vector3(4.75, 2.0, 11.6), -90.0, "S", "N", 1.7],
	[Vector3(-0.4, 1.9, 6.3), 0.0, "B", "B", 1.5],
	[Vector3(0.0, 2.0, 31.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
	[Vector3(-17.0, 1.9, 21.15), 180.0, "SOUTH", "NORTH", 0.9],
]
const HALF_AREAS := [
	["S ROOF", "N ROOF", Vector3(12.8, 4.8, 13.5), Vector3(17.6, 3.4, 11.4)],
	["S HOUSE", "N HOUSE", Vector3(12.0, 1.0, 14.5), Vector3(14.0, 4.0, 9.0)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 26.8), Vector3(48.0, 7.0, 10.6)],
	["S ALLEY", "N ALLEY", Vector3(21.5, 1.5, 13.8), Vector3(5.0, 7.0, 15.6)],
	["S MARKET", "N MARKET", Vector3(-15.2, 1.5, 11.6), Vector3(17.6, 7.0, 20.0)],
	["S STREET", "N STREET", Vector3(3.0, 1.5, 13.8), Vector3(19.0, 7.0, 15.6)],
	["W YARD", "E YARD", Vector3(-16.0, 1.5, 0.0), Vector3(16.0, 7.0, 12.0)],
]
const CENTER_AREAS := [
	["ROOF", Vector3(0.0, 4.8, 0.0), Vector3(21.0, 3.4, 13.0)],
	["HOUSE", Vector3(0.0, 1.0, 0.0), Vector3(16.5, 4.0, 12.5)],
]

const HALF_SPAWNS := [
	[Vector3(0.0, 0.1, 27.6), 0.0],
	[Vector3(-4.0, 0.1, 30.4), 0.0],
	[Vector3(4.0, 0.1, 30.4), 0.0],
	[Vector3(-10.5, 0.1, 28.0), 0.0],
	[Vector3(10.5, 0.1, 28.0), 0.0],
	[Vector3(-14.5, 0.1, 30.8), 0.0],
	[Vector3(14.5, 0.1, 30.8), 0.0],
	[Vector3(-21.0, 0.1, 28.2), 0.0],
	[Vector3(21.0, 0.1, 28.2), 0.0],
]
const HOME_ZONE := Vector3(-15.0, 0.0, 11.0)
## 하드포인트: 가운데 집, 남쪽 장터, 북쪽 장터, 북쪽 집, 남쪽 집.
const HILLS := [
	Vector3.ZERO, HOME_ZONE, Vector3(15.0, 0.0, -11.0), Vector3(-9.4, 0.0, -15.0),
	Vector3(9.4, 0.0, 15.0),
]

const HALF_NODES := [
	# 진영과 가림막 뒤
	Vector3(-18.0, 0.0, 26.6), Vector3(-6.2, 0.0, 26.4), Vector3(5.6, 0.0, 26.4),
	Vector3(18.0, 0.0, 26.6), Vector3(0.0, 0.0, 27.4), Vector3(-22.2, 0.0, 23.2),
	Vector3(-18.0, 0.0, 23.2), Vector3(-11.7, 0.0, 23.2), Vector3(-6.0, 0.0, 23.2),
	Vector3(0.0, 0.0, 23.2), Vector3(5.6, 0.0, 23.2), Vector3(10.8, 0.0, 23.2),
	Vector3(16.6, 0.0, 23.2), Vector3(22.2, 0.0, 23.2),
	# 장터와 옆길
	Vector3(-22.2, 0.0, 20.4), Vector3(-22.4, 0.0, 12.0), Vector3(-22.4, 0.0, 8.0),
	Vector3(-19.6, 0.0, 4.6), Vector3(-19.6, 0.0, 0.0), Vector3(-11.8, 0.0, 19.8),
	Vector3(-17.0, 0.0, 18.6), Vector3(-12.6, 0.0, 14.6), HOME_ZONE,
	Vector3(-19.0, 0.0, 10.6), Vector3(-10.0, 0.0, 11.8), Vector3(-6.4, 0.0, 11.0),
	Vector3(-12.0, 0.0, 7.4), Vector3(-12.4, 0.0, 2.6),
	# 골목과 남쪽 길
	Vector3(0.0, 0.0, 19.6), Vector3(-1.0, 0.0, 14.8), Vector3(-4.0, 0.0, 11.0),
	Vector3(-4.0, 0.0, 7.6), Vector3(3.2, 0.0, 9.8), Vector3(3.8, 0.0, 15.2),
	Vector3(9.0, 0.0, 8.0), Vector3(15.2, 0.0, 8.0), Vector3(21.6, 0.0, 7.4),
	Vector3(11.0, 0.0, 4.2), Vector3(17.6, 0.0, 2.0),
	# 우리 집 안: 서쪽 문, 가운데, 남쪽 문, 동쪽 방, 북쪽 문
	Vector3(6.6, 0.0, 15.0), Vector3(9.6, 0.0, 14.8), Vector3(10.6, 0.0, 17.4),
	Vector3(10.6, 0.0, 20.2), Vector3(14.6, 0.0, 15.4), Vector3(15.2, 0.0, 12.0),
	# 옆 골목: 계단 앞, 계단 옆, 북쪽 끝
	Vector3(20.6, 0.0, 19.4), Vector3(22.6, 0.0, 18.0), Vector3(22.6, 0.0, 12.0),
	Vector3(16.0, 0.0, 20.2),
	# 가운데 집 안과 서쪽 문
	Vector3(-4.0, 0.0, 4.6), Vector3(-5.4, 0.0, 1.0), Vector3(0.6, 0.0, 4.4),
	Vector3(6.0, 0.0, 3.0), Vector3(-9.6, 0.0, 0.0), Vector3(-9.4, 0.0, 7.6),
	# 지붕들: 계단참, 우리 집 지붕, 다리, 가운데 지붕
	Vector3(20.2, FLOOR, 12.0), Vector3(17.0, FLOOR, 12.0), Vector3(14.6, FLOOR, 12.6),
	Vector3(10.4, FLOOR, 11.8), Vector3(6.4, FLOOR, 11.6), Vector3(6.3, FLOOR, 8.0),
	Vector3(6.3, FLOOR, 4.4), Vector3(0.0, FLOOR, 4.0), Vector3(-5.0, FLOOR, 3.0),
	Vector3(-5.0, FLOOR, 0.0), Vector3(-9.3, FLOOR, 0.6), Vector3(16.0, FLOOR, 16.6),
	Vector3(8.6, FLOOR, 16.6),
	# 뛰어내리기: 천장 구멍(68, 69), 남쪽 문 위(70, 71), 우리 집 북쪽(72, 73)
	Vector3(-1.0, FLOOR, 2.4), Vector3(-1.0, 0.0, 0.2), Vector3(-3.2, FLOOR, 5.4),
	Vector3(-3.2, 0.0, 7.6), Vector3(15.6, FLOOR, 10.8), Vector3(15.6, 0.0, 8.4),
]
const HALF_DROPS := [[68, 69], [70, 71], [72, 73]]
const CENTER_NODES := [Vector3.ZERO]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _houses()
	center_boxes = CENTER_OBJECTS
	half_rounds = HALF_ROUNDS
	half_ramps = HALF_RAMPS
	half_rails = HALF_RAILS
	half_signs = HALF_SIGNS
	half_areas = HALF_AREAS
	center_areas = CENTER_AREAS
	half_spawns = HALF_SPAWNS
	home_zone = HOME_ZONE
	hills = HILLS
	half_nodes = HALF_NODES
	half_drops = HALF_DROPS
	center_nodes = CENTER_NODES
	links = Nav.LINKS
	reach_limit = 4.5


func _ready() -> void:
	# 해 질 녘 구름 하늘. 사진 속 해는 지평선 가까이 있지만 그림자가 너무 길지 않게 조명은 26도에서 비춘다.
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun, SUN_ELEVATION)
	Dressing.add_far_ground(self, "ground")
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("ground")
	build_arena(ARENA, BOUNDARY_HEIGHT, BRICK)
	add_buildings(BACKDROP, "plaster_far")
	# 지붕 아래가 너무 어둡지 않게 실내등을 둔다. 그림자는 만들지 않는다(휴대폰 성능).
	for at: Vector3 in [Vector3(-5.0, 2.6, 0.0), Vector3(9.4, 2.6, 14.5), Vector3(15.8, 2.6, 14.5)]:
		for spot: Vector3 in [at, mirror(at)]:
			var lamp := OmniLight3D.new()
			lamp.position = spot
			lamp.light_color = Color(1.0, 0.82, 0.6)
			lamp.light_energy = 1.3
			lamp.omni_range = 8.0
			add_child(lamp)
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 가운데 집의 남쪽 절반 벽과, 우리 집(남동쪽)의 벽과 지붕.
static func _houses() -> Array:
	var y := Vector2(0.0, ROOM)
	var boxes: Array = []
	# 가운데 집: 남쪽 벽의 문(x -5.2 ~ -2.8)과 창(x 1 ~ 3), 동서 벽의 문(가운데, |z| < 1.2)
	boxes.append_array(Walls.wall("x", 6.0, -8.2, 8.2, y, WALL, [
		[-5.2, -2.8, 0.0, 2.4], [1.0, 3.0, 1.0, 2.2],
	]))
	for x: float in [-8.0, 8.0]:
		boxes.append_array(Walls.wall("z", x, 0.0, 6.2, y, WALL, [[-1.0, 1.2, 0.0, 2.4]]))
	# 우리 집: 서쪽 문, 남쪽 문, 북쪽 문과 창 둘
	boxes.append_array(Walls.wall("z", 5.0, 10.0, 19.0, y, WALL, [[13.8, 16.2, 0.0, 2.4]]))
	boxes.append_array(Walls.wall("z", 19.0, 10.0, 19.0, y, WALL))
	boxes.append_array(Walls.wall("x", 19.0, 4.8, 19.2, y, WALL, [[9.4, 11.8, 0.0, 2.4]]))
	boxes.append_array(Walls.wall("x", 10.0, 4.8, 19.2, y, WALL, [
		[8.6, 10.6, 1.0, 2.2], [14.0, 16.4, 0.0, 2.4],
	]))
	boxes.append([Vector3(12.0, 3.075, 14.5), Vector3(14.4, 0.25, 9.4), ROOF])
	return boxes


## 첨탑과 급수탑: 몸통은 충돌과 같은 원기둥이고 위쪽 모양이 다르다.
func _show_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	if kind == "minaret":
		var plaster := Surfaces.material(WALL)
		Kit.add_cylinder(self, base, radius, height * 0.62, plaster)
		Kit.add_cylinder(self, base + Vector3.UP * height * 0.62, radius * 1.45, 0.5, plaster)
		Kit.add_cylinder(self, base + Vector3.UP * height * 0.62, radius * 0.7, height * 0.3, plaster)
		Kit.add_dome(self, base + Vector3.UP * height * 0.92, radius * 0.85,
			Kit.side_material(side_colors[0]))
	elif kind == "water_tower":
		var steel := Surfaces.material("shed")
		Kit.add_cylinder(self, base, radius, height * 0.55, Surfaces.material(BRICK))
		Kit.add_cylinder(self, base + Vector3.UP * height * 0.55, radius * 2.0, height * 0.32, steel)
		Kit.add_dome(self, base + Vector3.UP * height * 0.87, radius * 2.0,
			Kit.side_material(side_colors[1]))
	else:
		super(base, radius, height, kind)
