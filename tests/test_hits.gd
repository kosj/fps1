extends RefCounted
## 서버의 명중 판정: 지난 위치 되감기, 총알, 폭발, 근접. 노드 없이 가짜 몸으로 확인한다.

const Authority := preload("res://game/net/authority.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const SessionCombat := preload("res://game/net/session_combat.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const HitEcho := preload("res://game/net/hit_echo.gd")
const SessionApi := preload("res://game/net/session_api.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakeSession:
	extends SessionApi
	static var asked := 0

	func peers() -> Dictionary[int, Participant]:
		asked += 1
		return {}


## 세션 대신: 참가자와 규칙을 갖고, 접속한 사람에게 보낸 것을 적어 둔다.
class HurtSession:
	extends SessionApi
	var plain := MatchRules.new()
	var everyone: Dictionary[int, Participant] = {}
	var sent: Array = []

	func peers() -> Dictionary[int, Participant]:
		return everyone

	func rules() -> MatchRules:
		return plain

	func tick_number() -> int:
		return 100

	func send_to(id: int, what: StringName, details: Array) -> void:
		sent.append([id, what, details])


class FakeWeapon:
	extends RefCounted
	## 벽: 이 z를 가로지르는 광선은 막힌다(INF면 벽 없음).
	var wall_z := INF

	func world_ray(from: Vector3, direction: Vector3, _mask: int) -> Dictionary:
		if wall_z == INF or absf(direction.z) < 0.0001:
			return {}
		var along := (wall_z - from.z) / direction.z
		return {} if along < 0.0 else {"position": from + direction * along}


class FakeBody:
	extends RefCounted
	var alive := true
	var low := false
	var health := 1000.0
	var max_health := 1000.0
	var global_position := Vector3.ZERO
	var weapon := FakeWeapon.new()

	func is_low() -> bool:
		return low


func _peer(team: int, at: Vector3) -> Participant:
	var body := FakeBody.new()
	body.global_position = at
	return People.make({"team": team, "player": body, "protected": 0.0, "history": [[100, at, false]]})


func _shoot(
	peers: Dictionary[int, Participant], tick := 100.0, friendly := false, reach := 100.0
) -> Array:
	return Authority.find_target(peers, 1, Vector3(0.0, 1.0, 0.0), Vector3.FORWARD, reach, tick,
		friendly)


func test_history_is_interpolated_and_clamped() -> String:
	var history := [[10, Vector3.ZERO, false], [12, Vector3(2.0, 0.0, 0.0), true]]
	var middle: Array = HitMath.history_at(history, 11.0)
	if not (middle[0] as Vector3).is_equal_approx(Vector3(1.0, 0.0, 0.0)):
		return "tick 11 is at %s" % [middle[0]]
	var early: Array = HitMath.history_at(history, 1.0)
	var late: Array = HitMath.history_at(history, 50.0)
	if early[0] != Vector3.ZERO or late[0] != Vector3(2.0, 0.0, 0.0):
		return "outside the record: %s and %s" % [early, late]
	return "" if HitMath.history_at([], 5.0).is_empty() else "an empty record gave a position"


func test_bullet_hits_where_the_target_was_seen() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(5.0, 0.0, -10.0))})
	# 100틱에는 총구 앞에 있었고 106틱에는 옆으로 5m 비켰다.
	peers[2].history = [[100, Vector3(0.0, 0.0, -10.0), false],
		[106, Vector3(5.0, 0.0, -10.0), false]]
	if int(_shoot(peers, 100.0)[0]) != 2:
		return "missed the target the shooter saw"
	return "" if int(_shoot(peers, 106.0)[0]) == 0 else "hit a place the target had left"


## 어느 쪽에서 쏘아도 몸과 머리의 폭이 같다(예전에는 상자라 비스듬히 보면 1.4배 넓었다).
func test_a_target_is_as_wide_from_every_direction() -> String:
	var feet := Vector3(3.0, 0.5, -7.0)
	for zone: Array in [["body", 0.9, HitMath.BODY_RADIUS], ["head", 1.66, HitMath.HEAD_RADIUS]]:
		for step in 24:
			var forward := Vector3.FORWARD.rotated(Vector3.UP, TAU * step / 24.0)
			var side := forward.cross(Vector3.UP)
			var eye := feet + Vector3.UP * float(zone[1]) - forward * 12.0
			for edge: float in [-1.0, 1.0]:
				var inside := HitMath.player_hit(
					eye + side * edge * (float(zone[2]) - 0.01), forward, feet, false)
				var outside := HitMath.player_hit(
					eye + side * edge * (float(zone[2]) + 0.01), forward, feet, false)
				if float(inside[0]) < 0.0 or bool(inside[1]) != (zone[0] == "head"):
					return "%s missed inside its edge at %d degrees" % [zone[0], step * 15]
				if float(outside[0]) >= 0.0:
					return "%s was hit beside its edge at %d degrees" % [zone[0], step * 15]
	return ""


