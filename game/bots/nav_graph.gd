extends RefCounted
## 맵의 이동 그래프에서 길을 찾는다. 봇이 벽을 돌아, 계단을 올라 목적지로 가는 데 쓴다.
## 지점은 높이를 가진다. 갑판 아래를 지나는 길과 갑판 위의 길이 서로 섞이지 않게, 가까운 지점을 고를
## 때 높이 차이를 크게 치고, 실제로 이어진 바닥인지 확인한다.

## 출발 지점 후보로 살펴볼 가까운 지점 수.
const START_CANDIDATES := 8
## 걸어갈 수 있는지 볼 광선 높이(무릎, 가슴)와 충돌층(구조물, 사람 막이).
const WALK_HEIGHTS := [0.4, 1.1]
const WALK_MASK := 1 | 8
## 바닥이 이어지는지 볼 간격(m)과, 한 간격에서 허용하는 높이 차이(계단 경사까지).
const FLOOR_STEP := 1.0
const FLOOR_RISE := 1.0
## 가까운 지점을 고를 때 높이 차이 1 m를 옆으로 이만큼 떨어진 것으로 친다.
const HEIGHT_WEIGHT := 3.0
## 같은 곳으로 가는 봇들이 늘 한 길로만 몰리지 않게 지점마다 비용을 흔드는 폭.
const ROUTE_VARIETY := 0.7
## 길 취향의 수. 지점마다 비용을 흔든 그래프를 취향마다 하나씩 미리 만들어 두어, 길을 찾을 때마다
## 비용을 다시 매기지 않는다. CLIMBERS가지는 높은 바닥(m)을 싸게 쳐서 지붕과 다리로 올라가고,
## 나머지는 아래로 다닌다.
const TASTES := 11
const CLIMBERS := 5
const HIGH_GROUND := 1.9
const CLIMB_COST := 0.5
const STAY_LOW_COST := 1.3
## 모든 비용에 곱한다. A*의 남은 거리 추정이 실제 비용보다 커지면(비용 1 미만) 싼 길을 놓친다.
const COST_SCALE := 1.0 / CLIMB_COST
## 이만큼마다 한 취향은 맵이 고른 옆길(byways)을 일부러 지나간다: 그 지점을 높은 길만큼 싸게 친다.
const ASIDE_EVERY := 2
## 목적지가 이 칸(m) 안에서 움직이는 동안은 같은 취향으로 길을 찾는다.
const GOAL_CELL := 8.0
## 눈에 띄지 않는 길(quiet)의 취향 수와, 보통만큼 트인 지점을 이만큼 더 먼 것으로 치는 배수.
const QUIET_TASTES := 4
const QUIET_COST := 1.6

## 취향마다 하나씩. 뒤의 것은 멀리서 보이는 지점을 돌아가는 길(hush를 부른 뒤에만 있다).
var _graphs: Array[AStar3D] = []
var _quiet: Array[AStar3D] = []
var _points: Array = []
var _links: Dictionary = {}
var _query := PhysicsRayQueryParameters3D.new()
## 맵의 물리 세계. 있으면 벽 너머의 지점에서 출발하지 않는다(테스트처럼 없으면 가장 가까운 지점).
var _world: World3D


## graph는 {"points": 지점 목록, "edges": 연결된 지점 번호 쌍 목록, "drops": 한쪽 길 [위, 아래] 목록,
## "byways": 옆길의 지점 번호 목록(없어도 된다)}.
func _init(graph: Dictionary, world: World3D = null) -> void:
	_world = world
	_links = graph
	_points = graph["points"]
	_query.collision_mask = WALK_MASK
	var rng := RandomNumberGenerator.new()
	for taste in TASTES:
		rng.seed = taste * 7919 + 1
		var high_cost := CLIMB_COST if taste < CLIMBERS else STAY_LOW_COST
		var costs := PackedFloat32Array()
		for index in _points.size():
			var cost := 1.0 + rng.randf() * ROUTE_VARIETY
			if (_points[index] as Vector3).y > HIGH_GROUND:
				cost *= high_cost
			costs.append(cost * COST_SCALE)
		if taste % ASIDE_EVERY == 0:
			for index: int in graph.get("byways", []):
				costs[index] = 1.0
		_graphs.append(_connect(costs))


## 지점마다 멀리서 얼마나 보이는지(exposure)를 받아, 눈에 띄지 않는 길을 만든다. 산탄총이나 기관단총처럼 붙어야
## 이기는 무기가 쓴다. 엄폐물 목록이 다 만들어진 뒤 한 번 부른다.
func hush(exposure: PackedFloat32Array) -> void:
	var usual := 0.0
	for value in exposure:
		usual += value / maxf(exposure.size(), 1.0)
	var rng := RandomNumberGenerator.new()
	_quiet.clear()
	for taste in QUIET_TASTES:
		rng.seed = taste * 104729 + 3
		var costs := PackedFloat32Array()
		for index in _points.size():
			costs.append(1.0 + rng.randf() * ROUTE_VARIETY * 0.5
				+ QUIET_COST * exposure[index] / maxf(usual, 1.0))
		_quiet.append(_connect(costs))


