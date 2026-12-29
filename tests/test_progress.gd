extends RefCounted
## 성장: 레벨과 풀리는 것, 무기 레벨과 위장, 도전 과제, 전적, 커스텀 게임의 경험치 제한.

const CallingCard := preload("res://game/core/calling_card.gd")
const Names := preload("res://game/core/names.gd")
const SaveCode := preload("res://game/match/save_code.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Career := preload("res://game/match/career.gd")
const Challenges := preload("res://game/match/challenges.gd")
const Charm := preload("res://game/weapons/charm.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const Progression := preload("res://game/core/progression.gd")
const RewardPolicy := preload("res://game/match/reward_policy.gd")
const Settings := preload("res://game/core/settings.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const GunLook := preload("res://game/weapons/gun_look.gd")
const XpTracker := preload("res://game/match/xp_tracker.gd")


## 판 하나의 끝까지: 결과를 정산시킨다.
static func _finish(tracker: XpTracker, outcome: String, minutes: float, mode := "tdm") -> void:
	tracker.played = minutes * 60.0
	for _repeat in 3:
		tracker.follow(true, outcome, 0, mode, {}, CustomRules.new())
	tracker.follow(false, "draw", 0, mode, {}, CustomRules.new())


func test_levels_follow_the_xp_curve() -> String:
	if Progression.level_for(0) != 1 or Progression.level_start(1) != 0:
		return "a new player should be level 1"
	if Progression.level_for(Progression.FIRST_SPAN - 1) != 1:
		return "levelled up before reaching the first threshold"
	if Progression.level_for(Progression.FIRST_SPAN) != 2:
		return "did not reach level 2 at %d xp" % Progression.FIRST_SPAN
	var previous_span := 0
	for level in range(1, Progression.MAX_LEVEL):
		var span := Progression.level_start(level + 1) - Progression.level_start(level)
		if span < previous_span or span == previous_span and level <= Progression.CORE_LEVEL:
			return "level %d is not harder than the one before" % level
		previous_span = span
		if Progression.level_for(Progression.level_start(level)) != level:
			return "level_for disagrees with level_start at %d" % level
	return ""


func test_level_cap_and_progress_within_a_level() -> String:
	if Progression.level_for(10000000) != Progression.MAX_LEVEL:
		return "level is not capped"
	if Progression.progress_in_level(10000000) != [0, 0]:
		return "the top level should have no progress bar"
	var progress := Progression.progress_in_level(Progression.level_start(3) + 50)
	if progress != [50, 1200]:
		return "progress in level 3 is %s" % [progress]
	return ""


func test_every_level_up_to_the_cap_unlocks_something() -> String:
	if not Progression.is_unlocked(Armory.DEFAULT_PRIMARY, 1):
		return "the default rifle must be usable at level 1"
	if not Progression.is_unlocked(Armory.SIDEARM, 1):
		return "the pistol must be usable at level 1"
	for level in range(2, Progression.CORE_LEVEL + 1):
		var rows := Progression.REWARDS.filter(func(row: Array) -> bool: return row[0] == level)
		if rows.is_empty() or rows.size() > 2:
			return "level %d has %d rewards" % [level, rows.size()]
		for row: Array in rows:
			if row[1] == "charm" and not Progression.CHARMS.has(row[2]):
				return "no data for the charm %s" % row[2]
	for weapon_id: int in [1, 2, 3, 8]:
		var level := Progression.unlock_level(weapon_id)
		if level < 2 or Progression.is_unlocked(weapon_id, level - 1) \
				or not Progression.unlocked_at(level).has(weapon_id):
			return "weapon %d does not unlock exactly at level %d" % [weapon_id, level]
	return ""


func test_there_is_something_to_reach_for_after_the_last_gun() -> String:
	var last := Progression.CORE_LEVEL
	for reward: Array in Progression.REWARDS:
		if int(reward[0]) - last > 4:
			return "nothing opens between level %d and %d" % [last, reward[0]]
		last = maxi(last, int(reward[0]))
		if reward[1] == "card" and not Progression.CARDS.has(reward[2]):
			return "no picture for the card %s" % reward[2]
	return "" if last == Progression.MAX_LEVEL else "the last reward is at level %d" % last


## 남에게 보이는 레벨, 칭호, 명함: 그대로 오가고, 그 레벨에 얻을 수 없는 것은 서버가 뺀다.
func test_the_badge_others_see_cannot_claim_unearned_things() -> String:
	var badge := CallingCard.pack(32, "LEGEND", "stripes")
	if CallingCard.unpack(CallingCard.clean(badge)) != {
			"level": 32, "title": "LEGEND", "card": "stripes"}:
		return "a fair badge became %s" % [CallingCard.unpack(CallingCard.clean(badge))]
	for title: String in CallingCard.names_of("title"):
		if CallingCard.unpack(CallingCard.pack(99, title, "gold"))["title"] != title:
			return "the title %s does not survive the trip" % title
	var early := CallingCard.unpack(CallingCard.clean(CallingCard.pack(12, "LEGEND", "gold")))
	if early != {"level": 12, "title": "", "card": ""}:
		return "level 12 claimed %s" % [early]
	var wild := CallingCard.unpack(CallingCard.clean(9223372036854775807))
	if int(wild["level"]) > Progression.MAX_LEVEL or CallingCard.unpack(
			CallingCard.clean(-5))["level"] != 1:
		return "a broken badge became %s" % [wild]
	return "" if CallingCard.unpack(0)["level"] == 0 else "a bot should have no level"


## 총마다 고른 위장은 badge에 실려 서버를 거쳐도 그대로이고, 없는 위장은 무늬 없음이 된다.
func test_others_learn_the_camo_of_every_gun() -> String:
	var names: Array = [WeaponMastery.PLAIN] + WeaponMastery.CAMOS.keys()
	if names.size() > 1 << CallingCard.CAMO_BITS:
		return "%d camos do not fit in the badge" % names.size()
	var badge := CallingCard.pack(32, "LEGEND", "stripes")
	for weapon in Armory.WEAPONS.size():
		badge = CallingCard.with_camo(badge, weapon, names[(weapon * 5 + 2) % names.size()])
	var back := CallingCard.clean(badge)
	for weapon in Armory.WEAPONS.size():
		var camo := CallingCard.camo_of(back, weapon)
		if camo != names[(weapon * 5 + 2) % names.size()]:
			return "gun %d arrived in %s" % [weapon, camo]
		if CallingCard.camo_of(CallingCard.pack(99, "", ""), weapon) != WeaponMastery.PLAIN:
			return "gun %d wears a camo nobody picked" % weapon
		if not names.has(CallingCard.camo_of(9223372036854775807, weapon)):
			return "a broken badge gave gun %d an unknown camo" % weapon
	if CallingCard.unpack(back) != {"level": 32, "title": "LEGEND", "card": "stripes"}:
		return "the camos broke the badge: %s" % [CallingCard.unpack(back)]
	return ""


## 저장 코드: 다른 기기에 옮기면 레벨과 전적이 그대로이고, 틀린 코드는 아무것도 바꾸지 않는다.
func test_a_save_code_carries_everything_over() -> String:
	var career := Career.new()
	for kill in 30:
		career.count("kills")
		career.weapon_kill(2, false, 9)
	career.finish_match("kc", true)
	var data := {Progression.XP_KEY: 123456, Career.KEY: career.to_data(),
		CallingCard.TITLE_KEY: "GHOST", Names.KEY: "Ace <b>"}
	var code := SaveCode.encode(data)
	var back := SaveCode.decode("  " + code.insert(40, "\n") + " ")
	if back.get(Progression.XP_KEY) != 123456 or back.get(CallingCard.TITLE_KEY) != "GHOST":
		return "came back as %s" % [back]
	if back[Names.KEY] != "Ace b":
		return "the name was not cleaned: %s" % back[Names.KEY]
	var moved := Career.new(back[Career.KEY]).summary()
	if moved["kills"] != 30 or moved["weapons"][0]["kills"] != 30 or moved["modes"].size() != 1:
		return "the record became %s" % [moved]
	for wrong: String in ["", "IY1-", code.left(-1), code.replace(code[30], "~"), code + "A",
			code.replace("IY1-", "IY2-")]:
		if not SaveCode.decode(wrong).is_empty():
			return "a wrong code was accepted: %s" % wrong.left(30)
	return ""


func test_a_save_code_from_a_stranger_is_checked() -> String:
	var data := {Progression.XP_KEY: -50, "audio/master": 0.0, Career.KEY: {
		"totals": {"kills": "many", 4: 4, "wins": 7}, "modes": [1, 2],
		"weapons": {0: [1, 2], 1: [5, 1, 20, -9]}, "challenges": {"daily": 3}}}
	var back := SaveCode.decode(SaveCode.encode(data))
	if back.has("audio/master") or back[Progression.XP_KEY] != 0:
		return "accepted %s" % [back]
	var career: Dictionary = back[Career.KEY]
	if career["totals"] != {"wins": 7} or career["modes"] != {} \
			or career["weapons"] != {1: [5, 1, 20, 0]}:
		return "the record was not checked: %s" % [career]
	Career.new(career).summary()
	return ""


func test_locked_parts_are_left_off() -> String:
	var build := Attachments.build_code(1, 1, 1)
	if Progression.allowed_build(build, 1) != 0:
		return "a new player should have no parts"
	var level := Progression.part_level(1, 1)
	if Attachments.parts(Progression.allowed_build(build, level)) != [1, 1, 0, 0, 0]:
		return "at level %d the red dot and the suppressor should stay" % level
	if Progression.allowed_build(build, Progression.MAX_LEVEL) != build:
		return "everything should be allowed at the top level"
	var heavy := Attachments.build_code(0, 0, 0, 1)
	var unlocks := Progression.unlock_level(Armory.SIDEARMS[1])
	if Progression.allowed_build(heavy, unlocks - 1) != 0 \
			or Progression.allowed_build(heavy, unlocks) != heavy:
		return "the revolver should be carried from level %d on" % unlocks
	return ""


func test_the_next_unlock_is_told() -> String:
	var next := Progression.next_unlock(1, 300)
	if int(next["level"]) != 2 or int(next["xp_left"]) != Progression.FIRST_SPAN - 300:
		return "next unlock is %s" % [next]
	# 무기와 부착물을 다 푼 뒤에도 기다릴 것이 있다.
	var late := Progression.next_unlock(Progression.CORE_LEVEL)
	if late.is_empty() or int(late["xp_left"]) > Progression.LATE_SPAN * 10:
		return "after level %d the next reward is %s" % [Progression.CORE_LEVEL, late]
	if not Progression.next_unlock(Progression.MAX_LEVEL).is_empty():
		return "nothing is left at the top"
	var tracker := XpTracker.new(null, false)
	return "" if tracker.summary().contains("NEXT: ") else "the result line misses the next unlock"


func test_a_match_pays_once_and_short_matches_pay_less() -> String:
	var tracker := XpTracker.new(null, false)
	tracker.on_kill(false)
	tracker.on_kill(true)
	var kills := Progression.KILL_XP * 2 + Progression.HEADSHOT_XP
	if tracker.earned != kills:
		return "two kills (one headshot) gave %d xp" % tracker.earned
	_finish(tracker, "victory", 5.0)
	if tracker.earned != kills + Progression.WIN_XP:
		return "a won match gave %d xp in total" % tracker.earned
	var before := tracker.earned
	_finish(tracker, "defeat", 5.0)
	if tracker.earned != before + Progression.LOSS_XP:
		return "a lost match counted %d xp" % (tracker.earned - before)
	before = tracker.earned
	_finish(tracker, "victory", 0.5)
	if tracker.earned - before > Progression.WIN_XP / 4:
		return "a 30 second match paid %d xp" % (tracker.earned - before)
	return ""


func test_easy_custom_rules_cannot_be_farmed() -> String:
	if RewardPolicy.factor(CustomRules.new()) != 1.0:
		return "a normal match should pay in full"
	var farm := CustomPresets.build({"difficulty": "easy", "damage": 100.0, "ammo": "bottomless",
		"respawn": 0.5, "enemies": 11, "allies": 0})
	if RewardPolicy.factor(farm) > 0.35 or RewardPolicy.counts(farm):
		return "one-shot rules against easy bots pay %.2f" % RewardPolicy.factor(farm)
	if RewardPolicy.factor(CustomPresets.build({"difficulty": "veteran"})) <= 1.0:
		return "veteran bots should pay more"
	var tracker := XpTracker.new(null, false)
	tracker.follow(false, "draw", 0, "tdm", {}, farm)
	for kill in 200:
		tracker.on_kill(true)
	if tracker.earned > RewardPolicy.CAP_PER_MINUTE:
		return "a minute paid %d xp" % tracker.earned
	return "" if tracker.career.totals.is_empty() else "farmed kills should not count"


func test_every_preset_pays_something() -> String:
	for index in CustomPresets.PRESETS.size():
		var amount := RewardPolicy.factor(CustomPresets.rules(index))
		if amount < 0.4 or amount > RewardPolicy.HIGHEST:
			return "%s pays %.2f" % [CustomPresets.PRESETS[index][0], amount]
	return ""


func test_challenges_are_the_same_all_day_and_change_at_midnight() -> String:
	var first := {}
	var second := {}
	Challenges.refresh(first, 20000, 30)
	Challenges.refresh(second, 20000, 30)
	if first != second or Challenges.rows(first).size() != 3 \
			or Challenges.rows(first, true).size() != 3:
		return "the day should have the same three challenges: %s" % [first]
	Challenges.count(first, "kills", 1000)
	if Challenges.refresh(first, 20000, 30):
		return "progress should survive the day"
	var seen := {}
	for day in range(20000, 20030):
		Challenges.refresh(first, day, 1)
		for row: Dictionary in Challenges.rows(first):
			seen[row["id"]] = true
	if seen.size() < 10:
		return "a month brings only %d kinds" % seen.size()
	if seen.has("d_sniper"):
		return "a level 1 player cannot use the sniper rifle yet"
	return ""


func test_a_finished_challenge_pays_once() -> String:
	var tracker := XpTracker.new(null, false)
	tracker.career.challenges = {"day": 0, "week": 0, "daily": {"d_heads": 0}, "weekly": {}}
	for kill in 12:
		tracker.on_kill(true)
	var kills := 12 * (Progression.KILL_XP + Progression.HEADSHOT_XP)
	if tracker.earned != kills + 600:
		return "expected one challenge reward, earned %d for %d" % [tracker.earned, kills]
	var row: Dictionary = Challenges.rows(tracker.career.challenges)[0]
	if not row["done"] or row["have"] != 6:
		return "the challenge should read done: %s" % [row]
	if tracker.report()["challenges"].size() != 1:
		return "the result screen should list the challenge"
	return ""


func test_weapons_level_up_and_open_camos() -> String:
	var career := Career.new()
	var levels := 0
	var camos: Array = []
	for kill in 40:
		var up := career.weapon_kill(1, kill % 4 == 0, 12)
		if not up.is_empty():
			levels += 1
			camos.append_array(up[2])
	if career.weapon_level(1) != levels + 1 or camos.is_empty():
		return "level %d after %d level-ups, camos %s" % [career.weapon_level(1), levels, camos]
	if camos != WeaponMastery.unlocked_camos(career.weapon_level(1)):
		return "camos opened %s" % [camos]
	if WeaponMastery.unlocked_camos(WeaponMastery.MAX_LEVEL).size() != WeaponMastery.CAMOS.size():
		return "some camos can never be reached"
	return ""


func test_career_keeps_records_through_a_save() -> String:
	var tracker := XpTracker.new(null, false)
	var rules := CustomRules.new()
	tracker.follow(false, "draw", 0, "ffa", {}, rules)
	for kill in 4:
		tracker.on_kill(false)
		tracker.on_kill_detail([1, "gun", 2, 100, 35, false, 0])
	tracker.follow(false, "draw", 1, "ffa", {}, rules)
	tracker.on_kill(false)
	tracker.on_kill_detail([1, "melee", 0, 100, 1, false, 0])
	tracker.played = 240.0
	tracker.follow(true, "victory", 1, "ffa", {}, rules)
	var back := Career.new(tracker.career.to_data())
	var shown := back.summary()
	if shown["best_streak"] != 4 or shown["best_kills"] != 5 or shown["kills"] != 5:
		return "records are %s" % [shown]
	if shown["favorite"] != 2 or shown["longest_kill"] != 35 or shown["kd"] != 5.0:
		return "the shotgun should be the favourite: %s" % [shown]
	if shown["modes"][0]["mode"] != "ffa" or shown["modes"][0]["wins"] != 1:
		return "wins per mode are %s" % [shown["modes"]]
	return "" if int(back.totals["solo_wins"]) == 1 else "the solo win was not counted"


func test_the_best_survival_wave_is_kept() -> String:
	var tracker := XpTracker.new(null, false)
	var rules := CustomPresets.rules(2)
	for wave: int in [1, 2, 3]:
		tracker.follow(false, "draw", 0, "surv", {"wave": [wave, 0.0, 3, false, "X"]}, rules)
	tracker.follow(true, "defeat", 0, "surv", {"wave": [3, 0.0, 3, false, "X"]}, rules)
	if int(tracker.career.best["best_wave"]) != 2 or int(tracker.career.totals["waves"]) != 2:
		return "two waves cleared, kept %s" % [tracker.career.best]
	return ""


func test_every_camo_has_a_pattern_and_can_be_worn() -> String:
	for camo: String in WeaponMastery.CAMOS:
		var look: Array = WeaponMastery.CAMOS[camo]
		if GunLook.PATTERNS.find(look[2]) < 1:
			return "%s uses the unknown pattern %s" % [camo, look[2]]
	WeaponMastery.choose_camo(0, "gold")
	var early := WeaponMastery.camo_of(0, 24)
	var late := WeaponMastery.camo_of(0, 25)
	WeaponMastery.choose_camo(0, WeaponMastery.PLAIN)
	if early != WeaponMastery.PLAIN or late != "gold":
		return "gold needs weapon level 25: %s at 24, %s at 25" % [early, late]
	return ""


## 장식은 레벨이 되어야 달 수 있고, 저마다 다른 모양이며, 총마다 매달 자리가 있다.
func test_charms_can_be_worn_once_unlocked() -> String:
	var saved: Variant = Settings.read(Charm.KEY, Charm.NONE)
	Charm.choose("skull")
	var early := Charm.chosen(23)
	var worn := Charm.chosen(24)
	Charm.choose("no such charm")
	var wrong := Charm.chosen(Progression.MAX_LEVEL)
	Settings.write(Charm.KEY, saved)
	if early != Charm.NONE or worn != "skull" or wrong != Charm.NONE:
		return "chosen charm: early '%s', unlocked '%s', unknown '%s'" % [early, worn, wrong]
	var shapes := {}
	for id: String in Progression.CHARMS:
		var mesh := Charm.mesh_of(id)
		var box := mesh.get_aabb()
		if mesh.get_surface_count() != 1 or box.size.y < 0.03 or box.size.y > 0.08:
			return "%s: %d surfaces, %.3f m tall" % [id, mesh.get_surface_count(), box.size.y]
		shapes[box.size.snappedf(0.0001)] = id
	if shapes.size() != Progression.CHARMS.size():
		return "some charms look the same: %s" % [shapes.values()]
	for gun: int in Armory.PRIMARIES + Armory.SIDEARMS:
		if not Charm.ANCHORS.has(gun):
			return "weapon %d has nowhere to hang a charm" % gun
	return ""