func test_bullet_takes_the_nearest_enemy() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(0.0, 0.0, -20.0)),
		3: _peer(1, Vector3(0.0, 0.0, -8.0)), 4: _peer(0, Vector3(0.0, 0.0, -4.0))})
	var hit := _shoot(peers)
	if int(hit[0]) != 3 or absf(float(hit[1]) - 7.7) > 0.4:
		return "expected player 3 near 7.7 m, got %s" % [hit]
	# 아군 사격을 켜면 앞에 선 아군이 맞는다.
	if int(_shoot(peers, 100.0, true)[0]) != 4:
		return "friendly fire went through a team mate"
	# 벽(닿는 거리)보다 뒤에 있으면 맞지 않는다.
	return "" if int(_shoot(peers, 100.0, false, 5.0)[0]) == 0 else "hit through a wall"


func test_dead_and_protected_players_are_not_hit() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(0.0, 0.0, -10.0))})
	peers[2].protected = 0.5
	if int(_shoot(peers)[0]) != 0:
		return "hit a player who had just spawned"
	peers[2].protected = 0.0
	(peers[2].player as FakeBody).alive = false
	return "" if int(_shoot(peers)[0]) == 0 else "hit a dead player"


## 방금 리스폰한 적에 쏘면 막혔다고 알고, 그 뒤에 선 적은 그대로 맞는다.
func test_a_shielded_enemy_is_reported_but_not_a_shield_for_others() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(0.0, 0.0, -10.0))})
	if float(_shoot(peers)[4]) >= 0.0:
		return "an ordinary hit was called blocked"
	peers[2].protected = 0.5
	var shot := _shoot(peers)
	if int(shot[0]) != 0 or absf(float(shot[4]) - 9.7) > 0.4:
		return "a shot into a fresh spawn came back as %s" % [shot]
	if float(_shoot(peers, 100.0, false, 5.0)[4]) >= 0.0:
		return "blocked by someone behind a wall"
	peers[3] = _peer(1, Vector3(0.0, 0.0, -20.0))
	return "" if int(_shoot(peers)[0]) == 3 else "a fresh spawn stopped a bullet meant for another"


## 온라인에서는 서버의 답을 기다리지 않고 내 화면이 피와 "막혔다" 가운데 하나를 고른다. 서버와 같은 규칙이다.
func test_the_client_tells_a_fresh_spawn_from_a_real_target() -> String:
	var eye := Vector3(0.0, 1.0, 0.0)
	var fresh := [Vector3(0.0, 0.0, -10.0), false, true]
	var target := [Vector3(0.0, 0.0, -20.0), false, false]
	var alone := HitMath.first_touched([fresh], eye, Vector3.FORWARD, false)
	if absf(float(alone[0]) - 9.7) > 0.4 or not alone[1]:
		return "a fresh spawn came back as %s" % [alone]
	for bodies: Array in [[fresh, target], [target, fresh]]:
		var both := HitMath.first_touched(bodies, eye, Vector3.FORWARD, false)
		if absf(float(both[0]) - 19.7) > 0.4 or both[1]:
			return "the enemy behind a fresh spawn came back as %s" % [both]
	if not HitMath.first_touched([target], eye, Vector3.FORWARD, true)[1]:
		return "a body shot bleeds under the headshots-only rule"
	var head := HitMath.first_touched([target], Vector3(0.0, 1.66, 0.0), Vector3.FORWARD, true)
	if float(head[0]) < 0.0 or head[1]:
		return "a head shot under the headshots-only rule came back as %s" % [head]
	return "" if float(HitMath.first_touched([], eye, Vector3.FORWARD, false)[0]) < 0.0 \
		else "touched nobody"


