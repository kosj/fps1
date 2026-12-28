extends RefCounted
## 리스폰 위치 선택. 후보마다 점수를 매겨 가장 좋은 곳을 고른다.
## - 가까운 적, 적에게 보이는 자리, 방금 누가 죽은 자리, 팀원이 서 있거나 방금 쓴 자리를 피한다.
## - 팀이 있는 방식은 자기 진영을 쓰되, 진영이 뚫려 모두 위험하면 상대 진영의 빈 곳으로 뒤집힌다.
## - 개인전과 생존의 적은 맵 전체(스폰 자리와 이동 그래프 지점)에서 고른다.
## 판을 시작할 때도 같은 점수를 쓰므로 팀원이 한 점에 겹쳐 서지 않는다.

const EYE := Vector3(0.0, 1.5, 0.0)
const WORLD_MASK := 1
## 적이 이보다 멀면 더 멀어도 좋아지지 않는다(m).
const FAR_ENOUGH := 40.0
const NEAR_ENEMY := 16.0
const NEAR_PENALTY := 60.0
## 적이 이 거리 안에서 이 자리를 볼 수 있으면(벽이 가리지 않으면) 깎는 점수.
const SIGHT_RANGE := 55.0
const SIGHT_PENALTY := 30.0
const CROWD_RADIUS := 2.0
const CROWD_PENALTY := 90.0
## 방금 쓴 자리와 방금 누가 죽은 자리를 기억하는 시간(초).
const USED_TIME := 3.0
const USED_PENALTY := 45.0
const DEATH_TIME := 7.0
const DEATH_RADIUS := 10.0
const DEATH_PENALTY := 12.0
## 상대 진영의 자리를 고를 때 깎는 점수.
const AWAY_PENALTY := 55.0
const LUCK := 9.0

var _clock := 0.0
## 방금 쓴 자리와 죽은 자리: [위치, 시각].
var _used: Array = []
var _deaths: Array = []


func tick(delta: float) -> void:
	_clock += delta


func reset() -> void:
	_used.clear()
	_deaths.clear()


func note_death(at: Vector3) -> void:
	_deaths.append([at, _clock])
	if _deaths.size() > 24:
		_deaths.pop_front()


## id가 태어날 자리. open이면 팀 진영을 따지지 않는다.
func choose(map: Node3D, peers: Dictionary, id: int, team: int, open: bool) -> Transform3D:
	var enemies: Array = []
	var allies: Array = []
	for other: int in peers:
		if other == id or not peers[other]["player"].alive:
			continue
		var list := allies if int(peers[other]["team"]) == team else enemies
		list.append(peers[other]["player"].global_position)
	var best := Transform3D.IDENTITY
	var best_score := -INF
	for spot: Array in _candidates(map, team, open):
		var place: Transform3D = spot[0]
		var score := float(spot[1]) + randf() * LUCK + _rate(place.origin, enemies, allies)
		if score <= best_score:
			continue
		score -= SIGHT_PENALTY * _watchers(map, place.origin, enemies)
		if score > best_score:
			best = place
			best_score = score
	_used.append([best.origin, _clock])
	if _used.size() > 16:
		_used.pop_front()
	return best


## 후보: [자리, 처음 점수].
static func _candidates(map: Node3D, team: int, open: bool) -> Array:
	var own: Array = range(int(map.call("spawn_count")))
	if not open and map.has_method("spawn_indices_for"):
		own = map.call("spawn_indices_for", team)
	var spots: Array = []
	for index in int(map.call("spawn_count")):
		spots.append([map.call("spawn_point", index), 0.0 if own.has(index) else -AWAY_PENALTY])
	if open and map.has_method("nav_points"):
		for point: Vector3 in map.call("nav_points"):
			# 맵 가운데를 보고 선다.
			var yaw := atan2(point.x, point.z) if Vector2(point.x, point.z).length() > 1.0 else 0.0
			spots.append([Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), point), 0.0])
	return spots


## 거리로 정해지는 점수(시야는 광선을 쏴야 해서 따로 잰다).
func _rate(at: Vector3, enemies: Array, allies: Array) -> float:
	var score := 0.0
	var nearest := FAR_ENOUGH
	for enemy: Vector3 in enemies:
		nearest = minf(nearest, at.distance_to(enemy))
	score += nearest
	if nearest < NEAR_ENEMY:
		score -= NEAR_PENALTY * (1.0 - nearest / NEAR_ENEMY) + 20.0
	for ally: Vector3 in allies:
		if at.distance_to(ally) < CROWD_RADIUS:
			score -= CROWD_PENALTY
	for row: Array in _used:
		if _clock - float(row[1]) < USED_TIME and at.distance_to(row[0]) < CROWD_RADIUS:
			score -= USED_PENALTY
	for row: Array in _deaths:
		if _clock - float(row[1]) < DEATH_TIME and at.distance_to(row[0]) < DEATH_RADIUS:
			score -= DEATH_PENALTY
	return score


## 이 자리를 볼 수 있는 적의 수(최대 2).
static func _watchers(map: Node3D, at: Vector3, enemies: Array) -> int:
	if not map.is_inside_tree():
		return 0
	var space := map.get_world_3d().direct_space_state
	var found := 0
	for enemy: Vector3 in enemies:
		if found >= 2 or at.distance_to(enemy) > SIGHT_RANGE:
			continue
		var query := PhysicsRayQueryParameters3D.create(at + EYE, enemy + EYE, WORLD_MASK)
		if space.intersect_ray(query).is_empty():
			found += 1
	return found
