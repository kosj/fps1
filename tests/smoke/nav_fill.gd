extends RefCounted
## 봇 이동 지점을 저절로 채운다(nav_bake가 쓴다). 맵은 뜻이 있는 지점(거점, 뛰어내리는 자리)만 적고,
## 나머지는 걸어서 닿는 바닥을 0.5 m 칸으로 훑어 고른다: 벽에서 먼 칸부터 하나씩 지점으로 삼고, 그 지점에서
## 곧장 걸어갈 수 있는 REACH m 안의 칸은 맡은 것으로 친다. 맡지 못한 칸이 없을 때까지 되풀이한다.
## 절반(z > 0)만 고르고 상대편은 짝을 쓰므로 두 팀의 길이 같다.

const MapProbe := preload("res://tests/smoke/map_probe.gd")
const CELL := 0.5
const REACH := 4.8
## 이웃 칸으로 걸어서 오르내리는 높이(m). 33도 계단의 반 칸.
const RISE := 0.37
## 벽에서 이만큼(칸) 떨어지면 더 넓어도 더 좋은 자리로 치지 않는다.
const ROOMY := 5
## 이만큼(칸) 벽에서 떨어진 칸만 꼭 맡는다. 벽에 붙은 좁은 띠에 지점을 뿌리지 않는다.
const NARROW := 1
const WAYS := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]

## 걸어서 닿는 칸: 열쇠 -> 자리, 그리고 벽까지의 칸 수.
var cells := {}
var rooms := {}
var _probe: MapProbe


func _init(probe: MapProbe) -> void:
	_probe = probe


## starts에서 걸어서 닿는 모든 칸.
func flood(starts: Array) -> void:
	var queue: Array = []
	for at: Vector3 in starts:
		var x := snappedf(at.x, CELL)
		var z := snappedf(at.z, CELL)
		for y: float in _probe.floors(x, z):
			if absf(y - at.y) < 0.5:
				_visit(Vector3(x, y, z), queue)
	var edges: Array = []
	while not queue.is_empty():
		var at: Vector3 = queue.pop_back()
		var open := 0
		for next: Vector3 in _beside(at):
			_visit(next, queue)
			open += 1
		if open < WAYS.size():
			edges.append(at)
	# 가장자리에서 안쪽으로 물결처럼 번지며 벽까지의 칸 수를 적는다.
	for at: Vector3 in edges:
		rooms[_key(at)] = 0
	while not edges.is_empty():
		var wave: Array = []
		for at: Vector3 in edges:
			for next: Vector3 in _beside(at):
				if not rooms.has(_key(next)):
					rooms[_key(next)] = int(rooms[_key(at)]) + 1
					wave.append(next)
		edges = wave


## known(짝까지 모두) 말고 더 있어야 할 절반의 지점들.
func fill(known: Array, mirror: Callable) -> Array:
	var open := {}
	for key: Vector3i in cells:
		if int(rooms.get(key, 0)) >= NARROW and (cells[key] as Vector3).z > 0.3:
			open[key] = true
	for at: Vector3 in known:
		_cover(at, open)
	var order := open.keys()
	order.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var room := Vector2i(mini(rooms[a], ROOMY), mini(rooms[b], ROOMY))
		return room.x > room.y if room.x != room.y else [a.y, a.z, a.x] < [b.y, b.z, b.x])
	var found: Array = []
	for key: Vector3i in order:
		if not open.has(key):
			continue
		var at: Vector3 = cells[key]
		found.append(at)
		_cover(at, open)
		_cover(mirror.call(at), open)
	return found


## 서로 이어지지 않은 지점 무리 사이에 놓을 다리 지점들. groups는 지점마다의 무리 번호.
func bridges(points: Array, groups: PackedInt32Array) -> Array:
	var owner := {}
	var edge: Array = []
	for index in points.size():
		var key := _nearest_key(points[index])
		if cells.has(key):
			owner[key] = groups[index]
			edge.append(cells[key])
	var best := {}
	while not edge.is_empty():
		var wave: Array = []
		for at: Vector3 in edge:
			var mine: int = owner[_key(at)]
			for next: Vector3 in _beside(at):
				var key := _key(next)
				if not owner.has(key):
					owner[key] = mine
					wave.append(next)
				elif int(owner[key]) != mine:
					var pair := Vector2i(mini(owner[key], mine), maxi(owner[key], mine))
					var old: Vector3 = best.get(pair, next)
					if int(rooms.get(key, 0)) >= int(rooms.get(_key(old), 0)):
						best[pair] = next
		edge = wave
	return best.values()


func _nearest_key(at: Vector3) -> Vector3i:
	var flat := Vector3(snappedf(at.x, CELL), at.y, snappedf(at.z, CELL))
	var best := _key(flat)
	var gap := INF
	for x in range(-1, 2):
		for z in range(-1, 2):
			for y: float in _probe.floors(flat.x + x * CELL, flat.z + z * CELL):
				var spot := Vector3(flat.x + x * CELL, y, flat.z + z * CELL)
				if cells.has(_key(spot)) and spot.distance_to(at) < gap:
					gap = spot.distance_to(at)
					best = _key(spot)
	return best


func _cover(at: Vector3, open: Dictionary) -> void:
	var steps := ceili(REACH / CELL)
	var x := snappedf(at.x, CELL)
	var z := snappedf(at.z, CELL)
	for dx in range(-steps, steps + 1):
		for dz in range(-steps, steps + 1):
			var spot := Vector3(x + dx * CELL, 0.0, z + dz * CELL)
			if Vector2(spot.x - at.x, spot.z - at.z).length() > REACH:
				continue
			for y: float in _probe.floors(spot.x, spot.z):
				spot.y = y
				if absf(y - at.y) < 1.6 and open.has(_key(spot)) and _probe.walk_clear(at, spot):
					open.erase(_key(spot))


func _visit(at: Vector3, queue: Array) -> void:
	if not cells.has(_key(at)):
		cells[_key(at)] = at
		queue.append(at)


func _beside(at: Vector3) -> Array:
	var found: Array = []
	for way: Vector2 in WAYS:
		var x := at.x + way.x * CELL
		var z := at.z + way.y * CELL
		for y: float in _probe.floors(x, z):
			if absf(y - at.y) <= RISE and (cells.has(_key(Vector3(x, y, z)))
					or _probe.fits(Vector3(x, y, z))):
				found.append(Vector3(x, y, z))
				break
	return found


static func _key(at: Vector3) -> Vector3i:
	return Vector3i((at / Vector3(CELL, 0.25, CELL)).round())
