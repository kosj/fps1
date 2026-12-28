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
## 같은 곳으로 가는 봇들이 늘 한 길로만 몰리지 않게, 길을 찾을 때마다 비용을 바꾼다.
## - ROUTE_VARIETY: 지점마다 무작위로 붙는 비용의 폭.
## - LANE_PULL: 그때그때 고른 세로길(x)에서 맵 폭만큼 떨어진 지점에 붙는 비용.
const ROUTE_VARIETY := 0.5
const LANE_PULL := 2.0
## 이만한 비율로는 높은 바닥(m)을 싸게 쳐서 지붕과 다리로 올라가고, 나머지는 아래로 다닌다.
const CLIMB_CHANCE := 0.45
const HIGH_GROUND := 1.9
const CLIMB_COST := 0.5
const STAY_LOW_COST := 1.3
## 모든 비용에 곱한다. A*의 남은 거리 추정이 실제 비용보다 커지면(비용 1 미만) 싼 길을 놓친다.
const COST_SCALE := 1.0 / CLIMB_COST

var _astar := AStar3D.new()
var _points: Array = []
## 지점들이 놓인 맵의 서쪽 끝과 동쪽 끝(x).
var _west := 0.0
var _east := 0.0
var _rng := RandomNumberGenerator.new()
## 맵의 물리 세계. 있으면 벽 너머의 지점에서 출발하지 않는다(테스트처럼 없으면 가장 가까운 지점).
var _world: World3D


## graph는 {"points": 지점 목록, "edges": 연결된 지점 번호 쌍 목록, "drops": 한쪽 길 [위, 아래] 목록}.
func _init(graph: Dictionary, world: World3D = null) -> void:
	_world = world
	_points = graph["points"]
	for index in _points.size():
		_astar.add_point(index, _points[index])
		_west = minf(_west, (_points[index] as Vector3).x)
		_east = maxf(_east, (_points[index] as Vector3).x)
	for edge: Array in graph["edges"]:
		_astar.connect_points(edge[0], edge[1])
	for drop: Array in graph.get("drops", []):
		_astar.connect_points(drop[0], drop[1], false)


func point_count() -> int:
	return _astar.get_point_count()


## from에서 to까지 차례로 거쳐 갈 지점들. 마지막 항목은 항상 to다.
func path(from: Vector3, to: Vector3) -> Array:
	var route: Array = []
	if not _points.is_empty():
		var start := _start_point(from)
		var goal: int = nearest(to, 1)[0]
		_vary_costs()
		for point: Vector3 in _astar.get_point_path(start, goal):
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


func _vary_costs() -> void:
	var lane := _rng.randf_range(_west, _east)
	var width := maxf(_east - _west, 1.0)
	var high_cost := CLIMB_COST if _rng.randf() < CLIMB_CHANCE else STAY_LOW_COST
	for index in _points.size():
		var point: Vector3 = _points[index]
		var cost := 1.0 + _rng.randf() * ROUTE_VARIETY + absf(point.x - lane) / width * LANE_PULL
		if point.y > HIGH_GROUND:
			cost *= high_cost
		_astar.set_point_weight_scale(index, cost * COST_SCALE)


## 가까운 순서로 지점 번호 count개. 높이가 다른 층은 멀게 친다.
func nearest(at: Vector3, count: int) -> Array:
	var ranked: Array = []
	for index in _points.size():
		var offset: Vector3 = (_points[index] as Vector3) - at
		offset.y *= HEIGHT_WEIGHT
		ranked.append([offset.length_squared(), index])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return ranked.slice(0, count).map(func(row: Array) -> int: return row[1])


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
	var query := PhysicsRayQueryParameters3D.create(from, to, WALK_MASK)
	return _world.direct_space_state.intersect_ray(query)
