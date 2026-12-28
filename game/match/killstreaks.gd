extends RefCounted
## 킬스트릭. Modern Warfare 2(2009)의 구성을 따른다.
## - 죽지 않고 3킬이면 UAV, 4킬이면 카운터 UAV, 6킬이면 정밀 공습을 얻는다. 계속 살아 있으면
##   6킬마다 처음부터 다시 얻는다(9킬 UAV, 10킬 카운터 UAV, 12킬 공습 ...). 죽으면 연속 킬 수만
##   0이 되고, 얻어 둔 킬스트릭은 쓸 때까지 남는다(판이 끝나면 사라진다).
## - UAV: 30초 동안 우리 팀 미니맵에 적 전원이 3초마다 드러난다.
## - 카운터 UAV: 30초 동안 상대 팀 미니맵을 방해해 아무것도 보이지 않게 한다.
## - 정밀 공습: 조준한 곳을 가운데로, 바라보는 방향을 따라 폭탄 다섯 발이 3초 뒤 차례로 떨어진다.
##   부른 사람과 그 팀은 다치지 않는다.
## - 봇은 얻자마자 쓴다(공습은 가장 가까운 적에게, 카운터 UAV는 상대 UAV가 떠 있을 때).
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)에서만 돌고, 클라이언트는 status_for 결과를 받는다.

const KINDS := ["uav", "counter_uav", "airstrike"]
const COST := {"uav": 3, "counter_uav": 4, "airstrike": 6}
const TITLES := {"uav": "UAV", "counter_uav": "COUNTER-UAV", "airstrike": "PRECISION AIRSTRIKE"}
const DURATION := 30.0
const BOMBS := 5
const BOMB_SPACING := 5.0
## 부른 뒤 첫 폭탄까지(초)와 폭탄 사이 간격(초).
const STRIKE_DELAY := 3.0
const BOMB_INTERVAL := 0.18
## 조준한 곳이 이보다 멀거나 하늘이면 이 거리에 떨어뜨린다(m).
const STRIKE_REACH := 70.0
const WORLD_MASK := 1

## 끄면 연속 킬은 세지만 킬스트릭을 주지 않는다(커스텀 규칙).
var enabled := true
## 모두에게 더하는 킬 수(커스텀 규칙. 음수면 빨리 얻는다)와, 미니맵의 적: "uav"(UAV가 있을 때만),
## "always"(늘), "never"(UAV를 써도 안 보임).
var extra_cost := 0
var radar := "uav"
## 팀별 UAV 남은 시간(초). 개인전은 한 사람이 한 팀이라 참가자 수만큼 늘어난다.
var uav_left := [0.0, 0.0]
## 팀별 미니맵 방해 남은 시간(초). 상대가 카운터 UAV를 쓰면 켜진다.
var jam_left := [0.0, 0.0]
## 팀별로 자기가 쓴 카운터 UAV의 남은 시간(초).
var counter_left := [0.0, 0.0]
## 지금까지 쓴 킬스트릭 수(자동 테스트 통계).
var used := 0
## 진행 중인 공습. 각 항목은 [번호, 부른 사람 id, 팀, 폭탄 지점들, 첫 폭탄까지 남은 시간, 떨어진 수].
var strikes: Array = []
var _next_strike := 1


## 킬 하나를 반영한다. 자살이나 사고사면 killer는 빈 사전.
func on_kill(killer: Dictionary, victim: Dictionary) -> void:
	victim["streak"] = 0
	if killer.is_empty():
		return
	var streak := int(killer.get("streak", 0)) + 1
	killer["streak"] = streak
	if not enabled:
		return
	for kind: String in KINDS:
		if lap_kills(streak, extra_cost) != int(COST[kind]) + extra_cost:
			continue
		var ready := ready_list(killer)
		if not ready.has(kind):
			ready.append(kind)


## 커스텀 규칙에서 켜고 끄기, 필요한 킬 수, 미니맵을 읽는다.
func use_rules(custom) -> void:
	enabled = bool(custom.value("streaks"))
	extra_cost = int(custom.value("streak_cost"))
	radar = str(custom.value("radar"))


