extends "res://maps/arena_base.gd"
## 네 번째 맵 "Harbor". 흐린 늦은 오후의 여객 터미널 부두. 동쪽 전체에 카페리 한 척이 붙어 있고, 서쪽의
## 터미널 위층에서 배까지 탑승교가 부두를 가로지른다.
##
## 크기 60 x 76 m. 0팀은 +z(남쪽, 주황 띠), 1팀은 -z(북쪽, 청록 띠)에서 시작한다. 이 맵만 비추는 대칭이다:
## 두 팀 모두 배가 같은 쪽(동쪽)에 있고, 거점 B는 가운데 선 위에서 동쪽으로 치우친 배 안에 있다.
## 세 길(서쪽부터):
## - 터미널: 서쪽 바깥 길과 앞마당(거점 A)에서 매표소 안의 근접전으로. 위층은 탑승교로 이어진다.
## - 부두: 컨테이너 사이의 중거리 마당과, 배 옆을 따라 끝에서 끝까지 트인 크레인 길(50 m 넘는 시야).
## - 배: 선미 문으로 들어가는 어두운 차량 갑판, 또는 그 위의 갑판. 둘 다 거점 B가 있는 화물창에서 만난다.
## 높은 자리(3.2 m): 터미널 위층, 탑승교, 배의 갑판이 모두 이어진다.
## - 오르는 길은 반쪽마다 넷: 매표소 계단, 탑승교 계단, 트랩, 배 안 계단.
## - 맞서는 자리: 갑판 난간과 부두의 컨테이너, 화물창 난간과 화물창 바닥, 탑승교와 양쪽 끝.
## 생존에서 지키기 좋은 곳은 배의 갑판이다.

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
const HULL := "hull"
const WHITE := "ship_white"
const PLATE := "ship_deck"
## 위층 바닥과 갑판의 높이. 바닥판의 두께 가운데.
const FLOOR := 3.2
const PLANK := FLOOR - 0.125
## 터미널: 가운데(x), 크기(x, z), 벽 높이.
const SHED_X := -17.0
const SHED_SIZE := Vector2(16.0, 18.0)
const SHED_HEIGHT := 6.6
## 배: 부두 쪽 뱃전(x), 선미(z), 난간벽 윗면.
const HULL_X := 17.0
const STERN := 27.0
const BULWARK := 4.25

## 경기장 밖 서쪽과 남북의 창고(보이기만 하고 충돌은 없다). [중심, 크기].
## 해가 +z 쪽에서 낮게 비추므로, 그림자가 0팀 진영을 덮지 않을 만큼 멀리 둔다.
const BACKDROP := [
	[Vector3(-30.0, 5.0, -62.0), Vector3(34.0, 10.0, 18.0)],
	[Vector3(-30.0, 4.5, 66.0), Vector3(38.0, 9.0, 18.0)],
	[Vector3(-52.0, 4.0, 8.0), Vector3(16.0, 8.0, 44.0)],
]

