extends RefCounted
## 맵의 네모난 엄폐물에 꼭 맞는 트럭. 충돌은 맵의 상자 그대로이고 겉모습만 놓는다. 한 대는 모델 셋이다: 차체, 천 덮개,
## 바퀴(tools/asset_pipeline/truck_models.py). 시트가 서로 달라 파일이 나뉘어 있고, 그리는 일은 prop_field.gd가 한다.

const Field := preload("res://game/world/prop_field.gd")
## 모델이 있는 상자의 크기(폭, 높이, 길이).
const SIZES := [Vector3(2.4, 2.6, 5.4), Vector3(2.2, 2.5, 4.0), Vector3(2.0, 2.5, 3.4)]


## 바닥 가운데 at에 트럭을 세운다. yaw 0이면 앞이 +z를 본다(도). paint는 차체, cover는 천 덮개의 색.
static func truck(map: Node3D, at: Vector3, yaw: float, size: Vector3, colors: Array) -> void:
	var field := Field.of(map)
	for part: Array in parts(at, yaw, size, colors):
		field.call("add", part[0], part[1], part[2])


## 트럭 한 대의 [모델 이름, 자리, 칠 색] 셋.
static func parts(at: Vector3, yaw: float, size: Vector3, colors: Array) -> Array:
	var name := "%d_%d_%d" % [
		roundi(size.x * 100.0), roundi(size.y * 100.0), roundi(size.z * 100.0)
	]
	var place := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)
	return [
		["cover/truck_" + name, place, colors[0]],
		["yard/truck_cover_" + name, place, colors[1]],
		["truck_wheels_" + name, place, Color.WHITE],
	]


## 트럭 목록 [[자리, 각도, 크기, 차체 색, 덮개 색], ...]을 짝까지 세운다.
static func park(map: Node3D, trucks: Array) -> void:
	for item: Array in trucks:
		var colors := [item[3], item[4]]
		truck(map, item[0], item[1], item[2], colors)
		truck(map, map.call("mirror", item[0]), map.call("twin_yaw", item[1]), item[2], colors)
