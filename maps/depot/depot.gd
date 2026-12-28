extends "res://maps/arena_base.gd"
## 첫 실전 맵 "Depot". 화물 야적장 한가운데에 컨테이너를 매단 노란 갠트리 크레인이 서 있다.
##
## 크기 60 x 80 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 철길 야적장. 유개화차 옆으로 40 m가 트인 긴 길(소총, 저격총)이고 거점 A가 있다.
##   끝은 상대 창고의 남쪽 문이다.
## - 가운데: 갠트리 아래 거점 B. 컨테이너 사이의 중거리 싸움.
## - 오른쪽: 우리 창고. 선반 사이의 근접전이고, 북쪽 문으로 나가면 상대 야적장(거점 C)이다.
## 높은 자리(3.2 m): 창고 중이층과, 거점 B 위를 지나 두 중이층을 잇는 갠트리 다리.
## - 오르는 길은 반쪽마다 둘: 창고 안 계단(진영 쪽)과 다리 끝의 바깥 계단(가운데 길).
## - 맞서는 자리: 상대 창고의 창, 다리를 올려다보는 컨테이너 뒤. 다리 난간은 총알을 막지 않는다.
## 생존에서 지키기 좋은 곳은 창고 중이층이다(계단 하나, 다리 문 하나, 뛰어내리는 틈 하나).

const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/depot/depot_nav.gd")
const ARENA := Vector2(60.0, 80.0)
const WALL_HEIGHT := 4.0
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v).
const SKY := preload("res://maps/sky/depot_sky.jpg")
const SKY_SUN := Vector2(0.5947, 0.2334)
const SKY_ENERGY := 1.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_yard.ogg")
const AMBIENCE_VOLUME_DB := -22.0
const WALL := "wall"
const SHEET := "shed"
const DECK := "deck"
const STEEL := "rack_steel"

## 창고(남동쪽, 돌린 짝은 북서쪽): x 12 ~ 30, z 6 ~ 26.
const HOUSE_WEST := 12.0
const HOUSE_NORTH := 6.0
const HOUSE_SOUTH := 26.0
const HOUSE_HEIGHT := 6.4
## 높은 바닥(중이층과 갠트리 다리)의 높이.
const FLOOR := 3.2

## 경기장 바깥의 창고 건물(보이기만 하고 충돌은 없다). [중심, 크기].
const BACKDROP := [
	[Vector3(-41.0, 5.0, -18.0), Vector3(18.0, 10.0, 34.0)],
	[Vector3(-41.0, 4.0, 22.0), Vector3(18.0, 8.0, 30.0)],
	[Vector3(41.0, 6.0, 12.0), Vector3(18.0, 12.0, 36.0)],
	[Vector3(41.0, 4.0, -24.0), Vector3(18.0, 8.0, 24.0)],
	[Vector3(-12.0, 5.5, -51.0), Vector3(36.0, 11.0, 18.0)],
	[Vector3(22.0, 4.0, -51.0), Vector3(22.0, 8.0, 18.0)],
	[Vector3(10.0, 5.0, 51.0), Vector3(40.0, 10.0, 18.0)],
	[Vector3(-24.0, 3.5, 51.0), Vector3(20.0, 7.0, 18.0)],
]

