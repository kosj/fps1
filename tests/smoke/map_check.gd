extends Node3D
## 맵 검사. 눈으로 확인할 수 없는 배치 실수를 물리 광선과 실제 플레이어 몸(player.gd)으로 찾아낸다.
## - 이동 그래프의 모든 연결과 계단을 실제 플레이어가 양쪽으로 달려서 지나갈 수 있는지
## - 스폰, 이동 지점, 거점이 바닥 위에 있고 구조물 속이 아닌지, 양 팀 진영이 그래프로 이어져 있는지
## - 어느 스폰에서도 상대 스폰이 보이지 않고, 상대 쪽 바닥과 우리 앞마당에서 거의 안 보이는지
## - 앞쪽 스폰 무리가 서로 다른 옆길에 둘 이상 있고, 진영을 겨누는 적에게서 떨어져 있는지
## - 남북으로 끝까지 트인 시야가 적은지, 거점과 하드포인트 자리마다 낮은 엄폐물과 높은 엄폐물이 있는지
## - 폭탄전 자리를 수비팀이 알맞게 먼저 닿고, 들어오는 길이 둘 이상이고, 숨어서 놓을 곳이 있는지(site_check.gd)
## - 높은 자리마다 올라가는 길이 둘 이상인지, 닿으면 안 되는 지붕이나 경기장 밖으로 나갈 수 없는지
## - 소품과 자국이 벽과 바닥에 붙어 있는지(뜨거나 묻히지 않았는지)
## - 맵 밖으로 떨어지면 쓰러지고 다시 태어나는지(진짜 경기 장면에서 확인)
## 실행: godot --headless --fixed-fps 60 res://tests/smoke/map_check.tscn [-- --map=compound]
##   --dump=<파일>: 배치를 JSON으로 저장한다(tools/telemetry/plan.py가 평면도를 그린다).
##   --only=dump: 저장만, --only=layout: 배치를 고치는 동안 빠르게(사람을 달려 보는 것과 진짜 경기는 뺀다).

const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const NavGraph := preload("res://game/bots/nav_graph.gd")
const MapProbe := preload("res://tests/smoke/map_probe.gd")
const DecorCheck := preload("res://tests/smoke/decor_check.gd")
const SiteCheck := preload("res://tests/smoke/site_check.gd")
const Walker := preload("res://tests/smoke/map_walker.gd")
const Domination := preload("res://game/match/domination.gd")
const Turned := preload("res://maps/turned.gd")
const MatchScene := preload("res://game/main.tscn")
const WorldLight := preload("res://game/world/world_light.gd")
const MIN_SPAWNS := 8
const SPAWN_SPACING := 2.0
## 스폰이 상대 쪽 바닥에서 보여도 되는 비율.
const MAX_EXPOSURE := 0.08
## 앞마당(가운데 선에서 8 m ~ 진영 앞)에 들어온 적에게는 이만큼까지 보여도 된다. 앞쪽 스폰은 마당 옆이라
## 조금 더 보인다.
const MAX_YARD_EXPOSURE := 0.12
const MAX_FRONT_EXPOSURE := 0.25
## 스폰이 있어야 하는 깊이(가운데 선에서 m): 뒤쪽과 앞쪽.
const BASE_DEPTH := 20.0
const FRONT_DEPTH := 14.0
## 앞쪽 스폰 무리의 최소 수, 한 무리의 최소 자리 수, 무리 사이의 최소 거리(m).
const MIN_FRONTS := 2
const MIN_FRONT_SPAWNS := 3
const FRONT_SPREAD := 12.0
## 남쪽 벽에서 북쪽 벽까지 트인 세로줄(1 m 간격)의 상한.
const MAX_COLUMNS := 6
## 걸어 올라갈 수 있는 높은 바닥(2 m 이상)의 최소 넓이(m2)와, 그 자리로 오르는 계단의 최소 수.
const RAISED := 2.0
const MIN_RAISED_AREA := 40.0
const MIN_RAMPS := 4
## 진짜 경기를 띄우고 자리잡기까지, 떨어뜨린 뒤 쓰러지기까지, 다시 태어나기까지 기다리는 틱 수.
const MATCH_WARMUP := 30
## 시험 경기가 이 시간(실제 ms) 안에 사람을 내보내지 않으면 멈춘 것으로 본다.
const LOAD_LIMIT := 240000
const FALL_TIME := 90
const RESPAWN_TIME := 900

