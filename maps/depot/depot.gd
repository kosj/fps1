extends "res://maps/arena_base.gd"
## 첫 실전 맵 "Depot". 화물 야적장 한가운데에 컨테이너를 매단 노란 갠트리 크레인이 서 있다.
##
## 진영과 마당 사이에는 화물 열차가 멈춰 서 있다. 화차 사이의 틈이나 열린 화차 속으로 지나고, 창고 쪽은
## 배차 사무실을 거쳐 실내로만 나간다.
##
## 크기 60 x 80 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 철길 야적장. 유개화차 옆으로 40 m가 트인 길이고, 끝은 상대 창고(거점 C)의 남쪽 문이다.
## - 가운데: 갠트리 아래 거점 B. 컨테이너 사이의 중거리 싸움과, 크레인 다리 옆으로 50 m쯤 트인 긴 길 둘.
## - 오른쪽: 우리 창고(거점 A). 선반 사이의 근접전이고, 북쪽 문으로 나가면 상대 야적장이다.
## 높은 자리(3.2 m): 창고 중이층과, 거점 B 위를 지나 두 중이층을 잇는 갠트리 다리.
## - 오르는 길은 반쪽마다 셋: 창고 안 계단, 다리 끝의 바깥 계단, 상대 야적장에서 중이층 북쪽 문으로.
## - 맞서는 자리: 상대 창고의 창, 다리를 올려다보는 컨테이너 뒤. 다리 난간은 총알을 막지 않는다.
## 생존에서 지키기 좋은 곳은 창고 중이층이다(계단 하나, 다리 문 하나, 뛰어내리는 틈 하나).

const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/depot/depot_nav.gd")
const Outskirts := preload("res://maps/outskirts.gd")
const ARENA := Vector2(60.0, 80.0)
const WALL_HEIGHT := 4.0
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v).
const SKY := "res://maps/sky/depot_sky.jpg"
const SKY_SUN := Vector2(0.5947, 0.2334)
const SKY_ENERGY := 1.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_yard.ogg")
const AMBIENCE_VOLUME_DB := -22.0
const WALL := "wall"
const SHEET := "shed"
const DECK := "deck"
const STEEL := "rack_steel"
const WAGON := "container_blue"
const BOGIE := "shed_unseen"

