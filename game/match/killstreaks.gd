extends RefCounted
## 킬스트릭. Modern Warfare 2(2009)처럼 다섯 가지 가운데 셋을 골라 든다(game/match/field_kit.gd).
## - 죽지 않고 정해진 만큼 잡으면 얻는다: 3킬 UAV, 4킬 카운터 UAV, 5킬 보급, 6킬 정밀 공습, 8킬 융단 폭격.
##   계속 살아 있으면 고른 것 가운데 가장 비싼 것의 킬마다 처음부터 다시 얻는다(기본 구성은 6킬이 한 바퀴:
##   9킬 UAV, 10킬 카운터 UAV, 12킬 공습 ...). 죽으면 연속 킬 수만 0이 되고, 얻어 둔 킬스트릭은 쓸 때까지
##   남는다(판이 끝나면 사라진다).
## - UAV: 30초 동안 우리 팀 미니맵에 적 전원이 3초마다 드러난다.
## - 카운터 UAV: 30초 동안 상대 팀 미니맵을 방해해 아무것도 보이지 않게 한다.
## - 정밀 공습: 조준한 곳을 가운데로, 바라보는 방향을 따라 폭탄 다섯 발이 3초 뒤 차례로 떨어진다.
##   부른 사람과 그 팀은 다치지 않는다.
## - 보급: 나와 12 m 안의 우리 편이 체력을 다 채우고 방탄복(체력 +50, 저절로 차오르지 않는다)을 입고,
##   탄창과 수류탄을 채운다.
## - 융단 폭격: 정밀 공습과 같은 식으로 여섯 발씩 두 줄, 모두 열두 발이 떨어진다.
## - 봇은 얻자마자 쓴다(공습은 가장 가까운 적에게, 카운터 UAV는 상대 UAV가 떠 있을 때).
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)에서만 돌고, 클라이언트는 status_for 결과를 받는다.

## 번호를 저장하고 주고받으므로 차례를 바꾸지 않고 뒤에만 붙인다.
const KINDS := ["uav", "counter_uav", "airstrike", "resupply", "carpet"]
const COST := {"uav": 3, "counter_uav": 4, "airstrike": 6, "resupply": 5, "carpet": 8}
const TITLES := {
	"uav": "UAV", "counter_uav": "COUNTER-UAV", "airstrike": "PRECISION AIRSTRIKE",
	"resupply": "RESUPPLY", "carpet": "CARPET BOMBING",
}
const NOTES := {
	"uav": "Every enemy on your team's minimap for 30 s",
	"counter_uav": "Blanks the enemy minimap for 30 s",
	"airstrike": "Five bombs along your aim, 3 s after the call",
	"resupply": "Full health, 50 armor, ammo and grenades for you and allies within 12 m",
	"carpet": "Twelve bombs in two rows along your aim",
}
## 고르지 않았을 때의 셋.
const DEFAULT := ["uav", "counter_uav", "airstrike"]
## 노리는 곳에 떨어지는 것. 버튼을 누르고 있는 동안 자리를 보여 주고 놓으면 부른다.
const STRIKES := ["airstrike", "carpet"]
const DURATION := 30.0
const BOMBS := 5
const BOMB_SPACING := 5.0
## 융단 폭격: 줄 수, 한 줄의 폭탄 수, 줄 사이(m).
const CARPET_ROWS := 2
const CARPET_BOMBS := 6
const CARPET_GAP := 9.0
## 보급: 우리 편에게도 미치는 거리(m)와 방탄복(최대 체력 위로 더하는 체력).
const SUPPLY_REACH := 12.0
const ARMOR := 50.0
## 봇은 체력이 이 비율보다 낮은 사람이 곁에 있으면 보급을 부른다.
const HURT := 0.65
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
	var picks := picks_of(killer)
	for kind: String in picks:
		if lap_kills(streak, extra_cost, picks) != int(COST[kind]) + extra_cost:
			continue
		var ready := ready_list(killer)
		if not ready.has(kind):
			ready.append(kind)


## 커스텀 규칙에서 켜고 끄기, 필요한 킬 수, 미니맵을 읽는다.
func use_rules(custom) -> void:
	enabled = bool(custom.value("streaks"))
	extra_cost = int(custom.value("streak_cost"))
	radar = str(custom.value("radar"))


## 이 참가자가 고른 킬스트릭 셋(싼 것부터, 버튼 칸의 차례). 살아 있는 몸이 든 것을 따른다.
static func picks_of(entry: Dictionary) -> Array:
	var picks: Variant = entry["player"].get("streak_kinds") if entry.has("player") else null
	return picks if picks is Array and not (picks as Array).is_empty() else DEFAULT


## 고른 것 가운데 가장 비싼 것의 킬 수. 이만큼이 한 바퀴다.
static func lap_length(picks: Array = DEFAULT) -> int:
	return picks.reduce(func(most: int, kind: String) -> int: return maxi(most, COST[kind]), 1)


## 킬스트릭 한 바퀴(기본 구성은 6킬) 안에서 몇 번째 킬인지. 바퀴가 끝나면 다시 1부터.
static func lap_kills(streak: int, extra := 0, picks: Array = DEFAULT) -> int:
	return (streak - 1) % maxi(lap_length(picks) + extra, 1) + 1 if streak > 0 else 0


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
			for kind: String in ready.duplicate():
				if _bot_wants(entry, kind, peers):
					use(entry, kind, id, peers)
			continue
		var slot := int(player.get("streak_request"))
		player.set("streak_request", 0)
		var picks := picks_of(entry)
		if slot > 0 and slot <= picks.size():
			use(entry, picks[slot - 1], id, peers)
	return _drop_bombs(delta)