var _map: Node3D
var _map_name := "depot"
var _match: Node
var _fell_at := -1
var _probe: MapProbe
var _tick := 0
var _failures := PackedStringArray()
var _notes := PackedStringArray()


func _ready() -> void:
	_map_name = str(LaunchArgs.parse().get("map", _map_name))
	_map = (load(Catalog.path(_map_name)) as PackedScene).instantiate()
	add_child(_map)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _match != null:
		_check_fall()
	elif _tick == 3:
		_check_layout()
		if LaunchArgs.parse().has("only"):
			_report()
		else:
			_start_match()


func _check_layout() -> void:
	_probe = MapProbe.new(_map)
	var graph: Dictionary = _map.call("nav_graph")
	var only := str(LaunchArgs.parse().get("only", ""))
	if LaunchArgs.parse().has("dump"):
		_dump(str(LaunchArgs.parse()["dump"]), graph)
	if only == "dump":
		return
	_check_places(graph)
	_check_spawns()
	_check_sight()
	_check_zones()
	var sites := SiteCheck.new(_map, _probe, graph)
	_failures.append_array(sites.failures)
	_notes.append_array(sites.notes)
	_check_heights()
	_check_two_ways_up(graph)
	for line in DecorCheck.problems(_map):
		_fail("decor: " + line)
	if only != "layout":
		_check_routes(graph)
		_check_light()
	_notes.append("%d nav points, %d links" % [graph["points"].size(), graph["edges"].size()])


## 구조물이나 해를 옮기고 빛을 다시 굽지 않으면 맵이 조용히 밋밋해진다.
func _check_light() -> void:
	var path := WorldLight.volume_path(Catalog.path(_map_name))
	if not ResourceLoader.exists(path):
		_fail("%s is missing" % path)
		return
	var image := (load(path) as Texture2D).get_image()
	image.convert(Image.FORMAT_RGBA8)
	var sun := _map.get_node("Sun") as Node3D
	var key := WorldLight.layout_hash(_map.get("layout_boxes"), sun.global_basis.z)
	if not WorldLight.is_current(image, _map.get("arena_size"), key):
		_fail("%s is out of date, run tools/lighting/bake_light.tscn" % path)


## 같은 맵으로 진짜 경기를 띄운다(혼자, 봇 하나).
func _start_match() -> void:
	remove_child(_map)
	_match = MatchScene.instantiate()
	add_child(_match)
	if _match.call("menu") != null:
		_match.call("menu").start_requested.emit(
			"bots", {"map": _map_name, "mode": "tdm", "bots": 1}
		)
	_tick = 0


## 맵 밖으로 떨어진 사람이 쓰러지고, 자기 진영에서 다시 태어나는지 본다.
func _check_fall() -> void:
	var player: Node3D = _match.call("local_player")
	# 맵을 뒤에서 읽는 동안에는 아직 사람이 없다. 나온 때부터 센다.
	if player == null:
		_tick = 0
		if Time.get_ticks_msec() > LOAD_LIMIT:
			_fail("the test match never gave us a player")
			_report()
		return
	if _tick < MATCH_WARMUP:
		return
	if _tick == MATCH_WARMUP:
		# 창에 마우스가 잡히지 않아도 멈추지 않게 한다.
		player.set("require_mouse_capture", false)
		player.global_position = Vector3(200.0, 0.5, 0.0)
		return
	var alive := bool(player.get("alive"))
	if _fell_at < 0 and not alive:
		_fell_at = _tick
	elif _fell_at < 0 and _tick > MATCH_WARMUP + FALL_TIME:
		_fail("a player who fell out of the map is still alive at %s" % player.global_position)
		_report()
	elif _fell_at > 0 and alive:
		var at := player.global_position
		var size: Vector2 = _map.get("arena_size")
		if at.y < -0.5 or absf(at.x) > size.x * 0.5 or absf(at.z) > size.y * 0.5:
			_fail("a player who fell came back outside the arena at %s" % at)
		_notes.append("a player who falls out dies and comes back at %s" % at)
		_report()
	elif _tick > MATCH_WARMUP + RESPAWN_TIME:
		_fail("a player who fell out of the map never came back")
		_report()


