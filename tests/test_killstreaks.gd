extends RefCounted
## 킬스트릭: 연속 킬로 얻고, 죽어도 남고, 쓰면 팀 효과가 30초 돈다.

const Killstreaks := preload("res://game/match/killstreaks.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")


class FakePlayer:
	extends RefCounted
	var alive := true
	var streak_request := 0


static func _entry(team: int, kind := "local") -> Dictionary:
	return {"team": team, "kind": kind, "player": FakePlayer.new()}


func test_three_kills_earn_a_uav_and_four_a_counter_uav() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0)
	var them := _entry(1)
	for kill in 2:
		streaks.on_kill(me, them)
	if not Killstreaks.ready_list(me).is_empty():
		return "two kills should earn nothing"
	streaks.on_kill(me, them)
	if Killstreaks.ready_list(me) != ["uav"]:
		return "third kill should earn a UAV, got %s" % [Killstreaks.ready_list(me)]
	streaks.on_kill(me, them)
	if Killstreaks.ready_list(me) != ["uav", "counter_uav"]:
		return "fourth kill should add a counter-UAV, got %s" % [Killstreaks.ready_list(me)]
	if streaks.status_for(me).slice(0, 2) != [4, 3]:
		return "status should show 4 kills and both ready: %s" % [streaks.status_for(me)]
	return ""


func test_dying_resets_the_count_but_keeps_earned_streaks() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0)
	var them := _entry(1)
	for kill in 3:
		streaks.on_kill(me, them)
	streaks.on_kill(them, me)
	if int(me["streak"]) != 0:
		return "death should reset the kill count"
	if Killstreaks.ready_list(me) != ["uav"]:
		return "the earned UAV should survive death"
	streaks.on_kill({}, them)
	if int(them["streak"]) != 0:
		return "a suicide should still reset the victim"
	return ""


func test_using_a_uav_lights_up_my_team_for_thirty_seconds() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0)
	var them := _entry(1)
	var peers := {1: me, 2: them}
	if streaks.use(me, "uav"):
		return "a streak that was not earned should not fire"
	for kill in 3:
		streaks.on_kill(me, them)
	(me["player"] as FakePlayer).streak_request = 1
	streaks.tick(peers, 0.5)
	if (me["player"] as FakePlayer).streak_request != 0:
		return "the request should be consumed"
	var mine := streaks.status_for(me)
	var theirs := streaks.status_for(them)
	if float(mine[2]) != Killstreaks.DURATION or float(theirs[3]) != Killstreaks.DURATION:
		return "UAV should run for my team and show as enemy UAV for theirs: %s %s" % [mine, theirs]
	if not Killstreaks.ready_list(me).is_empty():
		return "using the UAV should spend it"
	streaks.tick(peers, Killstreaks.DURATION)
	if float(streaks.status_for(me)[2]) != 0.0:
		return "UAV should run out"
	return ""


func test_counter_uav_jams_only_the_enemy() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(1)
	var them := _entry(0)
	for kill in 4:
		streaks.on_kill(me, them)
	streaks.use(me, "counter_uav")
	if float(streaks.status_for(them)[4]) <= 0.0:
		return "enemy minimap should be jammed"
	if float(streaks.status_for(me)[4]) > 0.0 or float(streaks.status_for(me)[5]) <= 0.0:
		return "my own minimap must stay clear and show the enemy jammed"
	return ""


func test_bots_use_streaks_as_soon_as_they_earn_them() -> String:
	var streaks := Killstreaks.new()
	var bot := _entry(1, "bot")
	var victim := _entry(0)
	for kill in 3:
		streaks.on_kill(bot, victim)
	if float(streaks.status_for(victim)[3]) <= 0.0:
		return "a bot UAV should be up right away"
	streaks.reset({1: bot, 2: victim})
	if float(streaks.status_for(victim)[3]) != 0.0 or int(bot["streak"]) != 0:
		return "a new match should clear streaks"
	return ""


func test_streak_buttons_survive_the_network() -> String:
	var cmd := InputCmd.new()
	cmd.buttons = InputCmd.STREAK_1 | InputCmd.STREAK_2 | InputCmd.FIRE
	var back := InputCmd.from_array(cmd.to_array())
	if back == null or back.buttons != cmd.buttons:
		return "streak buttons were dropped"
	return ""