const HALF_OBJECTS := [
	# 진영 앞 벽(z = 29)과 틈 뒤의 가림막(z = 32.2). 나가는 틈마다 가림막이 있어 바깥에서 스폰이 안 보인다.
	[Vector3(-22.0, 1.5, 29.0), Vector3(8.0, 3.0, 0.6), WALL],
	[Vector3(-11.0, 1.5, 29.0), Vector3(7.0, 3.0, 0.6), WALL],
	[Vector3(0.0, 1.5, 29.0), Vector3(8.0, 3.0, 0.6), WALL],
	[Vector3(9.75, 1.5, 29.0), Vector3(4.5, 3.0, 0.6), WALL],
	[Vector3(12.0, 1.5, 27.6), Vector3(0.6, 3.0, 3.4), WALL],
	[Vector3(-27.25, 1.5, 32.2), Vector3(5.5, 3.0, 0.6), WALL],
	[Vector3(-16.25, 1.5, 32.2), Vector3(6.5, 3.0, 0.6), WALL],
	[Vector3(-5.75, 1.25, 32.4), Vector3(4.0, 2.5, 1.0), CONTAINER],
	[Vector3(5.75, 1.25, 32.4), Vector3(4.0, 2.5, 1.0), CONTAINER],
	[Vector3(15.5, 1.25, 29.6), Vector3(4.0, 2.5, 1.0), CONTAINER],
	[Vector3(26.75, 1.25, 29.6), Vector3(4.0, 2.5, 1.0), CONTAINER],
	[Vector3(-14.0, 1.25, 37.0), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(14.5, 1.25, 37.0), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(21.0, 0.6, 32.5), Vector3(3.0, 1.2, 1.2), "crate"],
	# 철길 야적장: 유개화차(높다)와 평판화차(낮다)가 긴 길(x < -26)과 거점 A 사이를 가른다.
	[Vector3(-24.5, 1.6, 17.5), Vector3(3.0, 3.2, 9.0), SHEET],
	[Vector3(-24.5, 0.6, 6.5), Vector3(3.0, 1.2, 7.0), SHEET],
	[Vector3(-17.2, 0.6, 14.6), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-20.6, 0.5, 9.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(-16.4, 1.25, 7.6), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-18.5, 0.6, 21.5), Vector3(3.0, 1.2, 1.5), "crate"],
	[Vector3(-28.8, 0.5, 9.0), Vector3(0.6, 1.0, 3.0), "barrier"],
	[Vector3(-19.5, 0.5, 0.5), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 야적장과 가운데 길을 가르는 2단 컨테이너 줄. 틈: z 8.6 ~ 12.4, 16.6 ~ 20.
	[Vector3(-11.0, 1.25, 22.0), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(-11.0, 1.25, 14.5), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(-11.0, 1.25, 7.0), Vector3(2.0, 2.5, 3.0), STACK],
	# 가운데 길
	[Vector3(5.0, 1.25, 20.5), Vector3(2.0, 2.5, 4.0), CONTAINER],
	[Vector3(-5.5, 0.6, 20.0), Vector3(3.0, 1.2, 1.5), "crate"],
	[Vector3(-4.6, 0.5, 13.4), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(7.5, 0.6, 14.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-6.5, 1.25, 8.0), Vector3(3.0, 2.5, 1.5), CONTAINER],
	# 거점 B: 다리 아래의 컨테이너와 상자, 드럼통
	[Vector3(3.4, 1.25, 3.9), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-3.2, 0.6, 1.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(8.5, 0.5, 1.6), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 창고 안: 선반, 상자
	[Vector3(17.6, 1.25, 14.6), Vector3(1.0, 2.5, 4.4), SHEET],
	[Vector3(21.8, 0.6, 18.2), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(15.4, 0.6, 19.6), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(20.4, 1.25, 22.8), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(22.0, 0.5, 12.2), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 중이층: 북쪽 갑판과 동쪽 갑판, 그 위의 짐
	[Vector3(21.0, FLOOR - 0.125, 8.3), Vector3(17.6, 0.25, 4.2), DECK],
	[Vector3(27.2, FLOOR - 0.125, 14.5), Vector3(5.2, 0.25, 8.2), DECK],
	[Vector3(19.5, FLOOR + 0.6, 9.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(25.5, FLOOR + 0.5, 11.2), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 갠트리 다리의 옆 팔(가운데 갑판은 CENTER_DECK)
	[Vector3(6.6, FLOOR - 0.125, 9.0), Vector3(10.8, 0.25, 2.4), DECK],
	[Vector3(0.0, 1.5, 7.0), Vector3(0.4, 2.95, 0.4), STEEL],
	[Vector3(7.0, 1.5, 9.0), Vector3(0.4, 2.95, 0.4), STEEL],
	# 다리 위의 낮은 철판: 여기만 총알을 막는다.
	[Vector3(1.15, FLOOR + 0.5, 5.2), Vector3(0.12, 1.0, 3.0), STEEL],
	# 갠트리 크레인의 다리
	[Vector3(9.0, 4.6, 4.6), Vector3(0.7, 9.2, 0.7), STEEL],
	[Vector3(-9.0, 4.6, 4.6), Vector3(0.7, 9.2, 0.7), STEEL],
	[Vector3(0.0, 9.6, 4.6), Vector3(19.4, 0.9, 0.7), STEEL],
]
## 가운데 한 번만: 거점 B 위의 다리, 크레인 트롤리와 매달린 컨테이너.
const CENTER_OBJECTS := [
	[Vector3(0.0, FLOOR - 0.125, 0.0), Vector3(2.4, 0.25, 20.4), DECK],
	[Vector3(0.0, 9.4, 0.0), Vector3(3.0, 0.6, 9.9), STEEL],
	[Vector3(0.0, 7.2, 0.0), Vector3(2.0, 2.5, 4.0), "container_rust"],
	[Vector3(0.0, 8.8, 0.0), Vector3(0.2, 0.7, 3.0), STEEL],
]
const HALF_RAMPS := [
	# 창고 안 계단(남쪽 문 바로 앞)과 다리 남쪽 끝의 바깥 계단
	[Vector3(27.2, 0.0, 24.0), Vector3(27.2, FLOOR, 18.6), 2.4, DECK, "steps"],
	[Vector3(0.0, 0.0, 15.6), Vector3(0.0, FLOOR, 10.2), 2.4, DECK, "steps"],
]
const HALF_RAILS := [
	# 중이층: 북쪽 갑판의 남쪽 끝(x 14 ~ 16은 뛰어내리는 틈), 동쪽 갑판의 서쪽 끝과 계단 양옆
	[Vector3(12.2, FLOOR, 10.4), Vector3(14.0, FLOOR, 10.4)],
	[Vector3(16.0, FLOOR, 10.4), Vector3(24.6, FLOOR, 10.4)],
	[Vector3(24.6, FLOOR, 10.4), Vector3(24.6, FLOOR, 18.6)],
	[Vector3(24.6, FLOOR, 18.6), Vector3(26.0, FLOOR, 18.6)],
	[Vector3(28.4, FLOOR, 18.6), Vector3(29.6, FLOOR, 18.6)],
	# 다리의 옆 팔 남북, 가운데 갑판의 동쪽(z 0 ~ 2는 거점 B로 뛰어내리는 틈)과 서쪽
	[Vector3(1.2, FLOOR, 10.2), Vector3(11.8, FLOOR, 10.2)],
	[Vector3(1.2, FLOOR, 7.8), Vector3(11.8, FLOOR, 7.8)],
	[Vector3(1.2, FLOOR, 2.0), Vector3(1.2, FLOOR, 7.8)],
	[Vector3(-1.2, FLOOR, 0.0), Vector3(-1.2, FLOOR, 10.2)],
]
const HALF_SIGNS := [
	[Vector3(20.0, 5.9, 5.75), 180.0, "S WAREHOUSE", "N WAREHOUSE", 0.7],
	[Vector3(11.75, 4.4, 17.0), -90.0, "S", "N", 2.4],
	[Vector3(-29.9, 2.2, 12.0), 90.0, "A", "C", 1.8],
	[Vector3(0.0, 2.1, 28.65), 180.0, "SOUTH", "NORTH", 1.0],
	[Vector3(0.0, 2.0, 39.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
]
const HALF_AREAS := [
	["S MEZZANINE", "N MEZZANINE", Vector3(21.0, 4.8, 12.5), Vector3(18.0, 3.4, 13.0)],
	["S WAREHOUSE", "N WAREHOUSE", Vector3(21.0, 1.0, 16.0), Vector3(18.0, 4.0, 20.0)],
	["S RAIL YARD", "N RAIL YARD", Vector3(-20.5, 1.5, 11.5), Vector3(19.0, 7.0, 35.0)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 34.0), Vector3(60.0, 7.0, 16.0)],
	["S MIDDLE", "N MIDDLE", Vector3(0.5, 1.5, 16.0), Vector3(23.0, 7.0, 20.0)],
]
const CENTER_AREAS := [
	["BRIDGE", Vector3(0.0, 4.8, 0.0), Vector3(24.0, 3.4, 21.0)],
	["GANTRY", Vector3(0.0, 1.0, 0.0), Vector3(20.0, 4.0, 12.0)],
]

const HALF_SPAWNS := [
	[Vector3(0.0, 0.1, 35.5), 0.0],
	[Vector3(-9.0, 0.1, 38.6), 0.0],
	[Vector3(10.0, 0.1, 35.6), 0.0],
	[Vector3(-19.0, 0.1, 35.0), 0.0],
	[Vector3(19.5, 0.1, 36.0), 0.0],
	[Vector3(-26.0, 0.1, 37.0), 0.0],
	[Vector3(26.5, 0.1, 34.5), 0.0],
	[Vector3(-4.5, 0.1, 38.0), 0.0],
	[Vector3(4.5, 0.1, 38.0), 0.0],
]
const HOME_ZONE := Vector3(-19.0, 0.0, 12.0)
## 하드포인트: 갠트리, 남쪽 야적장, 북쪽 야적장, 북쪽 창고, 남쪽 창고.
const HILLS := [
	Vector3.ZERO, HOME_ZONE, Vector3(19.0, 0.0, -12.0), Vector3(-20.0, 0.0, -15.5),
	Vector3(20.0, 0.0, 15.5),
]

const HALF_NODES := [
	# 진영
	Vector3(-22.5, 0.0, 34.8), Vector3(-10.5, 0.0, 34.8), Vector3(0.0, 0.0, 34.8),
	Vector3(10.5, 0.0, 34.8), Vector3(20.5, 0.0, 35.0),
	# 가림막 뒤와 틈
	Vector3(-28.0, 0.0, 30.6), Vector3(-23.0, 0.0, 30.7), Vector3(-16.2, 0.0, 30.6),
	Vector3(-11.5, 0.0, 30.8), Vector3(-5.8, 0.0, 30.6), Vector3(-1.8, 0.0, 31.0),
	Vector3(1.8, 0.0, 31.0), Vector3(5.8, 0.0, 30.6), Vector3(15.5, 0.0, 27.6),
	Vector3(19.0, 0.0, 28.6), Vector3(26.8, 0.0, 27.6), Vector3(23.0, 0.0, 28.6),
	# 철길 야적장
	Vector3(-28.0, 0.0, 26.5), Vector3(-28.0, 0.0, 17.0), Vector3(-27.6, 0.0, 5.0),
	Vector3(-16.2, 0.0, 26.4), Vector3(-21.5, 0.0, 24.8), Vector3(-21.4, 0.0, 17.5),
	HOME_ZONE, Vector3(-14.0, 0.0, 18.3), Vector3(-13.6, 0.0, 10.6),
	Vector3(-21.0, 0.0, 4.5), Vector3(-14.5, 0.0, 3.5),
	# 컨테이너 줄의 틈
	Vector3(-11.0, 0.0, 18.3), Vector3(-11.0, 0.0, 10.5),
	# 가운데 길
	Vector3(-5.8, 0.0, 26.3), Vector3(5.8, 0.0, 26.3), Vector3(0.0, 0.0, 23.5),
	Vector3(-8.2, 0.0, 17.0), Vector3(9.0, 0.0, 23.0), Vector3(3.5, 0.0, 16.2),
	Vector3(0.0, 0.0, 16.2), Vector3(-3.0, 0.0, 10.8), Vector3(9.8, 0.0, 11.5),
	Vector3(6.0, 0.0, 6.6), Vector3(-6.0, 0.0, 4.5),
	# 창고 1층: 남서 문, 서쪽 문, 가운데, 셔터 문, 북동 문, 남동 문(계단 앞)
	Vector3(15.5, 0.0, 24.0), Vector3(13.8, 0.0, 22.0), Vector3(10.0, 0.0, 22.0),
	Vector3(18.2, 0.0, 19.6), Vector3(14.6, 0.0, 14.5), Vector3(20.0, 0.0, 15.5),
	Vector3(19.0, 0.0, 9.0), Vector3(19.0, 0.0, 3.8), Vector3(23.4, 0.0, 16.0),
	Vector3(27.6, 0.0, 9.0), Vector3(27.6, 0.0, 3.8), Vector3(26.0, 0.0, 14.0),
	Vector3(27.0, 0.0, 24.7), Vector3(23.6, 0.0, 24.0), Vector3(15.0, 0.0, 9.0),
	# 중이층과 다리
	Vector3(27.2, FLOOR, 18.0), Vector3(27.4, FLOOR, 13.0), Vector3(26.5, FLOOR, 8.0),
	Vector3(19.5, FLOOR, 7.2), Vector3(14.4, FLOOR, 9.0), Vector3(6.5, FLOOR, 9.0),
	Vector3(0.0, FLOOR, 9.0),
	# 뛰어내리는 자리와 내려선 자리: 창고 안(63, 64), 다리에서 거점 B로(65, 66)
	Vector3(15.0, FLOOR, 9.6), Vector3(15.0, 0.0, 12.2), Vector3(0.2, FLOOR, 1.0),
	Vector3(3.2, 0.0, 1.0),
]
const HALF_DROPS := [[63, 64], [65, 66]]
const CENTER_NODES := [Vector3(10.5, 0.0, -1.0), Vector3.ZERO, Vector3(-10.5, 0.0, 1.0)]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _warehouse()
	center_boxes = CENTER_OBJECTS
	half_ramps = HALF_RAMPS
	half_rails = HALF_RAILS
	half_signs = HALF_SIGNS
	half_areas = HALF_AREAS
	center_areas = CENTER_AREAS
	half_spawns = HALF_SPAWNS
	home_zone = HOME_ZONE
	hills = HILLS
	half_nodes = HALF_NODES
	center_nodes = CENTER_NODES
	links = Nav.LINKS
	half_drops = HALF_DROPS
	reach_limit = 4.5


func _ready() -> void:
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 맑은 날 뭉게구름(해 고도 48도). 사진 속 해의 방위로 조명을 돌린다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun)
	Dressing.add_far_ground(self, "floor")
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("floor")
	build_arena(ARENA, WALL_HEIGHT, WALL)
	add_buildings(BACKDROP, "warehouse")
	# 창고 안이 너무 어둡지 않게 실내등을 둔다. 그림자는 만들지 않는다(휴대폰 성능).
	for at: Vector3 in [Vector3(18.0, 5.6, 14.0), Vector3(25.0, 5.6, 19.0)]:
		for spot: Vector3 in [at, mirror(at)]:
			var lamp := OmniLight3D.new()
			lamp.position = spot
			lamp.light_color = Color(1.0, 0.93, 0.8)
			lamp.light_energy = 2.0
			lamp.omni_range = 13.0
			add_child(lamp)
	# 야적장의 바람과 먼 기계음. 끝과 처음을 겹쳐 만든 반복 음원이다.
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 창고의 벽과 지붕. 문: 남쪽 둘, 서쪽 하나, 북쪽 셔터와 작은 문. 중이층에는 야적장을 내다보는 창 둘과
## 다리로 나가는 문이 있다.
static func _warehouse() -> Array:
	var y := Vector2(0.0, HOUSE_HEIGHT)
	var boxes: Array = []
	boxes.append_array(Walls.wall("z", HOUSE_WEST, HOUSE_NORTH, HOUSE_SOUTH, y, SHEET, [
		[7.8, 10.2, FLOOR, FLOOR + 2.4], [13.0, 16.0, 1.0, 2.3], [20.6, 23.4, 0.0, 2.6],
	]))
	boxes.append_array(Walls.wall("x", HOUSE_NORTH, HOUSE_WEST, 30.0, y, SHEET, [
		[14.4, 16.6, FLOOR + 1.0, FLOOR + 2.2], [17.0, 21.0, 0.0, 2.7],
		[22.0, 25.4, FLOOR + 1.0, FLOOR + 2.2], [26.4, 28.8, 0.0, 2.4],
	]))
	boxes.append_array(Walls.wall("x", HOUSE_SOUTH, HOUSE_WEST, 30.0, y, SHEET, [
		[14.0, 17.0, 0.0, 2.6], [25.6, 28.2, 0.0, 2.4],
	]))
	boxes.append_array(Walls.wall("z", 29.8, HOUSE_NORTH, HOUSE_SOUTH, y, SHEET))
	boxes.append([
		Vector3(21.0, HOUSE_HEIGHT + 0.15, 16.0), Vector3(18.6, 0.3, 20.8), "roof",
	])
	return boxes
