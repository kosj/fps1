extends "res://maps/arena_base.gd"
## 다섯 번째 맵 "Refinery". 해 질 녘 금빛이 도는 정유 공장의 콘크리트 마당.
## 경기장 밖에는 증류탑과 불꽃이 타는 플레어 스택, 큰 저장 탱크들이 둘러서 있다.
##
## - 크기 64 x 80 m. 0팀은 +z 끝, 1팀은 -z 끝에서 시작한다.
## - 가운데 선을 따라 머리 위로 배관 다리(높이 3.8 m부터)가 지나가고 거점 B는 그 아래 펌프 자리다.
##   배관 다리 기둥은 가운데 선에서 비켜 서 있어 거점 A·B·C가 가운데 선으로 이어진다.
## - 서쪽(0팀 기준 왼쪽, 거점 C 쪽)은 둥근 저장 탱크 두 개가 선 탱크 마당이다. 탱크 사이의 좁은 틈이 옆길이다.
## - 동쪽(거점 A 쪽)은 1.2 m 높이의 하역장(올라서면 높은 자리, 사람만 기어오를 수 있다)과
##   그 앞 머리 위 배관 길.
## - 양쪽 가장자리 길(|x| > 27)은 진영 앞 컨테이너에서 상대 쪽 컨테이너까지 54 m가 곧게 트인 긴 시야 길이다.
## - 한쪽 절반만 정의하고 180도 돌려 복사하므로 두 팀의 조건이 같다.

const RefineryDressing := preload("res://maps/refinery/refinery_dressing.gd")
## 하늘 사진(maps/sky/README.md)과 그 속의 해 자리(u, v). 해가 지평선에 걸린 사진이라
## 조명 고도는 그림자가 너무 길지 않게 올린다.
const SKY := preload("res://maps/sky/refinery_sky.jpg")
const SKY_SUN := Vector2(0.5999, 0.4868)
const SKY_ENERGY := 1.0
const SUN_ELEVATION := 24.0
const AMBIENCE := preload("res://game/audio/sfx/ambience_refinery.ogg")
const AMBIENCE_VOLUME_DB := -21.0
const ARENA := Vector2(64.0, 80.0)
const BOUNDARY_HEIGHT := 3.2
const WALL := "plant_wall"
const SLAB := "plant_slab"
const STEEL := "rack_steel"
## 배관 다리: 기둥 높이(바닥에서 배관 밑까지), 배관 묶음의 두께.
const RACK_CLEAR := 3.8
const RACK_DEPTH := 0.7
const POST := Vector3(0.4, RACK_CLEAR, 0.4)
## 동쪽 배관 길(절반, x = 9)의 배관 묶음: [중심, 크기]. 기둥은 HALF_OBJECTS에 있다.
const SIDE_RACK := [
	Vector3(9.0, RACK_CLEAR + RACK_DEPTH * 0.5, 16.0), Vector3(3.4, RACK_DEPTH, 14.0),
]
## 가운데 선 위의 배관 다리(한 번만 놓는다): [중심, 크기].
const CENTER_RACK := [
	Vector3(0.0, RACK_CLEAR + RACK_DEPTH * 0.5, 0.0), Vector3(30.0, RACK_DEPTH, 3.4),
]
## 서쪽 탱크 마당의 저장 탱크(절반): [바닥 중심, 반지름, 높이].
const HALF_TANKS := [
	[Vector3(-23.0, 0.0, 10.5), 2.8, 7.0],
	[Vector3(-21.0, 0.0, 20.5), 2.6, 6.0],
]

