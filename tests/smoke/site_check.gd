extends RefCounted
## 폭탄전 자리 검사(map_check가 쓴다). 수비가 먼저 자리를 잡고, 공격이 고를 길과 숨어서 놓을 곳이 있는지 잰다:
## - 뒤쪽 스폰에서 걸어온 거리의 가운데 값이 지키는 팀 쪽이 LEAD만큼 짧다(너무 짧으면 뚫을 수 없다).
## - 자리에서 ENTRY m 밖의 서로 다른 방향 ENTRANCES곳에서 들어올 수 있다.
## - 낮고 높은 엄폐물이 있고, 원 안에 사방의 SHELTER만큼이 막힌 자리가 있다(그 뒤에서 놓는다).
## 맵이 대칭이라 0팀이 지키는 쪽만 본다.
## 먼 총의 길(long_lanes)도 잰다: 두 자리의 거리가 LANE 안이고, 서 있으면 서로 보이고, 앉으면 숨는다.

const Domination := preload("res://game/match/domination.gd")
const MapProbe := preload("res://tests/smoke/map_probe.gd")
const NavGraph := preload("res://game/bots/nav_graph.gd")
const LEAD := Vector2(10.0, 18.0)
const APART := 20.0
const ENTRY := 6.0
const ENTRANCES := 2
## 이만큼(도)보다 벌어진 방향이면 다른 길로 센다.
const SPREAD := 45.0
const SHELTER := 0.6
const SHELTER_REACH := 5.0
const FEELERS := 24
const LANE := Vector2(35.0, 45.0)
## 선 사람의 눈과 웅크린 사람의 머리 높이.
const EYE := 1.6
const LOW := 0.95
## 웅크려 놓는 사람의 가슴 높이.
const CHEST := 0.9

var failures := PackedStringArray()
var notes := PackedStringArray()

var _map: Node3D
var _probe: MapProbe
var _points: Array = []
var _edges: Array = []
var _graph := AStar3D.new()
var _finder: NavGraph


func _init(map: Node3D, probe: MapProbe, graph: Dictionary) -> void:
	_map = map
	_probe = probe
	_points = graph["points"]
	_edges = graph["edges"]
	_finder = NavGraph.new(graph, map.get_world_3d())
	for index in _points.size():
		_graph.add_point(index, _points[index])
	for edge: Array in _edges:
		_graph.connect_points(edge[0], edge[1])
	for drop: Array in graph["drops"]:
		_graph.connect_points(drop[0], drop[1], false)
	var sites: Array = map.get("bomb_sites")
	if sites.size() != 2:
		failures.append("needs two bomb sites, has %d" % sites.size())
		return
	var apart := (sites[0] as Vector3).distance_to(sites[1])
	if apart < APART:
		failures.append("the bomb sites are only %.0f m apart" % apart)
	for at: Vector3 in sites:
		_look_at(at)
	for lane: Array in map.get("long_lanes"):
		_look_down(lane[0], lane[1])


func _look_down(near: Vector3, far: Vector3) -> void:
	var length := near.distance_to(far)
	notes.append("long lane %s to %s: %.0f m" % [near, far, length])
	if length < LANE.x or length > LANE.y:
		failures.append("the long lane from %s is %.0f m" % [near, length])
	for at: Vector3 in [near, far]:
		if not _probe.fits(at) or not _has_floor(at):
			failures.append("nobody can stand at the lane post %s" % at)
	if not _probe.ray(near + Vector3.UP * EYE, far + Vector3.UP * EYE).is_empty():
		failures.append("the long lane from %s is blocked" % near)
	if _probe.ray(near + Vector3.UP * LOW, far + Vector3.UP * LOW).is_empty():
		failures.append("no cover at the lane posts of %s" % near)


func _look_at(at: Vector3) -> void:
	var defence := _median_route(0, at)
	var attack := _median_route(1, at)
	var lead := attack - defence
	var ways := _entrances(at)
	var cover := _probe.zone_cover(at, Domination.RADIUS)
	var shelter := _shelter(at)
	notes.append(("bomb site %s: attack %.0f m, defence %.0f m (lead %.0f), %d ways in, "
		+ "%d low and %d tall cover, best plant spot %.0f%% closed") % [
		at, attack, defence, lead, ways, cover.x, cover.y, shelter * 100.0])
	if lead < LEAD.x or lead > LEAD.y:
		failures.append("bomb site %s: the defenders are %.1f m closer, should be %.0f to %.0f" % [
			at, lead, LEAD.x, LEAD.y])
	if ways < ENTRANCES:
		failures.append("bomb site %s has %d ways in" % [at, ways])
	if cover.x < 1 or cover.y < 1:
		failures.append("bomb site %s needs low and tall cover, has %s" % [at, cover])
	if shelter < SHELTER:
		failures.append("bomb site %s has no plant spot behind cover (%.0f%%)" % [at, shelter * 100.0])


