extends RefCounted
## 리스폰 위치 선택. 후보마다 점수를 매겨 가장 좋은 곳을 고른다.
## - 가까운 적, 적에게 보이는 자리, 방금 누가 죽은 자리, 팀원이 서 있거나 방금 쓴 자리를 피한다.
## - 팀이 있는 방식은 자기 진영을 쓰되, 진영이 뚫려 모두 위험하면 상대 진영의 빈 곳으로 뒤집힌다.
## - 뒤쪽 스폰도 서쪽과 동쪽 무리로 나누어 몫을 둔다(BACK_SHARE). 한 구석에서만 나오면 그 앞이 막힌다.
## - 갇힌 팀(최근 목숨 LIVES개의 가운데 값이 SHORT_LIFE초보다 짧다)은 두 팀의 진영을 통째로 맞바꾼다(_swapped).
##   한 팀만 옮기면 상대가 되살아나는 자리 한가운데에 떨어지지만, 상대는 이미 우리 진영에 들어와 있으므로
##   맞바꾸면 두 팀 모두 자기편 곁에서 나온다. 다음에 또 갇히면 다시 맞바꾼다.
## - 진영은 뒤쪽 스폰과 서로 다른 옆길에 있는 앞쪽 스폰 무리들(맵이 번호를 매긴다)이다. 앞쪽은 판이 자리를
##   잡은 뒤에만, 적이 나가는 길목에 붙어 있지 않을 때 쓴다. 한 무리의 앞이 막히면 다른 무리에서 나온다.
## - 어디서 나올지 외워서 기다리지 못하게, 앞쪽 무리는 쓸 때마다 점수가 깎이고 몫도 정해져 있다: 팀의
##   최근 리스폰 BIRTHS번 가운데 GROUP_SHARE번까지만 한 무리에서 나온다.
## - 목표가 있는 방식은 우리가 가진 거점이나 다음 하드포인트로 가는 길목에 가까운 자리를 더 쳐준다.
## - 개인전과 생존의 적은 맵 전체(스폰 자리와 이동 그래프 지점)에서 고른다.
## 판을 시작할 때도 같은 점수를 쓰므로 팀원이 한 점에 겹쳐 서지 않는다.

const Participant := preload("res://game/net/participant.gd")

const EYE := Vector3(0.0, 1.5, 0.0)
const WORLD_MASK := 1
## 적이 이보다 멀면 더 멀어도 좋아지지 않는다(m).
const FAR_ENOUGH := 34.0
const NEAR_ENEMY := 16.0
const NEAR_PENALTY := 60.0
## 적이 이 거리 안에서 이 자리를 볼 수 있으면(벽이 가리지 않으면) 깎는 점수. 긴 길이 50 m를 넘으므로 그보다 멀리 본다.
const SIGHT_RANGE := 75.0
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
## 갇힌 팀: 최근 목숨 LIVES개의 가운데 값이 SHORT_LIFE초보다 짧은 팀. 상대 진영을 PINNED_AWAY만 깎고 견주어,
## 그쪽이 나으면 진영을 맞바꾼다. 앞쪽 스폰은 더 쳐주지 않는다(길목을 잡힌 팀을 그 앞으로 보내는 셈이다).
const LIVES := 6
const SHORT_LIFE := 8.0
const PINNED_AWAY := 20.0
const LUCK := 9.0
## 나가는 길목(스폰이 바라보는 쪽 EXIT m 앞)에서 이 거리 안에 있는 적 하나마다 깎는 점수(셋까지).
const EXIT := 6.0
const PRESSURE_RANGE := 20.0
const PRESSURE_PENALTY := 11.0
## 판을 시작하고 이만큼(초)은 앞쪽 스폰을 쓰지 않는다. 두 팀이 같은 거리에서 출발하게 한다.
const FRONT_DELAY := 15.0
const FRONT_PENALTY := 200.0
## 앞쪽 스폰은 등 뒤가 진영이 아니므로 더 까다롭다: 적이 이 거리 안에 있으면 가까울수록 더 깎는다.
const FRONT_NEAR := 27.0
const FRONT_RISK := 70.0
## 그런 적이 없으면 앞쪽을 조금 더 쳐준다: 다시 걸어오는 길이 짧고, 팀이 여러 길로 나뉜다.
const FRONT_DRAW := 6.0
## 팀마다 기억하는 최근 리스폰 수, 앞쪽 한 무리가 그 안에서 가질 수 있는 몫, 쓸 때마다 깎는 점수.
const BIRTHS := 10
const GROUP_SHARE := 4
const GROUP_TIRED := 4.0
const GROUP_FULL := 120.0
## 뒤쪽 스폰의 서쪽 무리와 동쪽 무리의 번호, 몫, 깎는 점수. 뒤쪽은 마지막 피난처라 앞쪽보다 훨씬 덜 깎는다:
## 한쪽이 정말 위험하면 몫을 넘겨서라도 다른 쪽에서 나온다.
const WEST := -1
const EAST := -2
const BACK_SHARE := 6
const BACK_TIRED := 2.0
const BACK_FULL := 24.0
## 팀이 최근 BIRTHS번 가운데 같은 자리(SAME_SPOT m 안)에서 나온 횟수마다 깎는 점수.
const SAME_SPOT := 1.0
const SPOT_TIRED := 5.0
## 목표에 가까운 자리에 더하는 점수: GOAL_NEAR m보다 가까우면(그 위에 서서 태어나면) 주지 않고,
## GOAL_FAR m까지 멀어지며 줄어든다.
const GOAL_NEAR := 9.0
const GOAL_FAR := 40.0
const HELD_BONUS := 16.0
const HILL_BONUS := 18.0

