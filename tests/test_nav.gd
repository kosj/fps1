extends RefCounted

const NavGraph := preload("res://game/bots/nav_graph.gd")
const BotLegs := preload("res://game/bots/bot_legs.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const ArenaBase := preload("res://maps/arena_base.gd")
const Catalog := preload("res://maps/catalog.gd")
const Walls := preload("res://maps/arena_walls.gd")
const Hardpoint := preload("res://game/match/hardpoint.gd")
## ㄷ자 길: 0 -(동쪽)- 1 -(북쪽)- 2. 0과 2 사이에는 벽이 있다고 가정한다.
const GRAPH := {
	"points": [Vector3(0.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0), Vector3(10.0, 0.0, -10.0)],
	"edges": [[0, 1], [1, 2]],
}


func test_path_follows_edges_and_ends_at_goal() -> String:
	var graph := NavGraph.new(GRAPH)
	var goal := Vector3(11.0, 0.0, -11.0)
	var route: Array = graph.path(Vector3(-1.0, 0.0, 0.0), goal)
	var wanted := [GRAPH["points"][0], GRAPH["points"][1], GRAPH["points"][2], goal]
	if route != wanted:
		return "expected the route to pass every node, got %s" % [route]
	return ""


## 맵이 고른 옆길은 조금 돌아가더라도 몇몇 취향이 지나고, 나머지는 곧은 길로 간다.
func test_some_routes_take_the_byway() -> String:
	var points := [Vector3.ZERO, Vector3(10.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0),
		Vector3(10.0, 0.0, 7.0)]
	var edges := [[0, 1], [1, 2], [0, 3], [3, 2]]
	var plain := NavGraph.new({"points": points, "edges": edges})
	var drawn := NavGraph.new({"points": points, "edges": edges, "byways": [3]})
	var before := 0
	var after := 0
	for who in 40:
		before += int(points[3] in plain.path(Vector3.ZERO, points[2], who))
		after += int(points[3] in drawn.path(Vector3.ZERO, points[2], who))
	if after <= before + 4 or after >= 36:
		return "the byway was taken %d times, without the mark %d times" % [after, before]
	return ""


## 옆길로 적은 구역마다 양쪽 진영에 지점이 있어야 봇이 간다(이름을 잘못 적으면 아무 일도 없다).
func test_every_byway_of_a_map_has_points() -> String:
	for entry: Array in Catalog.MAPS:
		var map: Node = load(entry[2]).instantiate()
		var graph: Dictionary = map.call("nav_graph")
		var found := {}
		for index: int in graph["byways"]:
			found[map.call("callout_at", graph["points"][index])] = true
		var missing: Array = (map.call("_byway_names") as Array).filter(
			func(place: String) -> bool: return not found.has(place))
		map.free()
		if not missing.is_empty():
			return "%s has no points in %s" % [entry[0], missing]
	return ""


## 산탄총은 조금 돌아가더라도 멀리서 보이지 않는 길로 간다.
func test_quiet_routes_avoid_the_open() -> String:
	var graph := NavGraph.new({
		"points": [Vector3.ZERO, Vector3(10.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0),
			Vector3(10.0, 0.0, 6.0)],
		"edges": [[0, 1], [1, 2], [0, 3], [3, 2]],
	})
	var goal := Vector3(20.0, 0.0, 0.0)
	var open_yard := Vector3(10.0, 0.0, 0.0)
	if not graph.path(Vector3.ZERO, goal, 0, true).has(goal):
		return "before the map is known the quiet route is just a route"
	graph.hush(PackedFloat32Array([1.0, 30.0, 1.0, 2.0]))
	for who in 12:
		if graph.path(Vector3.ZERO, goal, who, true).has(open_yard):
			return "bot %d took the shotgun through the open yard" % who
	return ""


func test_path_skips_a_node_already_passed() -> String:
	var graph := NavGraph.new(GRAPH)
	# 0번 지점을 지나 1번 쪽으로 3 m 간 상태. 0번으로 되돌아가면 안 된다.
	var route: Array = graph.path(Vector3(3.0, 0.0, 0.0), Vector3(10.0, 0.0, -10.0))
	if route.is_empty() or route[0] != GRAPH["points"][1]:
		return "route should start at the next node, got %s" % [route]
	return ""


func test_bot_walks_the_route_instead_of_a_straight_line() -> String:
	var legs := BotLegs.new()
	var view := BotView.new()
	view.navigator = NavGraph.new(GRAPH)
	view.velocity = Vector3(5.0, 0.0, 0.0)
	legs.go(InputCmd.new(), view, GRAPH["points"][2], 0.0, true)
	# 목적지는 북동쪽이지만 길은 먼저 동쪽(+x)으로 난다.
	if legs.heading.distance_to(Vector3.RIGHT) > 0.05:
		return "bot should first head east along the graph, heading was %s" % legs.heading
	return ""


## 뛰어내리는 길은 한쪽으로만 간다: 위에서는 곧장 내려오고, 아래에서는 계단으로 돌아 올라간다.
func test_drops_are_one_way() -> String:
	var above := Vector3(0.0, 3.0, 0.0)
	var below := Vector3(2.0, 0.0, 0.0)
	var stairs := Vector3(10.0, 0.0, 0.0)
	var graph := NavGraph.new({
		"points": [above, below, stairs], "edges": [[0, 2], [1, 2]], "drops": [[0, 1]],
	})
	if graph.path(above, below) != [above, below, below]:
		return "a bot on the deck should jump straight down, got %s" % [graph.path(above, below)]
	if graph.path(below, above) != [below, stairs, above, above]:
		return "from below a bot should take the stairs, got %s" % [graph.path(below, above)]
	return ""


## 다리 아래에 있는 사람에게 가장 가까운 지점은 머리 위의 다리가 아니라 같은 바닥의 지점이다.
func test_nearest_point_prefers_the_same_floor() -> String:
	var graph := NavGraph.new({
		"points": [Vector3(0.0, 3.2, 0.0), Vector3(6.0, 0.0, 0.0)], "edges": [],
	})
	if graph.nearest(Vector3.ZERO, 1) != [1]:
		return "a player under the bridge should start from the ground point"
	return ""


## 맵마다 두 팀의 조건이 같다: 스폰, 거점, 이동 지점이 모두 상대편 짝(돌리거나 비춘 것)을 가진다.
func test_every_map_is_fair_and_has_material_for_every_mode() -> String:
	for map_name: String in Catalog.names():
		var arena: Node3D = (load(Catalog.path(map_name)) as PackedScene).instantiate()
		var problem := _zone_problem(arena)
		if problem.is_empty():
			problem = _spawn_problem(arena)
		arena.free()
		if not problem.is_empty():
			return "%s: %s" % [map_name, problem]
	return ""


static func _zone_problem(arena: Node3D) -> String:
	var zones: Array = arena.capture_zones()
	for index in 3:
		if not (zones[index][1] as Vector3).is_equal_approx(arena.mirror(zones[2 - index][1])):
			return "flag %d has no twin, zones are %s" % [index, zones]
	if (zones[0][1] as Vector3).z < 4.0:
		return "A should sit on the first team's side, it is at %s" % zones[0][1]
	var hills: Array = arena.hill_zones()
	var centers: Array = hills.map(func(hill: Array) -> Vector3: return hill[1])
	if hills.size() < 5:
		return "hardpoint should have five hills, has %d" % hills.size()
	for center: Vector3 in centers:
		var turned: Vector3 = arena.mirror(center)
		if not centers.any(func(at: Vector3) -> bool: return at.is_equal_approx(turned)):
			return "hill at %s has no twin on the other side" % center
		if arena.callout_at(center).is_empty():
			return "the hill at %s has no callout" % center
	return ""


static func _spawn_problem(arena: Node3D) -> String:
	var graph: Dictionary = arena.nav_graph()
	for link: Array in graph["edges"]:
		if maxi(link[0], link[1]) >= graph["points"].size():
			return "bake the navigation links again, link %s has no point" % [link]
	for index in int(arena.spawn_count() / 2.0):
		var home: Transform3D = arena.spawn_point(index)
		var away: Transform3D = arena.spawn_point(index + arena.half_spawns.size())
		if not away.origin.is_equal_approx(arena.mirror(home.origin)):
			return "spawn %d is not mirrored" % index
		if not away.basis.z.is_equal_approx(arena.mirror(home.basis.z)):
			return "spawn %d and its twin should face matching ways" % index
		if arena.callout_at(home.origin).is_empty():
			return "spawn %d has no callout" % index
	return ""


## 다섯 자리가 있는 맵은 적힌 차례대로 모두 열고 처음으로 돌아온다.
func test_five_hills_open_in_order() -> String:
	var zones: Array = []
	for index in 5:
		zones.append([str(index + 1), Vector3(index * 10.0, 0.0, 0.0)])
	var hill := Hardpoint.new(zones)
	hill.turned = false
	var order: Array = []
	for step in 6:
		order.append(hill.next_zone_at(step))
	return "" if order == [0, 1, 2, 3, 4, 0] else "hills should open in order, got %s" % [order]


## 맵마다 다섯 하드포인트를 다 여는 데 4분이 안 걸리고, 뒤집힌 판은 상대 쪽 자리부터 같은 차례로 돈다.
func test_a_match_sees_every_hill_and_either_side_can_go_first() -> String:
	for map_name: String in Catalog.names():
		var arena: Node3D = (load(Catalog.path(map_name)) as PackedScene).instantiate()
		var hill := Hardpoint.new(arena.hill_zones())
		var tour := Hardpoint.START_DELAY + Hardpoint.HILL_TIME * hill.centers.size()
		var plain: Array = []
		var turned: Array = []
		for step in hill.centers.size():
			hill.turned = false
			plain.append(hill.centers[hill.next_zone_at(step)])
			hill.turned = true
			turned.append(arena.mirror(hill.centers[hill.next_zone_at(step)]))
		arena.free()
		if tour > 240.0:
			return "%s: a full tour of the hills takes %.0f s" % [map_name, tour]
		for step in plain.size():
			if not (plain[step] as Vector3).is_equal_approx(turned[step]):
				return "%s: hill %d has no matching hill in a turned match" % [map_name, step]
	return ""


## 문은 바닥부터, 창은 턱 위부터 뚫리고 나머지는 막혀 있다.
func test_walls_leave_the_openings_free() -> String:
	var boxes := Walls.wall("x", 5.0, 0.0, 10.0, Vector2(0.0, 4.0), "wall", [
		[2.0, 4.0, 0.0, 2.4], [6.0, 8.0, 1.0, 2.2],
	])
	var cases := [
		[Vector3(3.0, 1.0, 5.0), false, "inside the door"],
		[Vector3(3.0, 3.0, 5.0), true, "above the door"],
		[Vector3(7.0, 0.5, 5.0), true, "under the window"],
		[Vector3(7.0, 1.6, 5.0), false, "inside the window"],
		[Vector3(7.0, 3.0, 5.0), true, "above the window"],
		[Vector3(1.0, 1.0, 5.0), true, "beside the door"],
		[Vector3(9.9, 3.9, 5.0), true, "at the far end"],
	]
	for case: Array in cases:
		var spot: Vector3 = case[0]
		var solid := boxes.any(
			func(box: Array) -> bool:
				var offset: Vector3 = (spot - box[0]).abs() * 2.0
				var size: Vector3 = box[1]
				return offset.x <= size.x and offset.y <= size.y and offset.z <= size.z
		)
		if solid != case[1]:
			return "%s should be %s" % [case[2], "solid" if case[1] else "open"]
	return ""


## 판마다 맵이 차례로 바뀌고 마지막 다음은 처음으로 돌아온다.
func test_map_rotation_visits_every_map() -> String:
	var names := Catalog.names()
	var current: String = names[0]
	var seen := [current]
	for i in names.size():
		current = Catalog.next(current)
		seen.append(current)
	if seen.slice(0, names.size()) != names or current != names[0]:
		return "rotation should visit %s in order, got %s" % [names, seen]
	if names != ["depot", "compound", "outpost", "harbor", "refinery"]:
		return "catalog should rotate Depot, Compound, Outpost, Harbor, Refinery, got %s" % [names]
	return ""
