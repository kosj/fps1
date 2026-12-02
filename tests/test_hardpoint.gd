extends RefCounted
## 하드포인트: 첫 하드포인트 지연, 혼자 잡으면 초당 1점, 경합, 60초마다 옮김과 10초 전 예고,
## 봇 목표, 경기 규칙 연결, 화면이 방식 바뀜을 따라가는지.

const Hardpoint := preload("res://game/match/hardpoint.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const MatchView := preload("res://game/net/match_view.gd")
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


static func _entry(team: int, at: Vector3) -> Dictionary:
	var body := FakeBody.new()
	body.global_position = at
	return {"team": team, "player": body}


## seconds초를 delta 간격으로 돌린다.
static func _run(hill: Hardpoint, peers: Dictionary, seconds: float, scores: Array) -> void:
	var steps := roundi(seconds / 0.1)
	for step in steps:
		hill.tick(peers, 0.1, scores)


func test_first_hill_opens_after_the_delay_and_one_player_scores() -> String:
	var hill := Hardpoint.new(ZONES)
	var blue := _entry(0, Vector3(1.0, 0.0, 0.0))
	var scores := [0, 0]
	_run(hill, {1: blue}, Hardpoint.START_DELAY - 0.5, scores)
	if hill.active != -1 or scores != [0, 0]:
		return "no hardpoint should be open before %.0f s" % Hardpoint.START_DELAY
	if hill.next_zone() != 1:
		return "the first hardpoint should be B, next is %d" % hill.next_zone()
	_run(hill, {1: blue}, 10.5, scores)
	if hill.active != 1 or hill.holder != 0:
		return "blue standing on B should hold it (active %d, holder %d)" % [
			hill.active, hill.holder]
	if scores[0] < 9 or scores[0] > 10 or scores[1] != 0:
		return "one point per second expected after 10 s on the hill, scores %s" % [scores]
	if float(blue.get("hill_time", 0.0)) < 9.5:
		return "the player on the hill should get hill time"
	return ""


func test_contested_hill_scores_nobody() -> String:
	var hill := Hardpoint.new(ZONES)
	var peers := {1: _entry(0, Vector3(1.0, 0.0, 1.0)), 2: _entry(1, Vector3(-1.0, 0.0, -1.0)),
		3: _entry(1, Vector3(0.5, 0.0, 0.0))}
	var scores := [0, 0]
	_run(hill, peers, Hardpoint.START_DELAY + 8.0, scores)
	if not hill.contested or hill.holder != Hardpoint.NEUTRAL or scores != [0, 0]:
		return "both teams on the hill should freeze scoring: %s" % [scores]
	(peers[1]["player"] as FakeBody).alive = false
	_run(hill, peers, 3.0, scores)
	if hill.contested or hill.holder != 1 or scores[1] < 2:
		return "red should score once blue is gone: holder %d scores %s" % [hill.holder, scores]
	return ""


func test_hill_moves_every_minute_with_a_warning() -> String:
	var hill := Hardpoint.new(ZONES)
	var scores := [0, 0]
	_run(hill, {}, Hardpoint.START_DELAY + 0.1, scores)
	var order := [hill.active]
	if hill.revealing():
		return "a fresh hill should not announce the next one yet"
	_run(hill, {}, Hardpoint.HILL_TIME - Hardpoint.REVEAL_TIME, scores)
	if not hill.revealing() or hill.next_zone() != 0:
		return "10 s before moving the next hill (A) should be shown"
	for move in 3:
		_run(hill, {}, Hardpoint.REVEAL_TIME if move == 0 else Hardpoint.HILL_TIME, scores)
		order.append(hill.active)
	if order != [1, 0, 2, 1]:
		return "hills should go B, A, C, B; got %s" % [order]
	if hill.activations != 4:
		return "expected 4 activations, got %d" % hill.activations
	return ""


func test_bots_go_to_the_hill_and_rotate_early() -> String:
	var hill := Hardpoint.new(ZONES)
	var far := Vector3(0.0, 0.0, 30.0)
	if hill.objectives_for(0, far) != [ZONES[1][1]]:
		return "before the start bots should head to the first hill"
	var blue := _entry(0, Vector3.ZERO)
	_run(hill, {1: blue}, Hardpoint.START_DELAY + 1.0, [0, 0])
	if hill.hold_zone_for(0, Vector3.ZERO) != 1 or hill.hold_zone_for(1, far) != -1:
		return "a bot inside the hill should hold it"
	_run(hill, {1: blue}, Hardpoint.HILL_TIME - Hardpoint.BOT_ROTATE_EARLY - 1.5, [0, 0])
	if hill.objectives_for(1, far) != [ZONES[1][1]]:
		return "the attacking team should still push the current hill"
	_run(hill, {1: blue}, 1.0, [0, 0])
	if hill.objectives_for(1, far) != [ZONES[0][1]] or hill.objectives_for(0, far) != [ZONES[1][1]]:
		return "in the last seconds the losing team pre-rotates while the holder stays"
	return ""


func test_rules_and_view_switch_in_and_out_of_hardpoint() -> String:
	var map := FakeMap.new()
	var rules := MatchRules.new()
	rules.setup("hp", map)
	var fallback := MatchRules.new()
	fallback.setup("hp", null)
	var message := ""
	if rules.mode != "hp" or rules.score_limit() != Hardpoint.SCORE_LIMIT or fallback.mode != "tdm":
		message = "hp needs zones and its own score limit"
	var entry := {"team": 0}
	var status := rules.hill_status(entry)
	if message.is_empty() and (status.size() != 6 or rules.objective() != rules.hardpoint):
		message = "hill status or bot objective missing: %s" % [status]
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
