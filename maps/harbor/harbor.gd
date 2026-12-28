extends "res://maps/arena_base.gd"
## 네 번째 맵 "Harbor". 흐린 늦은 오후의 항만 컨테이너 부두. 양옆 바깥은 바다와 크레인, 정박한 화물선이다.
## 한가운데 통관 창고의 지붕 위로 관제탑이 솟아 있어 어디서나 가운데를 안다.
##
## 크기 60 x 76 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 안벽 길(거점 A). 계선주가 늘어선 물가의 긴 시야. 컨테이너 줄이 가운데 길과 나눈다.
## - 가운데: 통관 창고(거점 B). 셔터와 옆문으로 드나드는 근접전이고 위층 통로가 내려다본다.
## - 오른쪽: 컨테이너 미로. 모퉁이가 많은 중거리 싸움이고 상대 안벽(거점 C)으로 나간다.
## 높은 자리(3.2 m): 창고 안 양쪽 벽의 통로와 둘을 잇는 다리, 컨테이너 위 하역대로 나가는 구름다리.
## - 오르는 길은 반쪽마다 둘: 창고 안 계단과 하역대 동쪽 계단.
## - 맞서는 자리: 건너편 통로, 창고 위층 창, 하역대 남쪽의 컨테이너.
## 생존에서 지키기 좋은 곳은 창고 위층이다(계단 둘, 문 둘).

const HarborDressing := preload("res://maps/harbor/harbor_dressing.gd")
const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/harbor/harbor_nav.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v). 흐린 하늘이라 해 고도는 낮게 잡는다.
const SKY := "res://maps/sky/harbor_sky.jpg"
const SKY_SUN := Vector2(0.4690, 0.3081)
const SKY_ENERGY := 1.0
const SUN_ELEVATION := 30.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_harbor.ogg")
const AMBIENCE_VOLUME_DB := -21.0
const ARENA := Vector2(60.0, 76.0)
const BOUNDARY_HEIGHT := 4.4
const QUAY := "quay_wall"
const SHED := "shed_wall"
const DECK := "deck"
const STEEL := "rack_steel"
## 위층 바닥 높이. 통관 창고: 벽 높이, 바닥 크기(x, z).
const FLOOR := 3.2
const SHED_HEIGHT := 6.6
const SHED_SIZE := Vector2(16.0, 14.0)
const TOWER_HEIGHT := 9.0

## 경기장 밖 남북의 창고(보이기만 하고 충돌은 없다). [중심, 크기].
## 해가 +z 쪽에서 낮게 비추므로, 그림자가 0팀 진영을 덮지 않을 만큼 멀리 둔다.
const BACKDROP := [
	[Vector3(-12.0, 5.0, -66.0), Vector3(34.0, 10.0, 18.0)],
	[Vector3(20.0, 4.0, -66.0), Vector3(22.0, 8.0, 18.0)],
	[Vector3(8.0, 4.5, 66.0), Vector3(38.0, 9.0, 18.0)],
	[Vector3(-24.0, 3.5, 66.0), Vector3(18.0, 7.0, 18.0)],
]

