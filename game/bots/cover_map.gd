extends RefCounted
## 맵에서 몸을 숨길 자리와 전망 좋은 자리를 찾아 둔다. 맵마다 따로 적지 않고, 이동 그래프의 지점 둘레를
## 물리 광선으로 더듬어 벽이나 상자에 붙은 빈자리를 모은다. 그래서 맵을 고쳐도 저절로 맞는다.
## 광선이 많아(맵 하나에 수만 개) 맵을 연 뒤 여러 틱에 나눠 만든다(build_step). 봇이 멈춰 있는 시작
## 카운트다운에 몰아서 하고, 그 뒤에는 조금씩 한다.
## 자리마다 여덟 방향으로 "앉으면 가려짐"과 "서도 가려짐"을 비트로 적어 두어 찾을 때는 계산이 가볍다.

const WORLD_MASK := 1
## 지점에서 사방으로 뻗는 광선 수와 길이(m). 벽에 닿으면 그 앞 GAP m에 자리를 잡는다.
const FEELERS := 24
const FEELER_REACH := 9.0
const GAP := 0.6
## 한 번(build_step)에 뻗는 광선 수와, 한 번에 전망을 재는 지점 수.
const PER_STEP := 6
const VIEWS_PER_STEP := 70
const DIRECTIONS := 8
## 이만큼(m) 안에 벽이 있으면 붙어 선 것으로 본다.
const LEAN := 1.15
const LOW_HEIGHT := 0.7
const TALL_HEIGHT := 1.5
## 숨을 자리를 찾을 때 광선으로 확인해 보는 수.
const TRIES := 9
## 자리끼리 이보다 가까우면 하나만 남긴다(m).
const SPACING := 1.7
## 지점 사이 전망(서로 보이는지)을 재는 가장 먼 거리(m).
const VISTA := 48.0

## 숨을 자리: [위치, 낮은 가림 비트, 높은 가림 비트].
var spots: Array = []
## 이동 그래프의 지점들과, 지점마다 보이는 다른 지점 번호 목록.
var points: Array = []
var vistas: Array = []
## 지점마다 얼마나 트여 있는지(exposure)와 전망 좋은 차례(overlooks). 다 더듬은 뒤 한 번만 센다.
var _open_counts := PackedInt32Array()
var _best_views: Array = []

var _space: PhysicsDirectSpaceState3D
var _query := PhysicsRayQueryParameters3D.new()
var _next := 0
var _feeler := 0
var _other := 0
## 자리가 있는 칸(SPACING m) -> 그 칸의 자리들. 가까운 자리가 이미 있는지 빨리 본다.
var _cells := {}


func _init(nav_points: Array = [], space: PhysicsDirectSpaceState3D = null) -> void:
	points = nav_points
	_space = space
	_query.collision_mask = WORLD_MASK
	for index in points.size():
		vistas.append([])


func is_ready() -> bool:
	return _space == null or _next >= points.size()


## 지점 하나의 둘레를 조금 더듬는다. 맵 전체가 끝났으면 true.
func build_step() -> bool:
	if is_ready():
		return true
	var center: Vector3 = points[_next]
	if _feeler < FEELERS:
		for step in PER_STEP:
			_try_spot(center, Vector3.FORWARD.rotated(Vector3.UP, TAU * (_feeler + step) / FEELERS))
		_feeler += PER_STEP
		_other = _next + 1
		return false
	var last := mini(_other + VIEWS_PER_STEP, points.size())
	for other in range(_other, last):
		var at: Vector3 = points[other]
		if center.distance_squared_to(at) <= VISTA * VISTA and _open(center, at, 1.5):
			vistas[_next].append(other)
			vistas[other].append(_next)
	_other = last
	if last < points.size():
		return false
	_feeler = 0
	_next += 1
	if is_ready():
		_count_views()
	return is_ready()


## threat에서 가려지는 가장 가까운 자리: [위치, 앉아야 가려지는지]. 없으면 빈 목록.
## reach는 갈 수 있는 거리(m), sees는 두 점 사이가 비었는지 보는 함수.
func find(feet: Vector3, threat: Vector3, reach: float, sees: Callable) -> Array:
	var found: Array = []
	for spot: Array in spots:
		var at: Vector3 = spot[0]
		var distance := feet.distance_to(at)
		if distance > reach or absf(at.y - feet.y) > 1.5:
			continue
		var bit := 1 << _octant(threat - at)
		# 적에게 다가가야 하는 자리와, 적 쪽에 붙은 벽이 없는 자리(모퉁이 너머)는 덜 좋다.
		var toward := maxf(feet.distance_to(threat) - at.distance_to(threat), 0.0)
		var walled := (int(spot[1]) & bit) != 0
		var low := walled and (int(spot[2]) & bit) == 0
		found.append([distance + toward * 1.5 + (0.0 if walled else 4.0), at, low])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for choice: Array in found.slice(0, TRIES):
		var height := 0.8 if choice[2] else 1.5
		var hidden := not bool(sees.call(threat + Vector3.UP * 1.6, choice[1] + Vector3.UP * height))
		if hidden and bool(sees.call(feet + Vector3.UP * 0.6, choice[1] + Vector3.UP * 0.6)):
			return [choice[1], choice[2]]
	return []


