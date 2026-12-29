extends "res://maps/arena_base.gd"
## 다섯 번째 맵 "Refinery". 해 질 녘 금빛이 도는 정유 공장의 콘크리트 마당. 가장 큰 맵이다.
## 마당을 S자로 가르는 1.8 m 깊이의 배수로가 있고, 한가운데 쌍둥이 증류탑 사이 그 바닥이 거점 B다.
##
## 크기 64 x 80 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다.
## 진영은 탱크 기지다. 크고 둥근 탱크 둘과 배관 묶음 사이로 나간다.
## 세 길(0팀에서 본 모습. 1팀은 180도 돌린 것이라 똑같다):
## - 왼쪽: 탱크 마당. 둥근 탱크와 컨테이너 사이로 난 긴 시야의 길이고, 끝은 서쪽 마당의 거점 C다.
## - 가운데: 배수로. 진영 앞에서 거점 B까지 몸을 숨기고 간다. 땅 위의 마당은 그 옆으로 트여 있다.
## - 오른쪽: 펌프실을 지나는 근접전. 북쪽 문으로 나가면 동쪽 마당의 거점 A이고, 그 너머가 상대 탱크 마당이다.
## 높이가 셋이다: 배수로 바닥(-1.8 m), 땅, 그리고 조종실과 옥상, 배관 다리, 배관 길이 이어진 3.2 m.
## - 오르는 길은 반쪽마다 넷: 옥상 바깥 계단, 거점 A 옆 계단, 배관 길 남쪽 계단, 증류탑 옆 계단.
## - 거점 B로 내려가는 길은 반쪽마다 셋: 배수로, 남쪽 비탈, 서쪽 비탈. 다리에서 뛰어내릴 수도 있다.
## - 맞서는 자리: 조종실 창과 배관 길이 가운데를 사이에 두고 마주 본다. 다리에서는 배수로가 내려다보인다.
## 생존에서 지키기 좋은 곳은 조종실과 옥상이다.