const HALF_OBJECTS := [
	# 진영 앞 안벽 담(z = 27)과 틈 뒤의 가림막(z = 30)
	[Vector3(-21.25, 1.6, 27.0), Vector3(11.5, 3.2, 0.6), QUAY],
	[Vector3(-7.25, 1.6, 27.0), Vector3(10.5, 3.2, 0.6), QUAY],
	[Vector3(6.75, 1.6, 27.0), Vector3(11.5, 3.2, 0.6), QUAY],
	[Vector3(20.5, 1.6, 27.0), Vector3(10.0, 3.2, 0.6), QUAY],
	[Vector3(29.25, 1.6, 27.0), Vector3(1.5, 3.2, 0.6), QUAY],
	[Vector3(-27.25, 1.6, 30.0), Vector3(5.5, 3.2, 0.6), QUAY],
	[Vector3(-14.0, 1.6, 30.0), Vector3(7.0, 3.2, 0.6), QUAY],
	[Vector3(-0.5, 1.6, 30.0), Vector3(7.0, 3.2, 0.6), QUAY],
	[Vector3(14.0, 1.6, 30.0), Vector3(7.0, 3.2, 0.6), QUAY],
	[Vector3(26.5, 1.6, 30.0), Vector3(7.0, 3.2, 0.6), QUAY],
	# 진영 안
	[Vector3(-10.0, 1.25, 35.5), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(9.5, 1.25, 35.5), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(-20.6, 0.6, 32.6), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(20.0, 0.6, 32.6), Vector3(3.0, 1.2, 1.2), "crate"],
	# 안벽 길(거점 A)
	[Vector3(-23.6, 1.25, 8.2), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-18.6, 0.6, 9.6), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-21.6, 0.5, 14.2), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-27.6, 1.25, 1.6), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-25.8, 0.6, 18.8), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-20.0, 0.6, 20.4), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(-17.4, 0.5, 2.0), Vector3(0.6, 1.0, 3.0), "barrier"],
	[Vector3(-22.4, 0.5, 3.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 안벽 길과 가운데 길을 나누는 2단 컨테이너. 틈: z 3 ~ 8, 12 ~ 15.5, 19.5 ~ 27.
	[Vector3(-13.0, 1.25, 10.0), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(-13.0, 1.25, 17.5), Vector3(2.0, 2.5, 4.0), STACK],
	# 가운데 길: 셔터 옆의 컨테이너, 상자, 방호벽. 진영 문에서 셔터까지 좁고 긴 시야가 트여 있다.
	[Vector3(-6.0, 1.25, 11.4), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-1.0, 0.6, 14.6), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(2.8, 1.25, 19.6), Vector3(2.0, 2.5, 4.0), CONTAINER],
	[Vector3(-6.6, 0.5, 21.4), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-9.6, 0.5, 6.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(4.6, 0.5, 23.6), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 창고 안
	[Vector3(-3.0, 0.6, 2.4), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(4.6, 1.2, 1.6), Vector3(1.4, 2.4, 2.6), "machine"],
	[Vector3(-6.6, 0.5, 5.8), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 위층: 동쪽 벽의 통로(서쪽 벽의 통로는 이것을 돌린 것)와 그 위의 상자
	[Vector3(6.6, FLOOR - 0.125, 0.0), Vector3(2.4, 0.25, 13.6), DECK],
	[Vector3(7.3, FLOOR + 0.5, -3.4), Vector3(0.8, 1.0, 1.4), "machine"],
	[Vector3(5.6, 1.5, 0.0), Vector3(0.25, 2.95, 0.25), STEEL],
	# 구름다리와 하역대(컨테이너 두 짝 위의 철판). 난간 벽은 허리 높이.
	[Vector3(6.6, FLOOR - 0.125, 9.6), Vector3(2.4, 0.25, 4.8), DECK],
	[Vector3(8.6, FLOOR - 0.35, 14.0), Vector3(7.2, 0.7, 4.2), DECK],
	[Vector3(6.8, 1.25, 14.0), Vector3(2.0, 2.5, 4.0), CONTAINER],
	[Vector3(10.4, 1.25, 14.0), Vector3(2.0, 2.5, 4.0), CONTAINER],
	[Vector3(8.6, 1.25, 14.0), Vector3(1.6, 2.5, 3.6), DECK],
	[Vector3(7.0, FLOOR + 0.5, 15.95), Vector3(4.0, 1.0, 0.2), DECK],
	[Vector3(5.1, FLOOR + 0.5, 14.0), Vector3(0.2, 1.0, 4.2), DECK],
	[Vector3(10.6, FLOOR + 0.5, 12.0), Vector3(3.2, 1.0, 0.2), DECK],
	[Vector3(9.6, FLOOR + 0.6, 14.2), Vector3(1.2, 1.2, 1.2), "crate"],
	# 컨테이너 미로
	[Vector3(20.0, 1.25, 20.4), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(26.4, 0.6, 21.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(22.6, 1.25, 11.0), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(28.6, 1.25, 13.4), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(14.4, 1.25, 7.0), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(20.0, 1.25, 4.6), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(25.4, 0.5, 5.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(23.8, 0.6, 15.8), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(13.6, 0.6, 22.8), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(18.4, 0.5, 9.4), Vector3(0.6, 1.0, 3.0), "barrier"],
	[Vector3(11.0, 0.5, 3.0), Vector3(1.4, 1.0, 1.4), "barrels"],
]
## 위층 다리와, 지붕 위의 관제탑(기둥, 유리 방, 지붕).
const CENTER_OBJECTS := [
	[Vector3(0.0, FLOOR - 0.125, 0.0), Vector3(10.8, 0.25, 2.2), DECK],
	[Vector3(0.0, 9.6, 0.0), Vector3(3.4, 5.6, 3.4), SHED],
	[Vector3(0.0, 13.6, 0.0), Vector3(5.6, 2.4, 5.6), "shed_glass"],
	[Vector3(0.0, 15.1, 0.0), Vector3(6.4, 0.6, 6.4), "shed_roof"],
]
## 항로 표지탑: 남쪽은 붉은 탑, 북쪽은 초록 탑(충돌은 같다).
const HALF_ROUNDS := [[Vector3(15.6, 0.0, 18.6), 1.1, TOWER_HEIGHT, "beacon_red", "beacon_green"]]
const HALF_RAMPS := [
	[Vector3(0.4, 0.0, 6.0), Vector3(5.4, FLOOR, 6.0), 1.5, DECK, "steps"],
	[Vector3(17.6, 0.0, 14.9), Vector3(12.2, FLOOR, 14.9), 2.0, DECK, "steps"],
]
const HALF_RAILS := [
	# 창고 안 통로의 안쪽 난간. 틈: 계단 머리(z 5.2 ~ 6.8), 가운데 다리.
	[Vector3(5.45, FLOOR, 1.1), Vector3(5.45, FLOOR, 5.2)],
	[Vector3(5.45, FLOOR, -6.8), Vector3(5.45, FLOOR, -1.1)],
	# 다리 난간. 틈(x -1 ~ 1)으로 거점 B에 뛰어내린다.
	[Vector3(1.0, FLOOR, 1.05), Vector3(5.4, FLOOR, 1.05)],
	[Vector3(-5.4, FLOOR, 1.05), Vector3(-1.0, FLOOR, 1.05)],
	# 창고와 하역대를 잇는 구름다리
	[Vector3(5.45, FLOOR, 7.3), Vector3(5.45, FLOOR, 11.9)],
	[Vector3(7.75, FLOOR, 7.3), Vector3(7.75, FLOOR, 11.9)],
	[Vector3(9.0, FLOOR, 16.0), Vector3(12.1, FLOOR, 16.0)],
	[Vector3(12.15, FLOOR, 12.0), Vector3(12.15, FLOOR, 13.8)],
]
## 안벽의 계선주(배를 묶는 낮은 쇠기둥).
const HALF_BOLLARDS := [
	Vector3(-29.2, 0.0, 6.0), Vector3(-29.2, 0.0, 14.0), Vector3(-29.2, 0.0, 22.0),
	Vector3(29.2, 0.0, 9.0), Vector3(29.2, 0.0, 18.0), Vector3(29.2, 0.0, 33.0),
]
const HALF_SIGNS := [
	[Vector3(-29.85, 2.2, 10.0), 90.0, "A", "C", 1.8],
	[Vector3(-2.0, 3.5, 7.25), 0.0, "B", "B", 1.1],
	[Vector3(-8.25, 3.2, 2.8), -90.0, "B", "B", 1.1],
	[Vector3(0.0, 13.6, 2.85), 0.0, "CUSTOMS", "CUSTOMS", 1.3],
	[Vector3(29.85, 2.2, 8.0), -90.0, "S YARD", "N YARD", 1.2],
	[Vector3(0.0, 2.2, 37.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
	[Vector3(-7.25, 1.9, 26.65), 180.0, "SOUTH", "NORTH", 1.0],
]
const HALF_AREAS := [
	["S DECK", "N DECK", Vector3(8.6, 4.8, 11.6), Vector3(7.4, 3.4, 9.2)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 32.4), Vector3(60.0, 7.0, 11.4)],
	["S QUAY", "N QUAY", Vector3(-21.5, 1.5, 15.0), Vector3(17.0, 7.0, 24.0)],
	["S YARD", "N YARD", Vector3(20.0, 1.5, 15.0), Vector3(20.0, 7.0, 24.0)],
	["S FRONT", "N FRONT", Vector3(-1.5, 1.5, 17.0), Vector3(23.0, 7.0, 20.0)],
	["W GATE", "E GATE", Vector3(-19.0, 1.5, 0.0), Vector3(22.0, 7.0, 8.0)],
]
const CENTER_AREAS := [
	["GALLERY", Vector3(0.0, 4.8, 0.0), Vector3(16.0, 3.4, 14.0)],
	["CUSTOMS", Vector3(0.0, 1.0, 0.0), Vector3(16.4, 4.0, 14.4)],
]

const HALF_SPAWNS := [
	[Vector3(-0.5, 0.1, 33.0), 0.0],
	[Vector3(-6.0, 0.1, 35.6), 0.0],
	[Vector3(5.4, 0.1, 35.6), 0.0],
	[Vector3(-13.6, 0.1, 33.2), 0.0],
	[Vector3(14.0, 0.1, 33.2), 0.0],
	[Vector3(-16.4, 0.1, 36.4), 0.0],
	[Vector3(16.4, 0.1, 36.4), 0.0],
	[Vector3(-26.4, 0.1, 33.6), 0.0],
	[Vector3(26.4, 0.1, 33.6), 0.0],
]
const HOME_ZONE := Vector3(-21.0, 0.0, 11.0)
## 하드포인트: 창고, 남쪽 안벽, 북쪽 안벽, 북쪽 야적장, 남쪽 야적장.
const HILLS := [
	Vector3.ZERO, HOME_ZONE, Vector3(21.0, 0.0, -11.0), Vector3(-23.0, 0.0, -13.4),
	Vector3(23.0, 0.0, 13.4),
]

const HALF_NODES := [
	# 진영과 가림막 뒤
	Vector3(-21.0, 0.0, 30.4), Vector3(-7.2, 0.0, 31.6), Vector3(6.6, 0.0, 31.6),
	Vector3(20.2, 0.0, 30.4), Vector3(-0.4, 0.0, 34.0), Vector3(-28.4, 0.0, 28.4),
	Vector3(-21.0, 0.0, 28.4), Vector3(-14.0, 0.0, 28.4), Vector3(-7.2, 0.0, 28.4),
	Vector3(-0.5, 0.0, 28.4), Vector3(6.6, 0.0, 28.4), Vector3(14.0, 0.0, 28.4),
	Vector3(20.2, 0.0, 28.4), Vector3(27.0, 0.0, 28.4),
	# 안벽 길
	Vector3(-28.2, 0.0, 24.4), Vector3(-22.6, 0.0, 23.6), Vector3(-15.0, 0.0, 23.6),
	Vector3(-28.0, 0.0, 17.0), Vector3(-23.6, 0.0, 17.6), Vector3(-16.6, 0.0, 16.4),
	Vector3(-27.4, 0.0, 10.0), HOME_ZONE, Vector3(-16.2, 0.0, 12.8), Vector3(-26.6, 0.0, 5.0),
	Vector3(-20.4, 0.0, 5.6), Vector3(-15.8, 0.0, 5.4), Vector3(-20.6, 0.0, 0.6),
	Vector3(-24.6, 0.0, 1.0), Vector3(-13.0, 0.0, 13.8), Vector3(-13.6, 0.0, 1.0),
	# 가운데 길
	Vector3(-10.0, 0.0, 24.0), Vector3(-2.6, 0.0, 23.8), Vector3(8.0, 0.0, 24.8),
	Vector3(-9.8, 0.0, 18.0), Vector3(-4.0, 0.0, 17.4), Vector3(5.4, 0.0, 19.0),
	Vector3(-10.4, 0.0, 11.0), Vector3(-3.0, 0.0, 9.2), Vector3(2.6, 0.0, 10.4),
	Vector3(-11.0, 0.0, 3.4), Vector3(9.6, 0.0, 9.4), Vector3(10.8, 0.0, 19.4),
	# 창고 안
	Vector3(-2.0, 0.0, 5.0), Vector3(-6.2, 0.0, 3.0), Vector3(1.4, 0.0, 3.4),
	Vector3(-4.2, 0.0, 0.6),
	# 야적장
	Vector3(16.4, 0.0, 24.4), Vector3(23.4, 0.0, 24.4), Vector3(28.6, 0.0, 24.4),
	Vector3(23.2, 0.0, 19.0), Vector3(18.0, 0.0, 16.6), Vector3(26.0, 0.0, 17.4),
	Vector3(20.6, 0.0, 14.0), Vector3(25.6, 0.0, 12.4), Vector3(19.0, 0.0, 12.0),
	Vector3(14.6, 0.0, 10.6), Vector3(26.4, 0.0, 8.8), Vector3(20.6, 0.0, 7.8),
	Vector3(17.0, 0.0, 4.4), Vector3(22.6, 0.0, 3.0), Vector3(28.4, 0.0, 6.0),
	Vector3(12.0, 0.0, 0.6),
	# 위층: 동쪽 통로, 다리, 구름다리, 하역대
	Vector3(6.5, FLOOR, 6.0), Vector3(6.4, FLOOR, 0.0), Vector3(6.4, FLOOR, -4.6),
	Vector3(6.6, FLOOR, 9.6), Vector3(6.6, FLOOR, 13.0), Vector3(11.2, FLOOR, 14.8),
	Vector3(10.9, FLOOR, 12.8), Vector3(18.2, 0.0, 14.9), Vector3(-0.6, 0.0, 6.0),
	# 뛰어내리기: 다리에서 거점 B로(71, 72)
	Vector3(0.0, FLOOR, 0.6), Vector3(0.0, 0.0, 2.6),
]
const HALF_DROPS := [[71, 72]]
const CENTER_NODES := [Vector3.ZERO]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _shed_half()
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
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 흐린 늦은 오후. 구름에 가린 해의 방위로 조명을 돌리고 고도는 낮춘다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun, SUN_ELEVATION)
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("dock")
	build_arena(ARENA, BOUNDARY_HEIGHT, QUAY)
	_add_shed_top()
	HarborDressing.add_quay_details(self, ARENA)
	HarborDressing.add_bollards(self, HALF_BOLLARDS)
	_add_backdrop()
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 창고의 남쪽 절반 벽. 북쪽 절반은 이것을 180도 돌린 것이다.
## 1층: 남쪽 셔터, 서쪽 옆문, 동쪽 창. 위층: 구름다리로 나가는 남쪽 문, 남쪽과 서쪽의 창.
static func _shed_half() -> Array:
	var y := Vector2(0.0, SHED_HEIGHT)
	var half := SHED_SIZE * 0.5
	var boxes: Array = []
	boxes.append_array(Walls.wall("x", half.y, -half.x - 0.2, half.x + 0.2, y, SHED, [
		[-4.4, 0.2, 0.0, 2.8], [5.5, 7.7, FLOOR, FLOOR + 2.3], [-7.4, -5.6, FLOOR + 1.0, FLOOR + 2.1],
	]))
	boxes.append_array(Walls.wall("z", -half.x, 0.0, half.y - 0.2, y, SHED, [
		[1.6, 4.0, 0.0, 2.4], [2.0, 4.2, FLOOR + 1.0, FLOOR + 2.1],
	]))
	boxes.append_array(Walls.wall("z", half.x, 0.0, half.y - 0.2, y, SHED, [[2.8, 4.6, 1.0, 2.2]]))
	return boxes


## 창고의 천장과 낮은 박공지붕(지붕도 충돌이 있다), 형광등.
func _add_shed_top() -> void:
	var ceiling := Vector3(SHED_SIZE.x + 0.4, 0.3, SHED_SIZE.y + 0.4)
	var at := Vector3(0.0, SHED_HEIGHT + 0.15, 0.0)
	add_box(at, ceiling, "shed_roof")
	# build_arena 뒤에 놓은 상자는 충돌만 생기므로 모양을 따로 그린다.
	Kit.add_box_batch(self, [[at, ceiling]], Surfaces.material("shed_roof"))
	var top := Vector3(0.0, SHED_HEIGHT + 0.31, 0.0)
	var eaves := Vector2(ceiling.x, ceiling.z) + Vector2.ONE * 0.8
	Dressing.add_gable_roof(self, top, eaves, 1.4, Surfaces.material("shed_roof"))
	Kit.add_gable_solid(self, top, eaves, 1.4)
	for z: float in [-3.6, 3.6]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, SHED_HEIGHT - 1.4, z)
		lamp.light_color = Color(0.86, 0.94, 1.0)
		lamp.light_energy = 5.0
		lamp.omni_range = 11.0
		add_child(lamp)


## 항로 표지탑: 몸통은 충돌과 같은 원기둥, 꼭대기에 색 띠와 등.
func _show_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	if not kind.begins_with("beacon"):
		super(base, radius, height, kind)
		return
	var paint := Color(0.66, 0.14, 0.1) if kind == "beacon_red" else Color(0.1, 0.42, 0.24)
	var white := HarborDressing.flat(Color(0.86, 0.86, 0.84), 0.6, 0.0)
	var color := HarborDressing.flat(paint, 0.6, 0.0)
	for band in 3:
		var from := base + Vector3.UP * height * band / 3.0
		Kit.add_cylinder(self, from, radius, height / 3.0, white if band == 1 else color)
	Kit.add_cylinder(self, base + Vector3.UP * height, radius * 1.4, 0.3, white)
	Kit.add_dome(self, base + Vector3.UP * (height + 0.3), radius * 0.8, color)


## 경기장 밖: 남북의 창고, 양옆 안벽 너머 바다와 크레인, 동쪽에 정박한 화물선, 서쪽 먼 곶의 등대.
func _add_backdrop() -> void:
	add_buildings(BACKDROP, "warehouse")
	HarborDressing.add_sea_and_land(self)
	HarborDressing.add_cranes(self)
	HarborDressing.add_ship(self, Vector3(74.0, 0.0, 4.0))
	HarborDressing.add_far_shore(self)
