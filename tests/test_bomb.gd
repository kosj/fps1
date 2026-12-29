extends RefCounted
## 폭탄전: 자리, 놓기와 해체, 라운드의 끝, 공수 교대, 점수와 표시, 봇의 할 일.

const BombOrders := preload("res://game/bots/bomb_orders.gd")
const BombPrompt := preload("res://game/ui/hud/bomb_prompt.gd")
const BombProp := preload("res://game/match/bomb_prop.gd")
const BombRules := preload("res://game/match/bomb_rules.gd")
const BombView := preload("res://game/match/bomb_view.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CoverMap := preload("res://game/bots/cover_map.gd")
const Catalog := preload("res://maps/catalog.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const Elimination := preload("res://game/match/elimination.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const MatchClock := preload("res://game/match/match_clock.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Roster := preload("res://game/match/roster.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
const STEP := 0.1


class FakeMap:
	extends Node
	func capture_zones() -> Array:
		return []
	func hill_zones() -> Array:
		return [["1", Vector3.ZERO], ["2", Vector3(-15.0, 0.0, 11.0)], ["3", Vector3(15.0, 0.0, -11.0)],
			["4", Vector3(-9.0, 0.0, -15.0)], ["5", Vector3(9.0, 0.0, 15.0)]]


class FakeWeapon:
	extends RefCounted
	func reset() -> void:
		pass


class FakePlayer:
	extends RefCounted
	var alive := true
	var health := 100.0
	var max_health := 100.0
	var grenades := 1
	var flashes := 1
	var frags_per_life := 2
	var flashes_per_life := 1
	var speed_scale := 1.0
	var global_position := Vector3(0.0, 0.0, 60.0)
	var velocity := Vector3.ZERO
	var held_buttons := 0
	var weapon := FakeWeapon.new()


## [규칙, 사람들, 점수, 맵]. 팀마다 둘씩이고, 0팀이 먼저 공격한다.
static func _start() -> Array:
	var map := FakeMap.new()
	var rules := MatchRules.new()
	rules.custom = CustomPresets.build({"mode": "bomb", "allies": 1, "enemies": 2})
	rules.setup("bomb", map)
	rules.bomb._first = 0
	rules.bomb._open_round()
	var peers := People.crowd()
	for index in 4:
		peers[1000 + index] = People.make({"team": index / 2, "kind": "bot", "player": FakePlayer.new(),
			"primary": 0, "bot": CombatBot.new(index + 1), "lives": 0, "respawn": 0.0})
	return [rules, peers, [0, 0], map]


static func _run(made: Array, seconds: float) -> void:
	for step in roundi(seconds / STEP):
		made[0].update(STEP, made[1], made[2], {})


## 쉬는 시간이 끝나고 모두 다시 나온다.
static func _next_round(made: Array) -> void:
	var before: int = made[0].bomb.number
	while made[0].bomb.number == before:
		_run(made, STEP)
	for id: int in made[1]:
		made[1][id].player.alive = true


## id를 자리(또는 폭탄)에 세우고 장전 키를 누르게 한다.
static func _work_at(made: Array, id: int, at: Vector3) -> void:
	made[1][id].player.global_position = at
	made[1][id].player.held_buttons = InputCmd.RELOAD


func test_sites_are_on_the_defenders_side_of_every_map() -> String:
	for entry: Array in Catalog.MAPS:
		var map: Node = load(entry[2]).instantiate()
		for team in 2:
			var side := 1.0 if team == 0 else -1.0
			var sites := BombRules.sites_for(map, team)
			var a: Vector3 = sites[0][1]
			var b: Vector3 = sites[1][1]
			if a.distance_to(b) < 20.0:
				map.free()
				return "%s: A and B are only %.0f m apart" % [entry[0], a.distance_to(b)]
			if maxf(a.z * side, b.z * side) > -4.0 or a.x * side > b.x * side:
				map.free()
				return "%s: team %d attacks %s and %s" % [entry[0], team, a, b]
		map.free()
	return ""


## 맵이 정한 자리를 쓰고, 공격과 수비가 바뀌면 그 짝을 쓴다. 하드포인트 자리와 같으면 공격팀이 먼저 닿는 곳도 있다.
func test_sites_come_from_the_map_and_swap_with_the_sides() -> String:
	for entry: Array in Catalog.MAPS:
		var map: Node = load(entry[2]).instantiate()
		var chosen: Array = map.get("bomb_sites")
		var place := func(site: Array) -> Vector3: return site[1]
		var defended: Array = BombRules.sites_for(map, 1).map(place)
		var twins: Array = BombRules.sites_for(map, 0).map(place)
		var wrong := ""
		if chosen.size() != 2:
			wrong = "%s names %d bomb sites" % [entry[0], chosen.size()]
		else:
			for at: Vector3 in chosen:
				if not at in defended or not map.call("mirror", at) in twins:
					wrong = "%s: %s is not played by both sides" % [entry[0], at]
		map.free()
		if wrong != "":
			return wrong
	return ""


func test_planting_takes_time_and_stops_when_you_move() -> String:
	var made := _start()
	var bomb: BombRules = made[0].bomb
	var site: Vector3 = bomb.sites[0][1]
	_work_at(made, 1000, site)
	_run(made, BombRules.PLANT_TIME - 0.5)
	if bomb.planted != BombRules.NOWHERE or bomb.progress < 0.8:
		return "the bomb should be nearly planted: %.2f" % bomb.progress
	made[1][1000].player.velocity = Vector3(3.0, 0.0, 0.0)
	_run(made, STEP)
	if bomb.progress > 0.0:
		return "walking should cancel"
	made[1][1000].player.velocity = Vector3.ZERO
	_run(made, BombRules.PLANT_TIME + 0.2)
	if bomb.planted != 0 or not bomb.bomb_at.is_equal_approx(site):
		return "the bomb should be planted at A"
	made[3].free()
	return "" if made[1][1000].captures == 1 else "the planter gets the credit"


func test_defenders_cannot_plant_and_attackers_cannot_defuse() -> String:
	var made := _start()
	var bomb: BombRules = made[0].bomb
	_work_at(made, 1002, bomb.sites[0][1])
	_run(made, BombRules.PLANT_TIME + 1.0)
	if bomb.planted != BombRules.NOWHERE:
		return "a defender planted the bomb"
	made[1][1002].player.held_buttons = 0
	_work_at(made, 1000, bomb.sites[1][1])
	_run(made, BombRules.PLANT_TIME + BombRules.DEFUSE_TIME + 1.0)
	made[3].free()
	if bomb.planted != 1 or bomb.defuses != 0:
		return "the bomb should still tick at B"
	return ""


func test_a_defuse_or_a_blast_ends_the_round() -> String:
	var made := _start()
	var bomb: BombRules = made[0].bomb
	_work_at(made, 1000, bomb.sites[0][1])
	_run(made, BombRules.PLANT_TIME + 0.2)
	# 공격팀이 모두 쓰러져도 폭탄은 간다.
	for id in [1000, 1001]:
		made[1][id].player.alive = false
	_run(made, 1.0)
	if not bomb.fighting():
		return "the round should go on while the bomb ticks"
	_work_at(made, 1002, bomb.bomb_at + Vector3(1.0, 0.0, 0.0))
	_run(made, BombRules.DEFUSE_TIME + 0.2)
	if made[2] != [0, 1] or bomb.how != BombRules.DEFUSED:
		return "a defuse should win it for the defenders: %s %s" % [made[2], bomb.how]
	made[1][1002].player.held_buttons = 0
	_next_round(made)
	if bomb.number != 2 or bomb.planted != BombRules.NOWHERE or not bomb.how.is_empty():
		return "round 2 should start without a bomb"
	_work_at(made, 1000, bomb.sites[1][1])
	_run(made, BombRules.PLANT_TIME + BombRules.FUSE + 0.5)
	made[3].free()
	if made[2] != [1, 1] or bomb.how != BombRules.EXPLODED:
		return "a blast should win it for the attackers: %s %s" % [made[2], bomb.how]
	return ""


func test_time_and_eliminations_decide_the_rest() -> String:
	var made := _start()
	var bomb: BombRules = made[0].bomb
	_run(made, Elimination.ROUND_TIME + 0.2)
	if made[2] != [0, 1] or bomb.how != BombRules.TIMED_OUT:
		return "time up should go to the defenders: %s" % [made[2]]
	_next_round(made)
	for id in [1002, 1003]:
		made[1][id].player.alive = false
	_run(made, STEP)
	if made[2] != [1, 1] or bomb.how != BombRules.WIPED:
		return "no defenders left should go to the attackers: %s" % [made[2]]
	_next_round(made)
	for id: int in made[1]:
		made[1][id].player.alive = id >= 1002
	_run(made, STEP)
	made[3].free()
	return "" if made[2] == [1, 2] else "no attackers left should go to the defenders"


func test_teams_swap_sides_after_three_rounds() -> String:
	var map := FakeMap.new()
	var bomb := BombRules.new(map)
	map.free()
	bomb._first = 1
	var order := range(1, 8).map(func(number: int) -> int: return bomb.attackers_in(number))
	return "" if order == [1, 1, 1, 0, 0, 0, 1] else "attackers by round: %s" % [order]


## 커스텀 규칙: 라운드 시간, 폭탄의 시계, 공수를 바꾸는 간격.
func test_custom_rounds_run_on_their_own_clocks() -> String:
	var made := _start()
	var rules: MatchRules = made[0]
	rules.custom = CustomPresets.build({"mode": "bomb", "round_time": 45, "fuse": 20, "swap": 1})
	rules.begin(made[1])
	var bomb: BombRules = rules.bomb
	if [bomb.attackers_in(1), bomb.attackers_in(2), bomb.attackers_in(3)] != [0, 1, 0]:
		made[3].free()
		return "sides should swap every round"
	_work_at(made, 1000, bomb.sites[0][1])
	_run(made, BombRules.PLANT_TIME + 0.5)
	made[1][1000].player.held_buttons = 0
	var planted := bomb.planted == 0
	_run(made, 18.0)
	var ticking := bomb.fighting()
	_run(made, 2.0)
	if not planted or not ticking or bomb.how != BombRules.EXPLODED:
		made[3].free()
		return "a 20 s bomb: planted %s, ticking at 18 s %s, then %s" % [planted, ticking, bomb.how]
	_next_round(made)
	_run(made, 44.0)
	var open := bomb.fighting()
	_run(made, 2.0)
	made[3].free()
	if not open or bomb.how != BombRules.TIMED_OUT:
		return "a 45 s round: still open at 44 s %s, then %s" % [open, bomb.how]
	rules.custom.set_value("swap", 0)
	bomb.use_rules(rules.custom)
	return "" if bomb.attackers_in(7) == bomb.attackers_in(1) else "NEVER should keep the sides"


func test_only_your_own_side_sees_who_is_working() -> String:
	var made := _start()
	var bomb: BombRules = made[0].bomb
	_work_at(made, 1000, bomb.sites[0][1])
	_run(made, 2.0)
	var clock := MatchClock.new()
	var rows := [1000, 1001, 1002].map(func(id: int) -> Array:
		return Roster.extra_status(made[0], made[1][id], made[1], clock, made[2])["bomb"])
	made[3].free()
	if int(rows[0][4]) != 1 or int(rows[1][4]) != 2 or float(rows[1][3]) <= 0.2:
		return "the attackers should see the plant: %s" % [rows]
	if int(rows[2][4]) != 0 or float(rows[2][3]) > 0.0:
		return "the defenders should not be told: %s" % [rows[2]]
	return ""


func test_a_plant_counts_as_an_objective() -> String:
	var entry := People.make({"kills": 0, "deaths": 0, "assists": 0, "captures": 2})
	if MatchScore.objective_title("bomb") != "BOMBS":
		return "the scoreboard should count bombs"
	return "" if MatchScore.score_of(entry) == 400 else "two bombs should be worth 400"


func test_the_words_fit_the_moment() -> String:
	if BombView.duty(true, BombRules.NOWHERE, "") != "ATTACK A OR B" \
			or BombView.duty(false, 1, "B") != "DEFUSE THE BOMB AT B":
		return "wrong duty"
	var line := ModeLine.text("bomb", 4, {"round": [2, 40, 0, false], "bomb": []})
	if line != "SEARCH & DESTROY  ·  ROUND 2  ·  FIRST TO 4":
		return "mode line: %s" % line
	if BombProp.beep_gap(3.0) > 0.25 or BombProp.beep_gap(BombRules.FUSE) < 0.9:
		return "the beeps should speed up"
	var prompt := BombPrompt.new()
	prompt.show_job(false, false, 0, 0.0)
	var hidden := not prompt.visible
	prompt.show_job(false, false, 2, 0.5)
	var told: bool = prompt.visible and prompt._text.text == "TEAMMATE DEFUSING"
	var mine := [prompt.job]
	for state: Array in [[false, true, 0], [true, true, 0], [true, false, 1], [true, false, 0]]:
		prompt.show_job(state[0], state[1], state[2], 0.0)
		mine.append(prompt.job)
	prompt.free()
	if not hidden or not told:
		return "the prompt should follow the work"
	return "" if mine == ["", "DEFUSE", "PLANT", "PLANT", ""] \
		else "the touch button should be named after my own work only, got %s" % [mine]


## 봇: 모이면 하나가 놓고, 수비는 나눠 서고, 놓이면 가장 가까운 수비 봇이 해체한다.
func test_bots_split_the_work() -> String:
	var made := _start()
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var bomb := rules.bomb
	var orders := BombOrders.new()
	var views := {}
	for id: int in peers:
		views[id] = BotView.new()
		peers[id].player.global_position = Vector3(0.0, 0.0, 30.0 if id < 1002 else -30.0)
		views[id].feet = peers[id].player.global_position
	orders.update(peers, views, rules, 1.0)
	if views[1000].order == BotView.Order.USE or views[1001].order == BotView.Order.USE:
		return "nobody should plant before the team is there"
	if views[1002].spot.distance_to(views[1003].spot) < 10.0:
		return "the defenders should take a site each"
	for id in [1000, 1001]:
		peers[id].player.global_position = bomb.sites[orders._site][1] + Vector3(id - 995, 0.0, 6.0)
	orders.update(peers, views, rules, 2.0)
	if [views[1000].order, views[1001].order].count(BotView.Order.USE) != 1:
		return "one attacker should plant"
	bomb.planted = 0
	bomb.bomb_at = bomb.sites[0][1]
	peers[1003].player.global_position = bomb.bomb_at + Vector3(4.0, 0.0, 0.0)
	orders.update(peers, views, rules, 3.0)
	made[3].free()
	if views[1003].order != BotView.Order.USE or views[1002].order == BotView.Order.USE:
		return "the closest defender should defuse"
	return "" if views[1000].order == BotView.Order.HOLD else "the attackers should guard the bomb"


## 폭탄을 놓은 뒤: 한 명은 폭탄이 보이는 자리에서 폭탄을 본다. 혼자 남으면 보이지 않는 곳에 숨되, 해체하는 데
## 걸리는 시간 안에 한 번은 나와서 본다. 해체할 시간이 없으면 수비하는 봇도 매달리지 않는다.
func test_attackers_watch_the_bomb_and_the_last_one_plays_for_time() -> String:
	var made := _start()
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var bomb := rules.bomb
	bomb.planted = 0
	bomb.bomb_at = bomb.sites[0][1]
	var open := bomb.bomb_at + Vector3(9.0, 0.0, 0.0)
	var dark := bomb.bomb_at + Vector3(-9.0, 0.0, 2.0)
	var cover := CoverMap.new()
	cover.spots = [[dark, 1, 1], [open, 1, 1]]
	var orders := BombOrders.new()
	orders._cover = cover
	var views := {}
	for id: int in peers:
		views[id] = BotView.new()
		peers[id].player.global_position = bomb.bomb_at + Vector3(0.0, 0.0, 12.0 + id - 1000)
		views[id].feet = peers[id].player.global_position
		views[id].sees = func(from: Vector3, _to: Vector3) -> bool: return from.x > bomb.bomb_at.x
	orders.update(peers, views, rules, 1.0)
	made[3].free()
	var watching := [1000, 1001].filter(
		func(id: int) -> bool: return views[id].watch == [bomb.bomb_at] and views[id].spot == open)
	if watching.size() != 1:
		return "one attacker should watch the bomb, not %s" % [watching]
	peers[1001].player.alive = false
	var hidden := 0
	var blind_for := 0.0
	var longest := 0.0
	for step in 240:
		orders.update(peers, views, rules, 10.0 + step * STEP)
		var sees: bool = views[1000].spot == open
		if not sees and views[1000].spot != dark:
			return "the last attacker stands at %s" % views[1000].spot
		hidden += int(not sees)
		blind_for = 0.0 if sees else blind_for + STEP
		longest = maxf(longest, blind_for)
	if hidden < 120 or longest > BombRules.DEFUSE_TIME - 2.0:
		return "the last attacker hides %d of 240 ticks, %.1f s at a time" % [hidden, longest]
	bomb.fuse_left = 3.0
	orders.update(peers, views, rules, 50.0)
	var tries := [views[1002].order, views[1003].order].has(BotView.Order.USE)
	return "" if not tries else "three seconds are not enough to defuse"


## 사람이 B를 가리키면 공격하는 봇이 모두 그리로 간다. 놓고 있는 봇은 부르지 않는다.
func test_bots_go_to_the_site_you_ping() -> String:
	var made := _start()
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var orders := BombOrders.new()
	var views := {}
	for id: int in peers:
		views[id] = BotView.new()
		peers[id].player.global_position = Vector3(id - 1000.0, 0.0, 30.0 if id < 1002 else -30.0)
	made[3].free()
	for wanted in 2:
		var site: Array = rules.bomb.sites[wanted]
		var call := [1000, TeamCalls.Kind.ATTACK, "Kim", site[0], site[1]]
		orders.hear(peers, views, rules, 0, call, 1.0)
		if orders._site != wanted:
			return "pinged %s, the attack goes to site %d" % [site[0], orders._site]
	views[1000].order = BotView.Order.USE
	views[1001].order = BotView.Order.USE
	orders.calls.reset()
	var follow := [1, TeamCalls.Kind.FOLLOW, "Kim", "", Vector3.ZERO]
	return "" if orders.hear(peers, views, rules, 0, follow, 2.0) == 0 \
		else "a call pulled the planter off the bomb"


## 봇은 자리에 서면 장전 키를 놓지 않고 가만히 있는다.
func test_a_bot_holds_the_key_until_it_is_done() -> String:
	var bot := CombatBot.new(3)
	var view := BotView.new()
	view.weapon = Armory.WEAPONS[Armory.DEFAULT_PRIMARY]
	view.ammo = 5
	view.order = BotView.Order.USE
	view.spot = Vector3(0.5, 0.0, 0.0)
	view.leash = 2.5
	bot.take_order()
	for tick in 120:
		view.now += 1.0 / 60.0
		var cmd := bot.make_cmd(view) if tick % 3 == 0 \
			else bot.follow(view, Vector3.INF, Vector3.ZERO)
		if not cmd.has(InputCmd.RELOAD) or cmd.move.length() > 0.1:
			return "tick %d: buttons %d move %s" % [tick, cmd.buttons, cmd.move]
	return ""