var _clock := 0.0
## 방금 쓴 자리와 죽은 자리: [위치, 시각].
var _used: Array = []
var _deaths: Array = []
## 팀 → 최근에 태어난 [무리의 번호, 자리]들.
var _births := {}
## 사람(Participant의 번호) → 태어난 시각, 팀 → 최근 목숨들의 길이(초).
var _born := {}
var _lives := {}
## 두 팀이 진영을 맞바꾸었는지.
var _swapped := false


func tick(delta: float) -> void:
	_clock += delta


func reset() -> void:
	_used.clear()
	_deaths.clear()
	_births.clear()
	_born.clear()
	_lives.clear()
	_swapped = false
	_clock = 0.0


## victim이 at에서 쓰러졌다. 얼마나 살았는지도 적어, 갇힌 팀을 알아본다.
func note_death(at: Vector3, victim: Participant = null) -> void:
	_deaths.append([at, _clock])
	if _deaths.size() > 24:
		_deaths.pop_front()
	if victim == null or not _born.has(victim.get_instance_id()):
		return
	var lives: Array = _lives.get_or_add(victim.team, [])
	lives.append(_clock - float(_born[victim.get_instance_id()]))
	if lives.size() > LIVES:
		lives.pop_front()


## 이 팀이 갇혀 있는지: 최근 목숨들이 나오자마자 끝났다.
func pinned(team: int) -> bool:
	var lives: Array = _lives.get(team, []).duplicate()
	lives.sort()
	return lives.size() == LIVES and (lives[LIVES / 2 - 1] + lives[LIVES / 2]) * 0.5 < SHORT_LIFE


## 두 팀이 진영을 맞바꾼 상태인지.
func swapped() -> bool:
	return _swapped


## 이 팀이 향할 곳: [위치, 점수]. 점령전은 우리가 가진(빼앗기고 있지 않은) 거점, 하드포인트는 지금 열린 곳
## (곧 옮기면 다음 곳). rules는 MatchRules. 목표가 없는 방식이면 빈 목록.
static func goals(rules, team: int) -> Array:
	var found: Array = []
	if rules.domination != null:
		for index in rules.domination.centers.size():
			var lost: bool = int(rules.domination.capturing[index]) == 1 - team
			if int(rules.domination.owners[index]) == team and not lost:
				found.append([rules.domination.centers[index], HELD_BONUS])
	elif rules.hardpoint != null and not rules.hardpoint.centers.is_empty():
		var hill = rules.hardpoint
		var place: int = hill.next_zone() if hill.revealing() else hill.active
		found.append([hill.centers[place], HILL_BONUS])
	return found


## id가 태어날 자리. open이면 팀 진영을 따지지 않는다. aims는 goals()의 목록.
func choose(
	map: Node3D, peers: Dictionary[int, Participant], id: int, team: int, open: bool,
	aims: Array = []
) -> Transform3D:
	var enemies: Array = []
	var allies: Array = []
	for other: int in peers:
		if other == id or not peers[other].player.alive:
			continue
		var list := allies if peers[other].team == team else enemies
		list.append(peers[other].player.global_position)
	var home := 1 - team if _swapped and not open else team
	var stuck := not open and pinned(team)
	var best: Array = [Transform3D.IDENTITY, 0.0, 0]
	var best_score := -INF
	for spot: Array in _candidates(map, home, open, PINNED_AWAY if stuck else AWAY_PENALTY):
		var place: Transform3D = spot[0]
		var score := float(spot[1]) + randf() * LUCK + _rate(place.origin, enemies, allies)
		score += _pull(place.origin, aims) - _pressure(place, enemies)
		if int(spot[2]) > 0:
			score += (0.0 if stuck else FRONT_DRAW) - _front_risk(place.origin, enemies)
			score -= FRONT_PENALTY if _clock < FRONT_DELAY else 0.0
		score -= 0.0 if open else _tired(team, spot[2], place.origin)
		if score <= best_score:
			continue
		score -= SIGHT_PENALTY * _watchers(map, place.origin, enemies)
		if score > best_score:
			best = spot
			best_score = score
	var at: Vector3 = (best[0] as Transform3D).origin
	if stuck and float(best[1]) < 0.0:
		_swap_sides()
	if not open:
		_note_birth(team, best[2], at)
	if peers.has(id):
		_born[peers[id].get_instance_id()] = _clock
	_used.append([at, _clock])
	if _used.size() > 16:
		_used.pop_front()
	return best[0]


