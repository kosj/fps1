extends Node3D
## 맵의 트인 정도를 잰다: 양 팀 진영과 가운데 사이(4 <= |z| <= 22 m)의 바닥에 3 m 간격 점을 깔고,
## 45 m 안의 맞은편 점 쌍 중 눈높이(1.6 m)에서 서로 보이는 비율을 출력한다.
## 맵을 고칠 때 비교용(Depot 0.21, Compound 0.08, Outpost 0.17, Harbor 0.16, Refinery 0.17).
## 1 m 간격의 세로줄도 센다: 남쪽 벽에서 북쪽 벽까지 눈높이로 막힘없이 보이는 줄의 수(맵마다 0)와,
## LONG_RUN 이상 트인 줄의 수. 뒤의 것이 저격총이 설 자리다.
## 실행: godot --headless --fixed-fps 60 res://tests/shots/sightlines.tscn -- --map=outpost

const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const EYE := 1.6
const STEP := 3
const NEAR_Z := 4.0
const FAR_Z := 22.0
const MAX_DISTANCE := 45.0
const LONG_RUN := 40.0
const WALL_MARGIN := 1.0

var _map: Node3D
var _tick := 0


func _ready() -> void:
	var map_name := str(LaunchArgs.parse().get("map", "depot"))
	_map = (load(Catalog.path(map_name)) as PackedScene).instantiate()
	add_child(_map)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _tick != 3:
		return
	var space := get_world_3d().direct_space_state
	var home: Array = []
	var away: Array = []
	for x in range(-30, 31, STEP):
		for z in range(-40, 41, STEP):
			var spot := Vector3(x, EYE, z)
			if not _open_floor(space, spot):
				continue
			if z >= NEAR_Z and z <= FAR_Z:
				home.append(spot)
			elif z <= -NEAR_Z and z >= -FAR_Z:
				away.append(spot)
	var seen := 0
	var total := 0
	for a: Vector3 in home:
		for b: Vector3 in away:
			if a.distance_to(b) > MAX_DISTANCE:
				continue
			total += 1
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty():
				seen += 1
	var share := float(seen) / maxi(total, 1)
	print("sightlines %s: %d pairs, %.2f visible" % [_map.name, total, share])
	_print_columns(space)
	get_tree().quit()


func _print_columns(space: PhysicsDirectSpaceState3D) -> void:
	var arena: Vector2 = _map.get("arena_size")
	var south := arena.y / 2.0 - WALL_MARGIN
	var open := 0
	var long: Array[int] = []
	for x in range(ceili(-arena.x / 2.0) + 1, floori(arena.x / 2.0)):
		var run := _longest_run(space, x + 0.01, south)
		if run >= south * 2.0 - 0.1:
			open += 1
		if run >= LONG_RUN:
			long.append(x)
	print("sightlines %s: %d columns open from wall to wall" % [_map.name, open])
	var details := [_map.name, long.size(), LONG_RUN, long]
	print("sightlines %s: %d columns open for %.0f m, x = %s" % details)


## 이 세로줄에서 가장 길게 트인 거리. 막힌 자리의 뒷면에서 다시 시작한다.
func _longest_run(space: PhysicsDirectSpaceState3D, x: float, south: float) -> float:
	var end := Vector3(x, EYE, -south)
	var from := Vector3(x, EYE, south)
	var best := 0.0
	while from.z > end.z:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, end))
		var stop: float = end.z if hit.is_empty() else (hit["position"] as Vector3).z
		best = maxf(best, from.z - stop)
		if hit.is_empty():
			break
		from.z = stop - 0.1
		while from.z > end.z and _inside(space, from):
			from.z -= 0.1
	return best


## 맨바닥이고(구조물 위가 아니고) 눈높이가 구조물 속이 아닌 자리.
func _open_floor(space: PhysicsDirectSpaceState3D, spot: Vector3) -> bool:
	var below := Vector3(spot.x, -0.5, spot.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spot, below))
	if hit.is_empty() or (hit["position"] as Vector3).y > 0.05:
		return false
	return not _inside(space, spot)


func _inside(space: PhysicsDirectSpaceState3D, spot: Vector3) -> bool:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = spot
	return not space.intersect_point(query).is_empty()
