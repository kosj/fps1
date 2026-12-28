extends Node3D
## 봇 이동 그래프를 굽는다. 맵이 정한 지점(half_nodes, center_nodes)들 중 사람 폭으로 곧장 걸어갈 수 있는
## 쌍을 찾아 maps/<맵>/<맵>_nav.gd에 적는다. 배치나 지점을 고치면 다시 돌린다.
## 맵 스크립트에 HALF_NODES 상수가 있으면 그것만 사람이 정한 지점으로 보고, 계단 양 끝과 나머지 바닥은
## 저절로 채워(nav_fill.gd) POINTS와 CENTER(짝이 자기 자신인 가운데 선 위의 지점)로 적는다.
## 맵은 half_nodes = HALF_NODES + Nav.POINTS, center_nodes = CENTER_NODES + Nav.CENTER로 읽는다.
## 실행: godot --headless --fixed-fps 60 res://tests/smoke/nav_bake.tscn -- --map=depot

const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const MapProbe := preload("res://tests/smoke/map_probe.gd")
const NavFill := preload("res://tests/smoke/nav_fill.gd")
const Walker := preload("res://tests/smoke/map_walker.gd")
const LONGEST := 15.0
## 한 번에 놓는 다리 지점 사이의 거리(m).
const BRIDGE_GAP := 3.0
## 짝과 이만큼(m) 가까운 지점은 하나로 합쳐 가운데 선 위에 둔다.
const SELF_TWIN := 1.2
## 다른 지점을 거쳐 가도 이 배율보다 덜 돌아가면 그 연결은 뺀다(그래프를 가볍게).
const DETOUR := 1.14

var _map: Node3D
var _tick := 0
var _clear := {}
var _filler: NavFill
## 맵이 정한 지점과 저절로 채운 지점: [절반, 가운데].
var _own: Array = [[], []]
var _extra: Array = [[], []]


func _ready() -> void:
	var map_name := str(LaunchArgs.parse().get("map", "depot"))
	_map = (load(Catalog.path(map_name)) as PackedScene).instantiate()
	add_child(_map)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _tick != 3:
		return
	var probe := MapProbe.new(_map)
	var table := (_map.get_script() as Script).get_script_constant_map()
	if (_map.get_script() as Script).source_code.contains("Nav.POINTS"):
		_own = [table["HALF_NODES"], table["CENTER_NODES"]]
		_filler = NavFill.new(probe)
		_fill()
	var kept := _link(probe)
	for round_index in 8:
		if _filler == null or not _bridge(kept):
			break
		kept = _link(probe)
	var walker := Walker.new(self)
	for round_index in 6:
		if not _drop_stuck(walker, kept):
			break
		kept = _link(probe)
		if _filler != null and _bridge(kept):
			kept = _link(probe)
	walker.free_body()
	var points: Array = _map.call("nav_points")
	var reached := {}
	for pair: Array in kept:
		reached[pair[0]] = true
		reached[pair[1]] = true
	for index in points.size():
		if not reached.has(index):
			printerr("NAV BAKE nothing reaches point %d at %s" % [index, points[index]])
	_save(kept)
	print("nav bake: %d points, %d links" % [points.size(), kept.size()])
	get_tree().quit()


## 계단 양 끝과 빈 바닥을 채운다.
func _fill() -> void:
	var ends: Array = []
	for ramp: Array in _map.get("half_ramps"):
		var run := ((ramp[1] - ramp[0]) as Vector3) * Vector3(1.0, 0.0, 1.0)
		ends.append(ramp[0] - run.normalized() * 0.7)
		ends.append(ramp[1] + run.normalized() * 0.7)
	_put(ends)
	var starts: Array = _map.call("nav_points").duplicate()
	for index in int(_map.call("spawn_count")):
		starts.append((_map.call("spawn_point", index) as Transform3D).origin)
	_filler.flood(starts)
	_put(_filler.fill(_map.call("nav_points"), Callable(_map, "mirror")))


