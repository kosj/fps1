extends "res://game/bots/bot_director.gd"
## 봇 감독이 한 일을 세는 자(tick_cost.gd가 진짜 감독 대신 끼운다). 하는 일은 진짜와 같다.
## 시간은 컴퓨터가 바쁘면 흔들리므로, 검사는 세어지는 것(광선, 길찾기, 판단)으로 한다.

## 이번 틱에 한 일: 광선, 길찾기(와 그 광선), 판단.
var rays := 0
var paths := 0
var path_rays := 0
var brains := 0
var hands := 0
## 부분 이름 -> 부를 때마다 걸린 시간(마이크로초).
var spent := {}


func clear(from: Vector3, to: Vector3) -> bool:
	rays += 1
	return super(from, to)


func start_tick() -> void:
	rays = 0
	paths = 0
	path_rays = 0
	brains = 0
	hands = 0


func use_map(map: Node3D) -> void:
	super(map)
	navigator = MeteredGraph.new(map.call("nav_graph"), map.get_world_3d())
	navigator.meter = self
	for id: int in _views:
		_views[id].navigator = navigator


func tick(peers: Dictionary[int, Participant], rules, grenades, streaks, delta: float) -> void:
	var from := Time.get_ticks_usec()
	super(peers, rules, grenades, streaks, delta)
	add("tick", from)


func command(peers: Dictionary[int, Participant], id: int, rules, delta: float) -> InputCmd:
	var from := Time.get_ticks_usec()
	var cmd := super(peers, id, rules, delta)
	add("command", from)
	return cmd


func _decide(peers: Dictionary[int, Participant], id: int, rules, delta: float) -> InputCmd:
	var from := Time.get_ticks_usec()
	var cmd := super(peers, id, rules, delta)
	brains += 1
	add("brain", from)
	return cmd


func _follow(peers: Dictionary[int, Participant], id: int, rules, delta: float) -> InputCmd:
	var from := Time.get_ticks_usec()
	var cmd := super(peers, id, rules, delta)
	hands += 1
	add("hand", from)
	return cmd


func _look_around(peers: Dictionary[int, Participant], id: int) -> void:
	var from := Time.get_ticks_usec()
	super(peers, id)
	add("look", from)


func add(part: String, from: int) -> void:
	if not spent.has(part):
		spent[part] = PackedInt32Array()
	spent[part].append(Time.get_ticks_usec() - from)


class MeteredGraph:
	extends "res://game/bots/nav_graph.gd"
	var meter: RefCounted

	func path(from: Vector3, to: Vector3, who: int = 0, quiet := false) -> Array:
		var started := Time.get_ticks_usec()
		var route := super(from, to, who, quiet)
		meter.paths += 1
		meter.add("path", started)
		return route

	func _ray(from: Vector3, to: Vector3) -> Dictionary:
		meter.path_rays += 1
		return super(from, to)
