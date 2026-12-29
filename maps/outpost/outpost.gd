extends "res://maps/arena_base.gd"
## 세 번째 맵 "Outpost". 안개 낀 겨울 아침의 산속 고갯길 초소. 바위가 길을 가르고, 진영의 동쪽 절반은
## 언덕으로 곧장 이어지는 높은 바위 턱이다. 광장 한가운데에 무전탑이 서 있다.
##
## 크기 56 x 72 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 진영은 두 층이다: 동쪽 절반은 2.6 m 바위 턱이고, 서쪽 절반은 땅이다(사이에 비탈).
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 통나무 막사와 그 옆 좁은 골목. 근접전이고, 북쪽 문으로 나가면 상대 언덕 밑의 마당(거점 A)이다.
## - 가운데: 무전탑 아래 광장(거점 B). 바위 사이로 나가 트럭과 장작더미 사이에서 싸운다.
## - 오른쪽: 바위 턱에서 땅을 밟지 않고 언덕(2.6 m)으로. 광장과 상대 막사 앞을 내려다보는 긴 시야의 길.
## 높은 자리(2.6 m): 바위 턱, 언덕, 구름다리, 상대 막사의 다락이 한 줄로 이어진다.
## - 오르는 길: 언덕의 비탈 둘(광장, 북쪽), 진영의 비탈 둘, 막사 안 계단과 막사 동쪽 바깥 계단.
## - 맞서는 자리: 광장 건너 상대 언덕, 구름다리 아래, 막사 동쪽 문.
## 생존에서 지키기 좋은 곳은 언덕 위다(비탈마다 돌담).

