extends "res://maps/arena_base.gd"
## 다섯 번째 맵 "Refinery". 해 질 녘 금빛이 도는 정유 공장의 콘크리트 마당. 가장 큰 맵이다.
## 한가운데에 쌍둥이 증류탑이 서 있고 그 사이가 거점 B다.
##
## 크기 64 x 80 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 탱크 마당(거점 A). 둥근 탱크와 컨테이너 사이로 난 긴 시야의 길.
## - 가운데: 증류탑 아래(거점 B). 펌프와 계단이 엄폐가 되는 중거리 싸움이고 머리 위로 다리가 지난다.
## - 오른쪽: 펌프실을 지나는 근접전, 또는 그 바깥의 좁은 길. 상대 탱크 마당(거점 C)으로 나간다.
## 높은 자리(3.2 m): 조종실과 옥상, 배관 다리, 탱크 마당 옆 배관 길이 모두 이어진다.
## - 오르는 길은 반쪽마다 셋: 옥상 바깥 계단, 배관 길 남쪽 계단, 증류탑 옆 계단.
## - 맞서는 자리: 조종실 창과 배관 길이 가운데를 사이에 두고 마주 본다.
## 생존에서 지키기 좋은 곳은 조종실과 옥상이다.

const RefineryDressing := preload("res://maps/refinery/refinery_dressing.gd")
const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/refinery/refinery_nav.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v). 해가 지평선에 걸린 사진이라
## 조명 고도는 그림자가 너무 길지 않게 올린다.
const SKY := preload("res://maps/sky/refinery_sky.jpg")
const SKY_SUN := Vector2(0.5999, 0.4868)
const SKY_ENERGY := 1.0
const SUN_ELEVATION := 24.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_refinery.ogg")
const AMBIENCE_VOLUME_DB := -21.0
const ARENA := Vector2(64.0, 80.0)
const BOUNDARY_HEIGHT := 4.4
const WALL := "plant_wall"
const SLAB := "plant_slab"
const STEEL := "rack_steel"
const DECK := "deck"
const PUMP := "machine"
## 높은 바닥, 1층 천장, 조종실 벽의 높이.
const FLOOR := 3.2
const ROOM := 2.95
const ROOF := 6.2
## 가운데 선 위의 배관 묶음(다리보다 높이 지난다): [중심, 크기].
const PIPE_RACK := [Vector3(0.0, 6.35, 0.0), Vector3(33.0, 0.7, 3.4)]
const POST := Vector3(0.35, 6.0, 0.35)

