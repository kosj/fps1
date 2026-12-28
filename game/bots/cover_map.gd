extends RefCounted
## 맵에서 몸을 숨길 자리와 전망 좋은 자리를 찾아 둔다. 맵마다 따로 적지 않고, 이동 그래프의 지점 둘레를
## 물리 광선으로 더듬어 벽이나 상자에 붙은 빈자리를 모은다. 그래서 맵을 고쳐도 저절로 맞는다.
## 광선이 많아(지점당 수백 개) 맵을 연 뒤 여러 틱에 나눠 만든다(build_step).
## 자리마다 여덟 방향으로 "앉으면 가려짐"과 "서도 가려짐"을 비트로 적어 두어 찾을 때는 계산이 가볍다.

const WORLD_MASK := 1
const RINGS := [1.6, 3.2, 4.8]
const RING_STEPS := 10
const DIRECTIONS := 8
## 이만큼(m) 안에 벽이 있으면 붙어 선 것으로 본다.
const LEAN := 1.15
const LOW_HEIGHT := 0.7
const TALL_HEIGHT := 1.5
const BODY := 0.36
## 자리끼리 이보다 가까우면 하나만 남긴다(m).
const SPACING := 1.4
## 지점 사이 전망(서로 보이는지)을 재는 가장 먼 거리(m).
const VISTA := 48.0

## 숨을 자리: [위치, 낮은 가림 비트, 높은 가림 비트].
var spots: Array = []
## 이동 그래프의 지점들과, 지점마다 보이는 다른 지점 번호 목록.
var points: Array = []
var vistas: Array = []

var _space: PhysicsDirectSpaceState3D
var _query := PhysicsRayQueryParameters3D.new()
var _next := 0


func _init(nav_points: Array = [], space: PhysicsDirectSpaceState3D = null) -> void:
	points = nav_points
	_space = space
	_query.collision_mask = WORLD_MASK
	for index in points.size():
		vistas.append([])


func is_ready() -> bool:
	return _space == null or _next >= points.size()


## 지점 하나의 둘레를 더듬는다. 다 끝났으면 true.
func build_step() -> bool:
	if is_ready():
		return true
	var center: Vector3 = points[_next]
	for ring: float in RINGS:
		for step in RING_STEPS:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * (step + ring) / RING_STEPS)
			_try_spot(center, way, ring)
	for other in range(_next + 1, points.size()):
		var at: Vector3 = points[other]
		if center.distance_to(at) <= VISTA and _open(center, at, 1.5):
			vistas[_next].append(other)
			vistas[other].append(_next)
	_next += 1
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
		if (int(spot[1]) & bit) == 0:
			continue
		# 적에게 다가가야 하는 자리는 덜 좋다.
		var toward := maxf(feet.distance_to(threat) - at.distance_to(threat), 0.0)
		found.append([distance + toward * 1.5, at, (int(spot[2]) & bit) == 0])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for choice: Array in found.slice(0, 5):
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


## 가장 멀리 보이는 지점들(저격 자리). 앞쪽 절반만 고르려면 side(그쪽을 보는 방향)를 준다.
func overlooks(side: Vector3, count: int) -> Array:
	var rated: Array = []
	for index in points.size():
		var at: Vector3 = points[index]
		var value := 0.0
		for other: int in vistas[index]:
			value += clampf(at.distance_to(points[other]) - 12.0, 0.0, 30.0)
		if side != Vector3.ZERO and at.dot(side) < 0.0:
			value *= 0.25
		rated.append([value, at])
	rated.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return rated.slice(0, count).map(func(row: Array) -> Vector3: return row[1])


func nearest(at: Vector3) -> int:
	var best := -1
	var best_distance := INF
	for index in points.size():
		var distance := at.distance_squared_to(points[index])
		if distance < best_distance:
			best = index
			best_distance = distance
	return best


func _try_spot(center: Vector3, way: Vector3, ring: float) -> void:
	var at := center + way * ring
	for spot: Array in spots:
		if at.distance_squared_to(spot[0]) < SPACING * SPACING:
			return
	if not _open(center, at + way * BODY, 0.4) or not _open(center, at + way * BODY, 1.2):
		return
	var floor_hit := _ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.8)
	if floor_hit.is_empty():
		return
	at.y = (floor_hit["position"] as Vector3).y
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


static func _octant(way: Vector3) -> int:
	# Vector3.FORWARD(-z)에서 위 축을 돌린 각도와 같은 셈이다.
	return posmod(roundi(atan2(-way.x, -way.z) / TAU * DIRECTIONS), DIRECTIONS)


func _open(from: Vector3, to: Vector3, height: float) -> bool:
	return _ray(from + Vector3.UP * height, to + Vector3.UP * height).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return _space.intersect_ray(_query)
