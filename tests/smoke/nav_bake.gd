extends Node3D
## 봇 이동 그래프를 굽는다. 맵이 정한 지점(half_nodes, center_nodes)들 중 사람 폭으로 곧장 걸어갈 수 있는
## 쌍을 찾아 maps/<맵>/<맵>_nav.gd에 적는다. 배치나 지점을 고치면 다시 돌린다.
## 맵 스크립트에 HALF_NODES 상수가 있으면 그것만 사람이 정한 지점으로 보고, 계단 양 끝과 나머지 바닥은
## 저절로 채워(nav_fill.gd) POINTS로 적는다. 맵은 half_nodes = HALF_NODES + Nav.POINTS로 읽는다.
## 실행: godot --headless --fixed-fps 60 res://tests/smoke/nav_bake.tscn -- --map=depot

const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const MapProbe := preload("res://tests/smoke/map_probe.gd")
const NavFill := preload("res://tests/smoke/nav_fill.gd")
const LONGEST := 15.0
## 다른 지점을 거쳐 가도 이 배율보다 덜 돌아가면 그 연결은 뺀다(그래프를 가볍게).
const DETOUR := 1.14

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
	var probe := MapProbe.new(_map)
	var own: Variant = (_map.get_script() as Script).get_script_constant_map().get("HALF_NODES")
	var filler: NavFill = null
	var extra: Array = []
	if (_map.get_script() as Script).source_code.contains("Nav.POINTS"):
		filler = NavFill.new(probe)
		extra = _fill(filler, own)
	var kept := _link(probe)
	for round_index in 8:
		var bridges := _bridges(filler, kept)
		if bridges.is_empty():
			break
		extra.append_array(bridges)
		_map.set("half_nodes", own + extra)
		kept = _link(probe)
	var points: Array = _map.call("nav_points")
	_save(kept, extra)
	print("nav bake: %d points, %d links" % [points.size(), kept.size()])
	get_tree().quit()


## 계단 양 끝과 빈 바닥을 채운 지점들. 맵의 half_nodes도 함께 바꾼다.
func _fill(filler: NavFill, own: Array) -> Array:
	var extra: Array = []
	for ramp: Array in _map.get("half_ramps"):
		var run := ((ramp[1] - ramp[0]) as Vector3) * Vector3(1.0, 0.0, 1.0)
		extra.append(ramp[0] - run.normalized() * 0.7)
		extra.append(ramp[1] + run.normalized() * 0.7)
	_map.set("half_nodes", own + extra)
	var starts: Array = _map.call("nav_points").duplicate()
	for index in int(_map.call("spawn_count")):
		starts.append((_map.call("spawn_point", index) as Transform3D).origin)
	filler.flood(starts)
	extra.append_array(filler.fill(_map.call("nav_points"), Callable(_map, "mirror")))
	_map.set("half_nodes", own + extra)
	return extra


## 이어지지 않은 무리가 있으면 그 사이에 놓을 절반의 지점들.
func _bridges(filler: NavFill, kept: Array) -> Array:
	var points: Array = _map.call("nav_points")
	var graph := AStar3D.new()
	for index in points.size():
		graph.add_point(index, points[index])
	for pair: Array in kept:
		graph.connect_points(pair[0], pair[1])
	var groups := PackedInt32Array()
	groups.resize(points.size())
	groups.fill(-1)
	var count := 0
	for start in points.size():
		if groups[start] >= 0:
			continue
		var queue := [start]
		groups[start] = count
		while not queue.is_empty():
			for next in graph.get_point_connections(queue.pop_back()):
				if groups[next] < 0:
					groups[next] = count
					queue.append(next)
		count += 1
	if count == 1 or filler == null:
		return []
	var found: Array = []
	for at: Vector3 in filler.bridges(points, groups):
		var half: Vector3 = at if at.z >= 0.0 else _map.call("mirror", at)
		var near := func(other: Vector3) -> bool: return other.distance_to(half) < 0.6
		if not found.any(near) and not points.any(near):
			found.append(half)
	return found


## 곧장 걸어갈 수 있는 지점 쌍들. 다른 지점을 거쳐 가도 별로 안 도는 쌍은 뺀다.
func _link(probe: MapProbe) -> Array:
	var points: Array = _map.call("nav_points")
	var last := points.size() - 1
	var twins := _twins(points)
	var pairs: Array = []
	for a in points.size():
		for b in range(a + 1, points.size()):
			var length := (points[a] as Vector3).distance_to(points[b])
			# 상대편 짝도 함께 확인하므로 한쪽만 본다.
			var other := Vector2i(mini(twins[a], twins[b]), maxi(twins[a], twins[b]))
			if length > LONGEST or [other.x, other.y] < [a, b]:
				continue
			if _both_ways(probe, points[a], points[b]):
				pairs.append([length, a, b])
				if other != Vector2i(a, b):
					pairs.append([length, other.x, other.y])
	pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var graph := AStar3D.new()
	for index in points.size():
		graph.add_point(index, points[index])
	var kept: Array = []
	for pair: Array in pairs:
		var around := graph.get_point_path(pair[1], pair[2])
		if not around.is_empty() and _length(around) <= float(pair[0]) * DETOUR:
			continue
		graph.connect_points(pair[1], pair[2])
		kept.append([pair[1], pair[2]])
	for index in last + 1:
		if graph.get_point_connections(index).is_empty():
			printerr("NAV BAKE nothing reaches point %d at %s" % [index, points[index]])
	return kept


## 지점마다 상대편 짝의 번호. 가운데 지점의 짝은 가운데 지점이거나 자기 자신이다.
func _twins(points: Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	for at: Vector3 in points:
		var twin: Vector3 = _map.call("mirror", at)
		var best := 0
		for index in points.size():
			if twin.distance_to(points[index]) < twin.distance_to(points[best]):
				best = index
		if twin.distance_to(points[best]) > 0.05:
			printerr("NAV BAKE the point at %s has no twin" % at)
		found.append(best)
	return found


static func _both_ways(probe: MapProbe, a: Vector3, b: Vector3) -> bool:
	return probe.walk_clear(a, b) and probe.walk_clear(b, a)


static func _length(route: PackedVector3Array) -> float:
	var total := 0.0
	for index in range(1, route.size()):
		total += route[index - 1].distance_to(route[index])
	return total


func _save(pairs: Array, extra: Array) -> void:
	var rows := pairs.map(func(pair: Array) -> String: return "[%d, %d]" % pair)
	var folder: String = _map.scene_file_path.get_base_dir()
	var text := "extends RefCounted\n"
	text += "## tests/smoke/nav_bake가 만든 파일. 손으로 고치지 않는다.\n"
	text += "## 이동 그래프의 연결(지점 번호 쌍). 지점은 맵 스크립트의 HALF_NODES와 CENTER_NODES다.\n\n"
	if not extra.is_empty():
		text += "## 빈 바닥에 저절로 채운 절반의 지점(HALF_NODES 뒤에 잇는다).\nconst POINTS := [\n"
		for at: Vector3 in extra:
			text += "\tVector3(%.2f, %.2f, %.2f),\n" % [at.x, at.y, at.z]
		text += "]\n"
	text += "const LINKS := [\n"
	for start in range(0, rows.size(), 8):
		text += "\t" + ", ".join(PackedStringArray(rows.slice(start, start + 8))) + ",\n"
	text += "]\n"
	var path := "%s/%s_nav.gd" % [folder, folder.get_file()]
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
	print("wrote ", path)
