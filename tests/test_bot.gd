extends "res://tests/bot_bench.gd"
## 전투 봇: 사람이 느끼는 버릇(반응, 조준, 기억, 숨기, 받은 일)이 맞는지.

const BotSkill := preload("res://game/bots/bot_skill.gd")
const BotOrders := preload("res://game/bots/bot_orders.gd")
const CoverMap := preload("res://game/bots/cover_map.gd")


func test_bot_waits_for_reaction_time_then_fires() -> String:
	for level: String in ["easy", "veteran"]:
		var bot := CombatBot.new(5)
		bot.set_difficulty(level)
		var view := _view(RIFLE, Vector3(0.0, 0.0, -10.0))
		var first := -1.0
		for tick in 240:
			if _step(bot, view).has(InputCmd.FIRE):
				first = tick * TICK
				break
		if first < 0.0:
			return "%s bot never fired at an enemy 10 m ahead" % level
		if first < bot.skill.reaction * 0.85 or first > bot.skill.reaction + 1.2:
			return "%s bot fired after %.2f s, its reaction time is %.2f s" % [
				level, first, bot.skill.reaction]
	return ""


func test_bot_turn_rate_is_limited() -> String:
	var bot := CombatBot.new(5)
	# 가까운 적은 등 뒤에 있어도 안다. 돌아서는 데 걸리는 시간이 사람만큼은 되어야 한다.
	var view := _view(RIFLE, Vector3(0.0, 0.0, 6.0))
	var last := 0.0
	for tick in 60:
		var cmd := _step(bot, view)
		var turned := absf(angle_difference(last, cmd.yaw)) / TICK
		if turned > bot.skill.turn + 0.01:
			return "bot turned at %.1f rad/s, limit %.1f" % [turned, bot.skill.turn]
		if tick < 12 and cmd.has(InputCmd.FIRE):
			return "bot fired while still facing away"
		last = cmd.yaw
	return ""


## 시선이 목표를 지나쳤다가 돌아오고(사람의 손), 시간이 지나면 몸 위에 자리 잡는다.
func test_bot_aim_overshoots_then_settles() -> String:
	var overshot := 0
	for number in 8:
		var bot := CombatBot.new(100 + number)
		var enemy := Vector3(9.0, 0.0, -9.0)
		var view := _view(RIFLE, enemy)
		var wanted := atan2(-enemy.x, -enemy.z)
		var late := 0.0
		var beyond := false
		for tick in 240:
			var cmd := _step(bot, view)
			view.velocity = Vector3.ZERO
			var off := angle_difference(wanted, cmd.yaw)
			beyond = beyond or off < -0.02
			if tick >= 180:
				late = maxf(late, absf(off))
		overshot += int(beyond)
		if late > 0.12:
			return "seed %d is still %.2f rad off after 3 s" % [number, late]
	if overshot < 3:
		return "only %d of 8 flicks went past the target; that looks like an aimbot" % overshot
	return ""


## 어려울수록 실제로 더 많이 맞힌다: 좌우로 뛰는 적을 겨눈 시간.
func test_harder_bots_track_better() -> String:
	var seconds := {}
	for level: String in BotSkill.LEVELS:
		var on := 0
		for number in 4:
			var bot := CombatBot.new(20 + number)
			bot.set_difficulty(level)
			var view := _view(RIFLE, Vector3(0.0, 0.0, -15.0))
			for tick in 360:
				var side := 1.0 if int(tick * TICK / 0.7) % 2 == 0 else -1.0
				view.enemies[0][2] = Vector3(side * 4.0, 0.0, 0.0)
				view.enemies[0][1] += view.enemies[0][2] * TICK
				_step(bot, view)
				on += int(bot.aim.off_target < 0.025)
		seconds[level] = on * TICK / 4.0
	var order := [seconds["easy"], seconds["normal"], seconds["hard"], seconds["veteran"]]
	for index in 3:
		if order[index + 1] <= order[index]:
			return "seconds on a strafing target should grow with difficulty: %s" % seconds
	if order[1] > 3.6:
		return "a normal bot stays on a strafing target %.1f of 6 s: not beatable" % order[1]
	return ""