## 맞힌 사람은 준 피해와, 상대가 보통보다 체력이 많은지(방탄복)를 함께 듣는다.
func test_the_shooter_hears_how_much_a_hit_did() -> String:
	for case: Array in [[150.0, 30.0, true], [100.0, 46.0, false], [60.0, 17.0, false]]:
		var session := HurtSession.new()
		for id: int in [1, 2]:
			session.everyone[id] = _peer(id - 1, Vector3.ZERO)
			session.everyone[id].kind = "peer"
			(session.everyone[id].player as FakeBody).max_health = 100.0
		(session.everyone[2].player as FakeBody).health = case[0]
		SessionCombat.new(session).apply_damage(1, 2, case[1], false, Vector3.UP, "")
		var told := session.sent.filter(func(row: Array) -> bool: return row[1] == &"_rpc_hit")
		session.free()
		if told.size() != 1 or int(told[0][0]) != 1:
			return "the shooter was told %d times" % told.size()
		if told[0][2].slice(3) != [case[1], case[2]]:
			return "%s health: told %s" % [case[0], told[0][2].slice(3)]
	return ""


func test_blast_needs_a_clear_line_and_spares_the_team() -> String:
	var peers := People.crowd({
		1: _peer(0, Vector3(0.0, 0.0, 2.0)), 2: _peer(1, Vector3(0.0, 0.0, -2.0)),
		3: _peer(0, Vector3(1.0, 0.0, 0.0)),
	})
	var ids := _ids(Authority.blast_hits(peers, 1, Vector3.ZERO))
	if ids != [1, 2]:
		return "expected the thrower and the enemy, got %s" % [ids]
	ids = _ids(Authority.blast_hits(peers, 1, Vector3.ZERO, "airstrike", true))
	if ids != [2, 3]:
		return "spared thrower with friendly fire: got %s" % [ids]
	(peers[2].player as FakeBody).weapon.wall_z = -1.0
	ids = _ids(Authority.blast_hits(peers, 1, Vector3.ZERO))
	if ids != [1]:
		return "the blast went through a wall: %s" % [ids]
	return ""


func test_blast_fades_with_distance() -> String:
	if Grenades.damage_at(0.5) <= Grenades.damage_at(3.0):
		return "a far blast hurts as much as a near one"
	return "" if Grenades.damage_at(50.0) <= 0.0 else "a blast 50 m away hurts"


func test_melee_reaches_only_what_is_in_front() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(0.0, 0.0, -1.5)),
		3: _peer(1, Vector3(0.0, 0.0, 1.2))})
	var eye := Vector3(0.0, 1.6, 0.0)
	var found := Authority.melee_target(peers, 1, eye, Vector3.FORWARD)
	if found.is_empty() or int(found[0]) != 2:
		return "expected to hit player 2 in front, got %s" % [found]
	(peers[2].player as FakeBody).weapon.wall_z = -0.7
	if not Authority.melee_target(peers, 1, eye, Vector3.FORWARD).is_empty():
		return "a knife went through a wall"
	(peers[2].player as FakeBody).weapon.wall_z = INF
	peers[2].history = [[100, Vector3(0.0, 0.0, -4.0), false]]
	return "" if Authority.melee_target(peers, 1, eye, Vector3.FORWARD).is_empty() \
		else "a knife reached 4 m"


func test_melee_hits_where_the_target_was_seen() -> String:
	# 100틱에는 눈앞을 지나고 있었고 106틱에는 옆으로 빠져나갔다. 총처럼 본 자리로 되감는다.
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(2.6, 0.0, -1.5))})
	peers[2].history = [[100, Vector3(0.0, 0.0, -1.5), false],
		[106, Vector3(2.6, 0.0, -1.5), false]]
	var eye := Vector3(0.0, 1.6, 0.0)
	if Authority.melee_target(peers, 1, eye, Vector3.FORWARD, false, 100.0).is_empty():
		return "the knife missed someone seen right in front"
	return "" if Authority.melee_target(peers, 1, eye, Vector3.FORWARD, false, 106.0).is_empty() \
		else "the knife hit a place the target had left"


## 옆으로 35도쯤 벗어난 칼은 빗나가고, 조준점이 몸 위에 있으면 머리를 보든 배를 보든 닿는다.
func test_melee_wants_the_enemy_near_the_crosshair() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(0.0, 0.0, -1.8))})
	var eye := Vector3(0.0, 1.6, 0.0)
	for case: Array in [[0.0, true], [22.0, true], [35.0, false], [60.0, false]]:
		for side: float in [-1.0, 1.0]:
			var look := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(case[0]) * side))
			if Authority.melee_target(peers, 1, eye, look).is_empty() == bool(case[1]):
				return "%d degrees to the side: hit should be %s" % [case[0] * side, case[1]]
	peers[2].history = [[100, Vector3(0.0, 0.0, -1.0), false]]
	for height: float in [1.7, 1.1, 0.4]:
		var look := (Vector3(0.0, height, -1.0) - eye).normalized()
		if Authority.melee_target(peers, 1, eye, look).is_empty():
			return "looking at %.1f m of a body one metre away missed" % height
	return ""