## 이어지지 않았거나 멀리 도는 이웃 사이에 지점을 놓는다. 한 번에 서로 떨어진 것만 놓고, 놓았으면 true.
func _bridge(kept: Array) -> bool:
	var points: Array = _map.call("nav_points")
	var graph := AStar3D.new()
	for index in points.size():
		graph.add_point(index, points[index])
	for pair: Array in kept:
		graph.connect_points(pair[0], pair[1])
	var found: Array = []
	for at: Vector3 in _filler.bridges(points, graph):
		var half: Vector3 = at if at.z >= 0.0 else _map.call("mirror", at)
		var near := func(other: Vector3) -> bool: return other.distance_to(half) < BRIDGE_GAP
		var same := func(other: Vector3) -> bool: return other.distance_to(half) < 0.6
		if not found.any(near) and not points.any(same):
			found.append(half)
	_put(found)
	return not found.is_empty()


## 새 지점을 맵에 더한다. 짝과 거의 겹치는 것은 가운데 지점 하나로 만든다.
func _put(found: Array) -> void:
	for at: Vector3 in found:
		var twin: Vector3 = _map.call("mirror", at)
		if at.distance_to(twin) < SELF_TWIN:
			_extra[1].append((at + twin) * 0.5)
		else:
			_extra[0].append(at)
	_map.set("half_nodes", _own[0] + _extra[0])
	_map.set("center_nodes", _own[1] + _extra[1])


## 곧장 걸어갈 수 있는 지점 쌍들. 다른 지점을 거쳐 가도 별로 안 도는 쌍은 뺀다.
func _link(probe: MapProbe) -> Array:
	var points: Array = _map.call("nav_points")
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
	return kept


## 고른 연결을 실제 플레이어 몸으로 달려 보고, 막히는 것(비탈 옆면에 걸리는 길 따위)은 없는 셈 친다.
## 뺀 것이 있으면 true.
func _drop_stuck(walker: Walker, kept: Array) -> bool:
	var points: Array = _map.call("nav_points")
	var stuck := false
	for pair: Array in kept:
		var a: Vector3 = points[pair[0]]
		var b: Vector3 = points[pair[1]]
		if walker.run(a, b) == Vector3.INF and walker.run(b, a) == Vector3.INF:
			continue
		stuck = true
		for ends: Array in [[a, b], [_map.call("mirror", a), _map.call("mirror", b)]]:
			for key: Array in _clear.keys():
				if key[0].distance_to(ends[0]) + key[1].distance_to(ends[1]) < 0.1 \
						or key[1].distance_to(ends[0]) + key[0].distance_to(ends[1]) < 0.1:
					_clear[key] = false
	return stuck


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


## 지점을 보태며 몇 번 다시 잇기 때문에, 한 번 잰 쌍은 기억한다.
func _both_ways(probe: MapProbe, a: Vector3, b: Vector3) -> bool:
	if not _clear.has([a, b]):
		_clear[[a, b]] = probe.walk_clear(a, b) and probe.walk_clear(b, a)
	return _clear[[a, b]]


static func _length(route: PackedVector3Array) -> float:
	var total := 0.0
	for index in range(1, route.size()):
		total += route[index - 1].distance_to(route[index])
	return total


func _save(pairs: Array) -> void:
	var rows := pairs.map(func(pair: Array) -> String: return "[%d, %d]" % pair)
	var folder: String = _map.scene_file_path.get_base_dir()
	var text := "extends RefCounted\n"
	text += "## tests/smoke/nav_bake가 만든 파일. 손으로 고치지 않는다.\n"
	text += "## 이동 그래프의 연결(지점 번호 쌍). 지점은 맵 스크립트의 HALF_NODES와 CENTER_NODES다.\n\n"
	if _filler != null:
		text += "## 저절로 채운 지점: HALF_NODES 뒤에 잇는 절반의 것과, CENTER_NODES 뒤에 잇는 것.\n"
		for index in 2:
			text += "const %s := [\n" % ["POINTS", "CENTER"][index]
			for at: Vector3 in _extra[index]:
				text += "\tVector3(%.2f, %.2f, %.2f),\n" % [at.x, at.y, at.z]
			text += "]\n"
	text += "const LINKS := [\n"
	for start in range(0, rows.size(), 8):
		text += "\t" + ", ".join(PackedStringArray(rows.slice(start, start + 8))) + ",\n"
	text += "]\n"
	var path := "%s/%s_nav.gd" % [folder, folder.get_file()]
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
	print("wrote ", path)
