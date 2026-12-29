extends RefCounted
## 아나운서가 말할 일을 찾는 규칙(game/audio/callouts.gd)과 할 말의 차례(announcer.gd).

const Callouts := preload("res://game/audio/callouts.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const GunGame := preload("res://game/match/gun_game.gd")


func _state(changes := {}) -> Dictionary:
	var state := {
		"own": 0, "other": 0, "team": 0, "time": 200.0, "over": false, "limit": 50, "mode": "tdm",
		"extra": {}, "streaks": [0, 0, 0.0, 0.0, 0.0, 0.0, []], "tags": [], "hill": [], "zones": [],
	}
	state.merge(changes, true)
	return state


## 상태를 차례로 보여 주고 나온 말을 모두 모은다.
func _said(states: Array) -> Array:
	var callouts := Callouts.new()
	var said: Array = []
	for state: Dictionary in states:
		said.append_array(callouts.follow(_state(state)))
	return said


func _expect(states: Array, wanted: Array) -> String:
	var said := _said(states)
	return "" if said == wanted else "said %s instead of %s" % [said, wanted]


func test_the_first_state_and_a_finished_match_are_quiet() -> String:
	return _expect([
		{"time": 8.0, "own": 49, "streaks": [3, 1, 20.0, 0.0, 0.0, 0.0, [[1, 1, [], 2.0]]]},
		{"time": 0.0, "over": true, "own": 50},
	], [])


func test_time_lines_are_said_once() -> String:
	return _expect([{"time": 31.0}, {"time": 29.9}, {"time": 20.0}, {"time": 9.9}, {"time": 5.0}],
		["thirty_seconds", "ten_seconds"])


func test_the_lead_is_announced_when_it_changes_hands() -> String:
	return _expect([
		{"time": 200.0}, {"time": 190.0, "own": 6, "other": 2}, {"time": 170.0, "own": 6, "other": 7},
		{"time": 165.0, "own": 8, "other": 7}, {"time": 140.0, "own": 9, "other": 8},
	], ["lead_lost", "lead_taken"])


func test_match_point_comes_earlier_when_points_flow() -> String:
	var kills := _expect([{}, {"own": 48}, {"own": 49}, {"own": 49, "time": 190.0}], ["match_point"])
	if not kills.is_empty():
		return kills
	return _expect([{"mode": "dom", "limit": 200}, {"mode": "dom", "limit": 200, "other": 191}],
		["enemy_match_point"])


func test_killstreaks_of_both_sides() -> String:
	return _expect([
		{}, {"streaks": [3, 1, 0.0, 0.0, 0.0, 0.0, []]}, {"streaks": [3, 0, 30.0, 0.0, 0.0, 0.0, []]},
		{"streaks": [3, 0, 29.0, 30.0, 0.0, 0.0, []]}, {"streaks": [3, 0, 28.0, 29.0, 30.0, 0.0, []]},
		{"streaks": [3, 0, 27.0, 28.0, 29.0, 30.0, []]},
		{"streaks": [3, 0, 26.0, 27.0, 28.0, 29.0, [[7, 1, [], 3.0]]]},
		{"streaks": [3, 0, 25.0, 26.0, 27.0, 28.0, [[7, 1, [], 2.0], [8, 0, [], 3.0]]]},
	], ["uav_ready", "uav_friendly", "uav_enemy", "counter_uav_enemy", "counter_uav_friendly",
		"airstrike_enemy", "airstrike_friendly"])


func test_tags_zones_and_hill() -> String:
	var tags := _expect([{"tags": [[], 1, 0]}, {"tags": [[], 2, 0]}, {"tags": [[], 2, 1]}],
		["tag_confirmed", "tag_denied"])
	if not tags.is_empty():
		return tags
	var zones := _expect([{"zones": [[0], [0], [-1]]}, {"zones": [[0], [0], [0]]},
		{"zones": [[0], [0], [0]]}], ["zone_all"])
	if not zones.is_empty():
		return zones
	return _expect([
		{"hill": [-1, 0, 5.0, -1, false, 0.0]}, {"hill": [0, 1, 60.0, -1, false, 0.0]},
		{"hill": [0, 1, 50.0, 0, false, 0.0]}, {"hill": [0, 1, 40.0, 0, true, 0.0]},
		{"hill": [0, 1, 30.0, 1, false, 0.0]}, {"hill": [0, 1, 9.0, 1, false, 0.0]},
	], ["hill_online", "hill_taken", "hill_contested", "hill_lost", "hill_moving"])


func test_custom_rules() -> String:
	var top := GunGame.size() - 1
	var guns := _expect([
		{"mode": "gun", "extra": {"tier": top - 1}}, {"mode": "gun", "extra": {"tier": top}},
		{"mode": "gun", "extra": {"tier": top - 1}},
		{"mode": "gun", "extra": {"tier": top - 1, "lives": 1}},
		{"mode": "gun", "extra": {"tier": top - 1, "lives": 0, "overtime": true}},
	], ["final_weapon", "demoted", "overtime", "last_life"])
	if not guns.is_empty():
		return guns
	var waves: Array = [[1, 6.0, 0, false, "SCOUTS"], [1, 4.0, 0, false, "SCOUTS"],
		[1, 0.0, 5, false, "SCOUTS"], [2, 8.0, 0, false, "RUSH"], [2, 0.0, 5, false, "RUSH"],
		[3, 4.0, 0, true, "JUGGERNAUT"], [3, 0.0, 5, true, "JUGGERNAUT"],
		[5, 4.0, 0, true, "FINAL ASSAULT"], [5, 0.0, 5, true, "FINAL ASSAULT"]]
	return _expect(waves.map(func(wave: Array) -> Dictionary:
		return {"mode": "surv", "limit": 5, "extra": {"wave": wave}}),
		["get_ready", "wave_start", "wave_cleared", "wave_rush", "wave_cleared", "wave_boss",
			"wave_cleared", "wave_final"])


func test_rounds_and_infection() -> String:
	var rounds := _expect([
		{"mode": "elim", "limit": 4, "extra": {"round": [1, 60, -1, false]}},
		{"mode": "elim", "limit": 4, "extra": {"round": [1, 20, 0, true]}},
		{"mode": "elim", "limit": 4, "extra": {"round": [2, 90, 0, false]}},
		{"mode": "elim", "limit": 4, "extra": {"round": [2, 30, 1, true]}},
		{"mode": "elim", "limit": 4, "extra": {"round": [3, 90, 1, false]}},
		{"mode": "elim", "limit": 4, "extra": {"round": [3, 0, -1, true]}},
	], ["round_won", "round_next", "round_lost", "round_next", "round_draw"])
	if not rounds.is_empty():
		return rounds
	return _expect([
		{"mode": "inf", "extra": {"outbreak": 3, "last": false}},
		{"mode": "inf", "extra": {"outbreak": 0, "last": false}, "own": 5, "other": 1},
		{"mode": "inf", "extra": {"outbreak": 0, "last": false}, "team": 1, "own": 2, "other": 4},
		{"mode": "inf", "extra": {"outbreak": 0, "last": true}, "team": 1, "own": 5, "other": 1},
	], ["outbreak", "infected", "last_survivor"])


func test_every_line_has_a_voice_file() -> String:
	var lines: Array = ["victory", "defeat", "draw", "one_minute", "get_ready", "overtime",
		"last_life", "final_weapon", "demoted", "zone_all", "zone_taken", "zone_lost"]
	for mode in ["tdm", "dom", "kc", "hp", "ffa", "gun", "surv", "inf", "elim", "bomb"]:
		lines.append("start_" + mode)
	for letter in ["a", "b", "c"]:
		lines.append_array(["zone_%s_taken" % letter, "zone_%s_lost" % letter])
	for row: Array in Callouts.EFFECTS + Callouts.TIME_LINES:
		lines.append(row[1])
	# 어느 킬스트릭을 얻었는지 귀로 알 수 있게 저마다 다른 말이 있다.
	for kind: String in Killstreaks.KINDS:
		if not Callouts.READY_LINES.has(kind):
			return "nothing is said when %s is ready" % kind
		if Callouts.READY_LINES[kind] in lines:
			return "%s borrows the line of another streak" % kind
		lines.append(Callouts.READY_LINES[kind])
	lines.append_array(["airstrike_friendly", "airstrike_enemy", "hill_online", "hill_moving",
		"hill_contested", "hill_taken", "hill_lost", "tag_confirmed", "tag_denied", "lead_taken",
		"lead_lost", "match_point", "enemy_match_point", "wave_start", "wave_rush", "wave_boss",
		"wave_final", "wave_cleared", "round_won", "round_lost", "round_next", "outbreak", "infected",
		"last_survivor", "round_draw", "grenade"])
	for line: String in Announcer.TAKES:
		lines.append(line + "_2")
	for line: String in lines:
		if not ResourceLoader.exists(Announcer.VOICE + line + ".ogg"):
			return "no voice file for %s" % line
	return ""


func test_urgent_lines_go_first_and_minor_ones_are_dropped() -> String:
	var queue: Array = [["tag_confirmed", "", 0.0], ["uav_ready", "", 0.0], ["overtime", "", 0.0],
		["victory", "", 0.0]]
	if Announcer.next_index(queue) != 2:
		return "the most urgent line should be said first"
	var voice := Announcer.new()
	for event in ["uav_ready", "tag_confirmed", "zone_lost", "overtime"]:
		voice.announce(event)
	var pending := voice.pending()
	voice.free()
	return "" if pending == ["uav_ready", "tag_confirmed", "overtime"] else "queued %s" % [pending]


## 수류탄 경고는 밀린 말을 모두 앞지르고, 늦으면 하지 않는다.
func test_a_grenade_warning_cannot_wait() -> String:
	var queue: Array = [["victory", "", 0.0], ["uav_ready", "", 0.0], ["grenade", "", 0.0]]
	if Announcer.next_index(queue) != 2:
		return "the grenade warning should be said first"
	if Announcer.patience("grenade") > 1.0 or Announcer.patience("victory") < 60.0:
		return "a late grenade warning is worse than none"
	return ""


func test_frequent_lines_alternate_between_two_takes() -> String:
	var voice := Announcer.new()
	var said := [voice.take("tag_denied"), voice.take("tag_denied"), voice.take("tag_denied"),
		voice.take("last_life"), voice.take("last_life")]
	voice.free()
	if said != ["tag_denied", "tag_denied_2", "tag_denied", "last_life", "last_life"]:
		return "said %s" % [said]
	return ""


## 한 판에 한 번 하는 말도 다음 판에는 다른 표현으로 한다.
func test_the_next_match_uses_the_other_take() -> String:
	var said: Array = []
	for game in 2:
		var voice := Announcer.new()
		said.append(voice.take("victory"))
		voice.free()
	return "" if said[0] != said[1] else "both matches end with %s" % said[0]


## 폭탄전은 섬멸전과 할 일이 다르므로 시작하는 말도 다르다.
func test_every_mode_starts_with_its_own_line() -> String:
	var voice := Announcer.new()
	voice._mode = "bomb"
	var file := voice._file(["start", "start", 0.0])
	voice.free()
	return "" if file == "start_bomb" else "Search & Destroy starts with %s" % file


func test_zone_lines_name_the_letter() -> String:
	var voice := Announcer.new()
	voice.announce("zone_taken", 1)
	var file: String = voice._queue[0][1]
	voice.free()
	return "" if file == "zone_b_taken" else "zone B is announced with %s" % file
