extends RefCounted
## 수류탄 던지기: 날아가는 거리, 봇이 겨누는 각도, 팔을 젖혔다가 손을 놓는 시간표.

const Grenades := preload("res://game/combat/grenades.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const BotAim := preload("res://game/bots/bot_aim.gd")
const BotArm := preload("res://game/bots/bot_arm.gd")
const BotMemory := preload("res://game/bots/bot_memory.gd")
const BotSkill := preload("res://game/bots/bot_skill.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const TICK := 1.0 / 60.0
## 서서 던질 때 눈과 바닥의 높이 차.
const EYE_DROP := -1.6


func test_throw_carries_far_enough() -> String:
	var level := Grenades.carry(0.0, EYE_DROP)
	if level < 15.5 or level > 19.0:
		return "a level throw should land about 17 m away, not %.1f" % level
	var lobbed := Grenades.carry(deg_to_rad(20.0), EYE_DROP)
	if lobbed < 29.0 or lobbed > 35.0:
		return "a 20 degree throw should land about 32 m away, not %.1f" % lobbed
	var best := 0.0
	for step in 90:
		best = maxf(best, Grenades.carry(deg_to_rad(step), EYE_DROP))
	if best < 35.0 or best > 42.0:
		return "the longest throw should be about 39 m, not %.1f" % best
	if absf(Grenades.carry(Grenades.BEST_PITCH, EYE_DROP) - best) > 0.5:
		return "BEST_PITCH is not the longest throw"
	# 가장 멀리 던져도 땅에 닿은 뒤에 터진다.
	var pitch := Grenades.BEST_PITCH
	var reach := Grenades.HAND_REACH * cos(pitch)
	var flight := (best - reach) / (Grenades.THROW_SPEED * cos(pitch))
	if flight >= Grenades.FUSE - 0.3:
		return "a long throw flies %.2f s but the fuse is %.2f s" % [flight, Grenades.FUSE]
	return ""


func test_launch_pitch_lands_on_the_distance() -> String:
	for distance: float in [9.0, 16.0, 24.0, 31.0]:
		for height: float in [EYE_DROP, -4.0, 1.0]:
			var pitch := Grenades.launch_pitch(distance, height)
			var landed := Grenades.carry(pitch, height)
			if absf(landed - distance) > 0.1:
				return "aiming %.0f m (height %.1f) lands at %.1f m" % [distance, height, landed]
	if Grenades.launch_pitch(80.0, EYE_DROP) != Grenades.BEST_PITCH:
		return "a target out of reach should get the longest throw"
	return ""


func test_throw_releases_once_after_the_windup() -> String:
	var timer := GrenadeThrow.new()
	if not timer.start("frag") or timer.start("flash"):
		return "only one throw at a time"
	var released_at := -1
	var releases := 0
	for tick in 60:
		if not timer.tick(TICK).is_empty():
			releases += 1
			released_at = tick + 1
	var expected := roundi(GrenadeThrow.RELEASE / TICK)
	if releases != 1 or absi(released_at - expected) > 1:
		return "released %d times, at tick %d (expected %d)" % [releases, released_at, expected]
	if timer.busy():
		return "the hands should be free a second later"
	timer.start("flash")
	timer.tick(TICK)
	if not timer.busy():
		return "the weapon stays blocked while throwing"
	timer.cancel()
	for tick in 30:
		if not timer.tick(TICK).is_empty():
			return "a cancelled throw (death) should never leave the hand"
	return ""


## 엄폐물 뒤로 숨은 적에게 포물선으로 던진다. 다 썼으면 던지지 않는다.
func test_bot_lifts_its_aim_to_lob_the_grenade() -> String:
	var skill := BotSkill.new()
	skill.throws = 10.0
	var rng := RandomNumberGenerator.new()
	var arm := BotArm.new(rng, skill)
	var aim := BotAim.new(rng, skill)
	var memory := BotMemory.new(rng, skill)
	var view := BotView.new()
	var hidden := Vector3(0.0, 0.0, -24.0)
	view.now = 10.0
	view.frags = 1
	arm._wait = 0.0
	arm.consider(view, memory, 0, hidden)
	var pressed := false
	for tick in 60:
		var cmd := InputCmd.new()
		if arm.throwing(view, aim, cmd) and cmd.has(InputCmd.GRENADE):
			pressed = true
			break
	if not pressed:
		return "the bot should lob a grenade at an enemy hiding 24 m away"
	for tick in roundi(GrenadeThrow.RELEASE / TICK):
		arm.throwing(view, aim, InputCmd.new())
	var wanted := Grenades.launch_pitch(24.0 * BotArm.THROW_SHORT, -1.6)
	if absf(aim.pitch - wanted) > 0.03:
		return "at release the bot looks %.3f rad up, the lob needs %.3f" % [aim.pitch, wanted]
	var empty := BotArm.new(rng, skill)
	empty._wait = 0.0
	view.frags = 0
	empty.consider(view, memory, 0, hidden)
	return "a bot with nothing left should not throw" if empty.throwing(view, aim, InputCmd.new()) \
		else ""


## 한쪽으로 걸어가는 적들에게는 앞질러 던지고, 제자리에서 좌우로 흔드는 적에게는 그 자리로 던진다.
## 앞이 벽이면 벽 너머로 던지지 않는다.
func test_bot_throws_ahead_of_a_walking_enemy() -> String:
	for row: Array in [["walks", 4.0, 9.0], ["dances", -1.3, 1.3], ["walks to a wall", -0.1, 0.1]]:
		var skill := BotSkill.new()
		skill.throws = 10.0
		var rng := RandomNumberGenerator.new()
		var arm := BotArm.new(rng, skill)
		var memory := BotMemory.new(rng, skill)
		var view := BotView.new()
		view.frags = 1
		view.delta = 0.1
		if row[0] == "walks to a wall":
			view.sees = func(_from: Vector3, _to: Vector3) -> bool: return false
		var at := Vector3(-6.0, 0.0, -20.0)
		for step in 20:
			var side := -1.0 if row[0] == "dances" and step % 4 > 1 else 1.0
			var speed := Vector3(5.0 * side, 0.0, 0.0)
			at += speed * view.delta
			view.now += view.delta
			view.enemies = [[1, at, speed, 1.2, true, true, false, false],
				[2, at + Vector3.BACK, speed, 1.2, true, true, false, false]]
			memory.update(view)
		arm._wait = 0.0
		view.now += 5.0
		arm.consider(view, memory, 1, Vector3.INF)
		var lead: float = arm._goal.x - at.x if row[0] != "walks to a wall" or arm._goal != Vector3.INF \
			else 0.0
		if not is_finite(lead) or lead < float(row[1]) or lead > float(row[2]):
			return "an enemy that %s gets a grenade %.1f m ahead" % [row[0], lead]
	return ""


func test_grenades_in_flight_are_cleared_with_the_match() -> String:
	var grenades := Grenades.new()
	grenades.throw(1, Vector3.UP, Vector3.FORWARD, "frag")
	var before := grenades.count()
	grenades.clear()
	var after := grenades.count()
	grenades.free()
	return "" if before == 1 and after == 0 else "%d in flight, %d after clearing" % [before, after]
