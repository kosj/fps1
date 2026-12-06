extends "res://maps/arena_base.gd"
## 네 번째 맵 "Harbor". 흐린 늦은 오후의 항만 컨테이너 부두. 양옆 바깥은 바다와 크레인, 정박한 화물선이다.
##
## - 크기 60 x 76 m. 0팀은 +z 끝, 1팀은 -z 끝에서 시작한다.
## - 가운데에 철판 창고(통관 창고, 14 x 12 m)가 있고 거점 B는 그 안이다. 남북 끝에 넓은 셔터 문,
##   동서 벽 가운데(|z| < 1.2)에 옆문이 있어 거점 A·B·C가 가운데 선을 따라 이어진다.
## - 2단으로 쌓은 컨테이너 줄(x = ±12)이 부두를 세 통로로 나누고, 줄 사이 틈으로 옆 통로로 넘어간다.
## - 바깥 두 통로(거점 A, C)는 안벽 쪽이라 계선주(배를 묶는 쇠기둥)가 늘어서 있다.
## - 한쪽 절반만 정의하고 180도 돌려 복사하므로 두 팀의 조건이 같다.

const HarborDressing := preload("res://maps/harbor/harbor_dressing.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v). 흐린 하늘이라 해 고도는 낮게 잡는다.
const SKY := preload("res://maps/sky/harbor_sky.jpg")
const SKY_SUN := Vector2(0.4690, 0.3081)
const SKY_ENERGY := 1.0
const SUN_ELEVATION := 30.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_harbor.ogg")
const AMBIENCE_VOLUME_DB := -21.0
const ARENA := Vector2(60.0, 76.0)
const BOUNDARY_HEIGHT := 3.2
const QUAY := "quay_wall"
const SHED := "shed_wall"
## 통관 창고: 벽 높이와 두께, 바닥 크기(x, z), 남북 셔터 문과 옆문의 너비·높이.
const SHED_HEIGHT := 4.0
const SHED_WALL := 0.4
const SHED_SIZE := Vector2(14.0, 12.0)
const SHUTTER_WIDTH := 4.0
const SHUTTER_HEIGHT := 2.8
const DOOR_WIDTH := 2.4
const DOOR_HEIGHT := 2.4
## 창의 아래턱과 위턱 높이.
const SILL := 1.0
const HEAD := 2.2

## 절반(z > 0)의 엄폐물. 각 항목은 [중심, 크기, 재질 종류]. 창고 벽은 _shed_half가 덧붙인다.
## 컨테이너는 짝수 번호이고 바닥 넓이가 4.5 이상이면 2단으로 쌓인다(arena_base.gd).
const HALF_OBJECTS := [
	# 통로를 나누는 컨테이너 줄(0, 2, 4, 6번: 2단). 틈: 서쪽 z 10 ~ 15.5, 동쪽 z 13 ~ 19.5.
	[Vector3(-12.0, 1.25, 8.0), Vector3(2.0, 2.5, 4.0), "container"],
	[Vector3(-9.0, 0.5, 21.5), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-12.0, 1.25, 17.5), Vector3(2.0, 2.5, 4.0), "container"],
	[Vector3(-26.5, 0.5, 20.0), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(12.0, 1.25, 11.0), Vector3(2.0, 2.5, 4.0), "container"],
	[Vector3(17.0, 0.5, 9.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(12.0, 1.25, 21.0), Vector3(2.0, 2.5, 3.0), "container"],
	# 바깥 통로의 한 단짜리 컨테이너(홀수 번호): 서쪽은 통로 가운데를 가로막고, 동쪽은 안벽에 붙었다.
	[Vector3(-21.5, 1.25, 9.0), Vector3(3.0, 2.5, 1.5), "container"],
	[Vector3(-25.5, 0.6, 3.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(24.5, 1.25, 14.0), Vector3(2.0, 2.5, 3.0), "container"],
	[Vector3(24.0, 0.6, 4.5), Vector3(3.0, 1.2, 1.2), "crate"],
	# 가운데 통로: 창고 남쪽 문 앞을 가리는 방호벽과 상자
	[Vector3(0.0, 0.5, 13.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-7.5, 0.6, 18.5), Vector3(3.0, 1.2, 1.5), "crate"],
	[Vector3(6.5, 0.6, 9.5), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-5.0, 0.5, 8.5), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 바깥 통로의 방호벽
	[Vector3(-17.5, 0.5, 21.0), Vector3(0.6, 1.0, 3.0), "barrier"],
	[Vector3(15.0, 0.5, 26.0), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 진영 앞: 가운데 콘크리트 벽이 양 팀 첫 스폰 사이의 시야를 막는다.
	[Vector3(0.0, 1.5, 28.5), Vector3(5.0, 3.0, 0.8), QUAY],
	[Vector3(-15.0, 1.25, 27.0), Vector3(3.0, 2.5, 1.5), "container"],
	[Vector3(18.5, 0.6, 25.5), Vector3(3.0, 1.2, 1.2), "crate"],
]
## 안벽의 계선주(배를 묶는 낮은 쇠기둥). 통로 가장자리라 이동 그래프의 선을 막지 않는다.
const HALF_BOLLARDS := [
	Vector3(-28.4, 0.0, 5.0), Vector3(-28.4, 0.0, 15.0), Vector3(-28.4, 0.0, 26.0),
	Vector3(28.4, 0.0, 8.0), Vector3(28.4, 0.0, 19.0), Vector3(28.4, 0.0, 30.0),
]
## 경기장 밖 남북의 창고(보이기만 하고 충돌은 없다). [중심, 크기].
## 해가 +z 쪽에서 낮게 비추므로, 그림자가 0팀 진영을 덮지 않을 만큼 멀리 둔다.
const BACKDROP := [
	[Vector3(-12.0, 5.0, -66.0), Vector3(34.0, 10.0, 18.0)],
	[Vector3(20.0, 4.0, -66.0), Vector3(22.0, 8.0, 18.0)],
	[Vector3(8.0, 4.5, 66.0), Vector3(38.0, 9.0, 18.0)],
	[Vector3(-24.0, 3.5, 66.0), Vector3(18.0, 7.0, 18.0)],
]

const HALF_SPAWNS := [
	Vector3(0.0, 0.1, 34.5),
	Vector3(-6.0, 0.1, 35.0),
	Vector3(6.0, 0.1, 35.0),
	Vector3(-13.0, 0.1, 34.0),
	Vector3(13.0, 0.1, 34.0),
	Vector3(-22.0, 0.1, 34.0),
	Vector3(22.0, 0.1, 34.0),
]

const HALF_NODES := [
	Vector3(0.0, 0.0, 32.0),
	Vector3(-21.0, 0.0, 30.0),
	Vector3(21.0, 0.0, 30.0),
	Vector3(-7.0, 0.0, 26.0),
	Vector3(7.0, 0.0, 26.0),
	Vector3(-4.0, 0.0, 15.5),
	# 창고 남쪽 셔터 문 앞과 안
	Vector3(0.0, 0.0, 9.0),
	Vector3(0.0, 0.0, 3.5),
	# 바깥 통로
	Vector3(-18.5, 0.0, 17.0),
	Vector3(-18.5, 0.0, 4.0),
	Vector3(21.0, 0.0, 17.0),
	Vector3(21.0, 0.0, 4.0),
	# 컨테이너 줄 사이의 틈
	Vector3(-12.0, 0.0, 12.75),
	Vector3(12.0, 0.0, 16.25),
]
const HALF_EDGES := [
	[0, 1], [0, 2], [0, 3], [0, 4], [3, 5], [4, 5], [5, 6], [6, 7],
	[1, 8], [8, 9], [2, 10], [10, 11],
	[5, 12], [12, 8], [4, 13], [13, 10],
]
## 거점 A(서쪽 안벽), B(창고 안), C(동쪽 안벽). 창고 옆문이 셋을 가운데 선으로 잇는다.
const CENTER_NODES := [
	Vector3(-21.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(21.0, 0.0, 0.0),
]
const HALF_TO_CENTER := [[9, 0], [7, 1], [11, 2]]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	var boxes: Array = HALF_OBJECTS.duplicate()
	boxes.append_array(_shed_half())
	half_boxes = boxes
	half_spawns = HALF_SPAWNS
	half_nodes = HALF_NODES
	half_edges = HALF_EDGES
	center_nodes = CENTER_NODES
	half_to_center = HALF_TO_CENTER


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


## 창고의 남쪽 절반(z > 0) 벽과 짐. 북쪽 절반은 이것을 180도 돌린 것이다.
## 동쪽 벽(z > 0)에는 창이, 서쪽 벽(z > 0)은 막혀 있어 돌려 놓으면 양쪽 벽에 창과 막힌 벽이 하나씩 생긴다.
static func _shed_half() -> Array:
	var h := SHED_HEIGHT
	var t := SHED_WALL
	var half_x := SHED_SIZE.x * 0.5
	var end_z := SHED_SIZE.y * 0.5
	var side := half_x - SHUTTER_WIDTH * 0.5
	var lintel := h - SHUTTER_HEIGHT
	var door := DOOR_WIDTH * 0.5
	var above := h - HEAD
	return [
		# 남쪽 벽과 셔터 문
		[Vector3(-half_x + side * 0.5, h * 0.5, end_z), Vector3(side, h, t), SHED],
		[Vector3(half_x - side * 0.5, h * 0.5, end_z), Vector3(side, h, t), SHED],
		[
			Vector3(0.0, SHUTTER_HEIGHT + lintel * 0.5, end_z),
			Vector3(SHUTTER_WIDTH, lintel, t), SHED
		],
		# 서쪽 벽: 옆문(|z| < 1.2) 다음부터 막혀 있다.
		[Vector3(-half_x, h * 0.5, (door + end_z) * 0.5), Vector3(t, h, end_z - door), SHED],
		# 동쪽 벽: 창(z 3 ~ 4.6)
		[Vector3(half_x, h * 0.5, 2.1), Vector3(t, h, 1.8), SHED],
		[Vector3(half_x, SILL * 0.5, 3.8), Vector3(t, SILL, 1.6), SHED],
		[Vector3(half_x, HEAD + above * 0.5, 3.8), Vector3(t, above, 1.6), SHED],
		[Vector3(half_x, h * 0.5, 5.3), Vector3(t, h, 1.4), SHED],
		# 창고 안의 짐: 팰릿에 쌓은 상자와 나무 상자
		[Vector3(3.5, 0.6, 3.0), Vector3(2.0, 1.2, 2.0), "crate"],
		[Vector3(-4.0, 0.6, 2.8), Vector3(3.0, 1.2, 1.2), "crate"],
	]


## 가운데 선 위에 걸친 창고 부분: 천장, 낮은 박공지붕, 양옆 문 위 인방, 형광등.
func _add_shed_top() -> void:
	var h := SHED_HEIGHT
	var ceiling := Vector3(SHED_SIZE.x + 0.4, 0.3, SHED_SIZE.y + 0.4)
	add_box(Vector3(0.0, h + 0.15, 0.0), ceiling, "shed_roof")
	var eaves := Vector2(ceiling.x, ceiling.z) + Vector2.ONE * 0.8
	Dressing.add_gable_roof(
		self, Vector3(0.0, h + 0.31, 0.0), eaves, 1.4, Surfaces.material("shed_roof")
	)
	var lintel := h - DOOR_HEIGHT
	for sign_x: float in [-1.0, 1.0]:
		var at := Vector3(sign_x * SHED_SIZE.x * 0.5, DOOR_HEIGHT + lintel * 0.5, 0.0)
		add_box(at, Vector3(SHED_WALL, lintel, DOOR_WIDTH), SHED)
	for z: float in [-3.0, 3.0]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0.0, h - 0.5, z)
		lamp.light_color = Color(0.86, 0.94, 1.0)
		lamp.light_energy = 2.4
		lamp.omni_range = 9.0
		add_child(lamp)


## 경기장 밖: 남북의 창고, 양옆 안벽 너머 바다와 크레인, 동쪽에 정박한 화물선, 서쪽 먼 곶의 등대.
func _add_backdrop() -> void:
	add_buildings(BACKDROP, "warehouse")
	HarborDressing.add_sea_and_land(self)
	HarborDressing.add_cranes(self)
	HarborDressing.add_ship(self, Vector3(74.0, 0.0, 4.0))
	HarborDressing.add_far_shore(self)
