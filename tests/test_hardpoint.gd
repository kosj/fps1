extends RefCounted
## 하드포인트: 첫 하드포인트 지연, 혼자 잡으면 초당 1점, 경합, 45초마다 옮김과 10초 전 예고,
## 경기 규칙 연결, 화면이 방식 바뀜을 따라가는지.

const Hardpoint := preload("res://game/match/hardpoint.gd")
const BotOrders := preload("res://game/bots/bot_orders.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const Domination := preload("res://game/match/domination.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const MatchView := preload("res://game/net/match_view.gd")
const Participant := preload("res://game/net/participant.gd")
const SpawnPicker := preload("res://game/match/spawn_picker.gd")
const People := preload("res://tests/people.gd")
const ZONES := [
	["A", Vector3(-20.0, 0.0, 0.0)], ["B", Vector3.ZERO], ["C", Vector3(20.0, 0.0, 0.0)],
]


class FakeMap:
	extends Node
	func capture_zones() -> Array:
		return ZONES


class FakeBody:
	extends RefCounted
	var alive := true
	var global_position := Vector3.ZERO


static func _entry(team: int, at: Vector3) -> Participant:
	var body := FakeBody.new()
	body.global_position = at
	return People.make({"team": team, "player": body})


## seconds초를 delta 간격으로 돌린다.
static func _run(
	hill: Hardpoint, peers: Dictionary[int, Participant], seconds: float, scores: Array
) -> void:
	var steps := roundi(seconds / 0.1)
	for step in steps:
		hill.tick(peers, 0.1, scores)


func test_first_hill_opens_after_the_delay_and_one_player_scores() -> String:
	var hill := Hardpoint.new(ZONES)
	var blue := _entry(0, Vector3(1.0, 0.0, 0.0))
	var scores := [0, 0]
	_run(hill, People.crowd({1: blue}), Hardpoint.START_DELAY - 0.5, scores)
	if hill.active != -1 or scores != [0, 0]:
		return "no hardpoint should be open before %.0f s" % Hardpoint.START_DELAY
	if hill.next_zone() != 1:
		return "the first hardpoint should be B, next is %d" % hill.next_zone()
	_run(hill, People.crowd({1: blue}), 10.5, scores)
	if hill.active != 1 or hill.holder != 0:
		return "blue standing on B should hold it (active %d, holder %d)" % [
			hill.active, hill.holder]
	if scores[0] < 9 or scores[0] > 10 or scores[1] != 0:
		return "one point per second expected after 10 s on the hill, scores %s" % [scores]
	if blue.hill_time < 9.5:
		return "the player on the hill should get hill time"
	return ""


func test_contested_hill_scores_nobody() -> String:
	var hill := Hardpoint.new(ZONES)
	var peers := People.crowd({
		1: _entry(0, Vector3(1.0, 0.0, 1.0)), 2: _entry(1, Vector3(-1.0, 0.0, -1.0)),
		3: _entry(1, Vector3(0.5, 0.0, 0.0)),
	})
	var scores := [0, 0]
	_run(hill, peers, Hardpoint.START_DELAY + 8.0, scores)
	if not hill.contested or hill.holder != Hardpoint.NEUTRAL or scores != [0, 0]:
		return "both teams on the hill should freeze scoring: %s" % [scores]
	(peers[1].player as FakeBody).alive = false
	_run(hill, peers, 3.0, scores)
	if hill.contested or hill.holder != 1 or scores[1] < 2:
		return "red should score once blue is gone: holder %d scores %s" % [hill.holder, scores]
	return ""


func test_hill_moves_on_with_a_warning() -> String:
	var hill := Hardpoint.new(ZONES)
	hill.turned = false
	var scores := [0, 0]
	_run(hill, People.crowd(), Hardpoint.START_DELAY + 0.1, scores)
	var order := [hill.active]
	if hill.revealing():
		return "a fresh hill should not announce the next one yet"
	_run(hill, People.crowd(), Hardpoint.HILL_TIME - Hardpoint.REVEAL_TIME, scores)
	if not hill.revealing() or hill.next_zone() != 0:
		return "10 s before moving the next hill (A) should be shown"
	for move in 3:
		_run(hill, People.crowd(), Hardpoint.REVEAL_TIME if move == 0 else Hardpoint.HILL_TIME, scores)
		order.append(hill.active)
	if order != [1, 0, 2, 1]:
		return "hills should go B, A, C, B; got %s" % [order]
	if hill.activations != 4:
		return "expected 4 activations, got %d" % hill.activations
	return ""


## 목표의 1/4을 뒤지면 빨리 되살아나고 앞선 팀은 거점 곁에서 나오는 이득을 잃는다. 따라붙으면 원래대로다.
func test_the_team_far_behind_gets_a_little_help() -> String:
	var map := FakeMap.new()
	var rules := MatchRules.new()
	rules.setup("hp", map)
	var peers := People.crowd({1: _entry(0, Vector3(40.0, 0.0, 0.0))})
	rules.hardpoint.active = 1
	var gap := int(rules.score_limit() * MatchRules.BEHIND)
	var delay := rules.respawn_delay()
	var message := ""
	for row: Array in [[[gap - 3, 0], MatchRules.NOBODY], [[gap, 0], 1], [[20, 20 + gap], 0]]:
		rules.update(0.1, peers, row[0], {})
		var behind: int = row[1]
		if rules.behind != behind:
			message = "at %s team %d counts as far behind" % [row[0], rules.behind]
			break
		for team in 2:
			var quick := rules.respawn_delay(team) < delay
			var pulled := not SpawnPicker.goals(rules, team).is_empty()
			if quick != (team == behind) or pulled != (behind != 1 - team):
				message = "at %s team %d: quick %s, near the hill %s" % [row[0], team, quick, pulled]
	rules.setup("tdm", null)
	rules.update(0.1, peers, [0, 60], {})
	if message.is_empty() and rules.behind != MatchRules.NOBODY:
		message = "team deathmatch should not help anyone"
	map.free()
	return message


## 크게 뒤진 팀의 봇(공격하는 수): 점령전에서는 셋으로 나뉘지 않고 가까운 두 거점에 몰려가고, 거점이 둘이면 한 명을 더
## 공격에 보낸다. 하드포인트에서는 한 명이 더 들어가되, 옮길 때가 되면 그러지 않고 다음 자리로 먼저 간다.
func test_bots_of_the_team_far_behind_attack_together() -> String:
	var peers := People.crowd()
	var ids: Array = []
	for index in 5:
		ids.append(1000 + index)
		peers[1000 + index] = _entry(0, Vector3(-30.0 + index, 0.0, 0.0))
		peers[1000 + index].bot = CombatBot.new(index + 1)
	var zones := Domination.new(ZONES)
	var hill := Hardpoint.new(ZONES)
	hill.active = 1
	for row: Array in [[[-1, 1, 1], false, [2, 2, 1]], [[-1, 1, 1], true, [3, 2, 0]],
			[[0, 0, 1], false, [0, 0, 2]], [[0, 0, 1], true, [0, 0, 3]],
			[30.0, false, [0, 4, 0]], [30.0, true, [0, 5, 0]], [8.0, true, [0, 4, 0]]]:
		var views := {}
		for id: int in ids:
			views[id] = BotView.new()
			views[id].feet = peers[id].player.global_position
		var orders := BotOrders.new()
		if row[0] is Array:
			zones.owners = row[0]
			orders._domination(peers, views, zones, 0, ids, 0.0, row[1])
		else:
			hill.time_left = row[0]
			orders._hardpoint(peers, views, hill, 0, ids, 0.0, row[1])
		var sent := [0, 0, 0]
		for id: int in ids:
			var job: Array = orders._jobs[id]
			sent[int(job[1])] += int(str(job[0]) in ["attack", "hill"])
		if sent != row[2]:
			return "%s, far behind %s: %s bots at A, B, C" % [row[0], row[1], sent]
	return ""


## 봇의 공습은 상대가 선 거점을 노린다: 다투는 곳이 먼저, 다음은 상대가 차지하는 곳. 우리만 있는 곳은 아니다.
func test_bots_know_which_zone_the_enemy_stands_on() -> String:
	var rules := MatchRules.new()
	rules.hardpoint = Hardpoint.new(ZONES)
	rules.hardpoint.active = 2
	rules.hardpoint.holder = 0
	if BotOrders._enemy_zone(rules, 0) != Vector3.INF \
			or BotOrders._enemy_zone(rules, 1) != ZONES[2][1]:
		return "only the team that wants the hill back should strike it"
	rules.hardpoint = null
	rules.domination = Domination.new(ZONES)
	if BotOrders._enemy_zone(rules, 0) != Vector3.INF:
		return "nobody stands on a zone yet"
	rules.domination.capturing[0] = 1
	if BotOrders._enemy_zone(rules, 0) != ZONES[0][1] \
			or BotOrders._enemy_zone(rules, 1) != Vector3.INF:
		return "red is taking A"
	rules.domination.contested[1] = true
	return "" if BotOrders._enemy_zone(rules, 1) == ZONES[1][1] else "B is fought over"


func test_rules_and_view_switch_in_and_out_of_hardpoint() -> String:
	var map := FakeMap.new()
	var rules := MatchRules.new()
	rules.setup("hp", map)
	var fallback := MatchRules.new()
	fallback.setup("hp", null)
	var message := ""
	if rules.mode != "hp" or rules.score_limit() != Hardpoint.SCORE_LIMIT or fallback.mode != "tdm":
		message = "hp needs zones and its own score limit"
	var entry := People.make({"team": 0})
	var status := rules.hill_status(entry)
	if message.is_empty() and (status.size() != 6):
		message = "hill status missing: %s" % [status]
	var view := MatchView.new()
	var parent := Node.new()
	view.show_hill(parent, null, map, [1, 0, 42.0, 0, false, 0])
	if message.is_empty() and (view.call("_current_mode", false) != "hp"
			or parent.get_child_count() != 3):
		message = "the view should switch to hardpoint and place hill markers"
	view.show_hill(parent, null, map, [])
	if message.is_empty() and view.call("_current_mode", false) != "tdm":
		message = "the view kept hardpoint after the server switched"
	var freed := 0
	for child in parent.get_children():
		if child.is_queued_for_deletion():
			freed += 1
	if message.is_empty() and freed != 3:
		message = "old hill markers should be removed, %d of 3 were" % freed
	parent.free()
	map.free()
	return message