## 킬스트릭 한 바퀴(보통 6킬) 안에서 몇 번째 킬인지. 바퀴가 끝나면 다시 1부터.
static func lap_kills(streak: int, extra := 0) -> int:
	return (streak - 1) % (int(COST["airstrike"]) + extra) + 1 if streak > 0 else 0


## 한 틱: 효과 시간을 줄이고, 플레이어가 누른 킬스트릭 버튼(player.streak_request)과 봇의 킬스트릭을
## 처리한다. 이번 틱에 떨어진 공습 폭탄을 [부른 사람 id, 위치]로 돌려준다.
func tick(peers: Dictionary, delta: float) -> Array:
	for left: Array in [uav_left, jam_left, counter_left]:
		for team in left.size():
			left[team] = maxf(float(left[team]) - delta, 0.0)
	for id: int in peers:
		var entry: Dictionary = peers[id]
		_make_room(int(entry["team"]))
		var player = entry["player"]
		if not player.get("alive"):
			player.set("streak_request", 0)
			continue
		if str(entry.get("kind", "")) == "bot":
			var ready := ready_list(entry)
			if ready.is_empty():
				continue
			# 봇은 카운터 UAV를 상대 UAV가 떠 있을 때만 쓴다(사람의 미니맵이 너무 자주 막히지 않게).
			var enemy_uav := _others(uav_left, int(entry["team"])) > 0.0
			for kind: String in ready.duplicate():
				if kind != "counter_uav" or enemy_uav:
					use(entry, kind, id, peers)
			continue
		var slot := int(player.get("streak_request"))
		player.set("streak_request", 0)
		if slot > 0 and slot <= KINDS.size():
			use(entry, KINDS[slot - 1], id, peers)
	return _drop_bombs(delta)


## 얻어 둔 킬스트릭을 쓴다. 없거나(공습이면) 노릴 곳이 없으면 false.
func use(entry: Dictionary, kind: String, id := 0, peers := {}) -> bool:
	var ready := ready_list(entry)
	if not ready.has(kind):
		return false
	var team := int(entry["team"])
	_make_room(team)
	if kind == "airstrike":
		var points := _strike_points_for(entry, id, peers)
		if points.is_empty():
			return false
		call_strike(id, team, points)
	match kind:
		"uav":
			uav_left[team] = DURATION
		"counter_uav":
			counter_left[team] = DURATION
			for other in jam_left.size():
				if other != team:
					jam_left[other] = DURATION
	ready.erase(kind)
	used += 1
	return true


## 공습을 예약한다. points는 폭탄이 떨어질 곳(차례대로).
func call_strike(owner_id: int, team: int, points: Array) -> void:
	strikes.append([_next_strike, owner_id, team, points, STRIKE_DELAY, 0])
	_next_strike += 1


## 공습 폭탄 지점. origin에서 direction으로 쏜 광선이 닿은 곳(없으면 STRIKE_REACH 앞)을 가운데로,
## heading(수평) 방향으로 BOMB_SPACING 간격의 BOMBS개 지점을 잡고, 각 지점은 위에서 내려 쏜 광선이
## 처음 닿는 곳(지붕이면 지붕)으로 내린다. ray는 (출발, 방향) -> 맞은 위치 또는 null.
static func strike_points(
	origin: Vector3, direction: Vector3, heading: Vector3, ray: Callable
) -> Array:
	var hit = ray.call(origin, direction)
	var target: Vector3 = hit if hit != null else origin + direction * STRIKE_REACH
	var along := Vector3(heading.x, 0.0, heading.z)
	along = along.normalized() if along.length() > 0.01 else Vector3.FORWARD
	var points: Array = []
	for index in BOMBS:
		var offset := (index - (BOMBS - 1) / 2.0) * BOMB_SPACING
		var above := Vector3(target.x, 40.0, target.z) + along * offset
		var ground = ray.call(above, Vector3.DOWN)
		points.append(ground if ground != null else Vector3(above.x, 0.0, above.z))
	return points


