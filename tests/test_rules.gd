extends RefCounted

const Vitals := preload("res://game/match/vitals.gd")
const AimAssist := preload("res://game/player/aim_assist.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Authority := preload("res://game/net/authority.gd")
const Names := preload("res://game/core/names.gd")
const MatchView := preload("res://game/net/match_view.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const People := preload("res://tests/people.gd")
const EYE := Vector3(0.0, 1.6, 0.0)


func test_health_waits_then_regenerates_to_full() -> String:
	if Vitals.regenerate(40.0, 100.0, Vitals.REGEN_DELAY - 0.1, 1.0) != 40.0:
		return "health regenerated before the delay passed"
	var after: float = Vitals.regenerate(40.0, 100.0, Vitals.REGEN_DELAY + 0.1, 1.0)
	if absf(after - (40.0 + Vitals.REGEN_RATE)) > 0.001:
		return "one second of regeneration gave %f" % after
	if Vitals.regenerate(95.0, 100.0, 60.0, 1.0) != 100.0:
		return "regeneration should stop at full health"
	if Vitals.regenerate(0.0, 100.0, 60.0, 1.0) != 0.0:
		return "dead players should not regenerate"
	return ""


func test_aim_assist_ignores_distant_and_off_screen_targets() -> String:
	var behind: Array = AimAssist.evaluate(EYE, 0.0, 0.0, [Vector3(0.0, 1.6, 20.0)])
	var far: Array = AimAssist.evaluate(EYE, 0.0, 0.0, [Vector3(0.0, 1.6, -200.0)])
	var none: Array = AimAssist.evaluate(EYE, 0.0, 0.0, [])
	for result: Array in [behind, far, none]:
		if result != [1.0, 0.0, 0.0]:
			return "assist should be off, got %s" % [result]
	return ""


func test_aim_assist_slows_and_pulls_toward_a_near_miss() -> String:
	# 적이 정면에서 오른쪽으로 약 3도 벗어나 있다.
	var target := Vector3(1.0, 1.6, -20.0)
	var result: Array = AimAssist.evaluate(EYE, 0.0, 0.0, [target])
	if float(result[0]) >= 1.0 or float(result[0]) < AimAssist.SLOWDOWN:
		return "look speed factor %f should be between the slowdown and 1" % float(result[0])
	# 오른쪽은 yaw가 줄어드는 방향이다.
	if float(result[1]) >= 0.0:
		return "assist should pull the view right (negative yaw), got %f" % float(result[1])
	if absf(float(result[1])) > AimAssist.PULL_SPEED:
		return "pull %f exceeds the maximum" % float(result[1])
	return ""


func test_aim_assist_stops_pulling_when_on_target() -> String:
	var result: Array = AimAssist.evaluate(EYE, 0.0, 0.0, [Vector3(0.0, 1.6, -20.0)])
	if float(result[1]) != 0.0 or float(result[2]) != 0.0:
		return "assist kept pulling while already on target: %s" % [result]
	if absf(float(result[0]) - AimAssist.SLOWDOWN) > 0.001:
		return "look speed should be fully slowed on target, got %f" % float(result[0])
	return ""


func test_aim_assist_converges_without_overshooting() -> String:
	var target := Vector3(1.5, 1.6, -20.0)
	var yaw := 0.0
	var wanted := atan2(-target.x, 20.0)
	for tick in 180:
		var result: Array = AimAssist.evaluate(EYE, yaw, 0.0, [target])
		yaw += float(result[1]) / 60.0
		if yaw < wanted - 0.001:
			return "assist overshot the target at tick %d" % tick
	if absf(yaw - wanted) > AimAssist.INNER + 0.002:
		return "after 3 s the view is still %f rad off" % absf(yaw - wanted)
	return ""


func test_grenade_damage_falls_off_to_zero_at_the_radius() -> String:
	if Grenades.damage_at(0.0) != Grenades.MAX_DAMAGE:
		return "a grenade at point blank should deal full damage"
	if Grenades.damage_at(Grenades.RADIUS) != 0.0 or Grenades.damage_at(Grenades.RADIUS + 5.0) != 0.0:
		return "no damage at or beyond the radius"
	var previous := Grenades.MAX_DAMAGE
	for step in range(1, 14):
		var amount := Grenades.damage_at(step * 0.5)
		if amount > previous:
			return "damage went up with distance at %.1f m" % (step * 0.5)
		previous = amount
	# 발 옆 3.3 m까지는 한 번에 쓰러지고(가슴 높이 1.1 m), 5 m면 살아남는다.
	if Grenades.damage_at(Vector2(3.2, 1.1).length()) < 100.0 \
			or Grenades.damage_at(Vector2(5.0, 1.1).length()) >= 60.0:
		return "a frag kills too close or too far"
	if Grenades.damage_at(3.0) < 60.0 or Grenades.damage_at(3.0) >= 100.0 + 20.0:
		return "damage at 3 m is %f" % Grenades.damage_at(3.0)
	return ""


func test_grenade_button_survives_the_network_format() -> String:
	var cmd := InputCmd.new()
	cmd.buttons = InputCmd.GRENADE | InputCmd.FIRE
	var back: InputCmd = InputCmd.from_array(cmd.to_array())
	if back == null or not back.has(InputCmd.GRENADE) or not back.has(InputCmd.FIRE):
		return "the grenade button was lost in to_array / from_array"
	return ""


func test_loadout_is_a_primary_and_the_pistol() -> String:
	for id: int in Armory.PRIMARIES:
		var weapons: Array = Armory.loadout(id)
		if weapons != [Armory.WEAPONS[id], Armory.WEAPONS[Armory.SIDEARM]]:
			return "loadout for %d is %s" % [id, weapons]
	# 커스텀 게임(건 게임, 권총만, 칼만)에서는 권총이나 칼 하나만 든다.
	for id: int in [Armory.SIDEARM, Armory.KNIFE]:
		if Armory.loadout(id) != [Armory.WEAPONS[id]] or Armory.valid_primary(id) == id:
			return "weapon %d should be carried alone and never be a normal primary" % id
	# 설정이나 네트워크에서 온 엉뚱한 번호(범위 밖)는 기본 주무기가 된다.
	for wrong: int in [-1, 99]:
		if Armory.loadout(wrong)[0] != Armory.WEAPONS[Armory.DEFAULT_PRIMARY]:
			return "invalid primary %d was accepted" % wrong
	for id in Armory.WEAPONS.size():
		if Armory.id_of(Armory.WEAPONS[id]) != id or Armory.ICONS[id] == null:
			return "weapon %d has no id or icon" % id
		for value: float in Armory.stats(id):
			if value <= 0.0 or value > 1.0:
				return "stat %f of weapon %d is outside 0..1" % [value, id]
	return ""


func test_primary_swaps_now_only_right_after_spawning() -> String:
	var player := FakePlayer.new()
	var entry := People.make({"player": player, "swap_left": 2.0, "primary": 0})
	if not Authority.choose_primary(entry, 3) or player.primary != 3:
		return "a fresh spawn should switch weapons at once"
	entry.swap_left = 0.0
	if Authority.choose_primary(entry, 1) or player.primary != 3 or entry.primary != 1:
		return "after the swap window the choice should wait for the next spawn"
	player.alive = false
	entry.swap_left = 2.0
	if Authority.choose_primary(entry, 2) or player.primary != 3:
		return "a dead player should not switch until he respawns"
	return ""


## choose_primary가 쓰는 부분만 흉내 낸 플레이어.
class FakePlayer:
	var alive := true
	var primary := 0

	func set_primary(id: int) -> void:
		primary = id


func test_names_are_cleaned() -> String:
	if Names.sanitize("  Ace   of <b>Spades</b>!!  ") != "Ace of bSpadesb":
		return "sanitize gave '%s'" % Names.sanitize("  Ace   of <b>Spades</b>!!  ")
	if Names.sanitize("한글이름") != "" or Names.sanitize("   ") != "":
		return "names without allowed letters should become empty"
	if Names.sanitize("x".repeat(40)).length() != Names.MAX_LENGTH:
		return "long names are not cut"
	return ""


func test_server_renames_keep_names_unique() -> String:
	var peers := People.crowd({1: {"name": "Viper"}, 2: {"name": "P-2"}})
	if not Names.rename(peers, 2, "Viper") or peers[2].name != "Viper2":
		return "a taken name was not made unique: %s" % peers[2].name
	if Names.rename(peers, 2, "###") or peers[2].name != "Viper2":
		return "an empty name should be refused"
	if Names.rename(peers, 9, "Ghost"):
		return "renaming someone who is not there should fail"
	return ""


## 판 상태 줄: [내 팀, 파랑 점수, 빨강 점수, 남은 시간, 끝남, 킬, 데스, 살아 있음].
func _status(blue: int, red: int, left: float, over: bool) -> Array:
	return [0, blue, red, left, over, 0, 0, true]


func test_announcer_follows_the_match() -> String:
	var view := MatchView.new()
	var voice := Announcer.new()
	view.announcer = voice
	view.show_match(null, _status(0, 0, 599.0, false))
	view.show_match(null, _status(3, 1, 200.0, false))
	view.show_match(null, _status(20, 12, 61.0, false))
	view.show_match(null, _status(21, 12, 59.5, false))
	view.show_match(null, _status(30, 12, 0.0, true))
	view.show_match(null, _status(30, 12, 0.0, true))
	view.show_match(null, _status(0, 0, 600.0, false))
	var heard := voice.pending()
	voice.free()
	if heard != ["start", "one_minute", "victory", "start"]:
		return "the announcer queued %s" % [heard]
	return ""


func test_announcer_reports_zone_changes_but_not_resets() -> String:
	var view := MatchView.new()
	var voice := Announcer.new()
	view.announcer = voice
	view.own_team = 0
	view.show_match(null, _status(0, 0, 250.0, false))
	view._announce_zones([[-1, 0.0, -1], [-1, 0.0, -1], [-1, 0.0, -1]])
	view._announce_zones([[0, 0.0, -1], [-1, 0.0, -1], [-1, 0.0, -1]])
	view._announce_zones([[1, 0.0, -1], [-1, 0.0, -1], [1, 0.0, -1]])
	# 판이 끝나 거점이 초기화되는 동안에는 말하지 않는다.
	view.show_match(null, _status(100, 150, 0.0, true))
	view._announce_zones([[-1, 0.0, -1], [-1, 0.0, -1], [-1, 0.0, -1]])
	var heard := voice.pending()
	var flagged := voice.domination
	voice.free()
	if heard != ["zone_taken", "zone_lost", "defeat"]:
		return "zone announcements were %s" % [heard]
	if not flagged:
		return "seeing zones should switch the start line to domination"
	return ""


func test_each_mode_has_its_score_limit() -> String:
	var limits := [MatchRules.score_limit_for("tdm"), MatchRules.score_limit_for("dom"),
		MatchRules.score_limit_for("kc"), MatchRules.score_limit_for("hp")]
	if limits != [45, 200, 20, 100]:
		return "score limits for six players are %s" % [limits]
	# 킬로 이기는 방식은 사람이 많을수록 목표가 높다.
	if MatchRules.score_limit_for("tdm", 12) != 75 or MatchRules.score_limit_for("tdm", 2) != 20:
		return "the kill limit should follow the player count"
	return ""
