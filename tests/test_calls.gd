extends RefCounted
## 팀 신호: 보는 곳에 따른 뜻, 양의 제한, 단추 하나로 핑과 말을 고르는 손, 신호를 듣는 봇.
## 같은 팀에게만 가고, 듣지 않겠다는 사람에게는 가지 않는 것은 tests/net/run_net_test.sh calls가 실제 서버로 본다.

const BombOrders := preload("res://game/bots/bomb_orders.gd")
const BotOrders := preload("res://game/bots/bot_orders.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CallInput := preload("res://game/player/call_input.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const EYE := Vector3(0.0, 1.6, 0.0)
const HUMAN := 1


class FakePlayer:
	var alive := true
	var global_position := Vector3.ZERO

	func _init(at := Vector3.ZERO) -> void:
		global_position = at


class FakeMap:
	extends Node
	func capture_zones() -> Array:
		return [["A", Vector3(-20.0, 0.0, -20.0)], ["B", Vector3(0.0, 0.0, -30.0)],
			["C", Vector3(20.0, 0.0, -20.0)]]


static func _rules(mode: String) -> MatchRules:
	var map := FakeMap.new()
	var rules := MatchRules.new()
	rules.setup(mode, map)
	map.free()
	return rules


## 사람 하나(0팀, 원점)와 at마다 봇 하나씩. teams는 봇들의 팀.
static func _crowd(spots: Array, teams: Array) -> Dictionary[int, Participant]:
	var peers := People.crowd({HUMAN: {"team": 0, "kind": "local", "player": FakePlayer.new()}})
	for index in spots.size():
		peers[1000 + index] = People.make({"team": teams[index], "kind": "bot",
			"player": FakePlayer.new(spots[index]), "bot": CombatBot.new(index + 1)})
	return peers


static func _views(peers: Dictionary[int, Participant]) -> Dictionary:
	var views := {}
	for id: int in peers:
		if peers[id].kind == "bot":
			views[id] = BotView.new()
			views[id].feet = peers[id].player.global_position
	return views


static func _call(kind: int, at := Vector3.ZERO, letter := "") -> Array:
	return [HUMAN, kind, "Kim", letter, at]


func test_a_ping_finds_the_enemy_you_look_at_but_not_through_a_wall() -> String:
	var spots := [Vector3(0.6, 0.0, -30.0), Vector3(12.0, 0.0, -30.0), Vector3(0.0, 0.0, -10.0)]
	var peers := _crowd(spots, [1, 1, 0])
	var open := func(_from: Vector3, _to: Vector3) -> bool: return true
	var wall := func(_from: Vector3, _to: Vector3) -> bool: return false
	if TeamCalls.enemy_in_view(peers, 0, EYE, Vector3.FORWARD, open) != 1000:
		return "the enemy in the sights was not found"
	if TeamCalls.enemy_in_view(peers, 0, EYE, Vector3.FORWARD, wall) != 0:
		return "a ping told where an enemy behind a wall is"
	if TeamCalls.enemy_in_view(peers, 0, EYE, Vector3.LEFT, open) != 0:
		return "looking away still found an enemy"
	peers[1000].player.alive = false
	return "" if TeamCalls.enemy_in_view(peers, 0, EYE, Vector3.FORWARD, open) == 0 \
		else "pinged a fallen enemy"


func test_a_ping_on_a_zone_says_attack_or_defend() -> String:
	var rules := _rules("dom")
	var to_mark := (Vector3(0.0, TeamCalls.MARK_LIFT, -30.0) - EYE).normalized()
	var goal := TeamCalls.goal_in_view(rules, 0, EYE, to_mark)
	if goal.is_empty() or goal[1] != TeamCalls.Kind.ATTACK or goal[2] != "B":
		return "looking at B's mark gave %s" % [goal]
	rules.domination.owners[1] = 0
	goal = TeamCalls.meaning_of(rules, 0, Vector3(2.0, 0.0, -29.0))
	if goal[1] != TeamCalls.Kind.DEFEND or goal[2] != "B":
		return "the floor of our own zone gave %s" % [goal]
	if TeamCalls.meaning_of(rules, 1, Vector3(2.0, 0.0, -29.0))[1] != TeamCalls.Kind.ATTACK:
		return "the other team should attack it"
	var ground := TeamCalls.meaning_of(rules, 0, Vector3(5.0, 0.0, 5.0))
	if ground[1] != TeamCalls.Kind.GO or ground[0] != Vector3(5.0, 0.0, 5.0):
		return "plain ground gave %s" % [ground]
	return "" if TeamCalls.goal_in_view(rules, 0, EYE, Vector3.BACK).is_empty() \
		else "found a zone behind the back"


func test_a_ping_on_a_dog_tag_and_modes_without_a_team() -> String:
	var rules := _rules("kc")
	rules.tags.drop(Vector3(3.0, 0.0, -12.0), 1)
	var goal := TeamCalls.goal_in_view(rules, 0, EYE, (Vector3(3.0, 0.6, -12.0) - EYE).normalized())
	if goal.is_empty() or goal[1] != TeamCalls.Kind.TAG:
		return "a dog tag gave %s" % [goal]
	if not TeamCalls.allowed(rules) or TeamCalls.allowed(_rules("ffa")):
		return "calls belong to team modes only"
	return "" if TeamCalls.is_known(4) and not TeamCalls.is_known(5) and not TeamCalls.is_known(-1) \
		else "an unknown call number was accepted"


func test_flooding_is_cut_off() -> String:
	var throttle := TeamCalls.Throttle.new()
	var heard := 0
	for step in 40:
		heard += int(throttle.ask(10.0 + step * 0.1) == TeamCalls.Throttle.Said.YES)
	if heard < 3 or heard > 6:
		return "%d of 40 calls in 4 seconds went through" % heard
	if throttle.ask(16.0) == TeamCalls.Throttle.Said.YES:
		return "someone who floods should be silent for a while"
	if throttle.ask(40.0) != TeamCalls.Throttle.Said.YES:
		return "the silence should end"
	# 평소대로 쓰는 사람: 3초에 하나는 늘 나간다.
	var calm := TeamCalls.Throttle.new()
	for step in 30:
		if calm.ask(step * 3.0) != TeamCalls.Throttle.Said.YES:
			return "a call every three seconds was refused"
	return ""


func test_one_button_pings_or_opens_the_wheel() -> String:
	var said: Array = []
	var input := CallInput.new()
	input.chosen.connect(func(what: int) -> void: said.append(what))
	input.press()
	input.release()
	if not said.is_empty():
		return "a call left while calls are off"
	input.enabled = true
	input.press()
	input.tick(0.1)
	if input.steer(Vector2(200.0, 0.0)):
		return "a short press took the mouse away from the view"
	input.release()
	input.press()
	input.tick(0.3)
	input.steer(Vector2(3.0, 30.0))
	input.release()
	input.press()
	input.tick(0.3)
	input.release()
	input.press()
	input.tick(0.3)
	input.point(Vector2(0.9, 0.1))
	input.point(Vector2.ZERO)
	input.release()
	return "" if said == [0, 3, 2] else "short, down, nothing, stick right gave %s" % [said]


func test_the_touch_button_pings_and_flicks() -> String:
	var said: Array = []
	var controls := TouchControls.new()
	controls.calls = CallInput.new()
	controls.calls.chosen.connect(func(what: int) -> void: said.append(what))
	var at: Vector2 = controls.places()["ping"][0]
	controls.handle_touch(1, at, true)
	controls.handle_touch(1, at, false)
	if not said.is_empty() or not controls.move.is_zero_approx():
		return "the button works while there is no team"
	controls.calls.enabled = true
	var turned := [0]
	controls.look.connect(func(_relative: Vector2) -> void: turned[0] += 1)
	controls.handle_touch(1, at, true)
	controls.handle_touch(1, at, false)
	controls.handle_touch(1, at, true)
	controls.handle_drag(1, at + Vector2(-40.0, 0.0), Vector2(-40.0, 0.0))
	controls.handle_touch(1, at, false)
	controls.covered = true
	controls.handle_touch(1, at, true)
	controls.handle_touch(1, at, false)
	controls.fallen = true
	controls.handle_touch(1, at, true)
	controls.handle_touch(1, at, false)
	controls.free()
	if turned[0] != 0:
		return "flicking the button turned the view"
	return "" if said == [0, 4, 0] else "tap, flick left, covered, fallen gave %s" % [said]


func test_the_nearest_bot_follows_and_then_goes_back_to_work() -> String:
	var rules := _rules("dom")
	var peers := _crowd([Vector3(4.0, 0.0, 0.0), Vector3(9.0, 0.0, 0.0), Vector3(30.0, 0.0, 0.0),
		Vector3(2.0, 0.0, 0.0)], [0, 0, 0, 1])
	var views := _views(peers)
	var orders := BotOrders.new()
	if orders.hear(peers, views, rules, 0, _call(TeamCalls.Kind.FOLLOW), 1.0) != 1000:
		return "the nearest teammate should answer"
	orders.update(peers, views, rules, 1.0)
	if views[1000].order != BotView.Order.ESCORT or views[1001].order != BotView.Order.ESCORT:
		return "two bots should follow"
	if views[1002].order == BotView.Order.ESCORT or views[1003].order == BotView.Order.ESCORT:
		return "a third bot or an enemy follows too"
	peers[HUMAN].player.global_position = Vector3(0.0, 0.0, 12.0)
	orders.update(peers, views, rules, 2.0)
	if views[1000].spot != Vector3(0.0, 0.0, 12.0):
		return "the bot did not keep up"
	peers[HUMAN].player.alive = false
	orders.update(peers, views, rules, 3.0)
	return "" if views[1000].order != BotView.Order.ESCORT else "the bot follows a fallen player"


func test_a_bot_defends_what_you_point_at() -> String:
	var rules := _rules("dom")
	var peers := _crowd([Vector3(2.0, 0.0, 0.0), Vector3(6.0, 0.0, 0.0)], [0, 0])
	var views := _views(peers)
	var orders := BotOrders.new()
	var spot := Vector3(12.0, 0.0, 3.0)
	orders.hear(peers, views, rules, 0, _call(TeamCalls.Kind.GO, spot), 1.0)
	orders.update(peers, views, rules, 1.0)
	var busy := 1000 if views[1000].spot == spot else 1001
	if views[busy].spot != spot or views[busy].order != BotView.Order.HOLD:
		return "nobody went to the mark: %s %s" % [views[1000].spot, views[1001].spot]
	orders.update(peers, views, rules, 40.0)
	if views[busy].spot == spot:
		return "the bot never went back to the match"
	# 부르지 않은 봇이 싸우는 중이면 방해하지 않는다.
	peers[1000].bot.target = 7
	peers[1001].bot.target = 7
	return "" if orders.hear(peers, views, rules, 0, _call(TeamCalls.Kind.GO, spot), 41.0) == 0 \
		else "a call pulled a bot out of a fight"