func _report() -> void:
	if _match != null:
		_match.queue_free()
		_match = null
	_map.queue_free()
	for note in _notes:
		print("  ", note)
	for failure in _failures:
		printerr("MAPCHECK FAIL ", failure)
	print("map check: %s, %d failures" % [_map_name, _failures.size()])
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _fail(text: String) -> void:
	_failures.append(text)


func _check_places(graph: Dictionary) -> void:
	var points: Array = graph["points"]
	for index in points.size():
		_check_on_floor(points[index], "nav point %d" % index)
	for index: int in _map.call("spawn_count"):
		_check_on_floor((_map.call("spawn_point", index) as Transform3D).origin, "spawn %d" % index)
	for zone: Array in _map.call("capture_zones"):
		_check_on_floor(zone[1], "zone %s" % zone[0])
	for zone: Array in _map.call("hill_zones"):
		_check_on_floor(zone[1], "hill %s" % zone[0])
	for site: Vector3 in _map.get("bomb_sites"):
		_check_on_floor(site, "bomb site")


## 그 높이에 바닥이 있고 사람이 설 자리가 있는지.
func _check_on_floor(point: Vector3, what: String) -> void:
	var hit := _probe.ray(point + Vector3.UP * 0.5, point + Vector3.DOWN * 0.5)
	if hit.is_empty() or absf((hit["position"] as Vector3).y - point.y) > 0.15:
		_fail("%s at %s has no floor under it" % [what, point])
	elif not _probe.fits(hit["position"]):
		_fail("%s at %s is inside or against a structure" % [what, point])


func _check_spawns() -> void:
	var teams: Array = [[], []]
	for team in 2:
		var indices: Array = _map.call("spawn_indices_for", team)
		if indices.size() < MIN_SPAWNS:
			_fail("team %d has %d spawns, needs %d" % [team, indices.size(), MIN_SPAWNS])
		for index: int in indices:
			var spawn: Transform3D = _map.call("spawn_point", index)
			var side := 1.0 if team == 0 else -1.0
			var front: bool = _map.call("spawn_is_front", index)
			if spawn.origin.z * side < (FRONT_DEPTH if front else BASE_DEPTH):
				_fail("team %d spawn %d is outside its base" % [team, index])
			for other: Vector3 in teams[team]:
				if other.distance_to(spawn.origin) < SPAWN_SPACING:
					_fail("spawn %d is only %.1f m from another" % [
						index, other.distance_to(spawn.origin)])
			teams[team].append(spawn.origin)
	for a: Vector3 in teams[0]:
		for b: Vector3 in teams[1]:
			if _probe.sees(a, b):
				_fail("spawns %s and %s see each other" % [a, b])
	_check_exposure()