const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/outpost/outpost_nav.gd")
const Rocks := preload("res://maps/outpost/outpost_rocks.gd")
const Towers := preload("res://maps/outpost/outpost_towers.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v).
const SKY := "res://maps/sky/outpost_sky.jpg"
const SKY_SUN := Vector2(0.4700, 0.3413)
const SKY_ENERGY := 1.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_wind.ogg")
const AMBIENCE_VOLUME_DB := -20.0
const ARENA := Vector2(56.0, 72.0)
const BOUNDARY_HEIGHT := 4.4
const STONE := "stone"
## 바위는 상자로는 충돌만 있고, 겉은 outpost_rocks.gd가 짓는다.
const ROCK := "rock_unseen"
const PLANKS := "planks"
const SNOW := "snow"
const STEEL := "shed"
## 언덕과 다락의 바닥 높이, 언덕 위 허리 높이 돌담의 윗면.
const FLOOR := 2.6
## 막사(남서쪽, 돌린 짝은 북동쪽): x -24 ~ -13, z 6 ~ 18.
const CABIN_CENTER := Vector3(-18.5, 0.0, 12.0)
const CABIN_SIZE := Vector2(11.0, 12.0)
const CABIN_HEIGHT := 5.3

## 경기장 밖의 통나무집들(보이기만 하고 충돌은 없다). [중심, 크기].
const BACKDROP := [
	[Vector3(-37.0, 2.5, -12.0), Vector3(8.0, 5.0, 10.0)],
	[Vector3(-38.0, 3.0, 16.0), Vector3(10.0, 6.0, 8.0)],
	[Vector3(37.0, 2.5, 10.0), Vector3(9.0, 5.0, 12.0)],
	[Vector3(36.0, 3.0, -20.0), Vector3(8.0, 6.0, 10.0)],
	[Vector3(-14.0, 2.5, 44.0), Vector3(12.0, 5.0, 8.0)],
	[Vector3(16.0, 3.0, -45.0), Vector3(10.0, 6.0, 9.0)],
]

const HALF_OBJECTS := [
	# 진영 서쪽 절반(땅): 길을 가르는 바위 셋과 틈 뒤의 바위, 남서쪽 모서리를 자르는 산줄기
	[Vector3(-19.4, 1.8, 26.0), Vector3(7.6, 3.6, 4.4), ROCK],
	[Vector3(-6.8, 1.9, 25.4), Vector3(8.4, 3.8, 4.4), ROCK],
	[Vector3(5.6, 2.2, 25.0), Vector3(4.8, 4.4, 4.4), ROCK],
	[Vector3(-25.2, 1.7, 30.0), Vector3(5.6, 3.4, 1.6), ROCK],
	[Vector3(-13.0, 1.6, 31.0), Vector3(6.6, 3.2, 1.6), ROCK],
	[Vector3(-0.8, 1.6, 30.2), Vector3(5.4, 3.2, 1.4), ROCK],
	[Vector3(-24.6, 2.6, 34.4), Vector3(6.8, 5.2, 3.2), ROCK],
	[Vector3(-8.4, 0.6, 34.8), Vector3(3.0, 1.2, 1.2), "crate"],
	# 진영 동쪽 절반: 바위 턱과 언덕으로 이어지는 목. 목 양옆은 넘어갈 수 없는 바위다.
	[Vector3(18.0, FLOOR * 0.5, 30.5), Vector3(20.0, FLOOR, 11.0), ROCK],
	[Vector3(19.8, FLOOR * 0.5, 21.5), Vector3(8.4, FLOOR, 7.0), ROCK],
	[Vector3(26.0, 2.6, 21.5), Vector3(4.0, 5.2, 7.0), ROCK],
	[Vector3(17.4, FLOOR + 1.3, 21.0), Vector3(3.6, 2.6, 1.6), ROCK],
	[Vector3(22.4, FLOOR + 1.4, 19.4), Vector3(3.4, 2.8, 0.6), STONE],
	[Vector3(21.6, FLOOR + 1.3, 25.8), Vector3(5.0, 2.6, 1.6), ROCK],
	[Vector3(14.6, FLOOR + 1.3, 25.7), Vector3(2.4, 2.6, 1.4), ROCK],
	[Vector3(8.7, FLOOR + 1.2, 25.7), Vector3(1.4, 2.4, 1.4), ROCK],
	[Vector3(12.0, FLOOR + 1.2, 29.2), Vector3(6.0, 2.4, 1.0), STONE],
	[Vector3(26.4, 3.9, 34.4), Vector3(3.2, 7.8, 3.2), ROCK],
	[Vector3(19.0, FLOOR + 0.6, 30.6), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(8.4, FLOOR + 0.55, 35.2), Vector3(0.8, 1.1, 1.6), STONE],
	# 막사 안(거점 A): 다락, 선반, 상자
	[Vector3(-18.5, FLOOR - 0.125, 8.1), Vector3(10.6, 0.25, 3.8), PLANKS],
	[Vector3(-17.0, 1.25, 10.6), Vector3(2.8, 2.5, 0.6), PLANKS],
	[Vector3(-19.2, 0.6, 16.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-14.6, 0.5, 16.2), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(-20.0, FLOOR + 0.5, 6.9), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 막사 옆 골목
	[Vector3(-25.2, 0.9, 20.6), Vector3(1.6, 1.8, 1.4), PLANKS],
	[Vector3(-25.2, 1.25, 9.6), Vector3(2.0, 2.5, 3.0), CONTAINER],
	# 막사 북쪽 마당
	[Vector3(-21.4, 0.55, 3.2), Vector3(3.0, 1.1, 0.6), STONE],
	[Vector3(-26.0, 0.9, 2.2), Vector3(1.2, 1.8, 3.0), PLANKS],
	# 구름다리: 막사 다락에서 상대 언덕까지
	[Vector3(-15.6, FLOOR - 0.125, 0.4), Vector3(2.4, 0.25, 11.2), PLANKS],
	[Vector3(-16.6, 1.2, 0.4), Vector3(0.3, 2.35, 0.3), PLANKS],
	[Vector3(-14.6, 1.2, 0.4), Vector3(0.3, 2.35, 0.3), PLANKS],
	# 광장: 군용 트럭, 장작더미, 돌담
	[Vector3(-7.6, 1.3, 15.8), Vector3(2.4, 2.6, 5.4), "shed_unseen", -16.0],
	[Vector3(-3.6, 0.9, 11.6), Vector3(3.0, 1.8, 1.2), PLANKS],
	[Vector3(0.4, 1.25, 19.2), Vector3(3.0, 2.5, 1.5), CONTAINER, 18.0],
	[Vector3(6.4, 0.55, 13.6), Vector3(3.0, 1.1, 0.6), STONE, 22.0],
	[Vector3(-8.4, 0.6, 7.4), Vector3(2.0, 1.2, 2.0), "crate", 25.0],
	# 다락 동쪽 문 밖의 계단참
	[Vector3(-11.7, FLOOR - 0.125, 8.6), Vector3(2.2, 0.25, 2.4), PLANKS],
	[Vector3(-10.75, 1.2, 9.6), Vector3(0.3, 2.35, 0.3), PLANKS],
	# 언덕에서 거점 B로 쏘는 줄을 끊는 컨테이너: 광장에서 비탈까지 다가갈 수 있다.
	[Vector3(8.4, 1.25, 7.2), Vector3(2.0, 2.5, 3.0), CONTAINER, -17.0],
	# 거점 B: 무전탑 다리 넷, 발전기, 모래주머니
	[Vector3(1.7, 4.0, 1.7), Vector3(0.35, 8.0, 0.35), STEEL],
	[Vector3(-1.7, 4.0, 1.7), Vector3(0.35, 8.0, 0.35), STEEL],
	[Vector3(3.6, 1.2, 3.4), Vector3(2.6, 2.4, 1.4), "machine"],
	[Vector3(-3.4, 0.55, 2.0), Vector3(0.6, 1.1, 3.0), STONE],
	[Vector3(8.6, 0.55, 1.0), Vector3(0.6, 1.1, 3.0), STONE],
	# 언덕(남동쪽): 바위 몸통과 그 위의 돌담, 바위, 장작
	[Vector3(20.0, FLOOR * 0.5, 11.5), Vector3(16.0, FLOOR, 13.0), ROCK],
	[Vector3(12.3, FLOOR + 0.5, 15.5), Vector3(0.6, 1.0, 5.0), STONE],
	[Vector3(12.3, FLOOR + 0.5, 7.2), Vector3(0.6, 1.0, 4.4), STONE],
	[Vector3(26.0, FLOOR + 0.5, 5.3), Vector3(4.0, 1.0, 0.6), STONE],
	[Vector3(13.7, FLOOR + 1.4, 17.7), Vector3(3.4, 2.8, 0.6), STONE],
	# 광장 쪽 끝의 둘째 줄: 비탈 머리에서 물러서도 앉아 숨을 곳이 있다.
	[Vector3(15.4, FLOOR + 0.5, 13.8), Vector3(0.6, 1.0, 2.6), STONE],
	[Vector3(17.6, FLOOR + 1.4, 11.0), Vector3(1.6, 2.8, 3.0), STONE],
	[Vector3(22.4, FLOOR + 0.55, 13.4), Vector3(3.0, 1.1, 1.2), PLANKS],
	[Vector3(21.4, FLOOR + 0.55, 8.0), Vector3(3.0, 1.1, 0.6), STONE],
]
## 무전탑의 윗부분(다리가 만나는 단, 위로 뻗은 기둥).
const CENTER_OBJECTS := [
	[Vector3(0.0, 8.1, 0.0), Vector3(3.9, 0.3, 3.9), STEEL],
	[Vector3(0.0, 4.4, 1.7), Vector3(3.2, 0.2, 0.2), STEEL],
	[Vector3(0.0, 4.4, -1.7), Vector3(3.2, 0.2, 0.2), STEEL],
	[Vector3(1.7, 4.4, 0.0), Vector3(0.2, 0.2, 3.2), STEEL],
	[Vector3(-1.7, 4.4, 0.0), Vector3(0.2, 0.2, 3.2), STEEL],
	[Vector3(0.0, 12.6, 0.0), Vector3(1.0, 8.8, 1.0), STEEL],
]
## 언덕 위의 표지물: 남쪽은 봉화대, 북쪽은 레이더(충돌은 같다. _show_round가 그린다).
const HALF_ROUNDS := [[Vector3(26.0, FLOOR, 9.0), 1.1, 7.0, "beacon", "radar"]]
const HALF_RAMPS := [
	# 비탈: 진영 안(땅에서 바위 턱으로), 바위 턱에서 광장으로, 언덕의 광장 쪽과 북쪽
	[Vector3(1.6, 0.0, 33.8), Vector3(8.0, FLOOR, 33.8), 3.8, SNOW, "slope"],
	[Vector3(11.4, 0.0, 19.6), Vector3(11.4, FLOOR, 25.0), 3.6, SNOW, "slope"],
	[Vector3(6.6, 0.0, 11.2), Vector3(12.0, FLOOR, 11.2), 3.4, SNOW, "slope"],
	[Vector3(21.2, 0.0, -0.4), Vector3(21.2, FLOOR, 5.0), 5.0, SNOW, "slope"],
	# 막사 안 계단
	[Vector3(-22.6, 0.0, 15.4), Vector3(-22.6, FLOOR, 10.0), 2.0, PLANKS, "steps"],
	# 막사 동쪽 바깥 계단
	[Vector3(-11.7, 0.0, 2.8), Vector3(-11.7, FLOOR, 7.4), 1.8, PLANKS, "steps"],
]
## 진영을 가르는 바위 위에는 올라설 수 없다.
const HALF_CLIPS := [
	[Vector3(-19.4, 5.6, 26.0), Vector3(7.6, 4.0, 4.4)],
	[Vector3(-6.8, 5.8, 25.4), Vector3(8.4, 4.0, 4.4)],
	[Vector3(5.6, 6.4, 25.0), Vector3(4.8, 4.0, 4.4)],
	[Vector3(26.0, 7.2, 21.5), Vector3(4.0, 4.0, 7.0)],
	[Vector3(17.4, 7.2, 21.0), Vector3(3.6, 4.0, 1.6)],
	[Vector3(21.6, 7.2, 25.8), Vector3(5.0, 4.0, 1.6)],
	[Vector3(14.6, 7.2, 25.7), Vector3(2.4, 4.0, 1.4)],
	[Vector3(8.7, 7.0, 25.7), Vector3(1.4, 4.0, 1.4)],
	[Vector3(12.0, 7.0, 29.2), Vector3(6.0, 4.0, 1.0)],
]
const HALF_RAILS := [
	# 다락 동쪽 계단참
	[Vector3(-10.65, FLOOR, 7.4), Vector3(-10.65, FLOOR, 9.75)],
	[Vector3(-12.8, FLOOR, 9.75), Vector3(-10.65, FLOOR, 9.75)],
	# 바위 턱의 서쪽 끝
	[Vector3(8.1, FLOOR, 26.5), Vector3(8.1, FLOOR, 31.8)],
	# 구름다리 양옆
	# 서쪽의 틈(z 1.4 ~ 3.4)으로 거점 A의 마당에 뛰어내린다.
	[Vector3(-16.8, FLOOR, -5.0), Vector3(-16.8, FLOOR, 1.4)],
	[Vector3(-16.8, FLOOR, 3.4), Vector3(-16.8, FLOOR, 5.8)],
	[Vector3(-14.4, FLOOR, -5.0), Vector3(-14.4, FLOOR, 5.8)],
	# 다락의 남쪽 끝(x -20.6 ~ -18.8은 뛰어내리는 틈)
	[Vector3(-21.6, FLOOR, 10.0), Vector3(-20.6, FLOOR, 10.0)],
	[Vector3(-18.8, FLOOR, 10.0), Vector3(-13.2, FLOOR, 10.0)],
]
const HALF_SIGNS := [
	[Vector3(-18.5, 4.2, 18.25), 0.0, "A", "C", 1.5],
	[Vector3(-12.75, 4.3, 12.4), 90.0, "A", "C", 1.3],
	[Vector3(-18.6, 2.5, 5.75), 180.0, "A", "C", 1.1],
	[Vector3(0.0, 5.5, 1.95), 0.0, "B", "B", 1.3],
	[Vector3(3.6, 1.35, 4.13), 0.0, "B", "B", 1.2],
	[Vector3(11.95, 1.3, 16.0), -90.0, "S RIDGE", "N RIDGE", 1.0],
	[Vector3(0.0, 2.2, 35.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
]
const HALF_AREAS := [
	["S LOFT", "N LOFT", Vector3(-18.5, 4.1, 8.0), Vector3(11.0, 3.2, 4.4)],
	["S CABIN", "N CABIN", Vector3(-18.5, 1.0, 12.0), Vector3(11.4, 4.0, 12.4)],
	["S FOOTBRIDGE", "N FOOTBRIDGE", Vector3(-15.6, 4.1, 0.4), Vector3(2.6, 3.2, 11.0)],
	["S RIDGE", "N RIDGE", Vector3(20.0, 3.0, 9.0), Vector3(16.4, 6.0, 19.0)],
	["S PASS", "N PASS", Vector3(19.8, 4.0, 21.8), Vector3(8.4, 4.0, 6.6)],
	["S SHELF", "N SHELF", Vector3(18.0, 4.2, 30.5), Vector3(20.0, 3.6, 11.0)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 30.0), Vector3(56.0, 7.0, 12.0)],
	["S ALLEY", "N ALLEY", Vector3(-26.0, 1.5, 14.5), Vector3(4.0, 7.0, 21.0)],
	["W YARD", "E YARD", Vector3(-20.0, 1.0, 0.5), Vector3(16.0, 5.0, 11.0)],
	["S PLAZA", "N PLAZA", Vector3(1.0, 1.5, 15.0), Vector3(29.0, 7.0, 20.0)],
]
const CENTER_AREAS := [["RADIO MAST", Vector3(0.0, 1.5, 0.0), Vector3(24.0, 7.0, 11.0)]]

const HALF_SPAWNS := [
	# 바위 턱
	[Vector3(12.4, FLOOR + 0.1, 31.6), 0.0],
	[Vector3(15.4, FLOOR + 0.1, 33.0), 0.0],
	[Vector3(18.8, FLOOR + 0.1, 33.8), 0.0],
	[Vector3(23.4, FLOOR + 0.1, 29.6), 0.0],
	# 땅
	[Vector3(-1.6, 0.1, 32.8), 0.0],
	[Vector3(-5.6, 0.1, 32.6), 0.0],
	[Vector3(-11.6, 0.1, 33.4), 0.0],
	[Vector3(-15.0, 0.1, 34.2), 0.0],
	[Vector3(-19.4, 0.1, 31.4), 0.0],
	# 앞쪽 1: 막사 옆 골목
	[Vector3(-26.8, 0.1, 19.2), 0.0, 1],
	[Vector3(-26.8, 0.1, 16.6), 0.0, 1],
	[Vector3(-26.8, 0.1, 21.6), 0.0, 1],
	# 앞쪽 2: 언덕으로 넘어가는 바위 목
	[Vector3(17.4, FLOOR + 0.1, 22.8), 0.0, 2],
	[Vector3(20.2, FLOOR + 0.1, 23.6), 0.0, 2],
	[Vector3(22.7, FLOOR + 0.1, 20.5), 0.0, 2],
]
## 거점 A는 막사 북쪽 마당이다: 우리 다락의 창과 구름다리, 상대 언덕의 비탈이 모두 거점을 내려다본다.
## 막사 안에 있을 때는 상대에게서 너무 멀어 싸움이 거점 B에만 몰렸고, 다락과 다리가 쓰이지 않았다.
const HOME_ZONE := Vector3(-21.0, 0.0, 4.4)
const CABIN_HILL := Vector3(-18.0, 0.0, 13.4)
## 하드포인트: 무전탑, 남쪽 막사, 북쪽 막사, 북쪽 언덕, 남쪽 언덕(언덕은 가운데 쪽 비탈 머리다).
const HILLS := [
	Vector3.ZERO, CABIN_HILL, Vector3(18.0, 0.0, -13.4), Vector3(-18.6, FLOOR, -7.0),
	Vector3(18.6, FLOOR, 7.0),
]
## 폭탄전: 막사 북쪽 문 앞, 언덕 위의 돌담 사이. 서쪽부터 적는다.
const BOMB_SITES := [Vector3(-21.8, 0.0, 4.2), Vector3(23.6, FLOOR, 9.8)]

## 뜻이 있는 지점만 적는다. 나머지는 nav_bake가 채운다(Nav.POINTS, Nav.CENTER).
const HALF_NODES := [
	CABIN_HILL,
	# 뛰어내리기: 다락에서 거점 A로(1, 2)
	Vector3(-19.7, FLOOR, 9.2), Vector3(-19.7, 0.0, 12.0),
	# 구름다리에서 거점 A의 마당으로(3, 4)
	Vector3(-15.9, FLOOR, 2.4), Vector3(-18.4, 0.0, 2.4),
]
const HALF_DROPS := [[1, 2], [3, 4]]
const CENTER_NODES := [Vector3.ZERO]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _cabin()
	center_boxes = CENTER_OBJECTS
	half_rounds = HALF_ROUNDS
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
	byways = ["S LOFT", "S FOOTBRIDGE"]
	half_nodes = HALF_NODES + Nav.POINTS
	half_drops = HALF_DROPS
	center_nodes = CENTER_NODES + Nav.CENTER
	links = Nav.LINKS
	reach_limit = 4.0


func _ready() -> void:
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 안개 낀 겨울 아침(해 고도 29도). 사진 속 해의 방위로 조명을 돌린다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun)
	Dressing.add_far_ground(self, SNOW)
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material(SNOW)
	build_arena(ARENA, BOUNDARY_HEIGHT, STONE)
	for center: Vector3 in [CABIN_CENTER, mirror(CABIN_CENTER)]:
		_add_cabin_top(center)
	_add_snow_caps()
	var rocks := layout_boxes.filter(func(box: Array) -> bool: return box[2] == ROCK)
	var banks: Array = []
	for ramp: Array in HALF_RAMPS:
		if ramp[3] == SNOW:
			banks.append(ramp)
			banks.append([mirror(ramp[0]), mirror(ramp[1]), ramp[2]])
	Rocks.build(self, rocks, banks, ARENA * 0.5)
	_add_backdrop()
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 막사의 벽. 문: 남쪽, 동쪽(광장), 북쪽 1층과 다락에서 구름다리로 나가는 북쪽 문.
## 다락의 넓은 창은 북쪽 마당의 거점 A를, 동쪽 문은 광장을 내다본다.
static func _cabin() -> Array:
	var y := Vector2(0.0, CABIN_HEIGHT)
	var west := CABIN_CENTER.x - CABIN_SIZE.x * 0.5
	var east := CABIN_CENTER.x + CABIN_SIZE.x * 0.5
	var north := CABIN_CENTER.z - CABIN_SIZE.y * 0.5
	var south := CABIN_CENTER.z + CABIN_SIZE.y * 0.5
	var boxes: Array = []
	boxes.append_array(Walls.wall("x", south, west - 0.2, east + 0.2, y, PLANKS, [
		[-19.7, -17.3, 0.0, 2.3],
	]))
	boxes.append_array(Walls.wall("x", north, west - 0.2, east + 0.2, y, PLANKS, [
		[-22.5, -20.1, 0.0, 2.3], [-16.8, -14.4, FLOOR, FLOOR + 2.3],
		[-22.6, -18.4, FLOOR + 1.0, FLOOR + 2.1],
	]))
	boxes.append_array(Walls.wall("z", east, north, south, y, PLANKS, [
		[12.2, 14.6, 0.0, 2.3], [7.5, 9.7, FLOOR, FLOOR + 2.3], [15.6, 17.0, 1.0, 2.1],
	]))
	boxes.append_array(Walls.wall("z", west, north, south, y, PLANKS, [[11.4, 13.4, 1.0, 2.1]]))
	return boxes


## 막사의 천장과 눈 덮인 박공지붕(지붕도 충돌이 있다), 실내등.
func _add_cabin_top(center: Vector3) -> void:
	var eaves := CABIN_SIZE + Vector2.ONE * 1.4
	var top := center + Vector3.UP * CABIN_HEIGHT
	Dressing.add_gable_roof(self, top, eaves, 2.6, Surfaces.material("roof_snow"))
	Kit.add_gable_solid(self, top, eaves, 2.6)
	var ceiling := [top + Vector3.DOWN * 0.06, Vector3(CABIN_SIZE.x, 0.1, CABIN_SIZE.y)]
	Kit.add_box_batch(self, [ceiling], Surfaces.material(PLANKS))
	var lamp := OmniLight3D.new()
	lamp.position = center + Vector3(0.0, CABIN_HEIGHT - 1.1, 1.0)
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 3.2
	lamp.omni_range = 10.0
	add_child(lamp)


## 봉화대와 레이더: 몸통은 충돌과 같은 원기둥이고 꼭대기가 다르다.
func _show_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	if kind == "beacon":
		Kit.add_cylinder(self, base, radius, height, Surfaces.material(STONE))
		Towers.fire_beacon(self, base + Vector3.UP * height, radius, side_colors[0])
	elif kind == "radar":
		Kit.add_cylinder(self, base, radius, height, Surfaces.material(STEEL))
		Towers.radar(self, base + Vector3.UP * height, radius, side_colors[1])
	else:
		super(base, radius, height, kind)


## 돌담과 경기장 벽 위에 얇게 쌓인 눈(보이기만 한다).
func _add_snow_caps() -> void:
	var caps: Array = []
	for box: Array in layout_boxes:
		if box[2] != STONE:
			continue
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		caps.append([
			center + Vector3.UP * (size.y * 0.5 + 0.02), Vector3(size.x + 0.08, 0.05, size.z + 0.08),
			Turned.yaw_of(box),
		])
	Kit.add_box_batch(self, caps, Surfaces.material("roof_snow"))


## 경기장 밖: 통나무집, 전나무 숲, 멀리 둘러선 설산.
func _add_backdrop() -> void:
	add_buildings(BACKDROP, "planks_far")
	Dressing.add_pines(self, ARENA * 0.5, 4.0, 150.0, 320, BACKDROP)
	var haze := Color(0.69, 0.7, 0.73)
	var rock := Color(0.26, 0.28, 0.32).lerp(haze, 0.4)
	var snow := Color(0.9, 0.92, 0.95).lerp(haze, 0.25)
	Dressing.add_mountains(self, 700.0, 190.0, rock, snow)