## 한 참가자의 HUD 상태:
## [연속 킬, 준비된 킬스트릭(KINDS 순서 비트), 우리 UAV, 상대 UAV, 우리 미니맵 방해, 상대 미니맵 방해,
##  공습 목록([번호, 팀, 폭탄 지점들, 첫 폭탄까지 남은 시간])]. 시간은 남은 초.
func status_for(entry: Dictionary) -> Array:
	var team := int(entry["team"])
	_make_room(team)
	var mask := 0
	var ready := ready_list(entry)
	for index in KINDS.size():
		if ready.has(KINDS[index]):
			mask |= 1 << index
	var strike_rows: Array = []
	for strike: Array in strikes:
		strike_rows.append([strike[0], strike[2], strike[3], snappedf(float(strike[4]), 0.02)])
	var own_uav := DURATION if radar == "always" else float(uav_left[team])
	return [
		int(entry.get("streak", 0)), mask,
		0.0 if radar == "never" else snappedf(own_uav, 0.1),
		snappedf(_others(uav_left, team), 0.1),
		snappedf(jam_left[team], 0.1), snappedf(counter_left[team], 0.1), strike_rows,
	]


## 이 팀의 미니맵에 적이 모두 보이는 때인지(UAV가 떠 있고 방해받지 않는다). 봇이 읽는다.
func sees_all(team: int) -> bool:
	if radar != "uav":
		return radar == "always"
	return team < uav_left.size() and float(uav_left[team]) > 0.0 and float(jam_left[team]) <= 0.0


## 나 말고 다른 팀들의 값 중 가장 큰 것.
static func _others(left: Array, team: int) -> float:
	var most := 0.0
	for other in left.size():
		if other != team:
			most = maxf(most, float(left[other]))
	return most


func _make_room(team: int) -> void:
	while uav_left.size() <= team:
		uav_left.append(0.0)
		jam_left.append(0.0)
		counter_left.append(0.0)


## 새 판: 효과와 공습, 모두의 연속 킬, 얻어 둔 킬스트릭을 지운다.
func reset(peers: Dictionary) -> void:
	uav_left = [0.0, 0.0]
	jam_left = [0.0, 0.0]
	counter_left = [0.0, 0.0]
	strikes.clear()
	for id: int in peers:
		var entry: Dictionary = peers[id]
		entry["streak"] = 0
		entry["streaks"] = []


static func ready_list(entry: Dictionary) -> Array:
	if not entry.has("streaks"):
		entry["streaks"] = []
	return entry["streaks"]


## 때가 된 폭탄을 떨어뜨리고, 다 떨어진 공습은 1초 뒤 지운다(클라이언트가 끝까지 보게).
func _drop_bombs(delta: float) -> Array:
	var bombs: Array = []
	for strike: Array in strikes:
		strike[4] = float(strike[4]) - delta
		while int(strike[5]) < BOMBS and float(strike[4]) <= -int(strike[5]) * BOMB_INTERVAL + 1e-4:
			bombs.append([strike[1], strike[3][strike[5]]])
			strike[5] = int(strike[5]) + 1
	strikes = strikes.filter(func(strike: Array) -> bool:
		return float(strike[4]) > -(BOMBS * BOMB_INTERVAL + 1.0))
	return bombs


## 공습을 노릴 곳. 사람은 조준한 곳, 봇은 가장 가까운 살아 있는 적.
func _strike_points_for(entry: Dictionary, id: int, peers: Dictionary) -> Array:
	var player = entry["player"]
	if not player is Node3D or not (player as Node3D).is_inside_tree():
		return []
	var body := player as Node3D
	var ray := func(from: Vector3, direction: Vector3) -> Variant:
		var query := PhysicsRayQueryParameters3D.create(from, from + direction * 120.0, WORLD_MASK)
		var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
		return hit["position"] if not hit.is_empty() else null
	if str(entry.get("kind", "")) != "bot":
		var head := body.get_node_or_null("Head") as Node3D
		var aim := -(head if head != null else body).global_transform.basis.z
		return strike_points(player.eye_position(), aim, aim, ray)
	var nearest: Node3D = null
	for other: int in peers:
		var target = peers[other]["player"]
		if other == id or int(peers[other]["team"]) == int(entry["team"]) or not target.alive:
			continue
		if nearest == null or body.global_position.distance_to(target.global_position) \
				< body.global_position.distance_to(nearest.global_position):
			nearest = target
	if nearest == null:
		return []
	var heading := nearest.global_position - body.global_position
	return strike_points(nearest.global_position + Vector3.UP * 30.0, Vector3.DOWN, heading, ray)