func _check_exposure() -> void:
	var spots := _probe.spots(2.0)
	var worst := Vector2.ZERO
	var fronts := {}
	for index: int in _map.call("spawn_indices_for", 0):
		var spawn: Vector3 = (_map.call("spawn_point", index) as Transform3D).origin
		var front: bool = _map.call("spawn_is_front", index)
		var far := _probe.exposure(spawn, spots)
		var yard := _probe.exposure(spawn, spots, true, spawn.z - 3.0)
		if front:
			(fronts.get_or_add(_map.call("spawn_group", index), []) as Array).append(spawn)
		worst = worst.max(Vector2(far, 0.0 if front else yard))
		if far > MAX_EXPOSURE:
			_fail("spawn %s is seen from %.0f%% of the enemy side" % [spawn, far * 100.0])
		if yard > (MAX_FRONT_EXPOSURE if front else MAX_YARD_EXPOSURE):
			_fail("spawn %s is seen from %.0f%% of its own yard" % [spawn, yard * 100.0])
	_check_fronts(fronts.values())
	_notes.append("most exposed spawn: seen from %.1f%% of the enemy side, %.1f%% of its yard" % [
		worst.x * 100.0, worst.y * 100.0])


## 앞쪽 무리가 하나뿐이면 상대가 그 앞을 지키고, 둘이 붙어 있으면 하나나 다름없다.
func _check_fronts(groups: Array) -> void:
	var middles: Array = []
	for spots: Array in groups:
		if spots.size() < MIN_FRONT_SPAWNS:
			_fail("a forward group has %d spawns, needs %d" % [spots.size(), MIN_FRONT_SPAWNS])
		var sum := Vector3.ZERO
		for at: Vector3 in spots:
			sum += at
		middles.append(sum / spots.size())
	if groups.size() < MIN_FRONTS:
		_fail("needs %d forward spawn groups, has %d" % [MIN_FRONTS, groups.size()])
	for index in range(1, middles.size()):
		var gap: float = (middles[index] as Vector3).distance_to(middles[index - 1])
		if gap < FRONT_SPREAD:
			_fail("two forward spawn groups are only %.1f m apart" % gap)
	_notes.append("forward spawn groups around %s" % [middles])


func _check_sight() -> void:
	var open := _probe.open_columns()
	_notes.append("open wall-to-wall columns: %d %s" % [open.size(), open])
	if open.size() > MAX_COLUMNS:
		_fail("%d columns are open from wall to wall" % open.size())


func _check_zones() -> void:
	for list: String in ["capture_zones", "hill_zones"]:
		var what := "zone" if list == "capture_zones" else "hill"
		for zone: Array in _map.call(list):
			var cover := _probe.zone_cover(zone[1], Domination.RADIUS)
			_notes.append("%s %s: %d low, %d tall cover" % [what, zone[0], cover.x, cover.y])
			if cover.x < 1 or cover.y < 1:
				_fail("%s %s needs low and tall cover, has %s" % [what, zone[0], cover])


## 걸어서 닿는 바닥을 모두 훑는다: 높은 자리가 있는지, 닿으면 안 되는 곳에 닿는지.
func _check_heights() -> void:
	var size: Vector2 = _map.get("arena_size")
	var limit: float = _map.get("reach_limit")
	var raised := 0.0
	var too_high := {}
	for at: Vector3 in _probe.reachable():
		if absf(at.x) > size.x / 2.0 or absf(at.z) > size.y / 2.0:
			_fail("the arena can be left at %s" % at)
			return
		if at.y > limit:
			too_high[Vector3i((at / 4.0).round())] = at
		elif at.y >= RAISED:
			raised += MapProbe.CELL * MapProbe.CELL
	for at: Vector3 in too_high.values():
		_fail("a player can reach %s, above the highest planned floor %.1f" % [at, limit])
	_notes.append("raised floor in play: %.0f m2" % raised)
	if raised < MIN_RAISED_AREA:
		_fail("only %.0f m2 of raised floor can be reached" % raised)
	if (_map.get("half_ramps") as Array).size() * 2 < MIN_RAMPS:
		_fail("needs at least %d stairs or ramps" % MIN_RAMPS)