func test_melee_on_a_fresh_spawn_is_blocked() -> String:
	var peers := People.crowd({1: _peer(0, Vector3.ZERO), 2: _peer(1, Vector3(0.0, 0.0, -1.2))})
	peers[2].protected = 0.5
	var eye := Vector3(0.0, 1.6, 0.0)
	var found := Authority.melee_target(peers, 1, eye, Vector3.FORWARD)
	if found.is_empty() or int(found[0]) != 0:
		return "a knife into a fresh spawn came back as %s" % [found]
	# 맞을 수 있는 적이 뒤에 있으면 그쪽을 때린다(누구를 먼저 보든).
	for id: int in [3, 0]:
		var crowd := peers.duplicate()
		crowd[id] = _peer(1, Vector3(0.1, 0.0, -1.6))
		if id == 0:
			crowd.erase(2)
			crowd[2] = peers[2]
		found = Authority.melee_target(crowd, 1, eye, Vector3.FORWARD)
		if not is_equal_approx((found[1] as Vector3).z, -1.6):
			return "the knife stopped at the one it cannot hurt"
	return ""


func _ids(hits: Array) -> Array:
	return hits.map(func(hit: Array) -> int: return int(hit[0]))


func test_nobody_is_hurt_after_the_match_is_decided() -> String:
	var session := FakeSession.new()
	var combat := SessionCombat.new(session)
	combat.armed = false
	# armed가 아니면 세션을 건드리지 않고 돌아온다(가짜 세션에는 참가자가 없어 다르면 오류가 난다).
	combat.apply_damage(1, 2, 500.0, false, Vector3.ZERO)
	session.free()
	return "" if FakeSession.asked == 0 else "damage was handled after the match"


## 맞은 쪽 표시는 피해가 온 곳을 가리킨다: 총과 근접은 때린 사람, 폭발은 터진 자리(던진 사람이 아니다).
func test_the_damage_mark_points_at_what_hurt_you() -> String:
	var shooter_at := Vector3(0.0, 0.0, 12.0)
	var blast_at := Vector3(-3.0, 0.0, 0.0)
	var wanted := {"": shooter_at, "melee": shooter_at, "frag": blast_at, "airstrike": blast_at}
	for cause: String in wanted:
		var session := HurtSession.new()
		for id: int in [1, 2]:
			session.everyone[id] = _peer(id - 1, shooter_at if id == 1 else Vector3.ZERO)
			session.everyone[id].kind = "peer"
			session.everyone[id].since_damage = 9.0
		var combat := SessionCombat.new(session)
		if wanted[cause] == blast_at:
			combat.explode(1, blast_at, cause)
		else:
			combat.apply_damage(1, 2, 20.0, false, Vector3.UP, cause)
		var told := session.sent.filter(func(row: Array) -> bool: return row[1] == &"_rpc_damaged")
		session.free()
		if told.size() != 1 or int(told[0][0]) != 2:
			return "%s: the victim was told %d times" % [cause, told.size()]
		if not (told[0][2][0] as Vector3).is_equal_approx(wanted[cause]):
			return "%s: the mark points at %s, not %s" % [cause, told[0][2][0], wanted[cause]]
	return ""


## 온라인: 쏜 순간 미리 보인 명중은 서버가 확인해 줘도 다시 나오지 않고, 미리 못 본 명중은 그때 나온다.
func test_a_hit_shown_early_is_not_shown_again() -> String:
	var echo := HitEcho.new()
	var chest := Vector3(0.0, 1.2, -12.0)
	if not echo.show(chest, 5.0):
		return "the first pellet showed nothing"
	if echo.show(chest + Vector3(0.2, 0.0, 0.0), 5.0):
		return "every pellet of one shell sprays blood"
	if not echo.show(chest, 5.085):
		return "the next bullet of a burst showed nothing"
	var near := chest + Vector3(0.4, 0.0, 0.3)
	if not echo.confirm(near, 5.15) or not echo.confirm(near, 5.2):
		return "a hit shown early was shown again when the server confirmed it"
	if echo.confirm(near, 5.25):
		return "a third hit, never shown early, stayed invisible"
	# 서버가 빗나갔다고 본 탄은 답이 없다. 한참 뒤의 다른 명중을 가리면 안 된다.
	echo.show(chest, 6.0)
	return "a miss hid a later hit" if echo.confirm(chest, 7.5) else ""
