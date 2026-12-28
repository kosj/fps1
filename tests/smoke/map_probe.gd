extends RefCounted
## 맵을 물리 광선으로 재는 도구. map_check(합격 여부), nav_bake(이동 그래프 굽기), sightlines(수치 출력)가 쓴다.
## 눈으로 보기 어려운 것만 잰다: 사람이 설 수 있는 바닥, 걸어서 닿는 곳, 시야, 스폰이 보이는 정도.

const Turned := preload("res://maps/turned.gd")
const EYE := 1.6
const WORLD := 1
const CLIP := 8
const RADIUS := 0.35
## 바닥을 훑는 간격(m)과 경기장 밖으로 더 보는 폭(m).
const CELL := 0.5
const OUTSIDE := 3.0
const TOP := 24.0
## 구덩이 바닥보다 낮은 높이(m). 여기까지 훑는다.
const BELOW := -3.5
const STEEPEST := 0.7
const VAULT := 1.5
## 뛰어서 건너기: 미끄러지며 뛸 때의 속도(m/s), 뛰는 속도, 중력(player.gd, move_math.gd).
const LEAP_SPEED := 9.5
const LEAP_RISE := 4.5
const GRAVITY := 9.8
## 이보다 좁은 것(기둥, 난간 받침)은 몸을 가려 주지 못하므로 엄폐물로 세지 않는다.
const COVER_WIDTH := 0.8

var map: Node3D
var space: PhysicsDirectSpaceState3D
var _body := CapsuleShape3D.new()
var _columns := {}


func _init(arena: Node3D) -> void:
	map = arena
	space = arena.get_world_3d().direct_space_state


func ray(from: Vector3, to: Vector3, mask := WORLD) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


func sees(from: Vector3, to: Vector3) -> bool:
	return ray(from + Vector3.UP * EYE, to + Vector3.UP * EYE).is_empty()