## 팀의 뒤쪽 스폰들에서 at까지 걷는 거리의 가운데 값. 라운드는 늘 뒤쪽 스폰에서 시작한다.
func _median_route(team: int, at: Vector3) -> float:
	var goals := _finder.nearest(at, 8).filter(func(index: int) -> bool:
		return _finder.walkable(at, _points[index]))
	var lengths: Array = []
	for index: int in _map.call("spawn_indices_for", team):
		if _map.call("spawn_is_front", index):
			continue
		var from: Vector3 = (_map.call("spawn_point", index) as Transform3D).origin
		var start := _near_point(from)
		var best := INF
		for goal: int in goals:
			var route := _graph.get_point_path(start, goal)
			var length := from.distance_to(_points[start]) + at.distance_to(_points[goal])
			for step in range(1, route.size()):
				length += route[step - 1].distance_to(route[step])
			best = minf(best, length)
		lengths.append(best)
	lengths.sort()
	var half := lengths.size() / 2
	return lengths[half] if lengths.size() % 2 == 1 else (lengths[half - 1] + lengths[half]) * 0.5


## at에서 곧장 걸어갈 수 있는 가장 가까운 지점.
func _near_point(at: Vector3) -> int:
	var near := _finder.nearest(at, 8)
	for index: int in near:
		if _finder.walkable(at, _points[index]):
			return index
	return near[0]


## 공격팀이 자리를 거치지 않고 닿을 수 있는, 자리 둘레의 서로 다른 방향의 수.
func _entrances(at: Vector3) -> int:
	var inside := {}
	for index in _points.size():
		var gap: Vector3 = _points[index] - at
		if Vector2(gap.x, gap.z).length() < ENTRY and absf(gap.y) < 2.0:
			inside[index] = true
	var links := {}
	for edge: Array in _edges:
		(links.get_or_add(int(edge[0]), []) as Array).append(int(edge[1]))
		(links.get_or_add(int(edge[1]), []) as Array).append(int(edge[0]))
	var far: Transform3D = _map.call("spawn_point", _map.call("spawn_indices_for", 1)[0])
	var start := _near_point(far.origin)
	var seen := {start: true}
	var queue: Array = [start]
	var doors: Array = []
	while not queue.is_empty():
		var here: int = queue.pop_back()
		for next: int in links.get(here, []):
			if inside.has(next):
				var way: Vector3 = _points[here] - at
				doors.append(rad_to_deg(atan2(way.x, way.z)))
			elif not seen.has(next):
				seen[next] = true
				queue.append(next)
	var ways: Array = []
	for door: float in doors:
		if not ways.any(func(way: float) -> bool: return absf(wrapf(door - way, -180.0, 180.0)) < SPREAD):
			ways.append(door)
	return ways.size()


## 원 안에서 가장 잘 가려진 자리가 사방의 몇 할에서 안 보이는지(SHELTER_REACH m 안의 벽이나 상자).
func _shelter(at: Vector3) -> float:
	var best := 0.0
	var reach := Domination.RADIUS - MapProbe.RADIUS
	var x := -reach
	while x <= reach:
		var z := -reach
		while z <= reach:
			var spot := at + Vector3(x, 0.0, z)
			if Vector2(x, z).length() <= reach and _probe.fits(spot) and _has_floor(spot):
				best = maxf(best, _closed(spot))
			z += MapProbe.CELL
		x += MapProbe.CELL
	return best


func _has_floor(at: Vector3) -> bool:
	return _probe.floors(at.x, at.z).any(func(y: float) -> bool: return absf(y - at.y) < 0.2)


func _closed(at: Vector3) -> float:
	var eye := at + Vector3.UP * CHEST
	var shut := 0
	for turn in FEELERS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * turn / FEELERS)
		shut += 0 if _probe.ray(eye, eye + way * SHELTER_REACH).is_empty() else 1
	return float(shut) / FEELERS