func _connect(costs: PackedFloat32Array) -> AStar3D:
	var astar := AStar3D.new()
	for index in _points.size():
		astar.add_point(index, _points[index], costs[index])
	for edge: Array in _links["edges"]:
		astar.connect_points(edge[0], edge[1])
	for drop: Array in _links.get("drops", []):
		astar.connect_points(drop[0], drop[1], false)
	return astar


func point_count() -> int:
	return _points.size()


## from에서 to까지 차례로 거쳐 갈 지점들. 마지막 항목은 항상 to다. who는 길을 찾는 봇의 번호(길 취향),
## quiet면 돌아가더라도 멀리서 보이지 않는 길을 고른다.
func path(from: Vector3, to: Vector3, who: int = 0, quiet := false) -> Array:
	var route: Array = []
	if not _points.is_empty():
		var start := _start_point(from)
		var goal: int = nearest(to, 1)[0]
		var graphs := _quiet if quiet and not _quiet.is_empty() else _graphs
		for point: Vector3 in graphs[_taste(who, to) % graphs.size()].get_point_path(start, goal):
			route.append(point)
	# 첫 지점이 진행 방향의 뒤쪽이면(다음 지점이 이미 더 가까우면) 되돌아가지 않고 건너뛴다.
	if route.size() >= 2:
		var first: Vector3 = route[0]
		var second: Vector3 = route[1]
		var ahead := from.distance_to(second) < first.distance_to(second)
		if ahead and (_world == null or walkable(from, second)):
			route.pop_front()
	route.append(to)
	return route


## 이번 길의 취향. 같은 봇이 같은 곳으로 갈 때는 늘 같아, 가는 도중에 길을 다시 찾아도 마음을 바꿔
## 되돌아가지 않는다.
static func _taste(who: int, to: Vector3) -> int:
	return posmod(hash(Vector4i(who, floori(to.x / GOAL_CELL), floori(to.y / GOAL_CELL),
		floori(to.z / GOAL_CELL))), TASTES)


## 가까운 순서로 지점 번호 count개. 높이가 다른 층은 멀게 친다.
func nearest(at: Vector3, count: int) -> Array:
	# 거리(0.1 m 단위의 제곱)와 번호를 정수 하나로 묶어 줄 세운다. 목록과 비교 함수로 하는 것보다
	# 훨씬 빠르다. 길을 찾을 때마다 두 번 한다.
	var ranked := PackedInt64Array()
	ranked.resize(_points.size())
	for index in _points.size():
		var offset: Vector3 = (_points[index] as Vector3) - at
		offset.y *= HEIGHT_WEIGHT
		ranked[index] = (int(offset.length_squared() * 100.0) << 16) | index
	ranked.sort()
	var found: Array = []
	for rank in mini(count, ranked.size()):
		found.append(ranked[rank] & 0xffff)
	return found


## 출발 지점: 가까운 지점 중 벽에 막히지 않고 곧장 걸어갈 수 있는 것.
## 가장 가까운 지점이 벽 너머(건물 안팎)에 있으면 봇이 벽에 붙어 멈추던 문제를 막는다.
func _start_point(from: Vector3) -> int:
	var candidates := nearest(from, START_CANDIDATES)
	if _world != null:
		for id: int in candidates:
			if walkable(from, _points[id]):
				return id
	return candidates[0]


## 두 자리 사이를 곧장 걸어갈 수 있는지: 바닥을 따라가며 벽이 없고, 바닥이 끊기지 않으며,
## 계단보다 가파르지 않은지 본다.
func walkable(from: Vector3, to: Vector3) -> bool:
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	if absf(to.y - from.y) > maxf(flat, 0.3):
		return false
	var steps := maxi(ceili(flat / FLOOR_STEP), 1)
	var last := from
	for step in range(1, steps + 1):
		var next := from.lerp(to, float(step) / steps)
		next.y = last.y + FLOOR_RISE
		var floor_hit := _ray(next, next + Vector3.DOWN * FLOOR_RISE * 2.0)
		if floor_hit.is_empty():
			return false
		next = floor_hit["position"]
		for height: float in WALK_HEIGHTS:
			if not _ray(last + Vector3.UP * height, next + Vector3.UP * height).is_empty():
				return false
		last = next
	return absf(last.y - to.y) <= FLOOR_RISE


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return _world.direct_space_state.intersect_ray(_query)