## 얻어 둔 킬스트릭을 쓴다. 없거나(공습이면) 노릴 곳이 없으면 false.
func use(entry: Dictionary, kind: String, id := 0, peers := {}) -> bool:
	var ready := ready_list(entry)
	if not ready.has(kind):
		return false
	var team := int(entry["team"])
	_make_room(team)
	if kind in STRIKES:
		var points := _strike_points_for(entry, id, peers, kind == "carpet")
		if points.is_empty():
			return false
		call_strike(id, team, points)
	match kind:
		"resupply":
			_resupply(entry, peers)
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


## 봇이 지금 쓸지. 카운터 UAV는 상대 UAV가 떠 있을 때만(사람의 미니맵이 너무 자주 막히지 않게), 보급은
## 나나 곁의 우리 편이 다쳤을 때만 쓴다.
func _bot_wants(entry: Dictionary, kind: String, peers: Dictionary) -> bool:
	if kind == "counter_uav":
		return _others(uav_left, int(entry["team"])) > 0.0
	return kind != "resupply" or _near_mates(entry, peers).any(func(mate: Dictionary) -> bool:
		return mate["player"].health < _full_health(mate) * HURT)


static func _full_health(entry: Dictionary) -> float:
	var own := float(entry.get("max_health", 0.0))
	return own if own > 0.0 else float(entry["player"].max_health)


## 보급이 닿는 사람들(부른 사람도 든다).
static func _near_mates(entry: Dictionary, peers: Dictionary) -> Array:
	var at: Vector3 = entry["player"].global_position
	return peers.values().filter(func(other: Dictionary) -> bool:
		return int(other["team"]) == int(entry["team"]) and other["player"].alive \
			and at.distance_to(other["player"].global_position) <= SUPPLY_REACH)


## 부른 사람과 가까운 우리 편의 체력, 방탄복, 탄, 수류탄을 채운다. 받은 횟수를 적어 화면에 알린다.
static func _resupply(entry: Dictionary, peers: Dictionary) -> void:
	for other: Dictionary in _near_mates(entry, peers):
		var player = other["player"]
		player.health = _full_health(other) + ARMOR
		player.weapon.fill_magazines()
		player.grenades = maxi(player.grenades, player.frags_per_life)
		player.flashes = maxi(player.flashes, player.flashes_per_life)
		other["supplied"] = int(other.get("supplied", 0)) + 1


## 공습을 예약한다. points는 폭탄이 떨어질 곳(차례대로).
func call_strike(owner_id: int, team: int, points: Array) -> void:
	strikes.append([_next_strike, owner_id, team, points, STRIKE_DELAY, 0])
	_next_strike += 1


## 공습 폭탄 지점. origin에서 direction으로 쏜 광선이 닿은 곳(없으면 STRIKE_REACH 앞)을 가운데로,
## heading(수평) 방향으로 BOMB_SPACING 간격의 BOMBS개 지점을 잡고, 각 지점은 위에서 내려 쏜 광선이
## 처음 닿는 곳(지붕이면 지붕)으로 내린다. ray는 (출발, 방향) -> 맞은 위치 또는 null.
## carpet이면 CARPET_BOMBS개씩 나란한 두 줄이고, 앞에서부터 좌우 번갈아 떨어진다.
static func strike_points(
	origin: Vector3, direction: Vector3, heading: Vector3, ray: Callable, carpet := false
) -> Array:
	var hit = ray.call(origin, direction)
	var target: Vector3 = hit if hit != null else origin + direction * STRIKE_REACH
	var along := Vector3(heading.x, 0.0, heading.z)
	along = along.normalized() if along.length() > 0.01 else Vector3.FORWARD
	var points: Array = []
	var rows := CARPET_ROWS if carpet else 1
	var length := CARPET_BOMBS if carpet else BOMBS
	for index in length * rows:
		var offset := (index / rows - (length - 1) / 2.0) * BOMB_SPACING
		var aside := (index % rows - (rows - 1) / 2.0) * CARPET_GAP
		var above := Vector3(target.x, 40.0, target.z) + along * offset \
			+ along.cross(Vector3.UP) * aside
		var ground = ray.call(above, Vector3.DOWN)
		points.append(ground if ground != null else Vector3(above.x, 0.0, above.z))
	return points


## 한 참가자의 HUD 상태:
## [연속 킬, 준비된 킬스트릭(KINDS 순서 비트), 우리 UAV, 상대 UAV, 우리 미니맵 방해, 상대 미니맵 방해,
##  공습 목록([번호, 팀, 폭탄 지점들, 첫 폭탄까지 남은 시간]), 보급받은 횟수]. 시간은 남은 초.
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
		int(entry.get("supplied", 0)),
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
		var count: int = strike[3].size()
		while int(strike[5]) < count and float(strike[4]) <= -int(strike[5]) * BOMB_INTERVAL + 1e-4:
			bombs.append([strike[1], strike[3][strike[5]]])
			strike[5] = int(strike[5]) + 1
	strikes = strikes.filter(func(strike: Array) -> bool:
		return float(strike[4]) > -(strike[3].size() * BOMB_INTERVAL + 1.0))
	return bombs


## 공습을 노릴 곳. 사람은 조준한 곳, 봇은 가장 가까운 살아 있는 적.
func _strike_points_for(entry: Dictionary, id: int, peers: Dictionary, carpet: bool) -> Array:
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
		return strike_points(player.eye_position(), aim, aim, ray, carpet)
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
	return strike_points(
		nearest.global_position + Vector3.UP * 30.0, Vector3.DOWN, heading, ray, carpet)