func test_bot_remembers_an_enemy_that_stepped_behind_a_wall() -> String:
	var bot := CombatBot.new(4)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -12.0))
	for tick in 60:
		_step(bot, view)
	view.enemies.clear()
	var toward := 0
	for tick in 90:
		var cmd := _step(bot, view)
		toward += int(absf(cmd.yaw) < 0.35)
	if bot.mode != CombatBot.Mode.HUNT:
		return "1.5 s after losing sight the bot should still look for the enemy, mode %d" % bot.mode
	if toward < 80:
		return "the bot looked away from where the enemy went (%d of 90 ticks)" % toward
	return ""


func test_bot_does_not_shoot_a_protected_player() -> String:
	var bot := CombatBot.new(4)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -10.0))
	view.enemies[0][6] = true
	for tick in 180:
		if _step(bot, view).has(InputCmd.FIRE):
			return "fired at a player under spawn protection"
	view.enemies[0][6] = false
	for tick in 180:
		if _step(bot, view).has(InputCmd.FIRE):
			return ""
	return "never fired after the protection ended"


func test_respawn_clears_what_the_bot_knew() -> String:
	var bot := CombatBot.new(4)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -10.0))
	for tick in 90:
		_step(bot, view)
	view.enemies.clear()
	bot.respawned(PI / 2.0)
	var cmd := _step(bot, view)
	if bot.target != 0 or bot.mode != CombatBot.Mode.ORDER or cmd.has(InputCmd.FIRE):
		return "after a respawn the bot still fights its old enemy (mode %d)" % bot.mode
	if absf(angle_difference(cmd.yaw, PI / 2.0)) > 0.1:
		return "the view should start where the spawn faces, yaw %.2f" % cmd.yaw
	return ""


## 뒤에서 맞거나 가까이서 총소리가 나면 그쪽을 본다. 멀리서 난 소리에는 반응하지 않는다.
func test_bot_turns_to_damage_and_gunfire() -> String:
	var hurt := CombatBot.new(6)
	var view := _view(RIFLE)
	view.hurt_from = Vector3(0.0, 0.0, 18.0)
	view.hurt_by = ENEMY
	_step(hurt, view)
	view.hurt_from = Vector3.INF
	var cmd: InputCmd
	for tick in 75:
		cmd = _step(hurt, view)
	if absf(angle_difference(cmd.yaw, PI)) > 0.5:
		return "shot in the back, but after 1.2 s the bot faces %.2f" % cmd.yaw
	var seen := {}
	for distance: float in [14.0, 80.0]:
		var bot := CombatBot.new(8)
		bot.skill.hearing = 1.0
		view = _view(RIFLE)
		view.noises = [[Vector3(distance, 0.0, 0.0), 46.0]]
		_step(bot, view)
		view.noises = []
		for tick in 45:
			cmd = _step(bot, view)
		seen[distance] = absf(angle_difference(cmd.yaw, -PI / 2.0)) < 0.6
	if not seen[14.0] or seen[80.0]:
		return "gunfire heard at 14 m: %s, at 80 m: %s" % [seen[14.0], seen[80.0]]
	return ""


## 다친 봇은 엄폐물 뒤로 간다(숨을 마음이 있는 봇만).
func test_hurt_bot_runs_to_cover() -> String:
	var bot := CombatBot.new(6)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -20.0))
	view.cover = CoverMap.new()
	# 왼쪽 5 m에, 적 쪽(-z)이 가려진 자리 하나.
	view.cover.spots = [[Vector3(-5.0, 0.0, 0.0), 1, 1]]
	view.sees = func(from: Vector3, to: Vector3) -> bool: return from.x > -3.0 and to.x > -3.0 \
		or absf(from.z - to.z) < 3.0
	bot.skill.cover = 1.0
	for tick in 40:
		_step(bot, view)
	view.health = 0.2
	var cmd: InputCmd
	for tick in 60:
		cmd = _step(bot, view)
	if bot.mode != CombatBot.Mode.COVER:
		return "20%% health in the open, but the bot is in mode %d" % bot.mode
	var way := Vector3(cmd.move.x, 0.0, cmd.move.y).rotated(Vector3.UP, cmd.yaw)
	if way.x > -0.6:
		return "the bot should run left to its cover, went %s" % way
	view.feet = Vector3(-5.0, 0.0, 0.0)
	view.health = 1.0
	view.enemies.clear()
	for tick in 60:
		_step(bot, view)
	return "" if bot.mode != CombatBot.Mode.COVER else "healed, but still hiding"