## at에 발을 두고 키 height의 사람이 설 수 있는지(비탈에서도 발밑이 닿지 않게 조금 띄워 본다).
func fits(at: Vector3, height := 1.8, lift := 0.25, mask := WORLD | CLIP) -> bool:
	_body.radius = RADIUS
	_body.height = maxf(height - lift, RADIUS * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _body
	query.collision_mask = mask
	query.transform.origin = at + Vector3.UP * (lift + _body.height * 0.5)
	return space.intersect_shape(query, 1).is_empty()


## 한 자리(x, z)에서 사람이 설 수 있는 바닥 높이들(위에서 아래로). 천장 아래의 바닥도 찾는다.
func floors(x: float, z: float) -> Array:
	var key := Vector2(x, z)
	if _columns.has(key):
		return _columns[key]
	var found: Array = []
	var top := TOP
	for layer in 12:
		var hit := ray(Vector3(x, top, z), Vector3(x, BELOW, z))
		if hit.is_empty():
			break
		var at: Vector3 = hit["position"]
		if (hit["normal"] as Vector3).y >= STEEPEST and fits(at, 1.1):
			found.append(at.y)
		top = at.y - 0.02
	_columns[key] = found
	return found


## 두 자리 사이를 사람 폭으로 곧장 걸어갈 수 있는지(계단 포함). 바닥이 이어지고 어디에도 안 닿아야 한다.
func walk_clear(from: Vector3, to: Vector3) -> bool:
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var steps := maxi(ceili(flat / 0.25), 1)
	var last := from.y
	for step in steps + 1:
		var at := from.lerp(to, float(step) / steps)
		var hit := ray(Vector3(at.x, last + 0.35, at.z), Vector3(at.x, last - 0.35, at.z))
		if hit.is_empty():
			return false
		last = (hit["position"] as Vector3).y
		if not fits(Vector3(at.x, last, at.z)):
			return false
	return absf(last - to.y) < 0.2


## 남쪽 벽에서 북쪽 벽까지 눈높이가 한 번도 안 막히는 세로줄들의 x(1 m 간격).
func open_columns() -> Array:
	var size: Vector2 = map.get("arena_size")
	var open: Array = []
	for x in range(-int(size.x / 2.0) + 1, int(size.x / 2.0)):
		var from := Vector3(x, EYE, size.y / 2.0 - 0.2)
		if ray(from, Vector3(x, EYE, -size.y / 2.0 + 0.2)).is_empty():
			open.append(x)
	return open


## 맨바닥과 높은 바닥에 step(m) 간격으로 고른 자리들.
func spots(step: float) -> Array:
	var size: Vector2 = map.get("arena_size")
	var found: Array = []
	var x := -size.x / 2.0 + 1.0
	while x < size.x / 2.0:
		var z := -size.y / 2.0 + 1.0
		while z < size.y / 2.0:
			for y: float in floors(x, z):
				if y < 3.6 and fits(Vector3(x, y, z)):
					found.append(Vector3(x, y, z))
			z += step
		x += step
	return found


## 이 스폰이 상대 쪽 바닥(가운데 선에서 8 m 넘어온 곳까지)의 몇 할에서 보이는지.
## own이면 우리 쪽 바닥(8 m부터 진영 앞 near까지)에서: 적이 우리 마당까지 들어왔을 때다.
func exposure(spawn: Vector3, all_spots: Array, own := false, near := 28.0) -> float:
	var side := signf(spawn.z)
	var seen := 0
	var total := 0
	for spot: Vector3 in all_spots:
		var depth := spot.z * side
		if depth > (near if own else 8.0) or own and depth < 8.0:
			continue
		total += 1
		if sees(spawn, spot):
			seen += 1
	return float(seen) / maxi(total, 1)


## 거점 원(반지름 radius)에 닿는 엄폐물 수: [낮은 것(0.8~2 m), 높은 것(2 m 이상)]. 가는 기둥은 세지 않는다.
func zone_cover(center: Vector3, radius: float) -> Vector2i:
	var count := Vector2i.ZERO
	for box: Array in map.get("layout_boxes"):
		var middle: Vector3 = box[0]
		var size: Vector3 = box[1]
		var top := middle.y + size.y * 0.5 - center.y
		if str(box[2]) == "ramp" or middle.y - size.y * 0.5 - center.y > 0.6 or top < 0.8:
			continue
		if maxf(size.x, size.z) < COVER_WIDTH:
			continue
		var gap := Turned.gap(box, center)
		if Vector2(maxf(gap.x, 0.0), maxf(gap.z, 0.0)).length() <= radius:
			count += Vector2i(0, 1) if top >= 2.0 else Vector2i(1, 0)
	return count


## 스폰에서 걷기, 뛰어넘기, 뛰어내리기, 건너뛰기로 닿는 모든 바닥: 자리(x, y, z) 목록.
func reachable() -> Array:
	var size: Vector2 = map.get("arena_size")
	var limit := Vector2(size.x, size.y) / 2.0 + Vector2.ONE * OUTSIDE
	var seen := {}
	var queue: Array = []
	for index in int(map.call("spawn_count")):
		var at: Vector3 = (map.call("spawn_point", index) as Transform3D).origin
		at = Vector3(snappedf(at.x, CELL), 0.0, snappedf(at.z, CELL))
		_visit(at, seen, queue)
	while not queue.is_empty():
		var at: Vector3 = queue.pop_back()
		if absf(at.x) > limit.x or absf(at.z) > limit.y:
			continue
		var edge := false
		for step: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var x := at.x + step.x * CELL
			var z := at.z + step.y * CELL
			var level := false
			for y: float in floors(x, z):
				level = level or absf(y - at.y) < 0.5
				if y - at.y <= VAULT and _passable(at, Vector3(x, y, z)):
					_visit(Vector3(x, y, z), seen, queue)
			edge = edge or not level
		if edge and at.y > 0.9:
			for turn in 8:
				_leap(at, Vector2.from_angle(turn * TAU / 8.0), seen, queue)
	return seen.values()


func _visit(at: Vector3, seen: Dictionary, queue: Array) -> void:
	var key := Vector3i((at / Vector3(CELL, 0.25, CELL)).round())
	if not seen.has(key):
		seen[key] = at
		queue.append(at)


## 이웃한 칸으로 넘어갈 수 있는지: 높은 쪽 발 위로 무릎과 가슴 높이가 비어 있어야 한다.
func _passable(from: Vector3, to: Vector3) -> bool:
	var base := maxf(from.y, to.y)
	for height: float in [0.35, 1.0]:
		var a := Vector3(from.x, base + height, from.z)
		if not ray(a, Vector3(to.x, base + height, to.z), WORLD | CLIP).is_empty():
			return false
	return true


## 가장자리에서 direction으로 힘껏 뛰었을 때 내려앉는 바닥.
func _leap(from: Vector3, direction: Vector2, seen: Dictionary, queue: Array) -> void:
	var at := from
	var speed := LEAP_RISE
	for step in 16:
		var next := at + Vector3(direction.x, 0.0, direction.y) * LEAP_SPEED * 0.08
		next.y += speed * 0.08 - GRAVITY * 0.5 * 0.08 * 0.08
		speed -= GRAVITY * 0.08
		var middle := Vector3.UP * 0.6
		if not ray(at + middle, next + middle, WORLD | CLIP).is_empty():
			return
		if speed < 0.0:
			var x := snappedf(next.x, CELL)
			var z := snappedf(next.z, CELL)
			for y: float in floors(x, z):
				if y <= at.y + 0.1 and y >= next.y:
					_visit(Vector3(x, y, z), seen, queue)
					return
		if next.y < BELOW:
			return
		at = next
