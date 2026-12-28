extends RefCounted
## 처음 하는 사람의 길: 사격장의 단계(drill_rules.gd)와, PLAY 판에서 고른 것을 경기로 바꾸기(quick_match.gd).

const DrillRules := preload("res://game/ui/hud/drill_rules.gd")
const HintRules := preload("res://game/ui/hud/hint_rules.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const QuickMatch := preload("res://game/match/quick_match.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")


func test_the_drill_begins_with_walking_and_ends_with_a_throw() -> String:
	if DrillRules.current({}) != "move":
		return "the first thing asked is '%s'" % DrillRules.current({})
	var seen := {}
	var asked: Array = []
	for step: String in DrillRules.STEPS:
		asked.append(DrillRules.current(seen))
		match step:
			"move":
				seen["walked"] = DrillRules.WALK
			"look":
				seen["turned"] = DrillRules.TURN
			_:
				seen[step] = true
	if asked != DrillRules.STEPS:
		return "the steps came as %s" % [asked]
	return "" if DrillRules.current(seen).is_empty() else "it never ends"


func test_a_step_done_early_is_not_asked_again() -> String:
	var seen := {"walked": 20.0, "fire": true, "reload": true}
	if DrillRules.count_done(seen) != 3:
		return "%d steps counted, 3 were done" % DrillRules.count_done(seen)
	seen["turned"] = 3.0
	seen["aim"] = true
	if DrillRules.current(seen) != "slide":
		return "after moving, looking, aiming, shooting and reloading it asks for '%s'" % [
			DrillRules.current(seen)]
	return ""


func test_a_twitch_is_not_a_step() -> String:
	var seen := {"walked": 0.4, "turned": 0.1}
	return "" if DrillRules.count_done(seen) == 0 else "a nudge ticked a step off"


func test_every_step_has_words_for_every_device() -> String:
	for step: String in DrillRules.STEPS:
		if not DrillRules.TITLES.has(step):
			return "%s has no title" % step
		for device: String in ["keys", "pad", "touch"]:
			var parts := DrillRules.text(step, device)
			if str(parts[1]).length() < 8 or str(parts[1]).contains("%"):
				return "%s on %s says '%s'" % [step, device, parts[1]]
			if (parts[0] as Array).is_empty() != (device == "touch"):
				return "%s on %s shows the keys %s" % [step, device, parts[0]]
	# 휴대폰에는 자판도 마우스도 없다.
	for step: String in DrillRules.STEPS:
		var said := str(DrillRules.text(step, "touch")[1]).to_lower()
		if said.contains("mouse") or said.contains("press"):
			return "the phone text of %s talks about a keyboard: %s" % [step, said]
	return ""


func test_the_drill_shows_the_keys_the_player_chose() -> String:
	KeyBindings.bind("reload", "key:%d" % KEY_T)
	var keys: Array = DrillRules.text("reload", "keys")[0]
	KeyBindings.reset()
	return "" if keys == ["T"] else "after moving reload to T it says %s" % [keys]


func test_the_drill_covers_real_tips() -> String:
	for step: String in DrillRules.COVERS:
		if not step in DrillRules.STEPS:
			return "%s is not a step" % step
		if not HintRules.LINES.has(DrillRules.COVERS[step]):
			return "there is no tip called %s" % DrillRules.COVERS[step]
	return ""


func test_standard_modes_start_as_picked() -> String:
	var picked := {"mode": "hp", "map": "harbor", "bots": 7, "difficulty": "hard"}
	var wanted := QuickMatch.request(picked)
	return "" if wanted == ["bots", picked] else "hardpoint became %s" % [wanted]


func test_more_modes_keep_the_map_bots_and_difficulty() -> String:
	for mode: String in QuickMatch.EXTRA:
		for bots in range(1, 12):
			var wanted := QuickMatch.request(
				{"mode": mode, "map": "harbor", "bots": bots, "difficulty": "hard"})
			if wanted[0] != "custom":
				return "%s starts as %s" % [mode, wanted[0]]
			var rules: CustomRules = wanted[1]["rules"]
			for pair: Array in [["mode", mode], ["map", "harbor"], ["difficulty", "hard"]]:
				if str(rules.value(pair[0])) != pair[1]:
					return "%s: %s is %s" % [mode, pair[0], rules.value(pair[0])]
			if rules.bot_total() != bots:
				return "%s with %d bots starts with %d" % [mode, bots, rules.bot_total()]
			if int(rules.value("enemies")) < 1:
				return "%s with %d bots has nobody to fight" % [mode, bots]
	return ""


func test_teams_are_even_in_team_modes() -> String:
	for bots in range(1, 12):
		var split := QuickMatch.teams("tdm", bots)
		if absi(split[0] + 1 - split[1]) > 1:
			return "%d bots split into %s" % [bots, split]
	if QuickMatch.teams("ffa", 9) != [0, 9] or QuickMatch.teams("inf", 9) != [0, 9]:
		return "everyone else is an enemy in free-for-all and infected"
	return ""
