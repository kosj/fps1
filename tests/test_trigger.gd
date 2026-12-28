extends RefCounted
## 방아쇠와 재장전의 타이밍: 진짜 무기 처리(weapon_controller.gd)에 틱마다 입력을 넣어,
## 누른 것이 사라지지 않는지와 늦게 바꾼 무기에 새 탄창이 남아 있는지 본다.

const WeaponController := preload("res://game/weapons/weapon_controller.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Armory := preload("res://game/weapons/armory.gd")
const TICK := 1.0 / 60.0
const DMR := 6
const SHOTGUN := 2
const SNIPER := 3


## 무기 처리가 묻는 것만 대답하는 몸.
class FakeBody:
	extends CharacterBody3D
	var sprinting := false

	func is_sprinting() -> bool:
		return sprinting

	func blocks_weapon() -> bool:
		return sprinting

	func horizontal_speed() -> float:
		return 0.0

	func is_low() -> bool:
		return false

	func eye_position() -> Vector3:
		return Vector3.ZERO


## 총 한 벌을 든 사람. down을 바꿔 가며 step을 부르면 그동안 나간 발수를 센다.
class Shooter:
	extends RefCounted
	var body := FakeBody.new()
	var gun := WeaponController.new()
	var shots := 0
	var slot := 0
	var _was := 0

	func _init(loadout: Array) -> void:
		gun.setup(body, loadout)
		gun.resolve_shot = func(_from: Vector3, _to: Vector3) -> void: pass
		gun.shot_resolved.connect(func() -> void: shots += 1)

	func step(seconds: float, down := false, extra := 0) -> void:
		for tick in roundi(seconds / TICK):
			var cmd := InputCmd.new()
			cmd.weapon = slot
			cmd.buttons = (InputCmd.FIRE if down else 0) | extra
			var pressed := cmd.buttons & ~_was
			_was = cmd.buttons
			gun.tick(cmd, pressed, TICK)

	func click() -> void:
		step(0.05, true)

	func done() -> void:
		gun.free()
		body.free()


func test_a_click_just_before_the_gun_is_ready_still_fires() -> String:
	for id: int in [DMR, SHOTGUN, SNIPER] + Armory.SIDEARMS:
		var data: Resource = Armory.WEAPONS[id]
		var hand := Shooter.new([data])
		hand.click()
		# 다음 발이 나갈 수 있기 0.1초 전에 짧게 누른다.
		hand.step(maxf(float(data.get("fire_interval")) - 0.15, TICK))
		hand.click()
		hand.step(0.3)
		var shots := hand.shots
		hand.done()
		if shots != 2:
			return "%s fired %d shots for two clicks" % [data.get("display_name"), shots]
	return ""


## 연사 간격에 맞춰, 사람처럼 12 % 흔들리며 누른 것이 거의 다 나간다(예전에는 넷 중 하나를 버렸다).
func test_clicking_at_the_fire_rate_loses_almost_nothing() -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for id: int in [DMR, SHOTGUN] + Armory.SIDEARMS:
		var data := (Armory.WEAPONS[id] as Resource).duplicate()
		data.set("magazine_size", 1000)
		var hand := Shooter.new([data])
		var clicks := 200
		for index in clicks:
			hand.click()
			var gap := float(data.get("fire_interval")) * maxf(rng.randfn(1.04, 0.12), 0.7)
			hand.step(maxf(gap - 0.05, TICK))
		hand.step(1.0)
		var lost := 100.0 * (clicks - hand.shots) / clicks
		hand.done()
		if lost > 4.0 or lost < 0.0:
			return "%s lost %.1f %% of the clicks" % [data.get("display_name"), lost]
	return ""


func test_one_pull_is_one_shot_and_an_old_click_is_forgotten() -> String:
	var hand := Shooter.new([Armory.WEAPONS[SHOTGUN]])
	hand.step(3.0, true)
	var held := hand.shots
	hand.step(1.0)
	# 쏜 바로 뒤에 누른 것은 기억하는 시간보다 이르다: 한참 뒤에 저절로 나가면 안 된다.
	hand.click()
	hand.step(0.05)
	hand.click()
	hand.step(1.5)
	var after := hand.shots - held
	hand.done()
	if held != 1:
		return "holding a pump gun fired %d shots" % held
	return "" if after == 1 else "a click 0.6 s early went off by itself (%d shots)" % after


## 앞당겨 누른 것은 무기를 바꾸거나 다시 달리면 잊는다.
func test_swapping_or_sprinting_forgets_the_click() -> String:
	var pair := Armory.loadout(DMR)
	var hand := Shooter.new(pair)
	hand.click()
	hand.step(0.1)
	hand.click()
	hand.slot = 1
	hand.step(1.0)
	var swapped := hand.shots
	hand.slot = 0
	hand.step(1.0)
	hand.click()
	hand.step(0.1)
	hand.click()
	hand.body.sprinting = true
	hand.step(0.1)
	hand.body.sprinting = false
	hand.step(1.0)
	var ran := hand.shots - swapped
	hand.done()
	if swapped != 1:
		return "the pistol fired a click meant for the rifle"
	return "" if ran == 1 else "a click went off after sprinting (%d shots)" % ran


## 달리기를 멈추며 짧게 누른 것도 총을 다 든 순간에 나간다.
func test_a_tap_while_the_gun_comes_up_from_a_sprint_fires() -> String:
	var hand := Shooter.new([Armory.WEAPONS[SNIPER]])
	hand.body.sprinting = true
	hand.step(0.5)
	hand.body.sprinting = false
	hand.click()
	var early := hand.shots
	hand.step(0.5)
	var shots := hand.shots
	hand.done()
	if early != 0:
		return "the gun fired before it was up"
	return "" if shots == 1 else "the tap was lost (%d shots)" % shots


## 새 탄창이 꽂힌 뒤에 무기를 바꾸면 탄이 남고, 그 전이면 남지 않는다. 쏘는 것은 끝까지 기다린다.
func test_a_seated_magazine_survives_a_swap() -> String:
	for id: int in [0, 1, SNIPER, DMR, 7] + Armory.SIDEARMS:
		var data: Resource = Armory.WEAPONS[id]
		var seated: float = WeaponState.seated_time(data)
		var full := float(data.get("reload_time"))
		if seated < full * 0.5 or seated > full * 0.85:
			return "%s seats its magazine at %.2f of %.2f s" % [data.get("display_name"), seated, full]
		for late: bool in [false, true]:
			var state := WeaponState.new(data)
			state.ammo = 2
			state.start_reload()
			var until := seated + (0.05 if late else -0.05)
			for tick in roundi(until / TICK):
				state.update(TICK)
			if state.can_fire():
				return "%s fires before the reload is over" % data.get("display_name")
			state.cancel_reload()
			var wanted := int(data.get("magazine_size")) if late else 2
			if state.ammo != wanted:
				return "%s holds %d after a swap at %.2f s, not %d" % [
					data.get("display_name"), state.ammo, until, wanted]
	return ""
