extends RefCounted
## 감염, 섬멸전, 생존의 물결 구성, 그리고 새 커스텀 규칙(흡혈은 전투 쪽, 여기서는 채우기와 킬스트릭).

const CustomPresets := preload("res://game/match/custom_presets.gd")
const Elimination := preload("res://game/match/elimination.gd")
const Infection := preload("res://game/match/infection.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const MatchClock := preload("res://game/match/match_clock.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Roster := preload("res://game/match/roster.gd")
const Survival := preload("res://game/match/survival.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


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
	var speed_scale := 1.0
	var global_position := Vector3.ZERO
	var weapon := FakeWeapon.new()


static func _entry(team: int, kind := "bot") -> Participant:
	return People.make({
		"team": team, "kind": kind, "player": FakePlayer.new(), "primary": 0, "bot": null,
		"lives": -1, "respawn": 0.0,
	})


static func _start(values: Dictionary, bots: int) -> Array:
	var rules := MatchRules.new()
	rules.custom = CustomPresets.build(values)
	rules.setup(str(rules.custom.value("mode")), null)
	var peers := People.crowd()
	var scores := [0, 0]
	for index in bots + 1:
		var id := 999 + index if index > 0 else 1
		var kind := "bot" if index > 0 else "local"
		peers[id] = _entry(Roster.team_for(rules, kind, id - 1000, peers, true), kind)
		Roster.enlist(rules, peers[id], scores)
	rules.begin(peers)
	return [rules, peers, scores]


func test_the_infection_starts_with_a_bot_and_spreads() -> String:
	var made := _start({"mode": "inf", "enemies": 7}, 7)
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var scores: Array = made[2]
	rules.update(1.0, peers, scores, {})
	if scores != [8, 0]:
		return "everyone should start as a survivor: %s" % [scores]
	rules.update(Infection.OUTBREAK, peers, scores, {})
	if scores != [7, 1] or peers[1].team != Infection.SURVIVORS or not rules.teams_changed:
		return "one bot should turn, scores %s" % [scores]
	# 쓰러진 사람은 감염자로 돌아오고 칼을 든다.
	peers[1].player.alive = false
	if not Roster.may_respawn(rules, peers[1]):
		return "the fallen should come back as infected"
	peers[1].player.alive = true
	if peers[1].team != Infection.INFECTED or peers[1].primary != Armory.KNIFE \
			or peers[1].look != Protocol.Look.INFECTED:
		return "an infected should carry the knife and look sick, got %s" % People.text(peers[1])
	if Roster.team_for(rules, "peer", 5, peers, false) != Infection.INFECTED:
		return "late joiners should be infected"
	return ""


func test_the_last_survivor_gets_a_last_stand_and_time_decides() -> String:
	var made := _start({"mode": "inf", "enemies": 3}, 3)
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var scores: Array = made[2]
	rules.update(Infection.OUTBREAK, peers, scores, {})
	for id: int in peers:
		if id != 1:
			peers[id].player.alive = false
			Roster.may_respawn(rules, peers[id])
			peers[id].player.alive = true
	rules.update(0.1, peers, scores, {})
	if not rules.infection.last_stand() or peers[1].player.health < Infection.LAST_STAND_HEALTH:
		return "the last survivor should get extra health"
	if Roster.is_over(rules, peers, scores) or Roster.winner(rules, peers, scores) != 0:
		return "one survivor left at time up should win"
	if Roster.is_tied(rules, peers, scores):
		return "infected never goes to overtime"
	peers[1].player.alive = false
	if not Roster.is_over(rules, peers, scores) or Roster.winner(rules, peers, scores) != 1:
		return "the infected should win when nobody is left"
	return ""


func test_a_round_ends_when_one_team_is_down() -> String:
	var made := _start({"mode": "elim", "allies": 1, "enemies": 2}, 3)
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var scores: Array = made[2]
	var team_two: Array = peers.keys().filter(func(id: int) -> bool: return peers[id].team == 1)
	rules.update(0.1, peers, scores, {})
	peers[team_two[0]].player.alive = false
	if Roster.may_respawn(rules, peers[team_two[0]]):
		return "nobody should respawn during a round"
	peers[team_two[1]].player.alive = false
	rules.update(0.1, peers, scores, {})
	if scores != [1, 0] or rules.elimination.fighting():
		return "team 0 should win the round: %s" % [scores]
	rules.update(Elimination.BREAK + 0.1, peers, scores, {})
	if rules.elimination.number != 2 or rules.hold_time <= 0.0:
		return "a new round with a short freeze should start"
	for id: int in peers:
		if peers[id].player.alive or not Roster.may_respawn(rules, peers[id]):
			return "everyone should come back for round 2"
		if Roster.may_respawn(rules, peers[id]):
			return "only once per round"
	return ""


func test_a_timed_out_round_goes_to_the_stronger_team() -> String:
	var made := _start({"mode": "elim", "allies": 1, "enemies": 2}, 3)
	var rules: MatchRules = made[0]
	var peers: Dictionary[int, Participant] = made[1]
	var scores: Array = made[2]
	for id: int in peers:
		peers[id].player.health = 60.0 if peers[id].team == 0 else 80.0
	rules.update(Elimination.ROUND_TIME + 1.0, peers, scores, {})
	if scores != [0, 1]:
		return "more health left should win the round: %s" % [scores]
	scores[1] = Elimination.WIN_ROUNDS
	return "" if Roster.is_over(rules, peers, scores) else "four rounds should win the match"


func test_round_time_follows_the_custom_rules() -> String:
	var made := _start({"mode": "elim", "allies": 1, "enemies": 2, "round_time": 45}, 3)
	var rules: MatchRules = made[0]
	var scores: Array = made[2]
	for id: int in made[1]:
		made[1][id].player.health = 60.0 if made[1][id].team == 0 else 80.0
	rules.update(44.0, made[1], scores, {})
	if not rules.elimination.fighting() or not rules.elimination.hunting():
		return "a 45 s round should still be on, with the bots out looking"
	rules.update(1.5, made[1], scores, {})
	return "" if scores == [0, 1] else "the round should be over: %s" % [scores]


## 경기 시계가 다 돼도 하던 라운드는 끝까지 한다. 상대가 없어 멈춘 라운드는 붙잡지 않는다.
func test_a_round_on_the_clock_is_finished_but_an_empty_one_is_not() -> String:
	var made := _start({"mode": "elim", "allies": 1, "enemies": 2}, 3)
	var peers: Dictionary[int, Participant] = made[1]
	made[0].update(0.1, peers, made[2], {})
	if not made[0].elimination.unfinished():
		return "a round being fought should hold the match open"
	for id: int in peers.keys():
		if peers[id].team == 1:
			peers.erase(id)
	made[0].update(0.1, peers, made[2], {})
	return "" if not made[0].elimination.unfinished() else "nobody to fight, but the match hangs"


func test_the_clock_waits_between_rounds() -> String:
	var clock := MatchClock.new()
	clock.start(100.0, 0.0)
	clock.hold(3.0)
	if not clock.frozen():
		return "players should wait before a round"
	clock.tick(2.0, false, false)
	if clock.time_left != 100.0:
		return "the match clock should stop"
	clock.tick(1.5, false, false)
	return "" if clock.scoring() else "the round should start"


func test_every_wave_brings_something_else() -> String:
	var titles := {}
	for number in range(1, 11):
		titles[Survival.plan(number)[0]] = true
		if number > 1 and Survival.wave_size(number, 6) < Survival.wave_size(number, 1):
			return "more defenders should face more enemies"
		if Survival.together(number, 1) > Survival.together(number, 6) \
				or Survival.together(number) > Survival.wave_size(number):
			return "the crowd of wave %d does not fit its defenders" % number
	if titles.size() != 10:
		return "ten waves use only %d kinds" % titles.size()
	if int(Survival.plan(10)[2]) != 2 or Survival.wave_size(13) <= Survival.wave_size(3):
		return "the last wave needs two juggernauts, and later loops more enemies"
	return ""


func test_wave_soldiers_differ_and_get_their_speed_back() -> String:
	var survival := Survival.new()
	var entry := _entry(1)
	entry.player.speed_scale = 1.25
	var seen := {}
	for number: int in [7, 5, 6, 3, 1]:
		survival.wave = number
		survival.break_left = 0.01
		survival.tick(People.crowd({1000: entry, 1: _entry(0)}), 0.1)
		if not survival.admit(entry):
			return "wave %d let nobody in" % number
		seen[number] = [Attachments.primary_of(entry.primary), entry.max_health,
			entry.player.speed_scale, entry.player.frags_per_life, entry.look]
		entry.player.alive = false
	if int(seen[7][0]) != Armory.KNIFE or float(seen[7][2]) < 1.5:
		return "blades should be fast and carry knives: %s" % [seen[7]]
	if float(seen[5][1]) < 500.0 or float(seen[5][2]) >= 1.0:
		return "the juggernaut should be tough and slow: %s" % [seen[5]]
	if int(seen[5][4]) != Protocol.Look.BOSS or int(seen[1][4]) != Protocol.Look.PLAIN:
		return "only the juggernaut should look like one: %s" % [seen]
	if int(seen[6][3]) < 3 or int(seen[3][3]) != 2:
		return "only grenadiers carry extra frags: %s" % [seen]
	return ""


func test_the_second_juggernaut_comes_halfway() -> String:
	var survival := Survival.new()
	var peers := People.crowd({1: _entry(0), 2: _entry(0), 3: _entry(0), 1000: _entry(1)})
	survival.wave = 10
	survival.break_left = 0.01
	survival.tick(peers, 0.1)
	var size := survival.waiting
	var came: Array = []
	for turn in size:
		peers[1000].player.alive = false
		survival.tick(peers, 2.0)
		if not survival.admit(peers[1000]):
			return "enemy %d could not enter" % turn
		peers[1000].player.alive = true
		if peers[1000].boss:
			came.append(turn)
	if came.size() != 2 or came[0] != 0 or absi(int(came[1]) * 2 - size) > 1:
		return "of %d enemies the juggernauts were number %s" % [size, came]
	return ""


func test_refill_hands_grenades_back() -> String:
	var made := _start({"mode": "tdm", "refill": 15.0, "frags": 2, "flashes": 1}, 1)
	var rules: MatchRules = made[0]
	var player = made[1][1].player
	player.grenades = 0
	player.flashes = 1
	rules.update(14.0, made[1], made[2], {})
	if player.grenades != 0:
		return "too early"
	rules.update(1.5, made[1], made[2], {})
	rules.update(15.5, made[1], made[2], {})
	rules.update(15.5, made[1], made[2], {})
	return "" if player.grenades == 2 else "expected 2 frags, got %d" % player.grenades


func test_killstreaks_can_cost_less_and_the_radar_can_stay_on() -> String:
	var streaks := Killstreaks.new()
	streaks.use_rules(CustomPresets.build({"streak_cost": -1, "radar": "always"}))
	var me := People.make({"team": 0, "player": FakePlayer.new(), "kind": "local"})
	streaks.on_kill(me, People.make())
	streaks.on_kill(me, People.make())
	if Killstreaks.ready_list(me) != ["uav"]:
		return "a UAV after two kills expected, got %s" % [Killstreaks.ready_list(me)]
	for kill in 3:
		streaks.on_kill(me, People.make())
	if not Killstreaks.ready_list(me).has("airstrike"):
		return "the airstrike should come after five kills"
	if float(streaks.status_for(me)[2]) <= 0.0:
		return "the radar should always be on"
	streaks.use_rules(CustomPresets.build({"radar": "never"}))
	streaks.uav_left[0] = 20.0
	return "" if float(streaks.status_for(me)[2]) == 0.0 else "the radar should stay off"


func test_the_mode_line_names_rounds_and_the_outbreak() -> String:
	var line := ModeLine.text("elim", 4, {"round": [2, 40, 0, false], "lives": 0})
	if not line.contains("ROUND 2") or line.contains("LAST LIFE"):
		return "elimination line is %s" % line
	if not ModeLine.text("inf", 0, {"outbreak": 5, "last": false}).contains("INFECTION IN 5"):
		return "the outbreak countdown is missing"
	if ModeLine.event({"outbreak": 1, "last": false}, {"outbreak": 0, "last": false}).is_empty():
		return "the outbreak should be announced"
	if ModeLine.goal("inf", 0).contains("%"):
		return "goal is %s" % ModeLine.goal("inf", 0)
	return ""


func test_bots_make_room_for_people() -> String:
	# [정한 봇 수, 사람 수, 있어야 할 봇 수]
	var cases := [[5, 0, 5], [5, 1, 5], [5, 2, 4], [5, 5, 1], [5, 6, 0], [5, 7, 1], [5, 8, 0],
		[0, 3, 0]]
	for case: Array in cases:
		var got := Roster.bots_wanted(case[0], case[1])
		if got != case[2]:
			return "%d bots with %d people should become %d, not %d" % [case[0], case[1], case[2], got]
	return ""


func test_the_bot_that_leaves_is_from_the_bigger_team() -> String:
	var peers := People.crowd({
		7: _member("peer", 0, true, 0), 1000: _member("bot", 0, true, 9),
		1001: _member("bot", 0, true, 2), 1002: _member("bot", 1, true, 0),
	})
	if Roster.bot_to_leave(peers) != 1001:
		return "the weakest bot of the bigger team should leave, not %d" % Roster.bot_to_leave(peers)
	peers[1000].player.alive = false
	return "" if Roster.bot_to_leave(peers) == 1000 else "a dead bot should leave first"


func test_teams_are_evened_when_people_leave() -> String:
	var rules := MatchRules.new()
	var peers := People.crowd({
		1000: _member("bot", 0, true, 3), 7: _member("peer", 0, true, 0),
		8: _member("peer", 0, true, 0), 9: _member("peer", 0, true, 0),
		10: _member("peer", 1, true, 0),
	})
	if Roster.even_out(rules, peers, false) != [1000]:
		return "the bot should change sides"
	peers.erase(1000)
	peers.erase(10)
	if Roster.even_out(rules, peers, false) != []:
		return "people should not be moved while they fight"
	if Roster.even_out(rules, peers, true) != [9]:
		return "the last to join should move between matches"
	return ""


func test_survival_ends_when_every_defender_is_out() -> String:
	var made := _start({"mode": "surv", "allies": 1, "enemies": 2, "lives": 1}, 3)
	var peers: Dictionary[int, Participant] = made[1]
	for id: int in peers:
		peers[id].kind = "bot"
		if peers[id].team == Survival.PLAYERS:
			peers[id].player.alive = false
	if not Roster.is_over(made[0], peers, made[2]):
		return "nobody is left to defend"
	for id: int in peers.keys():
		if peers[id].team == Survival.PLAYERS:
			peers.erase(id)
	if Roster.is_over(made[0], peers, made[2]):
		return "an empty server should wait for people"
	return ""


static func _member(kind: String, team: int, alive: bool, kills: int) -> Participant:
	var entry := _entry(team, kind)
	entry.player.alive = alive
	entry.kills = kills
	return entry


## 감염이 시간보다 빨리 퍼진 판의 감염자는 느리게 퍼진 판보다 늦게 돌아온다. 체력은 조금만 다르다: 똑같이
## 생긴 적이 어떤 판에서는 몇 배로 질기면 왜 졌는지 알 수 없다.
func test_a_fast_infection_slows_down_by_waiting_not_by_health() -> String:
	var healths: Array = []
	var waits: Array = []
	for turned: int in [6, 1]:
		var made := _start({"mode": "inf", "enemies": 9, "time": 120}, 9)
		var rules: MatchRules = made[0]
		var peers: Dictionary[int, Participant] = made[1]
		rules.update(Infection.OUTBREAK, peers, made[2], {})
		var ids: Array = peers.keys().filter(
			func(id: int) -> bool: return peers[id].team == Infection.SURVIVORS)
		for index in turned:
			peers[ids[index]].team = Infection.INFECTED
		rules.update(40.0, peers, made[2], {})
		Roster.may_respawn(rules, peers[ids[0]])
		healths.append(peers[ids[0]].max_health)
		waits.append(rules.respawn_delay())
	if healths[0] >= healths[1] or healths[1] > healths[0] * 2.5:
		return "health when fast and slow: %s" % [healths]
	return "" if waits[0] > waits[1] + 4.0 else "respawn when fast and slow: %s" % [waits]


## 가장 질긴 감염자는 고른 체력의 한 배 반보다 약하고, 가장 약한 감염자도 그 절반은 된다. 전에는 스무 배까지
## 벌어져, 똑같이 생긴 적이 몇 발에 쓰러질지 알 수 없었다.
func test_infected_health_stays_in_a_narrow_band() -> String:
	var toughest := Infection.infected_health(100.0 * Infection.pace(-1.0), 0.0)
	var weakest := Infection.infected_health(100.0 * Infection.pace(1.0), 1.0)
	if toughest > 150.0 or weakest < 45.0:
		return "infected have from %.0f to %.0f health" % [weakest, toughest]
	return ""


## 열두 명이면 첫 감염자가 둘이고, 넷이면 하나다. 한꺼번에 나오지 않는다. 커스텀 규칙으로 수를 정할 수 있다.
func test_a_full_match_starts_with_two_infected_one_after_the_other() -> String:
	for row: Array in [[3, 0, 1], [11, 0, 2], [11, 4, 4], [3, 4, 3]]:
		var made := _start({"mode": "inf", "enemies": row[0], "carriers": row[1]}, row[0])
		var rules: MatchRules = made[0]
		rules.update(Infection.OUTBREAK, made[1], made[2], {})
		if int(made[2][1]) != 1:
			return "the infected should come one at a time: %s" % [made[2]]
		for gap in 5:
			rules.update(Infection.CARRIER_GAP, made[1], made[2], {})
		if int(made[2][1]) != row[2]:
			return "%d players, %d asked for: %s" % [int(row[0]) + 1, row[1], made[2]]
	return ""