## 창고(남동쪽, 돌린 짝은 북서쪽): x 12 ~ 30, z 6 ~ 26.
const HOUSE_WEST := 12.0
const HOUSE_NORTH := 6.0
const HOUSE_SOUTH := 26.0
const HOUSE_HEIGHT := 6.4
## 높은 바닥(중이층과 갠트리 다리)의 높이.
const FLOOR := 3.2
## 열린 화차의 바닥 높이.
const CAR_FLOOR := 1.1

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
	# 진영 앞줄: 철길에 멈춰 선 화물 열차(z = 30). 서쪽부터 유개화차, 속으로 지나는 열린 화차(_boxcar), 기관차.
	# 나가는 길: 서쪽 바깥 철길, 화차 사이 틈 둘, 열린 화차 속, 창고 앞마당, 배차 사무실(창고로 이어진다).
	# 화차의 밑(바퀴와 차대)은 보이지 않는 상자이고 겉은 decor_depot.gd가 그린다.
	[Vector3(-20.5, 2.35, 30.0), Vector3(11.0, 2.7, 3.0), "container_rust"],
	[Vector3(-20.5, 0.5, 30.0), Vector3(11.0, 1.0, 3.0), BOGIE],
	[Vector3(7.9, 1.95, 30.0), Vector3(7.8, 3.9, 3.0), "machine_unseen"],
	# 틈 뒤의 가림막과 진영의 구석: 기관고
	[Vector3(-27.4, 1.25, 33.8), Vector3(4.0, 2.5, 1.0), CONTAINER],
	[Vector3(-13.3, 1.3, 34.4), Vector3(6.1, 2.6, 2.45), CONTAINER],
	[Vector3(2.4, 1.3, 34.6), Vector3(6.1, 2.6, 2.45), CONTAINER, -12.0],
	[Vector3(14.6, 1.25, 33.0), Vector3(4.0, 2.5, 1.0), CONTAINER, 15.0],
	[Vector3(-26.0, 2.3, 38.4), Vector3(8.0, 4.6, 3.2), WALL],
	# 진영의 동쪽 모서리를 비스듬히 자르는 기관고: 경기장이 네모반듯하지 않다.
	[Vector3(31.0, 2.3, 41.0), Vector3(12.0, 4.6, 12.0), SHEET, 45.0],
	[Vector3(13.9, 0.6, 28.4), Vector3(3.0, 1.2, 1.2), "crate"],
	# 배차 사무실 안: 책상과 선반
	[Vector3(25.0, 0.6, 30.2), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(21.6, 1.25, 28.4), Vector3(1.0, 2.5, 2.2), SHEET],
	# 철길 야적장: 유개화차(높다)와 평판화차(낮다)가 긴 길(x < -26)과 야적장 사이를 가른다.
	[Vector3(-24.5, 2.1, 17.5), Vector3(3.0, 2.2, 9.0), "container_rust"],
	[Vector3(-24.5, 0.5, 17.5), Vector3(3.0, 1.0, 9.0), BOGIE],
	[Vector3(-24.5, 1.05, 6.5), Vector3(3.0, 0.3, 7.0), "planks"],
	[Vector3(-24.5, 0.45, 6.5), Vector3(3.0, 0.9, 7.0), BOGIE],
	[Vector3(-17.2, 0.6, 14.6), Vector3(2.0, 1.2, 2.0), "crate", 24.0],
	[Vector3(-20.6, 0.6, 9.4), Vector3(2.0, 1.2, 2.0), "crate", -14.0],
	[Vector3(-16.4, 1.25, 7.6), Vector3(3.0, 2.5, 1.5), CONTAINER, 18.0],
	[Vector3(-16.0, 1.25, 21.5), Vector3(3.0, 2.5, 1.5), CONTAINER, -22.0],
	[Vector3(-27.6, 0.5, 9.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-27.4, 1.25, 28.0), Vector3(2.0, 2.5, 1.0), "machine"],
	[Vector3(-28.9, 1.2, 16.0), Vector3(2.0, 2.4, 1.0), "machine"],
	[Vector3(-19.5, 0.5, 0.5), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 야적장과 가운데 길을 가르는 2단 컨테이너 줄. 틈: z 8.6 ~ 12.4, 16.6 ~ 20.
	[Vector3(-11.0, 1.25, 22.0), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(-11.0, 1.25, 14.5), Vector3(2.0, 2.5, 4.0), STACK],
	[Vector3(-11.0, 1.25, 7.0), Vector3(2.0, 2.5, 3.0), STACK],
	# 가운데 길. 다리 양옆(x 7 ~ 9와 그 짝)은 크레인 다리 옆을 지나 끝에서 끝까지 50 m쯤 트인 긴 길이다.
	# 양 끝의 상자와 방호벽이 먼 총의 자리이고, 옆을 치는 길은 창고(서쪽 문)와 컨테이너 줄의 틈이다.
	[Vector3(5.0, 1.25, 20.5), Vector3(2.0, 2.5, 4.0), CONTAINER, 14.0],
	[Vector3(-4.8, 0.6, 20.0), Vector3(3.0, 1.2, 1.5), "crate", -16.0],
	[Vector3(-7.8, 0.5, 24.4), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(7.6, 0.6, 25.2), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-4.9, 1.25, 8.2), Vector3(3.0, 2.5, 1.5), CONTAINER, 20.0],
	# 거점 B: 다리 아래의 컨테이너와 상자, 드럼통
	[Vector3(3.4, 1.25, 3.9), Vector3(3.0, 2.5, 1.5), CONTAINER, 16.0],
	[Vector3(-3.2, 0.6, 1.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(8.5, 0.5, 1.6), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 창고 안: 선반, 상자
	[Vector3(17.6, 1.25, 14.6), Vector3(1.0, 2.5, 4.4), SHEET],
	[Vector3(21.8, 0.6, 18.2), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(15.4, 0.6, 19.6), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(20.4, 1.25, 22.8), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(20.4, 0.6, 12.4), Vector3(3.0, 1.2, 1.2), "crate"],
	# 중이층: 북쪽 갑판과 동쪽 갑판, 그 위의 짐
	[Vector3(21.0, FLOOR - 0.125, 8.3), Vector3(17.6, 0.25, 4.2), DECK],
	[Vector3(27.2, FLOOR - 0.125, 14.5), Vector3(5.2, 0.25, 8.2), DECK],
	[Vector3(19.5, FLOOR + 0.6, 9.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(25.5, FLOOR + 0.5, 11.2), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 갠트리 다리의 옆 팔(가운데 갑판은 CENTER_DECK)
	[Vector3(6.6, FLOOR - 0.125, 9.0), Vector3(10.8, 0.25, 2.4), DECK],
	[Vector3(0.0, 1.5, 7.0), Vector3(0.4, 2.95, 0.4), STEEL],
	[Vector3(7.0, 1.5, 9.0), Vector3(0.4, 2.95, 0.4), STEEL],
	# 다리 위의 낮은 철판(양옆을 번갈아 가린다)과 가운데의 배전함(서도 가려진다)
	[Vector3(1.15, FLOOR + 0.55, 5.4), Vector3(0.12, 1.1, 2.6), STEEL],
	[Vector3(-1.15, FLOOR + 0.55, 2.4), Vector3(0.12, 1.1, 2.6), STEEL],
	[Vector3(-1.15, FLOOR + 0.55, 8.2), Vector3(0.12, 1.1, 2.6), STEEL],
	[Vector3(4.6, FLOOR + 0.55, 7.85), Vector3(2.6, 1.1, 0.12), STEEL],
	[Vector3(9.2, FLOOR + 0.55, 10.15), Vector3(2.6, 1.1, 0.12), STEEL],
	[Vector3(0.7, FLOOR + 1.1, 2.9), Vector3(0.8, 2.2, 0.7), "machine"],
	# 중이층 북쪽 문 밖의 계단참: 상대 야적장으로 내려간다.
	[Vector3(23.6, FLOOR - 0.125, 5.0), Vector3(2.8, 0.25, 1.8), DECK],
	[Vector3(24.7, 1.475, 4.4), Vector3(0.3, 2.95, 0.3), STEEL],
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
	[Vector3(23.6, 0.0, -1.3), Vector3(23.6, FLOOR, 4.1), 2.0, DECK, "steps"],
	# 열린 화차의 발판
	[Vector3(-8.3, 0.0, 26.2), Vector3(-8.3, CAR_FLOOR, 28.5), 2.4, "planks", "slope"],
	[Vector3(-3.0, 0.0, 33.8), Vector3(-3.0, CAR_FLOOR, 31.5), 2.4, "planks", "slope"],
]
## 열차와 사무실 지붕에는 올라설 수 없다(진영이 보인다).
const HALF_CLIPS := [
	[Vector3(-7.0, 5.8, 30.0), Vector3(38.0, 4.2, 3.0)],
	[Vector3(24.2, 5.4, 29.8), Vector3(12.0, 4.0, 7.4)],
]
const HALF_RAILS := [
	[Vector3(22.25, FLOOR, 4.1), Vector3(22.25, FLOOR, 5.9)],
	[Vector3(24.95, FLOOR, 4.1), Vector3(24.95, FLOOR, 5.9)],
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
	[Vector3(11.75, 4.4, 17.0), -90.0, "A", "C", 2.4],
	[Vector3(20.6, 4.6, 25.74), 180.0, "A", "C", 1.8],
	[Vector3(3.62, 1.55, 4.7), 16.0, "B", "B", 1.3],
	[Vector3(4.6, 9.5, 5.0), 0.0, "B", "B", 1.2],
	[Vector3(24.4, 2.75, 33.25), 0.0, "DISPATCH", "DISPATCH", 0.5],
	[Vector3(0.0, 2.0, 39.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
]
const HALF_AREAS := [
	["S BOXCAR", "N BOXCAR", Vector3(-5.5, 2.4, 30.0), Vector3(12.0, 3.0, 3.0)],
	["S DISPATCH", "N DISPATCH", Vector3(24.3, 1.0, 29.7), Vector3(11.6, 4.0, 7.0)],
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
	[Vector3(-25.0, 0.1, 35.4), 0.0],
	[Vector3(-19.4, 0.1, 34.6), 0.0],
	[Vector3(-16.0, 0.1, 37.8), 0.0],
	[Vector3(-11.2, 0.1, 37.4), 0.0],
	[Vector3(-6.6, 0.1, 36.6), 0.0],
	[Vector3(0.6, 0.1, 37.6), 0.0],
	[Vector3(4.6, 0.1, 37.8), 0.0],
	[Vector3(9.4, 0.1, 35.4), 0.0],
	[Vector3(14.6, 0.1, 36.4), 0.0],
	[Vector3(20.0, 0.1, 37.4), 0.0],
	[Vector3(24.2, 0.1, 35.6), 0.0],
	# 앞쪽 1: 서쪽 바깥 철길, 유개화차 옆
	[Vector3(-28.8, 0.1, 25.0), 0.0, 1],
	[Vector3(-28.8, 0.1, 22.0), 0.0, 1],
	[Vector3(-28.8, 0.1, 19.0), 0.0, 1],
	# 앞쪽 2: 배차 사무실 안. 창고로 바로 이어진다.
	[Vector3(20.2, 0.1, 31.2), 0.0, 2],
	[Vector3(23.4, 0.1, 28.4), 0.0, 2],
	[Vector3(28.0, 0.1, 29.0), 0.0, 2],
]
## 거점 A는 창고 안의 북쪽 셔터 앞이다: 상대는 야적장에서 셔터로, 우리는 남쪽 문과 사무실에서 온다. 중이층의
## 동쪽 갑판이 거점을, 북쪽 창이 셔터로 오는 길을 내려다본다. 창고 한가운데(z 15.5)는 상대에게서 너무 멀어
## 싸움이 거점 B에만 몰렸다.
const HOME_ZONE := Vector3(18.4, 0.0, 9.0)
## 하드포인트: 갠트리, 남쪽 야적장, 북쪽 야적장, 북쪽 창고, 남쪽 창고(가운데 쪽 문 앞, 중이층 밑).
const HILLS := [
	Vector3.ZERO, Vector3(-19.0, 0.0, 12.0), Vector3(19.0, 0.0, -12.0), Vector3(-18.4, 0.0, -9.0),
	HOME_ZONE,
]
## 폭탄전: 철길 야적장의 평판화차 옆, 창고의 북쪽 셔터 안. 서쪽부터 적는다.
const BOMB_SITES := [Vector3(-21.0, 0.0, 7.6), Vector3(18.0, 0.0, 8.0)]

## 뜻이 있는 지점만 적는다. 나머지는 nav_bake가 채운다(Nav.POINTS, Nav.CENTER).
const HALF_NODES := [
	HOME_ZONE,
	# 뛰어내리는 자리와 내려선 자리: 창고 안(1, 2), 다리에서 거점 B로(3, 4)
	Vector3(15.0, FLOOR, 9.6), Vector3(15.0, 0.0, 12.2), Vector3(0.2, FLOOR, 1.0),
	Vector3(3.2, 0.0, 1.0),
]
const HALF_DROPS := [[1, 2], [3, 4]]
const CENTER_NODES := [Vector3.ZERO]

## 한 번 튕긴 햇빛의 색과 세기: 마른 아스팔트에서 되비친 빛이 그늘을 채운다(game/world/map_look.gd).
var bounce_color := Color(0.56, 0.54, 0.50)
@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _warehouse() + _boxcar()
	center_boxes = CENTER_OBJECTS
	half_ramps = HALF_RAMPS
	half_rails = HALF_RAILS
	half_clips = HALF_CLIPS
	half_signs = HALF_SIGNS
	half_areas = HALF_AREAS
	center_areas = CENTER_AREAS
	half_spawns = HALF_SPAWNS
	home_zone = HOME_ZONE
	hills = HILLS
	bomb_sites = BOMB_SITES
	byways = ["S MEZZANINE"]
	half_nodes = HALF_NODES + Nav.POINTS
	center_nodes = CENTER_NODES + Nav.CENTER
	links = Nav.LINKS
	half_drops = HALF_DROPS
	reach_limit = 4.5


func _ready() -> void:
	Surfaces.weather = "yard"
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 맑은 날 뭉게구름(해 고도 48도). 사진 속 해의 방위로 조명을 돌린다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun)
	Dressing.add_far_ground(self, "floor")
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("floor")
	build_arena(ARENA, WALL_HEIGHT, WALL)
	add_buildings(BACKDROP, "warehouse")
	Outskirts.add(self, {"stack": 26, "shed": 12, "mast": 7, "tree": 70}, ARENA * 0.5, 170.0, BACKDROP)
	Dressing.add_far_view(self, "depot")
	# 창고 안이 너무 어둡지 않게 실내등을 둔다. 그림자는 만들지 않는다(휴대폰 성능).
	for at: Vector3 in [Vector3(17.0, 5.0, 14.0), Vector3(23.6, 5.0, 20.6)]:
		for spot: Vector3 in [at, mirror(at)]:
			var lamp := OmniLight3D.new()
			lamp.position = spot
			lamp.light_color = Color(1.0, 0.93, 0.8)
			lamp.light_energy = 5.0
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
		[18.2, 21.2, FLOOR + 1.0, FLOOR + 2.1],
		[22.5, 24.7, FLOOR, FLOOR + 2.4], [26.4, 28.8, 0.0, 2.4],
	]))
	boxes.append_array(Walls.wall("x", HOUSE_SOUTH, HOUSE_WEST, 30.0, y, SHEET, [
		[14.0, 17.0, 0.0, 2.6], [25.6, 28.2, 0.0, 2.4],
	]))
	boxes.append_array(Walls.wall("z", 29.8, HOUSE_NORTH, HOUSE_SOUTH, y, SHEET))
	boxes.append([
		Vector3(21.0, HOUSE_HEIGHT + 0.15, 16.0), Vector3(18.6, 0.3, 20.8), "roof",
	])
	# 창고 남쪽에 붙은 배차 사무실: 진영 쪽 문과 서쪽 문, 북쪽은 창고의 문으로 이어진다.
	var room := Vector2(0.0, 3.1)
	boxes.append_array(Walls.wall("x", 33.0, 18.4, 30.0, room, WALL, [[20.2, 22.6, 0.0, 2.4]]))
	boxes.append_array(Walls.wall("z", 18.6, 26.2, 32.8, room, WALL, [[27.2, 29.4, 0.0, 2.4]]))
	boxes.append([Vector3(24.2, 3.225, 29.7), Vector3(12.0, 0.25, 7.0), "roof"])
	return boxes


## 속으로 지나는 열린 유개화차: 북쪽 문은 서쪽에, 남쪽 문은 동쪽에 있어 진영이 곧장 보이지 않는다.
static func _boxcar() -> Array:
	var y := Vector2(CAR_FLOOR, 3.45)
	var boxes: Array = [
		[Vector3(-5.5, CAR_FLOOR - 0.1, 30.0), Vector3(12.0, 0.2, 3.1), "planks"],
		[Vector3(-5.5, 0.45, 30.0), Vector3(12.0, 0.9, 2.7), BOGIE],
		[Vector3(-5.5, 3.575, 30.0), Vector3(12.0, 0.25, 3.0), "roof"],
	]
	boxes.append_array(Walls.wall("x", 28.6, -11.5, 0.5, y, WAGON, [[-9.6, -7.0, 1.0, 3.3]], 0.2))
	boxes.append_array(Walls.wall("x", 31.4, -11.5, 0.5, y, WAGON, [[-4.3, -1.7, 1.0, 3.3]], 0.2))
	for x: float in [-11.4, 0.4]:
		boxes.append_array(Walls.wall("z", x, 28.7, 31.3, y, WAGON, [], 0.2))
	return boxes