const HALF_OBJECTS := [
	# 진영 앞줄: 2단으로 쌓은 40피트 컨테이너 둘과 그 사이의 검문소. 나가는 길 넷(서쪽 길, 앞마당, 부두, 크레인 길).
	[Vector3(-20.4, 1.3, 28.4), Vector3(12.2, 2.6, 2.45), STACK],
	[Vector3(-7.9, 1.7, 28.4), Vector3(6.0, 3.4, 4.0), SHED],
	[Vector3(4.8, 1.3, 28.4), Vector3(12.2, 2.6, 2.45), STACK],
	[Vector3(15.8, 1.6, 28.0), Vector3(2.4, 3.2, 1.6), QUAY],
	# 나가는 길 뒤의 가림막. 배의 선미 문 뒤는 콘크리트 벽이다.
	[Vector3(-27.6, 1.6, 32.0), Vector3(4.8, 3.2, 0.6), QUAY],
	[Vector3(-12.6, 1.3, 33.0), Vector3(6.1, 2.6, 2.45), CONTAINER],
	[Vector3(-3.0, 1.3, 32.8), Vector3(6.1, 2.6, 2.45), CONTAINER],
	[Vector3(13.4, 1.3, 32.6), Vector3(6.1, 2.6, 2.45), CONTAINER, 12.0],
	[Vector3(23.4, 1.6, 31.2), Vector3(8.0, 3.2, 0.6), QUAY],
	# 진영 모서리를 채우는 창고와 사무실
	[Vector3(-26.5, 2.6, 36.2), Vector3(7.0, 5.2, 3.6), SHED],
	[Vector3(28.2, 2.6, 35.4), Vector3(3.6, 5.2, 5.2), SHED],
	[Vector3(4.4, 0.6, 33.6), Vector3(3.0, 1.2, 1.2), "crate"],
	# 앞마당(거점 A)
	[Vector3(-20.6, 1.25, 14.0), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(-18.0, 0.5, 17.4), Vector3(3.0, 1.0, 0.6), "barrier", -18.0],
	[Vector3(-13.4, 0.6, 15.4), Vector3(2.0, 1.2, 2.0), "crate", 22.0],
	[Vector3(-11.0, 1.3, 20.2), Vector3(2.45, 2.6, 6.1), CONTAINER, -18.0],
	[Vector3(-24.4, 1.3, 21.0), Vector3(2.4, 2.6, 5.4), "shed_unseen", 14.0],
	[Vector3(-28.9, 0.5, 14.0), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(-14.4, 0.5, 24.6), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 서쪽 바깥 길
	[Vector3(-28.8, 1.25, 4.6), Vector3(2.0, 2.5, 3.0), CONTAINER],
	[Vector3(-26.4, 0.5, 9.6), Vector3(3.0, 1.0, 0.6), "barrier"],
	# 부두 마당
	[Vector3(-4.4, 1.3, 13.8), Vector3(6.1, 2.6, 2.45), CONTAINER, 20.0],
	[Vector3(1.8, 1.3, 20.0), Vector3(2.45, 2.6, 6.1), STACK],
	[Vector3(-0.6, 0.6, 9.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-5.0, 0.5, 21.8), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(-5.6, 0.6, 5.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(6.6, 0.6, 9.6), Vector3(2.0, 1.2, 2.0), "crate", 20.0],
	[Vector3(-2.6, 1.2, 1.9), Vector3(1.4, 2.4, 2.6), "machine"],
	# 탑승교 밑(하드포인트 4): 상자와 컨테이너가 가운데를 둘러싸고, 가운데의 방호벽은 CENTER_OBJECTS에 있다.
	[Vector3(0.6, 0.6, 2.4), Vector3(2.0, 1.2, 2.0), "crate", 18.0],
	[Vector3(8.0, 1.25, 4.0), Vector3(3.0, 2.5, 1.5), CONTAINER, -24.0],
	# 부두 마당과 크레인 길을 나누는 2단 40피트 컨테이너
	[Vector3(7.8, 1.3, 17.4), Vector3(2.45, 2.6, 12.2), STACK],
	# 크레인 길(부두에서 가장 긴 길): 허리 높이의 엄폐물만 있어 곧게 트여 있다. 41 m 떨어져 마주 보는 두 상자
	# (z 20.4)가 먼 총의 자리이고, 옆을 치는 길은 컨테이너 줄 뒤(부두 마당), 트랩 위의 갑판, 배의 옆문이다.
	[Vector3(12.6, 0.5, 9.4), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(10.6, 0.6, 14.4), Vector3(2.0, 1.2, 2.0), "crate", 28.0],
	[Vector3(12.0, 0.6, 20.4), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(15.4, 0.6, 5.0), Vector3(2.0, 1.2, 2.0), "crate"],
	# 트랩의 계단참과 다리
	[Vector3(15.4, PLANK, 14.4), Vector3(2.8, 0.25, 2.8), DECK],
	[Vector3(14.2, 1.475, 13.2), Vector3(0.3, 2.95, 0.3), STEEL],
	# 터미널 1층: 짐 검색대, 의자 더미, 매표창구
	[Vector3(-19.6, 1.2, 2.6), Vector3(1.4, 2.4, 2.6), "machine"],
	[Vector3(-14.2, 0.6, 3.2), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(-11.4, 0.5, 7.2), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 터미널 위층 바닥. 가운데(x -21 ~ -13)는 뚫려 있고, 남쪽 줄에 계단 구멍이 있다.
	[Vector3(SHED_X, PLANK, 5.55), Vector3(15.6, 0.25, 2.1), DECK],
	[Vector3(-22.7, PLANK, 7.7), Vector3(4.2, 0.25, 2.2), DECK],
	[Vector3(-11.8, PLANK, 7.7), Vector3(5.2, 0.25, 2.2), DECK],
	[Vector3(-11.1, PLANK, 2.25), Vector3(3.8, 0.25, 4.5), DECK],
	[Vector3(-22.9, PLANK, 2.25), Vector3(3.8, 0.25, 4.5), DECK],
	[Vector3(-12.4, FLOOR + 0.5, 3.0), Vector3(0.8, 1.0, 1.4), "machine"],
	[Vector3(-23.6, FLOOR + 0.5, 4.6), Vector3(1.4, 1.0, 0.8), "machine"],
	[Vector3(-13.0, 1.475, 4.4), Vector3(0.3, 2.95, 0.3), STEEL],
	[Vector3(-21.0, 1.475, 4.4), Vector3(0.3, 2.95, 0.3), STEEL],
	# 위층에서 앞마당으로 나가는 계단참. 앞마당을 내려다보는 쪽은 허리 높이 철판이다.
	[Vector3(-21.7, PLANK, 10.4), Vector3(2.4, 0.25, 2.4), DECK],
	[Vector3(-21.7, FLOOR + 0.55, 11.53), Vector3(2.4, 1.1, 0.14), DECK],
	[Vector3(-22.7, 1.475, 11.4), Vector3(0.3, 2.95, 0.3), STEEL],
	# 탑승교: 계단이 붙은 가운데 발판, 난간 사이의 철판(앉으면 가려진다)
	[Vector3(4.0, PLANK, 1.8), Vector3(6.0, 0.25, 1.2), DECK],
	[Vector3(-5.8, FLOOR + 0.55, 1.13), Vector3(2.8, 1.1, 0.14), DECK],
	[Vector3(-0.6, FLOOR + 0.55, 1.13), Vector3(2.0, 1.1, 0.14), DECK],
	[Vector3(9.4, FLOOR + 0.55, 1.13), Vector3(2.4, 1.1, 0.14), DECK],
	[Vector3(14.2, FLOOR + 0.55, 1.13), Vector3(2.8, 1.1, 0.14), DECK],
	[Vector3(1.3, 1.475, 2.1), Vector3(0.3, 2.95, 0.3), STEEL],
	[Vector3(6.7, 1.475, 2.1), Vector3(0.3, 2.95, 0.3), STEEL],
	# 배의 갑판: 계단 구멍(x 27.4 ~, z 10.9 ~ 16.6)과 화물창(x 19.6 ~ 26.4, z 4.5까지)을 뺀 판
	[Vector3(22.1, PLANK, 15.85), Vector3(10.6, 0.25, 22.7), PLATE],
	[Vector3(28.7, PLANK, 7.7), Vector3(2.6, 0.25, 6.4), PLATE],
	[Vector3(28.7, PLANK, 21.8), Vector3(2.6, 0.25, 10.4), PLATE],
	[Vector3(18.2, PLANK, 2.25), Vector3(2.8, 0.25, 4.5), PLATE],
	[Vector3(28.2, PLANK, 2.25), Vector3(3.6, 0.25, 4.5), PLATE],
	# 화물창 둘레의 턱(앉으면 가려진다). 가운데 틈으로 뛰어내린다.
	[Vector3(20.6, FLOOR + 0.5, 4.65), Vector3(2.4, 1.0, 0.3), HULL],
	[Vector3(25.4, FLOOR + 0.5, 4.65), Vector3(2.4, 1.0, 0.3), HULL],
	[Vector3(19.45, FLOOR + 0.5, 3.0), Vector3(0.3, 1.0, 3.0), HULL],
	[Vector3(26.55, FLOOR + 0.5, 3.4), Vector3(0.3, 1.0, 2.2), HULL],
	# 갑판 위: 시야를 끊는 컨테이너 둘, 윈치, 상자
	[Vector3(21.9, FLOOR + 1.3, 9.6), Vector3(6.1, 2.6, 2.45), CONTAINER],
	[Vector3(18.5, FLOOR + 1.3, 20.6), Vector3(2.45, 2.6, 6.1), CONTAINER],
	[Vector3(23.6, FLOOR + 0.6, 15.8), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(25.6, FLOOR + 0.55, 20.4), Vector3(2.4, 1.1, 1.4), "machine"],
	[Vector3(21.8, FLOOR + 0.5, 23.8), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 차량 갑판: 트럭 둘, 컨테이너, 기둥
	[Vector3(20.2, 1.3, 15.8), Vector3(2.4, 2.6, 5.4), "shed_unseen"],
	[Vector3(24.8, 1.3, 21.0), Vector3(2.4, 2.6, 5.4), "shed_unseen"],
	[Vector3(22.6, 1.25, 9.4), Vector3(3.0, 2.5, 1.5), CONTAINER],
	[Vector3(25.4, 0.6, 14.4), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(19.5, 1.475, 21.4), Vector3(0.4, 2.95, 0.4), HULL],
	[Vector3(26.5, 1.475, 11.0), Vector3(0.4, 2.95, 0.4), HULL],
	# 거점 B(화물창 바닥)
	[Vector3(20.6, 1.2, 3.0), Vector3(1.4, 2.4, 2.6), "machine"],
	[Vector3(25.8, 0.6, 3.6), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(28.8, 0.5, 1.6), Vector3(1.4, 1.0, 1.4), "barrels"],
]
## 탑승교와 그 가운데 부스, 기둥, 배의 선교, 부두 쪽 뱃전 안의 판.
const CENTER_OBJECTS := [
	[Vector3(4.0, PLANK, 0.0), Vector3(26.0, 0.25, 2.4), DECK],
	[Vector3(4.0, FLOOR + 1.2, 0.0), Vector3(1.6, 2.4, 1.6), WHITE],
	[Vector3(9.4, 1.475, 0.0), Vector3(0.5, 2.95, 1.6), STEEL],
	[Vector3(7.0, 0.5, 0.0), Vector3(0.6, 1.0, 3.0), "barrier"],
	[Vector3(29.2, FLOOR + 1.5, 0.0), Vector3(1.6, 3.0, 8.0), WHITE],
	[Vector3(29.6, 7.7, 0.0), Vector3(7.6, 3.0, 11.0), WHITE],
	[Vector3(29.6, 9.9, 0.0), Vector3(5.2, 1.4, 7.0), WHITE],
	[Vector3(29.92, 2.22, 0.0), Vector3(0.16, 4.44, STERN * 2.0), HULL],
	# 터미널 지붕의 관제탑: 기둥, 유리 방, 지붕
	[Vector3(SHED_X, 9.6, 0.0), Vector3(3.4, 5.6, 3.4), SHED],
	[Vector3(SHED_X, 13.6, 0.0), Vector3(5.6, 2.4, 5.6), "shed_glass"],
	[Vector3(SHED_X, 15.1, 0.0), Vector3(6.4, 0.6, 6.4), "shed_roof"],
]
## 배를 묶는 계선주.
const HALF_ROUNDS := [
	[Vector3(16.3, 0.0, 11.9), 0.3, 0.9, "bollard"], [Vector3(16.3, 0.0, 24.6), 0.3, 0.9, "bollard"],
]
const HALF_RAMPS := [
	# 트랩, 탑승교 계단, 배 안 계단, 매표소 계단, 앞마당 계단
	[Vector3(15.4, 0.0, 21.4), Vector3(15.4, FLOOR, 15.8), 2.0, DECK, "steps"],
	[Vector3(4.0, 0.0, 8.0), Vector3(4.0, FLOOR, 2.4), 2.0, DECK, "steps"],
	[Vector3(28.6, 0.0, 16.6), Vector3(28.6, FLOOR, 10.9), 2.2, PLATE, "steps"],
	[Vector3(-20.2, 0.0, 7.7), Vector3(-14.4, FLOOR, 7.7), 2.0, DECK, "steps"],
	[Vector3(-15.0, 0.0, 10.4), Vector3(-20.5, FLOOR, 10.4), 2.0, DECK, "steps"],
]
const HALF_RAILS := [
	# 트랩 계단참
	[Vector3(14.05, FLOOR, 13.05), Vector3(14.05, FLOOR, 15.8)],
	[Vector3(14.05, FLOOR, 13.05), Vector3(16.8, FLOOR, 13.05)],
	# 탑승교와 가운데 발판
	[Vector3(-8.8, FLOOR, 1.15), Vector3(1.0, FLOOR, 1.15)],
	[Vector3(7.0, FLOOR, 1.15), Vector3(16.8, FLOOR, 1.15)],
	[Vector3(1.05, FLOOR, 1.15), Vector3(1.05, FLOOR, 2.35)],
	[Vector3(6.95, FLOOR, 1.15), Vector3(6.95, FLOOR, 2.35)],
	[Vector3(1.05, FLOOR, 2.35), Vector3(3.0, FLOOR, 2.35)],
	[Vector3(5.0, FLOOR, 2.35), Vector3(6.95, FLOOR, 2.35)],
	# 터미널 위층의 뚫린 가운데와 계단 구멍. 남쪽 난간의 틈으로 뛰어내린다.
	[Vector3(-21.0, FLOOR, 4.55), Vector3(-18.0, FLOOR, 4.55)],
	[Vector3(-16.0, FLOOR, 4.55), Vector3(-13.0, FLOOR, 4.55)],
	[Vector3(-13.0, FLOOR, 0.0), Vector3(-13.0, FLOOR, 4.55)],
	[Vector3(-21.0, FLOOR, 0.0), Vector3(-21.0, FLOOR, 4.55)],
	[Vector3(-20.6, FLOOR, 6.6), Vector3(-14.8, FLOOR, 6.6)],
	[Vector3(-20.6, FLOOR, 6.6), Vector3(-20.6, FLOOR, 8.7)],
	[Vector3(-22.85, FLOOR, 9.3), Vector3(-22.85, FLOOR, 11.5)],
	# 배 안 계단의 구멍
	[Vector3(27.42, FLOOR, 11.2), Vector3(27.42, FLOOR, 16.6)],
	[Vector3(27.42, FLOOR, 16.6), Vector3(29.8, FLOOR, 16.6)],
]
## 갑판 위 컨테이너에는 올라설 수 없다(진영이 보인다).
const HALF_CLIPS := [
	[Vector3(21.9, FLOOR + 4.6, 9.6), Vector3(6.1, 4.0, 2.45)],
	[Vector3(18.5, FLOOR + 4.6, 20.6), Vector3(2.45, 4.0, 6.1)],
]
const HALF_SIGNS := [
	[Vector3(-29.95, 2.2, 14.2), 90.0, "A", "C", 1.8],
	[Vector3(-15.2, 3.7, 9.25), 0.0, "A", "C", 1.4],
	[Vector3(HULL_X - 0.25, 2.0, 5.9), -90.0, "B", "B", 1.3],
	[Vector3(SHED_X, 5.6, 9.25), 0.0, "TERMINAL S", "TERMINAL N", 0.9],
	[Vector3(-8.75, 5.75, 3.2), 90.0, "BOARDING", "BOARDING", 0.7],
	[Vector3(22.5, 3.55, 27.25), 0.0, "CAR DECK", "CAR DECK", 0.8],
	[Vector3(9.05, 2.0, 17.4), 90.0, "PIER S", "PIER N", 0.9],
	[Vector3(-4.0, 2.2, 37.9), 180.0, "SOUTH BASE", "NORTH BASE", 1.0],
]
const HALF_AREAS := [
	["S DECK", "N DECK", Vector3(23.4, 5.2, 16.2), Vector3(13.4, 4.2, 22.4)],
	["S CAR DECK", "N CAR DECK", Vector3(23.6, 1.0, 16.2), Vector3(13.0, 4.0, 22.4)],
	["S BASE", "N BASE", Vector3(0.0, 1.5, 32.5), Vector3(60.0, 7.0, 11.0)],
	["S PIER", "N PIER", Vector3(13.0, 1.5, 17.0), Vector3(8.0, 7.0, 20.0)],
	["S YARD", "N YARD", Vector3(-19.6, 1.5, 18.0), Vector3(20.8, 7.0, 18.0)],
	["S DOCK", "N DOCK", Vector3(0.0, 1.5, 17.0), Vector3(18.4, 7.0, 20.0)],
]
const CENTER_AREAS := [
	["GANGWAY", Vector3(4.0, 5.2, 0.0), Vector3(25.8, 4.2, 5.0)],
	["GALLERY", Vector3(SHED_X, 5.2, 0.0), Vector3(16.4, 4.2, 18.4)],
	["SHIP BRIDGE", Vector3(23.4, 5.2, 0.0), Vector3(13.4, 4.2, 10.0)],
	["HOLD", Vector3(23.4, 1.0, 0.0), Vector3(13.0, 4.0, 10.0)],
	["TERMINAL", Vector3(SHED_X, 1.0, 0.0), Vector3(16.4, 4.0, 18.4)],
	["ROAD", Vector3(-27.6, 1.5, 0.0), Vector3(4.8, 7.0, 18.0)],
	["DOCK", Vector3(4.0, 1.5, 0.0), Vector3(26.0, 7.0, 14.0)],
]

const HALF_SPAWNS := [
	[Vector3(-20.6, 0.1, 31.4), 0.0],
	[Vector3(-17.4, 0.1, 35.6), 0.0],
	[Vector3(-8.0, 0.1, 32.0), 0.0],
	[Vector3(-6.4, 0.1, 36.0), 0.0],
	[Vector3(-11.4, 0.1, 36.2), 0.0],
	[Vector3(2.6, 0.1, 36.2), 0.0],
	[Vector3(6.4, 0.1, 32.2), 0.0],
	[Vector3(10.4, 0.1, 36.0), 0.0],
	[Vector3(16.0, 0.1, 35.8), 0.0],
	[Vector3(22.6, 0.1, 33.4), 0.0],
	[Vector3(22.4, 0.1, 36.4), 0.0],
	# 앞쪽 1: 차량 갑판의 선미, 트럭 뒤
	[Vector3(28.4, 0.1, 25.0), 0.0, 1],
	[Vector3(28.4, 0.1, 22.0), 0.0, 1],
	[Vector3(28.4, 0.1, 19.2), 0.0, 1],
	# 앞쪽 2: 서쪽 길, 앞마당에 세워 둔 트럭 뒤
	[Vector3(-28.4, 0.1, 26.0), 0.0, 2],
	[Vector3(-28.4, 0.1, 23.0), 0.0, 2],
	[Vector3(-28.4, 0.1, 20.0), 0.0, 2],
]
## 거점 A는 터미널 남쪽 벽 바로 앞이다: 터미널 안과 위층 계단이 거점을 치는 길이 된다.
const HOME_ZONE := Vector3(-17.2, 0.0, 13.2)
const HOLD := Vector3(23.4, 0.0, 0.0)
## 하드포인트: 화물창, 남쪽 앞마당, 북쪽 앞마당, 부두(탑승교 밑), 터미널.
const HILLS := [
	HOLD, HOME_ZONE, Vector3(-17.2, 0.0, -13.2), Vector3(4.0, 0.0, 0.0), Vector3(SHED_X, 0.0, 0.0),
]
## 먼 총의 길: 크레인 길의 두 상자 뒤.
const LONG_LANE := [Vector3(12.0, 0.0, 21.5), Vector3(12.0, 0.0, -21.5)]
## 폭탄전: 터미널의 우리 쪽 매표소(위층에서 내려다보인다), 배의 옆문 안. 서쪽부터 적는다.
const BOMB_SITES := [Vector3(-14.6, 0.0, 5.4), Vector3(22.8, 0.0, 6.2)]

## 뜻이 있는 지점만 적는다. 나머지는 nav_bake가 채운다(Nav.POINTS, Nav.CENTER).
const HALF_NODES := [
	HOME_ZONE,
	# 뛰어내리기: 갑판에서 화물창으로(1, 2), 위층에서 매표소로(3, 4)
	Vector3(23.0, FLOOR, 5.4), Vector3(23.0, 0.0, 3.0),
	Vector3(SHED_X, FLOOR, 5.2), Vector3(SHED_X, 0.0, 3.4),
]
const HALF_DROPS := [[1, 2], [3, 4]]
const CENTER_NODES := [HOLD, Vector3(4.0, 0.0, 0.0), Vector3(SHED_X, 0.0, 0.0)]

## 한 번 튕긴 햇빛의 색과 세기: 젖은 부두에서 되비친 빛이 그늘을 채운다(game/world/map_look.gd).
var bounce_color := Color(0.50, 0.51, 0.52)
@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	reflect = true
	half_boxes = HALF_OBJECTS + _terminal_half() + _ship_half()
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
	center_zone = HOLD
	hills = HILLS
	bomb_sites = BOMB_SITES
	byways = ["GALLERY", "SHIP BRIDGE"]
	long_lanes = [LONG_LANE]
	half_nodes = HALF_NODES + Nav.POINTS
	half_drops = HALF_DROPS
	center_nodes = CENTER_NODES + Nav.CENTER
	links = Nav.LINKS
	reach_limit = 4.6


func _ready() -> void:
	Surfaces.weather = "coast"
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 흐린 늦은 오후. 구름에 가린 해의 방위로 조명을 돌리고 고도는 낮춘다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun, SUN_ELEVATION)
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("dock")
	build_arena(ARENA, BOUNDARY_HEIGHT, QUAY)
	_add_terminal_top()
	_add_lamps()
	HarborDressing.add_ground_lines(self)
	add_buildings(BACKDROP, "warehouse")
	HarborDressing.add_sea_and_land(self)
	HarborDressing.add_cranes(self)
	HarborDressing.add_ship(self, Vector3(120.0, 0.0, 30.0))
	HarborDressing.add_far_shore(self)
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 터미널의 남쪽 절반 벽. 1층: 남쪽 셔터와 문, 동쪽 문, 서쪽 문. 위층: 탑승교로 나가는 동쪽 문(가운데),
## 앞마당 계단으로 나가는 남쪽 문, 창.
static func _terminal_half() -> Array:
	var y := Vector2(0.0, SHED_HEIGHT)
	var half := SHED_SIZE * 0.5
	var sill := Vector2(FLOOR + 1.0, FLOOR + 2.1)
	var boxes: Array = []
	boxes.append_array(Walls.wall("x", half.y, SHED_X - half.x - 0.2, SHED_X + half.x + 0.2, y, SHED, [
		[-24.2, -21.6, 0.0, 2.6], [-13.4, -10.8, 0.0, 2.4], [-22.8, -20.6, FLOOR, FLOOR + 2.3],
		[-13.0, -10.6, sill.x, sill.y],
	]))
	boxes.append_array(Walls.wall("z", SHED_X + half.x, 0.0, half.y - 0.2, y, SHED, [
		[0.0, 1.2, FLOOR, FLOOR + 2.3], [3.0, 5.4, 0.0, 2.4], [4.4, 7.0, sill.x, sill.y],
	]))
	boxes.append_array(Walls.wall("z", SHED_X - half.x, 0.0, half.y - 0.2, y, SHED, [
		[1.6, 4.0, 0.0, 2.4], [2.0, 5.0, sill.x, sill.y],
	]))
	return boxes


## 배의 남쪽 절반: 부두 쪽 뱃전(옆문, 현창, 트랩과 탑승교의 틈)과 선미 벽(차량 문).
## 갑판 위 선미 벽은 키보다 높아 진영을 내려다볼 수 없다.
static func _ship_half() -> Array:
	var y := Vector2(0.0, BULWARK)
	var top := BULWARK + 0.1
	var boxes: Array = []
	boxes.append_array(Walls.wall("z", HULL_X, 0.0, STERN + 0.2, y, HULL, [
		[0.0, 1.2, FLOOR, top], [2.6, 4.8, 1.0, 1.9], [7.0, 11.0, 0.0, 2.7], [13.2, 15.6, FLOOR, top],
	]))
	boxes.append_array(Walls.wall("x", STERN, HULL_X + 0.2, 30.0, y, HULL, [[20.0, 25.0, 0.0, 2.8]]))
	boxes.append_array(Walls.wall("x", STERN, HULL_X - 0.2, 30.0, Vector2(BULWARK, 6.4), WHITE))
	return boxes


func _show_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	if kind == "bollard":
		HarborDressing.add_bollard(self, base)
	else:
		super(base, radius, height, kind)


## 터미널의 천장과 낮은 박공지붕(지붕도 충돌이 있다).
func _add_terminal_top() -> void:
	var ceiling := Vector3(SHED_SIZE.x + 0.4, 0.3, SHED_SIZE.y + 0.4)
	var at := Vector3(SHED_X, SHED_HEIGHT + 0.15, 0.0)
	add_box(at, ceiling, "shed_roof")
	# build_arena 뒤에 놓은 상자는 충돌만 생기므로 모양을 따로 그린다.
	Kit.add_box_batch(self, [[at, ceiling]], Surfaces.material("shed_roof"))
	var top := Vector3(SHED_X, SHED_HEIGHT + 0.31, 0.0)
	var eaves := Vector2(ceiling.x, ceiling.z) + Vector2.ONE * 0.8
	Dressing.add_gable_roof(self, top, eaves, 1.4, Surfaces.material("shed_roof"))
	Kit.add_gable_solid(self, top, eaves, 1.4)


## 실내등: 터미널 형광등과 차량 갑판의 노란 등. [자리, 색, 세기, 닿는 거리].
func _add_lamps() -> void:
	var cold := Color(0.86, 0.94, 1.0)
	var warm := Color(1.0, 0.84, 0.62)
	for row: Array in [
		[Vector3(SHED_X, SHED_HEIGHT - 1.4, 4.2), cold, 5.0, 11.0],
		[Vector3(22.6, 2.6, 13.0), warm, 2.6, 9.0],
		[Vector3(22.4, 2.6, 23.6), warm, 2.2, 8.0],
	]:
		for spot: Vector3 in [row[0], mirror(row[0])]:
			var lamp := OmniLight3D.new()
			lamp.position = spot
			lamp.light_color = row[1]
			lamp.light_energy = row[2]
			lamp.omni_range = row[3]
			add_child(lamp)