## 실제 플레이어 몸으로 모든 연결, 뛰어내리는 길, 계단을 달려 보고 경기장 벽을 넘으려 해 본다.
func _check_routes(graph: Dictionary) -> void:
	var points: Array = graph["points"]
	var walker := Walker.new(self)
	for edge: Array in graph["edges"]:
		for pair: Array in [edge, [edge[1], edge[0]]]:
			var end: Vector3 = walker.run(points[pair[0]], points[pair[1]])
			if end != Vector3.INF:
				_fail("link %d-%d: a player gets stuck at %s" % [pair[0], pair[1], end])
	for drop: Array in graph["drops"]:
		var end: Vector3 = walker.run(points[drop[0]], points[drop[1]])
		if end != Vector3.INF:
			_fail("drop %d-%d: a player ends at %s" % [drop[0], drop[1], end])
	for ramp: Array in _map.get("half_ramps"):
		var low: Vector3 = ramp[0]
		var high: Vector3 = ramp[1]
		var run := (high - low) * Vector3(1.0, 0.0, 1.0)
		var reach := run.normalized() * 0.5
		for pair: Array in [[low - reach, high + reach], [high + reach, low - reach]]:
			var end: Vector3 = walker.run(pair[0], pair[1])
			if end != Vector3.INF:
				_fail("stairs %s to %s: a player gets stuck at %s" % [low, high, end])
	var size: Vector2 = _map.get("arena_size")
	var escape: Vector3 = walker.try_to_escape(_probe.reachable(), size)
	if escape != Vector3.INF:
		_fail("a player jumped out of the arena at %s" % escape)
	walker.free_body()
	var navigator := NavGraph.new(graph)
	for team in 2:
		var home: Transform3D = _map.call("spawn_point", _map.call("spawn_indices_for", team)[0])
		for goal: Vector3 in points:
			if navigator.path(home.origin, goal).size() < 2:
				_fail("no route from team %d to %s" % [team, goal])


## 높은 자리로 이어진 바닥마다 내려가지 않고 갈 수 있는 계단이 둘 이상인지(막다른 자리가 없는지) 본다.
func _check_two_ways_up(graph: Dictionary) -> void:
	var points: Array = graph["points"]
	var high := func(index: int) -> bool: return (points[index] as Vector3).y > RAISED - 0.1
	var seen := {}
	for start in points.size():
		if seen.has(start) or not high.call(start):
			continue
		var queue: Array = [start]
		var ways := 0
		seen[start] = true
		while not queue.is_empty():
			var at: int = queue.pop_back()
			for edge: Array in graph["edges"]:
				if not edge.has(at):
					continue
				var other: int = edge[1] if int(edge[0]) == at else edge[0]
				if not high.call(other):
					ways += 1
				elif not seen.has(other):
					seen[other] = true
					queue.append(other)
		if ways < 2:
			_fail("the raised floor at %s has only %d way up" % [points[start], ways])


func _dump(path: String, graph: Dictionary) -> void:
	var data := {"map": _map.name, "arena": _flat(_map.get("arena_size"))}
	data["reflect"] = _map.get("reflect")
	data["boxes"] = (_map.get("layout_boxes") as Array).map(
		func(box: Array) -> Array: return \
			_flat(box[0]) + _flat(box[1]) + [box[2], Turned.yaw_of(box)]
	)
	for key: String in ["half_ramps", "half_rails", "center_rails", "half_areas", "center_areas",
			"half_signs", "half_spawns"]:
		data[key] = (_map.get(key) as Array).map(func(row: Array) -> Array: return row.map(_flat))
	data["points"] = graph["points"].map(_flat)
	data["edges"] = graph["edges"]
	data["drops"] = graph["drops"]
	data["zones"] = _map.call("capture_zones").map(func(row: Array) -> Array: return row.map(_flat))
	data["sites"] = (_map.get("bomb_sites") as Array).map(_flat)
	data["hills"] = _map.call("hill_zones").map(func(row: Array) -> Array: return row.map(_flat))
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))


static func _flat(value: Variant) -> Variant:
	if value is Vector3:
		return [value.x, value.y, value.z]
	if value is Vector2:
		return [value.x, value.y]
	return value
