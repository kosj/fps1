extends RefCounted
## 커스텀 게임: 규칙 데이터, 공유 코드, 미리 만든 규칙, 무기 제한, 개인전·건 게임·생존의 판정.

const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Playlist := preload("res://game/match/playlist.gd")
const Roster := preload("res://game/match/roster.gd")
const Survival := preload("res://game/match/survival.gd")
const GunGame := preload("res://game/match/gun_game.gd")
const WeaponPool := preload("res://game/match/weapon_pool.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const ChangeList := preload("res://game/ui/menu/change_list.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakePlayer:
	extends RefCounted
	var alive := true
	var health := 100.0
	var max_health := 100.0
	var frags_per_life := 2
	var grenades := 0
	var flashes := 0
	var speed_scale := 1.0
	var global_position := Vector3.ZERO
	var primary := 0

	func set_primary(code: int) -> void:
		primary = code


static func _entry(team: int, kind := "bot") -> Participant:
	return People.make({
		"team": team, "kind": kind, "player": FakePlayer.new(), "primary": 0, "bot": null,
		"lives": -1, "respawn": 0.0,
	})


static func _rules(values: Dictionary) -> MatchRules:
	var rules := MatchRules.new()
	rules.custom = CustomPresets.build(values)
	rules.setup(str(rules.custom.value("mode")), null)
	return rules


func test_every_rule_is_well_formed() -> String:
	var letters := {}
	for field: Array in CustomRules.FIELDS:
		if letters.has(field[1]):
			return "two rules use the code letter %s" % field[1]
		letters[field[1]] = true
		if not field[2] in CustomRules.GROUPS:
			return "%s has no group" % field[0]
		if (field[4] as Array).size() != (field[5] as Array).size():
			return "%s has %d values but %d labels" % [field[0], field[4].size(), field[5].size()]
		if int(field[6]) >= (field[4] as Array).size() or (field[4] as Array).size() > 36:
			return "%s cannot be written in a code" % field[0]
	return ""


func test_code_round_trip_and_rejects_nonsense() -> String:
	var rules := CustomRules.new()
	for round_index in 60:
		for field: Array in CustomRules.FIELDS:
			rules.set_index(field[0], randi() % (field[4] as Array).size())
		var back: CustomRules = CustomCode.decode(CustomCode.encode(rules))
		if back == null or not back.custom:
			return "a valid code was rejected"
		for field: Array in CustomRules.FIELDS:
			if back.index_of(field[0]) != rules.index_of(field[0]):
				return "%s changed on the way" % field[0]
	if CustomCode.decode(CustomCode.encode(CustomRules.new())) == null:
		return "the default rules should have a code"
	var code := CustomCode.encode(CustomPresets.rules(2))
	if CustomCode.decode(" " + code.to_lower().insert(4, "-")) == null:
		return "spaces, dashes and lower case should be accepted"
	for wrong: String in ["", "ZZ", "A9", code + "A1", code.left(3), "한글코드이다", "A".repeat(500)]:
		if CustomCode.decode(wrong) != null:
			return "%s should not be a code" % wrong
	return ""


## 값과 규칙을 더해도 전에 나눈 코드는 같은 판을 뜻해야 한다. 아래는 지난 버전의 메뉴가 만든 코드다.
func test_codes_shared_before_still_mean_the_same_game() -> String:
	var old := {
		"A4C4F6Y": {"mode": "ffa", "score": 20, "enemies": 7},
		"A3B2CAE5F5G4I10251M": {"mode": "hp", "map": "outpost", "score": 100, "capture": 2.0},
		"A8E4F3W1Y06": {"mode": "elim", "round_time": 90, "score": 0},
	}
	for code: String in old:
		var rules: CustomRules = CustomCode.decode(code)
		if rules == null:
			return "%s is not accepted any more" % code
		for key: String in old[code]:
			if str(rules.value(key)) != str(old[code][key]):
				return "%s now means %s = %s" % [code, key, rules.value(key)]
	return ""


## 뒤에 붙인 작은 값들도 화면에서는 크기 차례로 넘어간다.
func test_the_score_arrows_go_up_and_down_in_order() -> String:
	var rules := CustomRules.new()
	var seen: Array = []
	for press in (CustomRules.field("score")[4] as Array).size():
		seen.append(int(rules.value("score")))
		rules.step("score", 1)
	if int(rules.value("score")) != 0 or seen.slice(0, 7) != [0, 1, 2, 3, 4, 5, 6]:
		return "the arrow goes through %s" % [seen]
	var sorted := seen.duplicate()
	sorted.sort()
	if seen != sorted:
		return "the arrow jumps: %s" % [seen]
	rules.step("score", -1)
	return "" if int(rules.value("score")) == seen.back() else "one step back from DEFAULT should wrap"


## 라운드 규칙은 라운드로 하는 방식에서만 고를 수 있고, 다른 방식의 요약에는 나오지 않는다.
func test_round_rules_only_apply_to_round_modes() -> String:
	var wanted := {
		"tdm": [], "elim": ["round_time"], "bomb": ["round_time", "fuse", "swap"],
		"inf": ["carriers"],
	}
	for mode: String in wanted:
		var rules := CustomPresets.build({
			"mode": mode, "round_time": 60, "fuse": 30, "swap": 1, "carriers": 3})
		for key: String in ["round_time", "fuse", "swap", "carriers"]:
			if rules.applies(key) != (key in wanted[mode]):
				return "%s in %s applies: %s" % [key, mode, rules.applies(key)]
		if rules.changes().size() != (wanted[mode] as Array).size():
			return "the summary of %s shows %s" % [mode, rules.changes()]
	return ""


func test_map_line_carries_the_rules() -> String:
	var rules := CustomPresets.rules(0)
	var parts := CustomCode.split_map(CustomCode.map_with_rules("harbor", rules))
	if parts[0] != "harbor" or CustomCode.encode(parts[1]) != CustomCode.encode(rules):
		return "the client got %s" % [parts]
	var plain := CustomCode.split_map(CustomCode.map_with_rules("depot", CustomRules.new()))
	if plain[0] != "depot" or plain[1].custom:
		return "a normal match got rules"
	# 공개 서버의 건 게임은 규칙이 조금 다르지만 커스텀 게임은 아니다(경험치를 깎지 않는다).
	var gun := CustomCode.split_map(CustomCode.map_with_rules("depot", Playlist.rules_for("gun")))
	if gun[0] != "depot" or gun[1].custom or bool(gun[1].value("streaks")):
		return "public gun game lost its rules: %s" % [gun]
	var tags := CustomCode.split_map(CustomCode.map_with_rules("depot", Playlist.rules_for("kc")))
	if tags[1].custom or int(tags[1].value("time")) != 300:
		return "the five minutes of Kill Confirmed did not reach the client: %s" % [tags]
	return ""


func test_presets_say_what_they_do() -> String:
	var seen := {}
	for index in CustomPresets.PRESETS.size():
		var preset: Array = CustomPresets.PRESETS[index]
		var rules := CustomPresets.rules(index)
		if not UiStyle.ICONS.has(preset[1]):
			return "%s has no icon" % preset[0]
		for key: String in preset[3]:
			if str(rules.value(key)) != str(preset[3][key]):
				return "%s asks for %s = %s, which is not a choice" % [preset[0], key, preset[3][key]]
		if CustomPresets.find(rules) != index or seen.has(CustomCode.encode(rules)):
			return "%s cannot be told apart" % preset[0]
		seen[CustomCode.encode(rules)] = true
	return ""


func test_player_count_stays_within_the_cap() -> String:
	var rules := CustomRules.new()
	rules.set_value("enemies", 11)
	rules.set_value("allies", 5)
	if rules.bot_total() + 1 > CustomRules.MAX_PARTICIPANTS:
		return "%d players in one match" % (rules.bot_total() + 1)
	rules.set_value("mode", "ffa")
	rules.set_value("enemies", 11)
	return "" if rules.bot_total() == 11 else "free-for-all should allow 11 enemies"


func test_free_for_all_gives_everyone_a_team() -> String:
	var rules := _rules({"mode": "ffa", "enemies": 3})
	var peers := People.crowd()
	var scores := [0, 0]
	for id in 4:
		var entry := _entry(Roster.team_for(rules, "local" if id == 0 else "bot", id, peers, true))
		peers[id] = entry
		Roster.enlist(rules, entry, scores)
	if peers[3].team != 3 or scores.size() != 4:
		return "teams are %s" % [peers.values().map(func(e: Participant) -> int: return e.team)]
	rules.on_kill(scores, peers[2], peers[0], Vector3.ZERO)
	rules.on_kill(scores, peers[2], peers[1], Vector3.ZERO)
	rules.on_kill(scores, peers[0], peers[1], Vector3.ZERO)
	if Roster.winner(rules, peers, scores) != 2:
		return "the player with most kills should win"
	if Roster.score_pair(rules, scores, 0) != [1, 2] or Roster.score_pair(rules, scores, 2) != [1, 2]:
		return "the score bar should show mine and the best other"
	peers.erase(1)
	return "" if Roster.team_for(rules, "peer", 9, peers, false) == 1 else "a free team is reused"


func test_lives_decide_the_match() -> String:
	var rules := _rules({"mode": "ffa", "enemies": 2, "lives": 1})
	var peers := People.crowd({1: _entry(0, "local"), 1000: _entry(1), 1001: _entry(2)})
	var scores := [0, 0, 0]
	for id: int in peers:
		Roster.enlist(rules, peers[id], scores)
	peers[1001].player.alive = false
	if Roster.may_respawn(rules, peers[1001]) or Roster.is_over(rules, peers, scores):
		return "one of three is out, the match should go on"
	peers[1000].player.alive = false
	if not Roster.is_over(rules, peers, scores) or Roster.winner(rules, peers, scores) != 0:
		return "the last one standing should win"
	var spare := _rules({"mode": "tdm", "lives": 3})
	var entry := _entry(0)
	Roster.enlist(spare, entry, [0, 0])
	var chances := 0
	while Roster.may_respawn(spare, entry):
		chances += 1
	return "" if chances == 2 else "three lives gave %d respawns" % chances


func test_gun_game_climbs_and_the_knife_wins() -> String:
	var rules := _rules({"mode": "gun"})
	var me := _entry(0, "local")
	var them := _entry(1)
	var scores := [0, 0]
	for entry: Participant in [me, them]:
		Roster.enlist(rules, entry, scores)
	if me.primary != GunGame.code(0):
		return "the first weapon is wrong"
	for kill in GunGame.size() - 1:
		rules.on_kill(scores, me, them, Vector3.ZERO)
	if Attachments.primary_of(me.player.primary) != Armory.KNIFE or scores[0] != GunGame.size() - 1:
		return "the last weapon should be the knife"
	if Roster.is_over(rules, People.crowd({1: me, 2: them}), scores):
		return "the match should not end before the knife kill"
	rules.on_kill(scores, them, me, Vector3.ZERO, "melee")
	if scores != [GunGame.size() - 2, 1]:
		return "a melee death should cost a tier: %s" % [scores]
	rules.on_kill(scores, me, them, Vector3.ZERO)
	rules.on_kill(scores, me, them, Vector3.ZERO, "melee")
	var over := Roster.is_over(rules, People.crowd({1: me, 2: them}), scores)
	return "" if over else "the knife kill should win"


func test_weapon_rules_pick_the_weapon() -> String:
	var wanted := Attachments.pack(3, 0)
	var shotguns := _rules({"mode": "tdm", "weapons": "shotgun"})
	if WeaponPool.code_for(shotguns, _entry(0), wanted) != 2:
		return "shotguns only should hand out a shotgun"
	var snipers := _rules({"mode": "tdm", "weapons": "sniper"})
	if WeaponPool.code_for(snipers, _entry(0), wanted) != wanted:
		return "your own sniper build should be kept"
	# 권총만 쓰는 규칙에서는 고른 보조 무기를 든다.
	var pistols := _rules({"mode": "tdm", "weapons": "pistol"})
	for choice in Armory.SIDEARMS.size():
		var picked := Attachments.pack(0, Attachments.build_code(1, 0, 0, choice))
		if WeaponPool.code_for(pistols, _entry(0), picked) != Armory.SIDEARMS[choice]:
			return "pistols only should give the sidearm you picked (%d)" % choice
	var lottery := _rules({"mode": "tdm", "weapons": "random"})
	var kinds := {}
	for attempt in 60:
		kinds[Attachments.primary_of(WeaponPool.code_for(lottery, _entry(0), wanted))] = true
	return "" if kinds.size() == Armory.PRIMARIES.size() else "random gave only %s" % [kinds.keys()]


func test_survival_waves_grow_and_end() -> String:
	var rules := _rules({"mode": "surv", "score": 5, "lives": 1})
	var peers := People.crowd({1: _entry(0, "local")})
	for index in 4:
		peers[1000 + index] = _entry(1)
	for id: int in peers:
		Roster.enlist(rules, peers[id], [0, 0])
	rules.begin(peers)
	var scores := [0, 0]
	var stats := {}
	var bosses := 0
	var most := 0
	for step in 6000:
		rules.update(0.1, peers, scores, stats)
		var standing := 0
		for index in 4:
			var entry: Participant = peers[1000 + index]
			if not entry.player.alive and Roster.may_respawn(rules, entry):
				entry.player.alive = true
				bosses += 1 if entry.boss else 0
			elif entry.player.alive and step % 7 == 0:
				entry.player.alive = false
			standing += 1 if entry.player.alive else 0
		most = maxi(most, standing)
		if Roster.is_over(rules, peers, scores):
			break
	if scores[0] != 5 or Roster.winner(rules, peers, scores) != 0 or bosses != 1 or most > 4:
		return "five waves: %s cleared, %d bosses, %d at once" % [scores, bosses, most]
	if Survival.wave_size(5) <= Survival.wave_size(1) or Survival.difficulty_for(10) != "hard":
		return "waves should get harder"
	# 고른 봇 난이도는 적에게도 듣는다: 같은 물결이 한 단계씩 다르다.
	if Survival.difficulty_for(10, "easy") != "easy" or Survival.difficulty_for(6, "hard") != "hard" \
			or Survival.difficulty_for(1, "veteran") != "hard" \
			or Survival.difficulty_for(12, "veteran") != "veteran":
		return "the chosen difficulty should shift the waves"
	if _rules({"mode": "surv", "difficulty": "hard"}).survival.level != "hard":
		return "survival should know the chosen difficulty"
	return ""


## 생존을 지는 길은 모두 쓰러지는 것뿐이다. 시계가 다 됐을 때 서 있으면 물결이 남았어도 버틴 것이다.
func test_survival_is_lost_only_when_everyone_falls() -> String:
	var rules := _rules({"mode": "surv", "lives": 1})
	var peers := People.crowd({1: _entry(0, "local"), 1000: _entry(0), 1001: _entry(1)})
	var scores := [9, 6]
	if Roster.is_over(rules, peers, scores) or Roster.winner(rules, peers, scores) != 0:
		return "still standing when the clock runs out should be a win"
	for id: int in [1, 1000]:
		peers[id].player.alive = false
		peers[id].lives = 0
	if not Roster.is_over(rules, peers, scores) or Roster.winner(rules, peers, scores) != 1:
		return "losing everyone should end the match in defeat"
	return ""


func test_clearing_a_wave_brings_the_team_back() -> String:
	var rules := _rules({"mode": "surv", "lives": 1})
	var peers := People.crowd({1: _entry(0, "local"), 1000: _entry(0), 1001: _entry(1)})
	for id: int in peers:
		Roster.enlist(rules, peers[id], [0, 0])
	rules.begin(peers)
	rules.survival.break_left = 0.05
	rules.update(0.1, peers, [0, 0], {})
	rules.survival.waiting = 0
	peers[1].player.alive = false
	peers[1000].player.health = 20.0
	rules.update(0.1, peers, [0, 0], {})
	if rules.survival.cleared != 1 or not Roster.may_respawn(rules, peers[1]):
		return "a cleared wave should bring the fallen back"
	if peers[1000].player.health != 100.0:
		return "a cleared wave should heal the team"
	# 쉬움은 목숨을 둘씩 돌려준다. 처음 수를 넘지는 않는다.
	for row: Array in [["easy", 0, 2], ["easy", 3, 4], ["normal", 0, 1]]:
		rules = _rules({"mode": "surv", "lives": 5, "difficulty": row[0]})
		rules.begin(peers)
		peers[1].lives = row[1]
		rules.survival.break_left = 0.0
		rules.survival.waiting = 0
		rules.update(0.1, peers, [0, 0], {})
		if peers[1].lives != row[2]:
			return "a wave on %s turned %d lives into %d" % [row[0], row[1], peers[1].lives]
	return ""


func test_mode_line_tells_the_state() -> String:
	var wave := ModeLine.text("surv", 10, {"wave": [3, 4.2, 0, false, "RUSH"], "lives": 0})
	if not wave.contains("WAVE 3 OF 10  ·  RUSH") or not wave.contains("STARTS IN 5") \
			or not wave.contains("LAST LIFE"):
		return "survival line is %s" % wave
	var last := GunGame.size() - 1
	var event := ModeLine.event({"tier": last - 1}, {"tier": last})
	if event != "FINAL TIER: %s" % Armory.title(Armory.KNIFE):
		return "gun game event is %s" % event
	if ModeLine.event({"wave": [5, 1.0, 0, true, "X"]}, {"wave": [5, 0.0, 9, true, "X"]}) \
			!= "WAVE 5  ·  JUGGERNAUT INCOMING":
		return "the boss wave should be announced"
	return "" if ModeLine.event({}, {"tier": 3}).is_empty() else "joining should stay quiet"


func test_streaks_come_round_again_and_can_be_off() -> String:
	var streaks := Killstreaks.new()
	var me := People.make({"team": 4, "player": FakePlayer.new(), "kind": "local"})
	for kill in 9:
		streaks.on_kill(me, People.make())
	if me.streak != 9 or Killstreaks.lap_kills(9) != 3 or Killstreaks.lap_kills(12) != 6:
		return "the second lap is wrong"
	Killstreaks.ready_list(me).clear()
	streaks.enabled = false
	for kill in 6:
		streaks.on_kill(me, People.make())
	return "" if Killstreaks.ready_list(me).is_empty() else "killstreaks were off"


## 건 게임을 끝까지 하면 게임에 있는 무기를 모두 한 번은 든다.
func test_the_gun_game_ladder_has_every_weapon() -> String:
	var held := {}
	for tier in GunGame.size():
		held[Attachments.primary_of(GunGame.code(tier))] = true
	for id in Armory.WEAPONS.size():
		if not held.has(id):
			return "%s is not in the ladder" % Armory.title(id)
	return ""


## 요약 칸이 낮아도 줄이 반쪽만 보이지 않고, 보이지 않는 줄은 빠짐없이 센다.
func test_the_summary_never_cuts_a_row_and_counts_the_rest() -> String:
	var rows: Array = range(9).map(func(at: int) -> Array: return ["Rule %d" % at, str(at)])
	for tall: float in [20.0, 60.0, 95.0, 130.0, 400.0]:
		var list := ChangeList.new()
		list.size = Vector2(200.0, tall)
		list.show_rows(rows)
		var last: Node = list._column.get_child(-1)
		var hidden := int((last as Label).text) if last is Label else 0
		var told := list._column.get_child_count() - (1 if last is Label else 0)
		var needs := list._column.get_combined_minimum_size().y
		list.free()
		if told + hidden != rows.size():
			return "%d rows shown and %d counted of %d" % [told, hidden, rows.size()]
		if needs > maxf(tall, ChangeList._line_height()):
			return "%d rows need %.0f, the box has %.0f" % [told, needs, tall]
	return ""