## 감염자는 숨지 않는다. 쓰러져도 다시 나오고, 숨어 있는 동안에는 아무도 감염되지 않는다.
func test_an_infected_bot_does_not_hide() -> String:
	var bot := CombatBot.new(6)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -20.0))
	view.cover = CoverMap.new()
	view.cover.spots = [[Vector3(-5.0, 0.0, 0.0), 1, 1]]
	view.fearless = true
	bot.skill.cover = 1.0
	view.health = 0.2
	for tick in 90:
		_step(bot, view)
		if bot.mode == CombatBot.Mode.COVER:
			return "an infected bot should keep coming"
	return ""


## 몰려가는 저격수는 자리를 잡았다가도 다시 민다(눌러앉으면 생존의 물결이 끝나지 않는다).
func test_a_sniper_in_a_wave_does_not_perch_forever() -> String:
	var perched := 0
	var turn := int(BotOrders.PERCH_TURN)
	for second in turn:
		perched += int(BotOrders._perches(1003, 100.0 + second))
	var wanted := int(BotOrders.PERCH_TIME)
	return "" if absi(perched - wanted) <= 1 else "perched %d of %d s" % [perched, turn]


func test_bot_runs_from_a_grenade() -> String:
	var bot := CombatBot.new(6)
	bot.skill.dodge = 1.0
	var view := _view(RIFLE)
	view.dangers = [Vector3(0.0, 0.0, -2.0)]
	var cmd: InputCmd
	for tick in 20:
		cmd = _step(bot, view)
	var way := Vector3(cmd.move.x, 0.0, cmd.move.y).rotated(Vector3.UP, cmd.yaw)
	return "" if way.z > 0.7 else "a grenade 2 m ahead, but the bot moves %s" % way


func test_bot_walks_to_its_order_and_holds_there() -> String:
	var bot := CombatBot.new(3)
	var view := _view(RIFLE)
	view.order = BotView.Order.HOLD
	view.spot = Vector3(-20.0, 0.0, 0.0)
	view.leash = 6.0
	bot.take_order()
	view.velocity = Vector3(-5.0, 0.0, 0.0)
	var cmd: InputCmd
	for tick in 120:
		cmd = _step(bot, view)
	# 목표가 왼쪽(-x)이므로 yaw는 +90도 쪽으로 돌아야 한다.
	if cmd.move.y > -0.5 or absf(angle_difference(cmd.yaw, PI / 2.0)) > 0.15:
		return "bot should run left, move %s yaw %.2f" % [cmd.move, cmd.yaw]
	view.feet = Vector3(-20.0, 0.0, 0.0)
	view.velocity = Vector3.ZERO
	for tick in 120:
		cmd = _step(bot, view)
	return "" if cmd.move.length() < 0.3 else "bot should stay on its post, move %s" % cmd.move


func test_bot_returns_to_its_post_while_fighting() -> String:
	var bot := CombatBot.new(4)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -12.0))
	view.order = BotView.Order.HOLD
	view.spot = Vector3(-6.0, 0.0, 0.0)
	view.leash = 3.0
	# 적은 정면(-z)에 있고 지킬 자리는 왼쪽(-x)에 있다. 적을 보면서 왼쪽으로 움직여야 한다.
	var left := 0.0
	var cmd: InputCmd
	for tick in 90:
		view.velocity = Vector3(-4.0, 0.0, 0.0)
		cmd = _step(bot, view)
		left -= cmd.move.x
	if left / 90.0 < 0.6 or absf(cmd.yaw) > 0.3:
		return "bot should strafe left facing the enemy, left %.2f yaw %.2f" % [left / 90.0, cmd.yaw]
	return ""


func test_stuck_bot_jumps_then_gives_up() -> String:
	var bot := CombatBot.new(3)
	var view := _view(RIFLE)
	view.spot = Vector3(0.0, 0.0, -30.0)
	bot.take_order()
	var jumped := false
	for tick in 150:
		# 속력 0: 벽에 막힌 상황.
		jumped = _step(bot, view).has(InputCmd.JUMP) or jumped
	if not jumped:
		return "bot blocked by a wall never tried to jump"
	return "" if bot.done else "bot blocked for 2.5 s should ask for something else to do"


func test_same_seed_gives_same_decisions() -> String:
	var first := CombatBot.new(77)
	var second := CombatBot.new(77)
	var view := _view(RIFLE, Vector3(5.0, 0.0, -12.0))
	var twin := _view(RIFLE, Vector3(5.0, 0.0, -12.0))
	for tick in 120:
		if _step(first, view).to_array() != _step(second, twin).to_array():
			return "bots with the same seed diverged at tick %d" % tick
	return ""