## 절반(z > 0)의 엄폐물. 각 항목은 [중심, 크기, 재질 종류].
## 컨테이너는 짝수 번호이고 바닥 넓이가 4.5 이상이면 2단으로 쌓인다(arena_base.gd).
const HALF_OBJECTS := [
	# 진영 앞 가운데 벽: 양 팀 첫 스폰 사이의 시야를 막는다.
	[Vector3(0.0, 1.5, 29.0), Vector3(6.0, 3.0, 0.8), WALL],
	# 서쪽 가장자리 긴 길의 진영 쪽 끝을 가리는 컨테이너(옆으로 2 m 틈)
	[Vector3(-29.5, 1.25, 28.0), Vector3(3.0, 2.5, 1.5), "container"],
	[Vector3(-14.0, 0.6, 27.0), Vector3(3.0, 1.2, 1.2), "crate"],
	[Vector3(16.0, 0.6, 26.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(30.5, 0.5, 28.0), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 가운데: 방호벽, 상자, 허리 높이의 배관 분기 장치
	[Vector3(-1.5, 0.5, 18.0), Vector3(3.0, 1.0, 0.6), "barrier"],
	[Vector3(3.0, 0.6, 14.0), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(-8.0, 0.6, 9.0), Vector3(4.0, 1.2, 0.8), "machine"],
	# 거점 B의 펌프와 드럼통(180도 돌린 짝과 함께 B를 둘러싼다)
	[Vector3(5.5, 0.6, 2.2), Vector3(1.6, 1.2, 2.4), "machine"],
	[Vector3(-5.5, 0.5, 1.8), Vector3(1.4, 1.0, 1.4), "barrels"],
	# 거점 B 네 귀퉁이의 펌프 하우스(2.6 m, 180도 돌린 짝과 넷): 맵 귀퉁이끼리 B를 지나는 대각선 시야를 끊는다.
	[Vector3(-2.5, 1.3, 3.4), Vector3(3.0, 2.6, 1.2), "machine"],
	[Vector3(2.5, 1.3, 3.4), Vector3(3.0, 2.6, 1.2), "machine"],
	# 가운데 길(z = 7)과 B 사이를 가리는 컨테이너 둘: 두 팀이 가운데를 건너는 길이 서로 덜 보인다.
	[Vector3(9.0, 1.25, 4.5), Vector3(3.0, 2.5, 1.5), "container"],
	[Vector3(-9.0, 1.25, 4.5), Vector3(3.0, 2.5, 1.5), "container"],
	# 탱크 마당 옆 펌프
	[Vector3(-11.0, 0.6, 11.5), Vector3(2.4, 1.2, 1.6), "machine"],
	# 거점 C 가장자리 드럼통과 거점 A 앞 상자
	[Vector3(-26.5, 0.5, 1.4), Vector3(1.4, 1.0, 1.4), "barrels"],
	[Vector3(17.5, 0.6, 4.0), Vector3(2.0, 1.2, 2.0), "crate"],
	# 동쪽 하역장(1.2 m)과 서쪽 디딤 턱, 하역장 위의 짐
	[Vector3(23.0, 0.6, 14.0), Vector3(8.0, 1.2, 10.0), SLAB],
	[Vector3(18.25, 0.3, 14.0), Vector3(1.5, 0.6, 2.0), SLAB],
	[Vector3(25.0, 1.8, 11.5), Vector3(2.0, 1.2, 2.0), "crate"],
	[Vector3(21.5, 1.8, 17.5), Vector3(3.0, 1.2, 1.2), "crate"],
	# 동쪽 배관 길의 기둥(x = 7.8, 10.2)
	[Vector3(7.8, RACK_CLEAR * 0.5, 10.0), POST, STEEL],
	[Vector3(10.2, RACK_CLEAR * 0.5, 10.0), POST, STEEL],
	[Vector3(7.8, RACK_CLEAR * 0.5, 16.0), POST, STEEL],
	[Vector3(10.2, RACK_CLEAR * 0.5, 16.0), POST, STEEL],
	[Vector3(7.8, RACK_CLEAR * 0.5, 22.0), POST, STEEL],
	[Vector3(10.2, RACK_CLEAR * 0.5, 22.0), POST, STEEL],
	# 가운데 배관 다리의 기둥(가운데 선에서 1.5 m 비켜 선다. 180도 돌린 짝이 반대편에 선다)
	[Vector3(7.0, RACK_CLEAR * 0.5, 1.5), POST, STEEL],
	[Vector3(-7.0, RACK_CLEAR * 0.5, 1.5), POST, STEEL],
	[Vector3(14.0, RACK_CLEAR * 0.5, 1.5), POST, STEEL],
	[Vector3(-14.0, RACK_CLEAR * 0.5, 1.5), POST, STEEL],
]

const HALF_SPAWNS := [
	Vector3(0.0, 0.1, 35.5),
	Vector3(-6.0, 0.1, 36.0),
	Vector3(6.0, 0.1, 36.0),
	Vector3(-13.0, 0.1, 35.0),
	Vector3(13.0, 0.1, 35.0),
	Vector3(-22.0, 0.1, 35.0),
	Vector3(22.0, 0.1, 35.0),
]

const HALF_NODES := [
	Vector3(0.0, 0.0, 33.0),
	Vector3(-22.0, 0.0, 31.0),
	Vector3(22.0, 0.0, 31.0),
	Vector3(-8.5, 0.0, 26.0),
	Vector3(8.5, 0.0, 26.0),
	# 서쪽 가장자리 긴 길
	Vector3(-28.5, 0.0, 22.0),
	Vector3(-28.5, 0.0, 6.0),
	# 탱크 사이의 틈, 탱크 마당 동쪽, 가운데 왼쪽, B 앞
	Vector3(-22.0, 0.0, 16.0),
	Vector3(-15.5, 0.0, 19.5),
	Vector3(-5.0, 0.0, 16.0),
	Vector3(0.0, 0.0, 7.0),
	Vector3(-12.0, 0.0, 6.5),
	# 동쪽 배관 길(배관 밑)
	Vector3(9.0, 0.0, 20.0),
	Vector3(9.0, 0.0, 8.0),
	# 동쪽 가장자리 긴 길과 하역장 서쪽
	Vector3(29.5, 0.0, 22.0),
	Vector3(29.5, 0.0, 5.0),
	Vector3(15.0, 0.0, 15.0),
]
const HALF_EDGES := [
	[0, 1], [0, 2], [0, 3], [0, 4],
	[1, 5], [5, 6], [5, 7], [7, 8], [8, 3], [8, 9], [7, 11], [3, 9], [9, 10],
	[4, 12], [12, 13], [13, 10], [12, 16], [2, 16], [2, 14], [14, 15],
]
## 거점 A(동쪽 하역장 앞), B(배관 다리 밑 펌프 자리), C(서쪽 탱크 마당 앞).
## 점령전 봇은 0팀이 A부터, 1팀이 C부터 노린다. 판이 시작할 때 양 팀은 서로에게서 가장 먼 동쪽
## 끝(0팀)과 서쪽 끝(1팀)에 서므로, A를 동쪽에 두면 두 팀이 각자 가까운 거점부터 잡고 가운데에서 만난다.
const CENTER_NODES := [
	Vector3(22.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(-22.0, 0.0, 0.0),
]
const HALF_TO_CENTER := [[6, 2], [11, 2], [10, 1], [15, 0], [16, 0]]

@onready var _sun: DirectionalLight3D = $Sun


func _init() -> void:
	half_boxes = HALF_OBJECTS
	half_spawns = HALF_SPAWNS
	half_nodes = HALF_NODES
	half_edges = HALF_EDGES
	center_nodes = CENTER_NODES
	half_to_center = HALF_TO_CENTER


func _ready() -> void:
	var environment: Environment = ($WorldEnvironment as WorldEnvironment).environment
	# 해 질 녘. 지평선에 걸린 해의 방위로 조명을 돌리고 고도는 올린다.
	Dressing.use_sky(environment, SKY, SKY_SUN, SKY_ENERGY, _sun, SUN_ELEVATION)
	($Floor/Mesh as MeshInstance3D).material_override = Surfaces.material("plant_ground")
	build_arena(ARENA, BOUNDARY_HEIGHT, WALL)
	_add_racks()
	_add_tanks()
	RefineryDressing.add_ground_details(self, ARENA)
	RefineryDressing.add_backdrop(self, ARENA)
	play_ambience(AMBIENCE, AMBIENCE_VOLUME_DB)


## 배관 묶음: 총알과 수류탄을 막는 상자 충돌에 배관과 철골 모양을 입힌다.
## 동쪽 배관 길은 180도 돌린 짝을 함께 놓고, 가운데 배관 다리는 한 번만 놓는다.
func _add_racks() -> void:
	var side_center: Vector3 = SIDE_RACK[0]
	var side_size: Vector3 = SIDE_RACK[1]
	for center: Vector3 in [side_center, mirror(side_center)]:
		_add_solid(center, side_size, STEEL)
		RefineryDressing.add_pipe_rack(self, center, side_size, [-6.0, 0.0, 6.0])
	var middle: Vector3 = CENTER_RACK[0]
	var middle_size: Vector3 = CENTER_RACK[1]
	_add_solid(middle, middle_size, STEEL)
	RefineryDressing.add_pipe_rack(self, middle, middle_size, [-14.0, -7.0, 7.0, 14.0])


## 둥근 저장 탱크: 원기둥 충돌과 모양. 미니맵에는 바닥 넓이만큼의 사각형으로 보인다.
func _add_tanks() -> void:
	for tank: Array in HALF_TANKS:
		var base: Vector3 = tank[0]
		for at: Vector3 in [base, mirror(base)]:
			var radius: float = tank[1]
			var height: float = tank[2]
			var body := StaticBody3D.new()
			body.position = at + Vector3.UP * height * 0.5
			var shape := CylinderShape3D.new()
			shape.radius = radius
			shape.height = height
			var collision := CollisionShape3D.new()
			collision.shape = shape
			body.add_child(collision)
			add_child(body)
			var footprint := Vector3(radius * 2.0, height, radius * 2.0)
			layout_boxes.append([body.position, footprint, "tank"])
			Dressing.add_contact_shadow(self, body.position, footprint * Vector3(0.8, 1.0, 0.8))
			RefineryDressing.add_tank(self, at, radius, height)


## 모양 없는 상자 충돌(모양은 꾸밈이 따로 입힌다). 미니맵 배치에도 넣는다.
func _add_solid(center: Vector3, size: Vector3, kind: String) -> void:
	layout_boxes.append([center, size, kind])
	var body := StaticBody3D.new()
	body.position = center
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
