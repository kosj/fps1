extends RefCounted
## 킬스트릭: 연속 킬로 얻고, 죽어도 남고, 쓰면 팀 효과가 30초 돈다.

const BotMemory := preload("res://game/bots/bot_memory.gd")
const BotSkill := preload("res://game/bots/bot_skill.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakePlayer:
	extends RefCounted
	var alive := true
	var streak_request := 0


static func _entry(team: int, kind := "local") -> Participant:
	return People.make({"team": team, "kind": kind, "player": FakePlayer.new()})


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
	if me.streak != 0:
		return "death should reset the kill count"
	if Killstreaks.ready_list(me) != ["uav"]:
		return "the earned UAV should survive death"
	streaks.on_kill(null, them)
	if them.streak != 0:
		return "a suicide should still reset the victim"
	return ""


func test_using_a_uav_lights_up_my_team_for_thirty_seconds() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0)
	var them := _entry(1)
	var peers := People.crowd({1: me, 2: them})
	if streaks.use(me, "uav"):
		return "a streak that was not earned should not fire"
	for kill in 3:
		streaks.on_kill(me, them)
	(me.player as FakePlayer).streak_request = 1
	streaks.tick(peers, 0.5)
	if (me.player as FakePlayer).streak_request != 0:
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
	streaks.tick(People.crowd({1: bot, 2: victim}), 0.0)
	if float(streaks.status_for(victim)[3]) <= 0.0:
		return "a bot UAV should be up right away"
	streaks.reset(People.crowd({1: bot, 2: victim}))
	if float(streaks.status_for(victim)[3]) != 0.0 or bot.streak != 0:
		return "a new match should clear streaks"
	return ""


func test_streak_buttons_survive_the_network() -> String:
	var cmd := InputCmd.new()
	cmd.buttons = InputCmd.STREAK_1 | InputCmd.STREAK_2 | InputCmd.FIRE
	var back := InputCmd.from_array(cmd.to_array())
	if back == null or back.buttons != cmd.buttons:
		return "streak buttons were dropped"
	return ""


## 땅은 y=0, x=-50~50 · z=-50~50 안에서만 맞는 가짜 광선.
static func _ground_ray(from: Vector3, direction: Vector3) -> Variant:
	if direction.y >= -0.01:
		return null
	var at := from + direction * (from.y / -direction.y)
	return at if absf(at.x) <= 50.0 and absf(at.z) <= 50.0 else null


func test_airstrike_lines_up_bombs_along_the_aim() -> String:
	var aim := Vector3(0.0, -0.5, -1.0).normalized()
	var points := Killstreaks.strike_points(Vector3(0.0, 10.0, 0.0), aim, aim, _ground_ray)
	if points.size() != Killstreaks.BOMBS:
		return "expected %d bombs, got %d" % [Killstreaks.BOMBS, points.size()]
	var middle: Vector3 = points[2]
	if not middle.is_equal_approx(Vector3(0.0, 0.0, -20.0)):
		return "the middle bomb should land where the aim hits the ground, got %s" % middle
	var first: Vector3 = points[0]
	var last: Vector3 = points[-1]
	if not first.is_equal_approx(Vector3(0.0, 0.0, -10.0)) or not last.is_equal_approx(
			Vector3(0.0, 0.0, -30.0)):
		return "bombs should run along the aim 5 m apart: %s" % [points]
	# 하늘을 조준하면 STRIKE_REACH 앞 땅에 떨어진다.
	var sky := Killstreaks.strike_points(Vector3.ZERO, Vector3.FORWARD, Vector3.FORWARD, _ground_ray)
	if not (sky[2] as Vector3).is_equal_approx(Vector3(0.0, 0.0, -Killstreaks.STRIKE_REACH)):
		return "aiming at the sky should still drop at reach distance, got %s" % sky[2]
	return ""


func test_airstrike_bombs_fall_after_the_delay_one_by_one() -> String:
	var streaks := Killstreaks.new()
	var points := [Vector3(1, 0, 0), Vector3(2, 0, 0), Vector3(3, 0, 0), Vector3(4, 0, 0),
		Vector3(5, 0, 0)]
	streaks.call_strike(7, 1, points)
	var rows: Array = streaks.status_for(_entry(0))[6]
	if rows.size() != 1 or int(rows[0][1]) != 1 or (rows[0][2] as Array).size() != 5:
		return "the strike should be in the status: %s" % [rows]
	var early := streaks.tick({}, Killstreaks.STRIKE_DELAY - 0.1)
	if not early.is_empty():
		return "bombs fell before the delay"
	var first := streaks.tick({}, 0.1)
	if first.size() != 1 or int(first[0][0]) != 7 or first[0][1] != points[0]:
		return "the first bomb should fall on time for its caller: %s" % [first]
	var rest: Array = []
	for step in 10:
		rest.append_array(streaks.tick({}, Killstreaks.BOMB_INTERVAL))
	if rest.size() != 4 or rest[-1][1] != points[-1]:
		return "the other four bombs should follow in order: %s" % [rest]
	streaks.tick({}, 2.0)
	if not streaks.strikes.is_empty():
		return "a finished strike should be cleared"
	return ""