## around에서 reach 안의 숨을 자리들(거점 둘레를 지킬 자리). 등을 가릴 벽이 있는 자리만.
func posts(around: Vector3, inner: float, reach: float) -> Array:
	var found: Array = []
	for spot: Array in spots:
		var at: Vector3 = spot[0]
		var distance := around.distance_to(at)
		if distance >= inner and distance <= reach and absf(at.y - around.y) < 1.6:
			found.append(at)
	return found


## 이 자리에서 보이는, 살펴볼 만한 곳들(가까운 이동 지점에서 보이는 지점 가운데 5 m보다 먼 곳).
func outlook(at: Vector3) -> Array:
	var index := nearest(at)
	var found: Array = []
	if index < 0:
		return found
	for other: int in vistas[index]:
		if at.distance_to(points[other]) > 5.0:
			found.append(points[other])
	return found


## 이동 지점이 얼마나 트여 있는지: 15 m보다 먼 곳에서 이 지점이 보이는 지점 수.
func exposure(index: int) -> float:
	return _open_counts[index] if index < _open_counts.size() else 0


## 지점 차례대로 모은 exposure. 아직 다 더듬지 않았으면 모두 0이다.
func exposures() -> PackedFloat32Array:
	var all := PackedFloat32Array()
	for index in points.size():
		all.append(exposure(index))
	return all


## 가장 멀리 보이는 지점들(저격 자리), 좋은 차례로.
func overlooks(count: int) -> Array:
	return (_best_views if not _best_views.is_empty() else points).slice(0, count)


func nearest(at: Vector3) -> int:
	var best := -1
	var best_distance := INF
	for index in points.size():
		var distance := at.distance_squared_to(points[index])
		if distance < best_distance:
			best = index
			best_distance = distance
	return best


func _count_views() -> void:
	var rated: Array = []
	for index in points.size():
		var at: Vector3 = points[index]
		var far := 0
		var value := 0.0
		for other: int in vistas[index]:
			var distance := at.distance_to(points[other])
			far += int(distance > 15.0)
			value += clampf(distance - 12.0, 0.0, 30.0)
		_open_counts.append(far)
		rated.append([value, at])
	rated.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_best_views = rated.map(func(row: Array) -> Vector3: return row[1])


func _try_spot(center: Vector3, way: Vector3) -> void:
	var lift := Vector3.UP * 0.5
	var wall := _ray(center + lift, center + lift + way * FEELER_REACH)
	if wall.is_empty():
		return
	var at := (wall["position"] as Vector3) - lift + (wall["normal"] as Vector3) * GAP
	at.y = center.y
	if _is_taken(at) or not _open(center, at, 0.5) or not _open(center, at, 1.2):
		return
	var floor_hit := _ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.8)
	if floor_hit.is_empty():
		return
	at.y = (floor_hit["position"] as Vector3).y
	if not _has_floor_between(center, at):
		return
	var low := 0
	var tall := 0
	for index in DIRECTIONS:
		var side := Vector3.FORWARD.rotated(Vector3.UP, TAU * index / DIRECTIONS) * LEAN
		if not _open(at, at + side, LOW_HEIGHT):
			low |= 1 << index
			if not _open(at, at + side, TALL_HEIGHT):
				tall |= 1 << index
	if low != 0:
		spots.append([at, low, tall])
		var cell := _cell(at)
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(at)


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / SPACING), floori(at.z / SPACING))


## 이미 찾은 자리와 너무 가까운지.
func _is_taken(at: Vector3) -> bool:
	var cell := _cell(at)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for spot: Vector3 in _cells.get(cell + Vector2i(x, y), []):
				if at.distance_squared_to(spot) < SPACING * SPACING:
					return true
	return false


## 지점에서 자리까지 걸어갈 바닥이 이어지는지(갑판 끝이나 다리 사이의 틈을 건너는 자리는 버린다).
func _has_floor_between(from: Vector3, to: Vector3) -> bool:
	var steps := floori(from.distance_to(to) / 1.5)
	for step in range(1, steps + 1):
		var at := from.lerp(to, float(step) / (steps + 1))
		if _ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.8).is_empty():
			return false
	return true


static func _octant(way: Vector3) -> int:
	# Vector3.FORWARD(-z)에서 위 축을 돌린 각도와 같은 셈이다.
	return posmod(roundi(atan2(-way.x, -way.z) / TAU * DIRECTIONS), DIRECTIONS)


func _open(from: Vector3, to: Vector3, height: float) -> bool:
	return _ray(from + Vector3.UP * height, to + Vector3.UP * height).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return _space.intersect_ray(_query)