const HALF_OBJECTS := [
	# 진영 앞 담(z = 29)과 틈 뒤의 가림막(z = 32.2)
	[Vector3(-30.25, 1.6, 29.0), Vector3(3.5, 3.2, 0.6), WALL],
	[Vector3(-20.0, 1.6, 29.0), Vector3(11.0, 3.2, 0.6), WALL],
	[Vector3(-6.5, 1.6, 29.0), Vector3(10.0, 3.2, 0.6), WALL],
	[Vector3(7.0, 1.6, 29.0), Vector3(11.0, 3.2, 0.6), WALL],
	[Vector3(21.0, 1.6, 29.0), Vector3(11.0, 3.2, 0.6), WALL],
	[Vector3(30.75, 1.6, 29.0), Vector3(2.5, 3.2, 0.6), WALL],
	[Vector3(-27.0, 1.6, 32.2), Vector3(7.0, 3.2, 0.6), WALL],
	[Vector3(-13.0, 1.6, 32.2), Vector3(7.0, 3.2, 0.6), WALL],
	[Vector3(0.0, 1.6, 32.2), Vector3(7.0, 3.2, 0.6), WALL],
	[Vector3(14.0, 1.6, 32.2), Vector3(7.0, 3.2, 0.6), WALL],
	[Vector3(28.5, 1.6, 32.2), Vector3(7.0, 3.2, 0.6), WALL],
	# 진영 안
	[Vector3(-9.6, 1.25, 37.6), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(9.6, 1.25, 37.6), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(-20.0, 0.6, 35.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(21.0, 0.6, 35.0), Vector3(3.0, 1.2, 1.2), "crate"],
	# 탱크 마당(거점 A)과 그 북쪽
	[Vector3(-24.6, 1.25, 8.0), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-19.4, 0.6, 9.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-22.6, 0.5, 14.2), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-29.8, 1.25, 4.4), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-18.6, 1.3, 2.4), Vector3(2.6, 2.6, 1.6), PUMP],
	[Vector3(-24.4, 0.6, 1.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(-30.6, 0.5, 12.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(-25.0, 0.6, 25.0), Vector3(2.0, 1.2, 2.0), "crate"],
	# 배관 길 밑의 펌프 벽. 틈: z 1 ~ 4.5, 8.5 ~ 12, 16 ~ 18.
	[Vector3(-14.0, 1.475, 6.5), Vector3(1.4, 2.95, 4.0), PUMP],
	[Vector3(-14.0, 1.475, 14.0), Vector3(1.4, 2.95, 4.0), PUMP],
	# 가운데 길
	[Vector3(-1.0, 1.25, 11.6), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-8.2, 0.6, 10.0), Vector3(3.0, 1.2, 1.2), PUMP],
	[Vector3(4.6, 1.25, 17.6), Vector3(2.0, 2.5, 4.0), CONTAINER],
	[Vector3(-5.6, 1.25, 20.6), Vector3(2.0, 2.5, 4.0), CONTAINER],
	[Vector3(0.4, 0.5, 22.6), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-9.6, 0.6, 16.8), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(6.0, 0.5, 9.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(7.6, 0.6, 25.0), Vector3(2.0, 1.2, 2.0), "crate"],
	# 거점 B의 펌프와 드럼통
	[Vector3(3.2, 0.55, 2.4), Vector3(2.4, 1.1, 1.2), PUMP],
	[Vector3(-7.4, 1.3, 3.0), Vector3(1.4, 2.6, 2.4), PUMP],
	[Vector3(0.0, 0.5, 5.6), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 펌프실(남동쪽 건물 1층) 안
	[Vector3(15.6, 0.6, 14.0), Vector3(2.0, 1.2, 2.6), PUMP],
	[Vector3(22.6, 0.6, 18.6), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(19.4, 1.475, 12.4), Vector3(0.4, 2.95, 5.0), WALL],
	[Vector3(24.4, 0.5, 10.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 옥상(x 19 ~ 27)의 난간 벽. 남쪽은 키보다 높아 진영을 내려다볼 수 없다.
	[Vector3(23.1, FLOOR + 1.4, 22.0), Vector3(8.0, 2.8, 0.3), WALL],
	[Vector3(23.1, FLOOR + 0.5, 8.0), Vector3(8.0, 1.0, 0.3), WALL],
	[Vector3(27.0, FLOOR + 0.5, 9.8), Vector3(0.3, 1.0, 3.8), WALL],
	[Vector3(27.0, FLOOR + 0.5, 18.0), Vector3(0.3, 1.0, 8.0), WALL],
	[Vector3(23.0, FLOOR + 0.55, 12.4), Vector3(2.4, 1.1, 1.2), PUMP],
	[Vector3(22.4, FLOOR + 1.45, 18.0), Vector3(1.6, 2.9, 1.6), PUMP],
	# 옥상 바깥 계단참
	[Vector3(28.2, FLOOR - 0.125, 12.8), Vector3(2.2, 0.25, 2.2), DECK],
	# 배관 다리에서 조종실로 가는 길과, 그 밑의 펌프 벽
	[Vector3(14.0, FLOOR - 0.125, 4.4), Vector3(2.4, 0.25, 6.8), DECK],
	[Vector3(14.4, 1.475, 5.4), Vector3(1.4, 2.95, 2.4), PUMP],
	# 탱크 마당 옆 배관 길(가운데 다리의 서쪽 끝에서 남쪽 계단까지)과 그 위의 배관
	[Vector3(-14.0, FLOOR - 0.125, 9.5), Vector3(2.4, 0.25, 17.0), DECK],
	[Vector3(-14.75, FLOOR + 0.6, 6.0), Vector3(0.7, 1.2, 1.8), PUMP],
	[Vector3(-13.25, FLOOR + 0.6, 12.6), Vector3(0.7, 1.2, 1.8), PUMP],
	# 동쪽 바깥 길과 북쪽 마당
	[Vector3(30.8, 1.25, 7.0), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(30.8, 0.6, 24.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(20.4, 0.6, 5.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(26.2, 1.25, 3.4), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(17.6, 1.25, 25.6), Vector3(3.0, 2.5, 1.5), CONTAINER],
	# 배관 묶음의 기둥(180도 돌린 짝이 반대편에 선다)
	[Vector3(7.5, 3.0, 1.5), POST, STEEL],
	[Vector3(-7.5, 3.0, 1.5), POST, STEEL],
	[Vector3(16.0, 3.0, 1.5), POST, STEEL],
	[Vector3(-16.0, 3.0, 1.5), POST, STEEL],
]
## 증류탑 사이를 지나는 배관 다리.
const CENTER_OBJECTS := [
	[Vector3(0.0, FLOOR - 0.125, 0.0), Vector3(30.4, 0.25, 2.2), DECK],
]
## 쌍둥이 증류탑과 저장 탱크.
const HALF_ROUNDS := [
	[Vector3(-3.4, 0.0, 3.4), 1.3, 18.0, "column_south", "column_north"],
	[Vector3(-28.2, 0.0, 19.0), 2.6, 7.0, "tank"],
	[Vector3(-20.0, 0.0, 20.4), 2.4, 6.0, "tank"],
]
const HALF_RAMPS := [
	[Vector3(28.2, 0.0, 19.4), Vector3(28.2, FLOOR, 13.9), 2.0, DECK, "steps"],
	[Vector3(-14.0, 0.0, 23.4), Vector3(-14.0, FLOOR, 18.0), 2.2, DECK, "steps"],
	[Vector3(7.4, 0.0, 3.6), Vector3(12.8, FLOOR, 3.6), 1.8, DECK, "steps"],
]
const HALF_RAILS := [
	# 옥상 계단참
	[Vector3(29.25, FLOOR, 11.7), Vector3(29.25, FLOOR, 13.9)],
	[Vector3(27.1, FLOOR, 11.75), Vector3(29.25, FLOOR, 11.75)],
	# 조종실로 가는 길. 틈: 증류탑 옆 계단(z 2.7 ~ 4.5).
	[Vector3(12.85, FLOOR, 1.1), Vector3(12.85, FLOOR, 2.7)],
	[Vector3(12.85, FLOOR, 4.5), Vector3(12.85, FLOOR, 7.8)],
	[Vector3(15.15, FLOOR, -1.1), Vector3(15.15, FLOOR, 7.8)],
	# 배관 길. 서쪽 난간의 틈(z 9 ~ 11)으로 탱크 마당에 뛰어내린다.
	[Vector3(-12.85, FLOOR, 1.1), Vector3(-12.85, FLOOR, 17.9)],
	[Vector3(-15.15, FLOOR, 1.1), Vector3(-15.15, FLOOR, 9.0)],
	[Vector3(-15.15, FLOOR, 11.0), Vector3(-15.15, FLOOR, 17.9)],
	# 가운데 다리. 틈(x -1 ~ 1)으로 거점 B에 뛰어내린다.
	[Vector3(1.0, FLOOR, 1.05), Vector3(12.8, FLOOR, 1.05)],
	[Vector3(-12.8, FLOOR, 1.05), Vector3(-1.0, FLOOR, 1.05)],
]
const HALF_SIGNS := [
	[Vector3(-31.85, 2.2, 9.6), 90.0, "A", "C", 1.8],
	[Vector3(-4.0, 6.35, 1.75), 0.0, "B", "B", 0.7],
	[Vector3(14.6, 2.72, 7.75), 180.0, "PUMPS", "PUMPS", 0.4],
	[Vector3(10.75, 5.75, 15.0), -90.0, "S CONTROL", "N CONTROL", 0.7],
	[Vector3(-20.0, 1.9, 28.65), 180.0, "TANKS S", "TANKS N", 1.0],
	[Vector3(0.0, 2.2, 39.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
]
const HALF_AREAS := [
	["S CONTROL", "N CONTROL", Vector3(15.0, 4.8, 15.0), Vector3(8.4, 3.4, 14.4)],
	["S TERRACE", "N TERRACE", Vector3(24.4, 4.8, 15.0), Vector3(10.4, 3.4, 14.4)],
	["S PIPE WALK", "N PIPE WALK", Vector3(-14.0, 4.8, 12.0), Vector3(3.0, 3.4, 22.0)],
	["S PUMPS", "N PUMPS", Vector3(19.0, 1.0, 15.0), Vector3(16.4, 4.0, 14.4)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 34.4), Vector3(64.0, 7.0, 11.4)],
	["S TANKS", "N TANKS", Vector3(-23.0, 1.5, 17.0), Vector3(18.0, 7.0, 24.0)],
	["S YARD", "N YARD", Vector3(-1.4, 1.5, 17.0), Vector3(25.0, 7.0, 24.0)],
	["S BACK LANE", "N BACK LANE", Vector3(21.6, 1.5, 17.0), Vector3(21.0, 7.0, 24.0)],
	["W YARD", "E YARD", Vector3(-22.0, 1.5, 0.0), Vector3(20.0, 7.0, 10.4)],
]
const CENTER_AREAS := [
	["PIPE BRIDGE", Vector3(0.0, 4.8, 0.0), Vector3(30.4, 3.4, 16.0)],
	["TOWERS", Vector3(0.0, 1.0, 0.0), Vector3(24.0, 4.0, 10.4)],
]

const HALF_SPAWNS := [
	[Vector3(0.0, 0.1, 35.4), 0.0],
	[Vector3(-5.6, 0.1, 37.8), 0.0],
	[Vector3(5.6, 0.1, 37.8), 0.0],
	[Vector3(-13.0, 0.1, 35.6), 0.0],
	[Vector3(14.0, 0.1, 35.6), 0.0],
	[Vector3(-16.6, 0.1, 38.4), 0.0],
	[Vector3(17.4, 0.1, 38.4), 0.0],
	[Vector3(-26.6, 0.1, 35.4), 0.0],
	[Vector3(28.0, 0.1, 35.4), 0.0],
	[Vector3(-29.4, 0.1, 38.4), 0.0],
	[Vector3(25.0, 0.1, 38.4), 0.0],
]
const HOME_ZONE := Vector3(-22.0, 0.0, 11.0)
## 하드포인트: 증류탑, 남쪽 탱크 마당, 북쪽 탱크 마당, 북쪽 펌프실, 남쪽 펌프실.
const HILLS := [
	Vector3.ZERO, HOME_ZONE, Vector3(22.0, 0.0, -11.0), Vector3(-22.4, 0.0, -15.0),
	Vector3(22.4, 0.0, 15.0),
]

const HALF_NODES := [
	# 진영과 가림막 뒤
	Vector3(-20.0, 0.0, 33.0), Vector3(-6.5, 0.0, 34.0), Vector3(7.0, 0.0, 34.0),
	Vector3(21.2, 0.0, 33.0), Vector3(0.0, 0.0, 36.6), Vector3(-27.0, 0.0, 30.6),
	Vector3(-20.0, 0.0, 30.6), Vector3(-13.0, 0.0, 30.6), Vector3(-6.5, 0.0, 30.6),
	Vector3(0.0, 0.0, 30.6), Vector3(7.0, 0.0, 30.6), Vector3(14.0, 0.0, 30.6),
	Vector3(21.2, 0.0, 30.6), Vector3(28.0, 0.0, 30.6),
	# 탱크 마당
	Vector3(-27.6, 0.0, 26.8), Vector3(-20.6, 0.0, 25.6), Vector3(-13.6, 0.0, 26.4),
	Vector3(-31.3, 0.0, 22.0), Vector3(-24.0, 0.0, 20.4), Vector3(-16.4, 0.0, 20.0),
	Vector3(-31.4, 0.0, 15.0), Vector3(-24.6, 0.0, 15.6), Vector3(-18.6, 0.0, 15.6),
	HOME_ZONE, Vector3(-28.0, 0.0, 10.4), Vector3(-17.0, 0.0, 11.6), Vector3(-27.4, 0.0, 6.0),
	Vector3(-20.8, 0.0, 6.2), Vector3(-16.8, 0.0, 5.6), Vector3(-27.6, 0.0, 1.6),
	Vector3(-21.4, 0.0, 2.6), Vector3(-14.0, 0.0, 10.2), Vector3(-14.0, 0.0, 17.0),
	Vector3(-14.2, 0.0, 2.8), Vector3(-19.4, 0.0, 0.0),
	# 가운데 길
	Vector3(-8.4, 0.0, 26.2), Vector3(0.0, 0.0, 26.0), Vector3(10.6, 0.0, 26.6),
	Vector3(-10.8, 0.0, 20.0), Vector3(-2.6, 0.0, 18.0), Vector3(1.6, 0.0, 15.0),
	Vector3(8.6, 0.0, 20.6), Vector3(-10.8, 0.0, 12.2), Vector3(-4.6, 0.0, 13.4),
	Vector3(8.6, 0.0, 13.0), Vector3(3.6, 0.0, 11.0), Vector3(-6.0, 0.0, 7.4),
	Vector3(2.4, 0.0, 7.2), Vector3(-10.2, 0.0, 6.0), Vector3(-10.0, 0.0, 1.4),
	Vector3(8.8, 0.0, 6.6), Vector3(5.6, 0.0, 4.2), Vector3(-5.2, 0.0, 0.4),
	# 펌프실과 그 둘레
	Vector3(9.8, 0.0, 17.0), Vector3(13.2, 0.0, 17.4), Vector3(17.6, 0.0, 16.6),
	Vector3(17.4, 0.0, 20.6), Vector3(17.4, 0.0, 23.6), Vector3(22.8, 0.0, 15.4),
	Vector3(25.6, 0.0, 14.4), Vector3(17.2, 0.0, 9.8), Vector3(13.0, 0.0, 11.4),
	Vector3(17.6, 0.0, 6.6), Vector3(23.4, 0.0, 6.4), Vector3(28.4, 0.0, 9.0),
	Vector3(28.2, 0.0, 20.4), Vector3(23.6, 0.0, 24.6), Vector3(30.6, 0.0, 20.4),
	Vector3(30.8, 0.0, 14.0), Vector3(28.6, 0.0, 4.6), Vector3(17.8, 0.0, 2.6),
	Vector3(22.8, 0.0, 2.4), Vector3(22.0, 0.0, 10.0),
	# 높은 자리: 옥상, 조종실, 조종실로 가는 길, 다리, 배관 길
	Vector3(28.0, FLOOR, 12.9), Vector3(25.4, FLOOR, 13.2), Vector3(21.0, FLOOR, 15.0),
	Vector3(24.6, FLOOR, 19.0), Vector3(20.8, FLOOR, 10.2), Vector3(16.6, FLOOR, 15.0),
	Vector3(12.8, FLOOR, 18.0), Vector3(12.8, FLOOR, 12.0), Vector3(14.0, FLOOR, 7.0),
	Vector3(14.0, FLOOR, 3.6), Vector3(14.0, FLOOR, 0.0), Vector3(7.4, FLOOR, 0.0),
	Vector3(-13.6, FLOOR, 5.4), Vector3(-14.2, FLOOR, 10.0), Vector3(-14.0, FLOOR, 16.4),
	Vector3(6.6, 0.0, 3.8), Vector3(-14.0, 0.0, 24.2),
	# 뛰어내리기: 다리에서 거점 B로(90, 91), 배관 길에서 탱크 마당으로(92, 93)
	Vector3(0.0, FLOOR, 0.6), Vector3(0.0, 0.0, 2.8), Vector3(-14.6, FLOOR, 10.2),
	Vector3(-17.0, 0.0, 10.2),
]
const HALF_DROPS := [[90, 91], [92, 93]]
const CENTER_NODES := [Vector3.ZERO]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _pump_house()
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
	# 해 질 녘. 지평선에 걸린 해의 방위로 조명을 돌리고 고도는 올린다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun, SUN_ELEVATION)
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("plant_ground")
	build_arena(ARENA, BOUNDARY_HEIGHT, WALL)
	# 머리 위 배관 묶음: 총알과 수류탄을 막는 상자 충돌에 배관 모양을 입힌다.
	layout_boxes.append([PIPE_RACK[0], PIPE_RACK[1], STEEL])
	Kit.add_solid(self, PIPE_RACK[0], PIPE_RACK[1])
	RefineryDressing.add_pipe_rack(self, PIPE_RACK[0], PIPE_RACK[1], [-16.0, -7.5, 7.5, 16.0])
	for at: Vector3 in [Vector3(15.0, 2.5, 15.0), Vector3(23.4, 2.5, 15.0), Vector3(15.0, 5.7, 15.0)]:
		for spot: Vector3 in [at, mirror(at)]:
			var lamp := OmniLight3D.new()
			lamp.position = spot
			lamp.light_color = Color(1.0, 0.88, 0.7)
			lamp.light_energy = 1.4
			lamp.omni_range = 9.0
			add_child(lamp)
	RefineryDressing.add_ground_details(self, ARENA)
	RefineryDressing.add_backdrop(self, ARENA)
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 남동쪽 건물: 1층 펌프실(x 11 ~ 27, z 8 ~ 22)과 그 위 서쪽 절반의 조종실(x 11 ~ 19).
static func _pump_house() -> Array:
	var low := Vector2(0.0, ROOM)
	var high := Vector2(FLOOR, ROOF)
	var door := FLOOR + 2.3
	var boxes: Array = []
	# 1층: 서쪽 셔터, 북쪽 문과 창, 동쪽 문, 남쪽 문
	boxes.append_array(Walls.wall("z", 11.0, 8.0, 22.0, low, WALL, [
		[9.8, 12.2, 0.0, 2.4], [15.6, 19.4, 0.0, 2.5],
	]))
	boxes.append_array(Walls.wall("x", 8.0, 10.8, 27.2, low, WALL, [
		[16.0, 18.4, 0.0, 2.4], [21.0, 23.0, 1.0, 2.2],
	]))
	boxes.append_array(Walls.wall("z", 27.0, 8.0, 22.0, low, WALL, [[13.2, 15.6, 0.0, 2.4]]))
	boxes.append_array(Walls.wall("x", 22.0, 10.8, 27.2, low, WALL, [[16.2, 18.6, 0.0, 2.4]]))
	boxes.append([Vector3(19.0, 3.075, 15.0), Vector3(16.4, 0.25, 14.4), SLAB])
	# 조종실: 배관 다리로 나가는 북쪽 문, 가운데를 보는 서쪽 창 둘, 옥상으로 나가는 문과 창
	boxes.append_array(Walls.wall("x", 8.0, 10.8, 19.2, high, WALL, [[12.9, 15.1, FLOOR, door]]))
	boxes.append_array(Walls.wall("z", 11.0, 8.0, 22.0, high, WALL, [
		[10.0, 13.6, FLOOR + 1.0, FLOOR + 2.1], [16.4, 20.0, FLOOR + 1.0, FLOOR + 2.1],
	]))
	boxes.append_array(Walls.wall("z", 19.0, 8.0, 22.0, high, WALL, [
		[13.8, 16.2, FLOOR, door], [9.4, 11.4, FLOOR + 1.0, FLOOR + 2.1],
	]))
	boxes.append_array(Walls.wall("x", 22.0, 10.8, 19.2, high, WALL))
	boxes.append([Vector3(15.0, ROOF + 0.125, 15.0), Vector3(8.8, 0.25, 14.8), SLAB])
	return boxes


## 저장 탱크와 증류탑. 증류탑은 몸통이 충돌과 같은 원기둥이고, 진영 색 띠와 점검 난간을 두른다.
func _show_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	if kind == "tank":
		RefineryDressing.add_tank(self, base, radius, height)
		return
	if not kind.begins_with("column"):
		super(base, radius, height, kind)
		return
	Kit.add_cylinder(self, base, radius, height, Surfaces.material("tank"))
	var color: Color = side_colors[0 if kind == "column_south" else 1]
	Kit.add_cylinder(self, base + Vector3.UP * 7.4, radius + 0.03, 1.6, Kit.side_material(color))
	for level: float in [10.5, 15.0]:
		Kit.add_cylinder(self, base + Vector3.UP * level, radius + 0.8, 0.25, Surfaces.material(STEEL))
	Kit.add_dome(self, base + Vector3.UP * height, radius, Surfaces.material("tank"))