const RefineryDressing := preload("res://maps/refinery/refinery_dressing.gd")
const Walls := preload("res://maps/arena_walls.gd")
const Nav := preload("res://maps/refinery/refinery_nav.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v). 해가 지평선에 걸린 사진이라
## 조명 고도는 그림자가 너무 길지 않게 올린다.
const SKY := "res://maps/sky/refinery_sky.jpg"
const SKY_SUN := Vector2(0.5999, 0.4450)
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
## 배수로 바닥의 높이와 너비.
const DITCH := -1.8
const DITCH_WIDE := 4.6
## 배수로와 거기로 내려가는 비탈의 자리. [가운데, 크기(x, z), 깊이].
const HALF_PITS := [
	[Vector3(-9.5, 0.0, 12.65), Vector2(DITCH_WIDE, 20.7), -DITCH],
	[Vector3(-13.6, 0.0, 0.0), Vector2(3.6, 2.4), -DITCH],
	[Vector3(0.6, 0.0, 4.1), Vector2(2.4, 3.6), -DITCH],
	[Vector3(-5.4, 0.0, 14.0), Vector2(3.6, 2.4), -DITCH],
]
const CENTER_PITS := [[Vector3.ZERO, Vector2(23.6, DITCH_WIDE), -DITCH]]

const HALF_OBJECTS := [
	# 진영 앞줄: 큰 탱크 둘(HALF_ROUNDS) 사이의 배관 묶음과 담, 틈 뒤의 가림막
	[Vector3(-3.2, 1.3, 29.4), Vector3(5.6, 2.6, 1.8), PUMP],
	[Vector3(-29.4, 1.6, 28.4), Vector3(5.2, 3.2, 0.6), WALL],
	[Vector3(18.4, 1.6, 30.0), Vector3(5.0, 3.2, 0.6), WALL],
	[Vector3(29.0, 1.6, 30.0), Vector3(6.0, 3.2, 0.6), WALL],
	[Vector3(-24.2, 1.6, 33.4), Vector3(6.0, 3.2, 0.6), WALL],
	[Vector3(-8.0, 1.3, 35.0), Vector3(6.1, 2.6, 2.45), CONTAINER],
	[Vector3(1.0, 1.3, 35.4), Vector3(6.1, 2.6, 2.45), CONTAINER],
	[Vector3(15.6, 1.25, 34.6), Vector3(3.0, 2.5, 1.5), CONTAINER, 16.0],
	[Vector3(23.6, 1.6, 33.6), Vector3(6.4, 3.2, 0.6), WALL],
	[Vector3(-29.2, 0.6, 32.2), Vector3(3.0, 1.2, 1.2), "crate", 45.0],
	# 진영의 서쪽 모서리를 비스듬히 자르는 창고: 경기장이 네모반듯하지 않다.
	[Vector3(-33.0, 2.6, 41.0), Vector3(12.0, 5.2, 12.0), WALL, 45.0],
	# 탱크 마당과 그 북쪽
	[Vector3(-24.6, 1.25, 8.0), Vector3(3.0, 2.5, 1.5), CONTAINER, -16.0],
	[Vector3(-17.4, 0.6, 7.8), Vector3(2.0, 1.2, 2.0), "crate", 24.0],
	[Vector3(-22.6, 0.5, 14.2), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-29.8, 1.25, 4.4), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-18.6, 1.3, 2.4), Vector3(2.6, 2.6, 1.6), PUMP],
	[Vector3(-24.4, 0.6, 1.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(-30.6, 0.5, 12.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(-25.0, 0.6, 25.0), Vector3(2.0, 1.2, 2.0), "crate", 20.0],
	# 배관 길 밑의 펌프 벽. 틈: z 1 ~ 4.5, 8.5 ~ 12, 16 ~ 18.
	[Vector3(-14.0, 1.475, 6.5), Vector3(1.4, 2.95, 4.0), PUMP],
	[Vector3(-14.0, 1.475, 14.0), Vector3(1.4, 2.95, 4.0), PUMP],
	# 가운데 마당
	[Vector3(-1.0, 1.25, 11.6), Vector3(3.0, 2.5, 1.5), CONTAINER, 18.0],
	# 동쪽 가장자리(x 6 ~ 9)는 펌프실 벽과 상대 배수로를 따라 50 m쯤 트인 긴 길이다. 옆을 치는 길은 펌프실과 배수로다.
	[Vector3(4.2, 1.25, 17.4), Vector3(2.0, 2.5, 4.0), CONTAINER, 14.0],
	[Vector3(-4.4, 1.25, 20.6), Vector3(2.0, 2.5, 4.0), CONTAINER],
	# 배수로 위로 트인 줄이 진영의 출구까지 닿지 않게 막는다(40 m 밖에서 출구를 노렸다).
	[Vector3(-9.6, 1.25, 26.2), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(1.0, 0.5, 22.6), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(6.4, 0.5, 9.6), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(7.6, 0.6, 23.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(4.6, 0.55, 3.6), Vector3(2.4, 1.1, 1.2), PUMP],
	[Vector3(-5.0, 1.3, 7.6), Vector3(1.4, 2.6, 2.4), PUMP],
	[Vector3(3.4, 0.5, 6.6), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 배수로 안: 밸브실과 배관 받침. 그 위를 건너는 발판(양 끝은 HALF_RAMPS의 짧은 비탈).
	[Vector3(-10.8, DITCH + 0.6, 8.4), Vector3(1.6, 1.2, 1.6), PUMP],
	[Vector3(-8.1, DITCH + 1.2, 5.6), Vector3(1.6, 2.4, 1.4), PUMP],
	[Vector3(-10.9, DITCH + 1.2, 12.4), Vector3(1.4, 2.4, 1.6), PUMP],
	[Vector3(-9.5, 0.26, 17.0), Vector3(DITCH_WIDE, 0.18, 1.8), DECK],
	# 거점 B(배수로 바닥)
	[Vector3(3.6, DITCH + 0.55, 1.3), Vector3(2.4, 1.1, 1.2), PUMP],
	[Vector3(-4.0, DITCH + 1.2, 1.4), Vector3(2.0, 2.4, 1.4), PUMP],
	# 펌프실(남동쪽 건물 1층) 안
	[Vector3(15.6, 0.6, 14.0), Vector3(2.0, 1.2, 2.6), PUMP],
	[Vector3(22.6, 0.6, 18.6), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(19.4, 1.475, 12.4), Vector3(0.4, 2.95, 5.0), WALL],
	[Vector3(24.4, 0.5, 10.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 옥상(x 19 ~ 27)의 난간 벽. 남쪽은 키보다 높아 진영을 내려다볼 수 없다.
	[Vector3(23.1, FLOOR + 1.4, 22.0), Vector3(8.0, 2.8, 0.3), WALL],
	[Vector3(22.1, FLOOR + 0.5, 8.0), Vector3(6.0, 1.0, 0.3), WALL],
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
	# 동쪽 바깥 길(막다른 길: 옥상 계단과 펌프실 동쪽 문으로만 이어진다)과 북쪽 마당
	[Vector3(29.6, 1.6, 9.4), Vector3(4.8, 3.2, 1.6), PUMP],
	[Vector3(29.2, 0.6, 25.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(20.4, 0.6, 5.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(28.4, 1.25, 1.6), Vector3(3.0, 2.5, 1.5), CONTAINER, -20.0],
	[Vector3(17.6, 1.25, 25.6), Vector3(3.0, 2.5, 1.5), CONTAINER],
	# 가운데 다리: 양옆을 번갈아 가리는 허리 높이 철판과, 서도 가려지는 배전함
	[Vector3(4.2, FLOOR + 0.55, 1.02), Vector3(2.6, 1.1, 0.12), DECK],
	[Vector3(10.6, FLOOR + 0.55, 1.02), Vector3(2.6, 1.1, 0.12), DECK],
	[Vector3(-7.4, FLOOR + 0.55, 1.02), Vector3(2.6, 1.1, 0.12), DECK],
	[Vector3(-11.3, FLOOR + 0.55, 1.02), Vector3(2.2, 1.1, 0.12), DECK],
	[Vector3(-4.6, FLOOR + 1.1, 0.77), Vector3(0.7, 2.2, 0.56), PUMP],
	# 배관 묶음의 기둥(180도 돌린 짝이 반대편에 선다)
	[Vector3(7.5, 2.1, 1.5), POST + Vector3(0.0, 1.8, 0.0), STEEL],
	[Vector3(-7.5, 2.1, 1.5), POST + Vector3(0.0, 1.8, 0.0), STEEL],
	[Vector3(16.0, 3.0, 1.5), POST, STEEL],
	[Vector3(-16.0, 3.0, 1.5), POST, STEEL],
]
## 증류탑 사이를 지나는 배관 다리.
const CENTER_OBJECTS := [
	[Vector3(0.0, FLOOR - 0.125, 0.0), Vector3(30.4, 0.25, 2.2), DECK],
]
## 쌍둥이 증류탑과 저장 탱크.
const HALF_ROUNDS := [
	[Vector3(-3.4, 0.0, 4.0), 1.3, 18.0, "column_south", "column_north"],
	# 진영의 큰 탱크 둘
	[Vector3(-17.0, 0.0, 30.0), 5.2, 7.6, "tank"],
	[Vector3(8.6, 0.0, 30.2), 5.0, 7.0, "tank"],
	[Vector3(-28.2, 0.0, 19.0), 2.6, 7.0, "tank"],
	[Vector3(-20.0, 0.0, 20.4), 2.4, 6.0, "tank"],
]
const HALF_RAMPS := [
	[Vector3(28.2, 0.0, 19.4), Vector3(28.2, FLOOR, 13.9), 2.0, DECK, "steps"],
	# 거점 A 옆에서 옥상으로 곧장: 옥상이 막다른 길 끝의 자리가 아니라 거점을 치고 지키는 길이 된다.
	[Vector3(26.1, 0.0, 2.3), Vector3(26.1, FLOOR, 7.8), 2.0, DECK, "steps"],
	[Vector3(-14.0, 0.0, 23.4), Vector3(-14.0, FLOOR, 18.0), 2.2, DECK, "steps"],
	[Vector3(7.4, 0.0, 3.6), Vector3(12.8, FLOOR, 3.6), 1.8, DECK, "steps"],
	# 배수로로 내려가는 비탈: 남쪽 끝, 서쪽 마당에서 거점 B로, 가운데 마당에서 거점 B로, 가운데 마당에서 배수로로
	[Vector3(-9.5, DITCH, 19.4), Vector3(-9.5, 0.0, 23.0), DITCH_WIDE, SLAB, "slope"],
	[Vector3(-11.8, DITCH, 0.0), Vector3(-15.4, 0.0, 0.0), 2.4, SLAB, "slope"],
	[Vector3(0.6, DITCH, 2.3), Vector3(0.6, 0.0, 5.9), 2.4, SLAB, "slope"],
	[Vector3(-7.2, DITCH, 14.0), Vector3(-3.6, 0.0, 14.0), 2.4, SLAB, "slope"],
	# 배수로 위 발판의 양 끝
	[Vector3(-13.1, 0.0, 17.0), Vector3(-11.8, 0.35, 17.0), 1.8, DECK, "slope"],
	[Vector3(-5.9, 0.0, 17.0), Vector3(-7.2, 0.35, 17.0), 1.8, DECK, "slope"],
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
	[Vector3(31.85, 2.2, 5.4), -90.0, "A", "C", 1.8],
	[Vector3(17.6, 5.0, 7.75), 180.0, "A", "C", 1.6],
	# 증류탑의 앞면(사다리 옆). 배관 다리의 들보에 있을 때는 탑에 가려 진영에서 보이지 않았다.
	[Vector3(-2.48, 5.2, 5.1), 40.0, "B", "B", 1.1],
	[Vector3(14.6, 2.72, 7.75), 180.0, "PUMPS", "PUMPS", 0.4],
	[Vector3(10.75, 5.75, 15.0), -90.0, "S CONTROL", "N CONTROL", 0.7],
	[Vector3(0.0, 2.2, 39.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
]
const HALF_AREAS := [
	["S CHANNEL", "N CHANNEL", Vector3(-9.5, -1.2, 12.0), Vector3(12.0, 1.6, 23.0)],
	["S CONTROL", "N CONTROL", Vector3(15.0, 4.8, 15.0), Vector3(8.4, 3.4, 14.4)],
	["S TERRACE", "N TERRACE", Vector3(24.4, 4.8, 15.0), Vector3(10.4, 3.4, 14.4)],
	["S PIPE WALK", "N PIPE WALK", Vector3(-14.0, 4.8, 12.0), Vector3(3.0, 3.4, 22.0)],
	["S PUMPS", "N PUMPS", Vector3(19.0, 1.0, 15.0), Vector3(16.4, 4.0, 14.4)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 34.4), Vector3(64.0, 7.0, 11.4)],
	["S TANKS", "N TANKS", Vector3(-23.0, 1.5, 17.0), Vector3(18.0, 7.0, 24.0)],
	["S YARD", "N YARD", Vector3(-1.4, 1.5, 17.0), Vector3(25.0, 7.0, 24.0)],
	["S PUMP YARD", "N PUMP YARD", Vector3(21.6, 1.5, 17.0), Vector3(21.0, 7.0, 24.0)],
	["W YARD", "E YARD", Vector3(-22.0, 1.5, 0.0), Vector3(20.0, 7.0, 10.4)],
]
const CENTER_AREAS := [
	["CHANNEL", Vector3(0.0, -1.2, 0.0), Vector3(31.0, 1.6, 9.0)],
	["PIPE BRIDGE", Vector3(0.0, 4.8, 0.0), Vector3(30.4, 3.4, 16.0)],
	["TOWERS", Vector3(0.0, 1.0, 0.0), Vector3(24.0, 4.0, 10.4)],
]

const HALF_SPAWNS := [
	[Vector3(-24.6, 0.1, 36.6), 0.0],
	[Vector3(-20.4, 0.1, 37.4), 0.0],
	[Vector3(-15.0, 0.1, 37.0), 0.0],
	[Vector3(-9.6, 0.1, 38.0), 0.0],
	[Vector3(-6.4, 0.1, 38.6), 0.0],
	[Vector3(0.4, 0.1, 38.2), 0.0],
	[Vector3(5.4, 0.1, 37.8), 0.0],
	[Vector3(10.6, 0.1, 37.4), 0.0],
	[Vector3(15.4, 0.1, 37.8), 0.0],
	[Vector3(22.4, 0.1, 36.2), 0.0],
	[Vector3(28.6, 0.1, 35.4), 0.0],
	# 앞쪽 1: 펌프실 동쪽의 막다른 길
	[Vector3(30.6, 0.1, 14.4), 0.0, 1],
	[Vector3(30.6, 0.1, 17.6), 0.0, 1],
	[Vector3(30.6, 0.1, 20.8), 0.0, 1],
	# 앞쪽 2: 탱크 마당의 탱크 뒤
	[Vector3(-30.4, 0.1, 24.0), 0.0, 2],
	[Vector3(-28.0, 0.1, 23.2), 0.0, 2],
	[Vector3(-28.0, 0.1, 25.8), 0.0, 2],
]
## 거점 A는 펌프실 북쪽 벽 바로 앞이다: 펌프실의 창과 문이 거점을 내다본다. 세 거점이 맵을 가로로 지르고,
## 우리 거점으로는 펌프실을, 상대 거점으로는 탱크 마당을 지나간다.
const HOME_ZONE := Vector3(23.0, 0.0, 5.4)
const EAST_HILL := Vector3(21.0, 0.0, 1.6)
const BASIN := Vector3(0.0, DITCH, 0.0)
## 폭탄전: 탱크 마당의 배관 길 옆, 펌프실의 북쪽 문 안. 서쪽부터 적는다.
const BOMB_SITES := [Vector3(-17.4, 0.0, 5.2), Vector3(17.0, 0.0, 9.8)]
## 하드포인트: 증류탑 밑의 배수로, 남쪽 탱크 마당, 북쪽 탱크 마당, 서쪽 마당, 동쪽 마당.
const HILLS := [
	BASIN, Vector3(-22.0, 0.0, 11.0), Vector3(22.0, 0.0, -11.0), Vector3(-21.0, 0.0, -1.6),
	EAST_HILL,
]

## 뜻이 있는 지점만 적는다. 나머지는 nav_bake가 채운다(Nav.POINTS, Nav.CENTER).
const HALF_NODES := [
	HOME_ZONE,
	# 뛰어내리기: 다리에서 거점 B로(1, 2), 배관 길에서 탱크 마당으로(3, 4), 탱크 마당 쪽에서 배수로로(5, 6)
	Vector3(-0.2, FLOOR, 0.5), Vector3(-0.2, DITCH, 1.8), Vector3(-14.6, FLOOR, 10.2),
	Vector3(-17.0, 0.0, 10.2), Vector3(-12.5, 0.0, 10.2), Vector3(-10.2, DITCH, 10.2),
]
const HALF_DROPS := [[1, 2], [3, 4], [5, 6]]
const CENTER_NODES := [BASIN]

## 한 번 튕긴 햇빛의 색과 세기: 먼지 앉은 콘크리트에서 되비친 빛이 그늘을 채운다(game/world/map_look.gd).
var bounce_color := Color(0.66, 0.59, 0.49)
@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS + _pump_house()
	center_boxes = CENTER_OBJECTS
	half_rounds = HALF_ROUNDS
	half_pits = HALF_PITS
	center_pits = CENTER_PITS
	pit_kinds = ["plant_ground", SLAB]
	half_ramps = HALF_RAMPS
	half_rails = HALF_RAILS
	half_signs = HALF_SIGNS
	half_areas = HALF_AREAS
	center_areas = CENTER_AREAS
	half_spawns = HALF_SPAWNS
	home_zone = HOME_ZONE
	center_zone = BASIN
	hills = HILLS
	bomb_sites = BOMB_SITES
	byways = ["S TERRACE", "S TANKS", "S PUMP YARD"]
	half_nodes = HALF_NODES + Nav.POINTS
	half_drops = HALF_DROPS
	center_nodes = CENTER_NODES + Nav.CENTER
	links = Nav.LINKS
	reach_limit = 4.5


func _ready() -> void:
	Surfaces.weather = "plant"
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 해 질 녘. 지평선에 걸린 해의 방위로 조명을 돌리고 고도는 올린다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun, SUN_ELEVATION)
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("plant_ground")
	build_arena(ARENA, BOUNDARY_HEIGHT, WALL)
	# 머리 위 배관 묶음: 총알과 수류탄을 막는 상자 충돌에 배관 모양을 입힌다.
	layout_boxes.append([PIPE_RACK[0], PIPE_RACK[1], STEEL])
	Kit.add_solid(self, PIPE_RACK[0], PIPE_RACK[1])
	RefineryDressing.add_pipe_rack(self, PIPE_RACK[0], PIPE_RACK[1], [-16.0, -7.5, 7.5, 16.0])
	for at: Vector3 in [Vector3(18.4, 2.5, 16.4), Vector3(15.0, 5.7, 15.0)]:
		for spot: Vector3 in [at, mirror(at)]:
			var lamp := OmniLight3D.new()
			lamp.position = spot
			lamp.light_color = Color(1.0, 0.88, 0.7)
			lamp.light_energy = 2.8
			lamp.omni_range = 10.0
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