## 두 팀의 진영을 맞바꾼다. 새 진영에서의 기록을 처음부터 다시 모은다.
func _swap_sides() -> void:
	_swapped = not _swapped
	_births.clear()
	_lives.clear()


func _note_birth(team: int, group: int, at: Vector3) -> void:
	var births: Array = _births.get_or_add(team, [])
	births.append([group, at])
	if births.size() > BIRTHS:
		births.pop_front()


## 이 팀이 방금까지 이 무리와 이 자리를 쓴 만큼 깎는 점수. 앞쪽 무리는 몫을 다 쓰면 다른 길이 정말 없을 때만 나온다.
func _tired(team: int, group: int, at: Vector3) -> float:
	var count := 0
	var cost := 0.0
	for birth: Array in _births.get(team, []):
		count += 1 if int(birth[0]) == group else 0
		cost += SPOT_TIRED if at.distance_to(birth[1]) < SAME_SPOT else 0.0
	if group > 0:
		return cost + (GROUP_FULL if count >= GROUP_SHARE else GROUP_TIRED * count)
	return cost + (BACK_FULL if count >= BACK_SHARE else BACK_TIRED * count)


## 후보: [자리, 처음 점수, 무리의 번호(앞쪽은 1과 2, 뒤쪽은 WEST와 EAST, 상대 진영의 것은 10만큼 더 멀리)].
## home은 지금 이 팀이 쓰는 진영, away_cost는 상대 진영의 자리에서 깎는 점수.
static func _candidates(map: Node3D, home: int, open: bool, away_cost: float) -> Array:
	var own: Array = range(int(map.call("spawn_count")))
	if not open and map.has_method("spawn_indices_for"):
		own = map.call("spawn_indices_for", home)
	var spots: Array = []
	for index in int(map.call("spawn_count")):
		var group: int = map.call("spawn_group", index) if map.has_method("spawn_group") else 0
		var place: Transform3D = map.call("spawn_point", index)
		var away := not own.has(index)
		if group == 0:
			group = WEST if place.origin.x < 0.0 else EAST
		group += 10 * signi(group) if away else 0
		spots.append([place, -away_cost if away else 0.0, group])
	if open and map.has_method("nav_points"):
		for point: Vector3 in map.call("nav_points"):
			# 맵 가운데를 보고 선다.
			var yaw := atan2(point.x, point.z) if Vector2(point.x, point.z).length() > 1.0 else 0.0
			spots.append([Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), point), 0.0, 0])
	return spots


## 목표에 가까운 만큼 더하는 점수. 목표가 여럿이면 가장 큰 하나.
static func _pull(at: Vector3, aims: Array) -> float:
	var best := 0.0
	for aim: Array in aims:
		var gap := at.distance_to(aim[0])
		if gap >= GOAL_NEAR:
			best = maxf(best, float(aim[1]) * clampf(inverse_lerp(GOAL_FAR, GOAL_NEAR, gap), 0.0, 1.0))
	return best


## 이 자리에서 나가는 길목에 적이 몰려 있는 만큼 깎는 점수.
static func _pressure(place: Transform3D, enemies: Array) -> float:
	var exit := place.origin - place.basis.z * EXIT
	var count := 0
	for enemy: Vector3 in enemies:
		if exit.distance_to(enemy) < PRESSURE_RANGE:
			count += 1
	return PRESSURE_PENALTY * mini(count, 3)


## 앞쪽 스폰에서 태어나기에 적이 너무 가까운 만큼 깎는 점수.
static func _front_risk(at: Vector3, enemies: Array) -> float:
	var nearest := FRONT_NEAR
	for enemy: Vector3 in enemies:
		nearest = minf(nearest, at.distance_to(enemy))
	return FRONT_RISK * (1.0 - nearest / FRONT_NEAR)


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
