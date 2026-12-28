extends Node3D
## 봇 이동 그래프의 연결을 굽는다: 맵이 정한 지점(half_nodes, center_nodes)들 중 사람 폭으로 곧장
## 걸어갈 수 있는 쌍을 찾아 maps/<맵>/<맵>_nav.gd에 적는다. 배치나 지점을 고치면 다시 돌린다.
## 실행: godot --headless --fixed-fps 60 res://tests/smoke/nav_bake.tscn -- --map=depot

const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const MapProbe := preload("res://tests/smoke/map_probe.gd")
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
	var points: Array = _map.call("nav_points")
	var last := points.size() - 1
	var half: int = (_map.get("half_nodes") as Array).size()
	var shift: int = half + (_map.get("center_nodes") as Array).size()
	var pairs: Array = []
	for a in points.size():
		for b in range(a + 1, points.size()):
			var length := (points[a] as Vector3).distance_to(points[b])
			# 돌린 짝도 함께 확인하므로 한쪽만 본다.
			var other := _twin(a, b, half, shift)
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
		kept.append("[%d, %d]" % [pair[1], pair[2]])
	for index in last + 1:
		if graph.get_point_connections(index).is_empty():
			printerr("NAV BAKE nothing reaches point %d at %s" % [index, points[index]])
	_save(kept)
	print("nav bake: %d points, %d links" % [points.size(), kept.size()])
	get_tree().quit()


## 180도 돌린 짝의 지점 번호 쌍(작은 번호 먼저).
static func _twin(a: int, b: int, half: int, shift: int) -> Vector2i:
	var turned := [0, 0]
	for slot in 2:
		var index: int = [a, b][slot]
		if index < half:
			turned[slot] = index + shift
		elif index >= shift:
			turned[slot] = index - shift
		else:
			turned[slot] = half + shift - 1 - index
	return Vector2i(mini(turned[0], turned[1]), maxi(turned[0], turned[1]))


static func _both_ways(probe: MapProbe, a: Vector3, b: Vector3) -> bool:
	return probe.walk_clear(a, b) and probe.walk_clear(b, a)


static func _length(route: PackedVector3Array) -> float:
	var total := 0.0
	for index in range(1, route.size()):
		total += route[index - 1].distance_to(route[index])
	return total


func _save(rows: Array) -> void:
	var folder: String = _map.scene_file_path.get_base_dir()
	var text := "extends RefCounted\n"
	text += "## tests/smoke/nav_bake가 만든 파일. 손으로 고치지 않는다.\n"
	text += "## 이동 그래프의 연결(지점 번호 쌍). 지점은 맵 스크립트의 HALF_NODES와 CENTER_NODES다.\n\n"
	text += "const LINKS := [\n"
	for start in range(0, rows.size(), 8):
		text += "\t" + ", ".join(PackedStringArray(rows.slice(start, start + 8))) + ",\n"
	text += "]\n"
	var path := "%s/%s_nav.gd" % [folder, folder.get_file()]
	FileAccess.open(path, FileAccess.WRITE).store_string(text)
	print("wrote ", path)