func test_airstrike_needs_a_target_and_spares_the_streak_otherwise() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0)
	for kill in 6:
		streaks.on_kill(me, _entry(1))
	if not Killstreaks.ready_list(me).has("airstrike"):
		return "six kills should earn an airstrike"
	# 세계에 없는 가짜 플레이어는 노릴 곳이 없다: 쓰지 않고 남겨 둔다.
	if streaks.use(me, "airstrike", 1, People.crowd({1: me})):
		return "an airstrike without a target should not fire"
	if not Killstreaks.ready_list(me).has("airstrike") or not streaks.strikes.is_empty():
		return "a failed airstrike should keep the streak"
	return ""


func test_bots_do_not_stack_uavs() -> String:
	var streaks := Killstreaks.new()
	var first := _entry(1, "bot")
	var second := _entry(1, "bot")
	var victim := _entry(0)
	var peers := People.crowd({1: first, 2: second, 3: victim})
	for kill in 3:
		streaks.on_kill(first, victim)
		streaks.on_kill(second, victim)
	streaks.tick(peers, 0.0)
	if not Killstreaks.ready_list(second).has("uav") or Killstreaks.ready_list(first).has("uav"):
		return "the second UAV should wait while the first is up"
	streaks.tick(peers, Killstreaks.DURATION + 0.1)
	return "" if Killstreaks.ready_list(second).is_empty() else "then it should go up"


## 봇의 공습은 방금 본 적에게만 간다. 여럿이 모인 곳을 고른다.
func test_bots_call_strikes_only_on_enemies_they_have_seen() -> String:
	var rng := RandomNumberGenerator.new()
	var skill := BotSkill.new()
	skill.setup("normal")
	var memory := BotMemory.new(rng, skill)
	if memory.strike_spot() != Vector3.INF:
		return "a bot that saw nobody has no target"
	var view := BotView.new()
	view.delta = 0.1
	var pair := Vector3(12.0, 0.0, -14.0)
	view.enemies = [[1, Vector3(-9.0, 0.0, -9.0), Vector3.ZERO, 1.2, true, true, false, false],
		[2, pair, Vector3.ZERO, 1.2, true, true, false, false],
		[3, pair + Vector3(4.0, 0.0, 0.0), Vector3.ZERO, 1.2, true, true, false, false]]
	for step in 20:
		view.now += view.delta
		memory.update(view)
	if memory.strike_spot().distance_to(pair) > 5.0:
		return "the strike should go to the pair, not %s" % memory.strike_spot()
	# 적이 선 거점은 혼자인 적보다 먼저, 모여 있는 적보다는 나중이다.
	memory.zone = Vector3(30.0, 0.0, 0.0)
	if memory.strike_spots().size() != 2 or memory.strike_spots()[1] != memory.zone:
		return "a pair in the open comes before the contested zone: %s" % [memory.strike_spots()]
	memory.forget(3)
	if memory.strike_spots()[0] != memory.zone:
		return "the contested zone comes before a single enemy: %s" % [memory.strike_spots()]
	memory.zone = Vector3.INF
	view.enemies = []
	view.now += BotMemory.STRIKE_MEMORY + 0.5
	memory.update(view)
	return "" if memory.strike_spot() == Vector3.INF else "an old sighting is not a target"


func test_bots_save_counter_uav_for_an_enemy_uav() -> String:
	var streaks := Killstreaks.new()
	var bot := _entry(1, "bot")
	var victim := _entry(0)
	var peers := People.crowd({1: bot, 2: victim})
	for kill in 4:
		streaks.on_kill(bot, victim)
	streaks.tick(peers, 0.0)
	if not Killstreaks.ready_list(bot).has("counter_uav") or float(streaks.jam_left[0]) > 0.0:
		return "a bot should hold its counter-UAV while no enemy UAV is up"
	streaks.uav_left[0] = 10.0
	streaks.tick(peers, 0.0)
	if float(streaks.jam_left[0]) <= 0.0:
		return "a bot should answer an enemy UAV with its counter-UAV"
	return ""
