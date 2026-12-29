extends RefCounted
## 터치 조작의 입력 해석. 화면 크기는 기본값 1280x720을 쓴다.

const BombRules := preload("res://game/match/bomb_rules.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const Options := preload("res://game/core/options.gd")
const LEFT := Vector2(200.0, 500.0)
const RIGHT := Vector2(800.0, 300.0)
const FIRE := Vector2(1160.0, 590.0)
const JUMP := Vector2(1205.0, 455.0)
const AIM := Vector2(1030.0, 645.0)
const WEAPON := Vector2(1090.0, 420.0)
const PAUSE := Vector2(1242.0, 36.0)
const SCORE := Vector2(1182.0, 36.0)
const CROUCH := "crouch"
const FLASH := Vector2(850.0, 560.0)
const MELEE := Vector2(980.0, 458.0)
const UAV := Vector2(994.0, 36.0)
const COUNTER_UAV := Vector2(1054.0, 36.0)
const AIRSTRIKE := Vector2(1114.0, 36.0)


func test_left_side_drag_moves_and_sprints() -> String:
	var touch := TouchControls.new()
	touch.handle_touch(0, LEFT, true)
	touch.handle_drag(0, LEFT + Vector2(0.0, -40.0), Vector2(0.0, -40.0))
	var message := ""
	if absf(touch.move.y + 0.5) > 0.01 or (touch.buttons() & InputCmd.SPRINT) != 0:
		message = "half push should walk forward without sprinting, move was %s" % touch.move
	touch.handle_drag(0, LEFT + Vector2(0.0, -200.0), Vector2(0.0, -160.0))
	if message.is_empty() and (touch.move.length() > 1.001 or touch.move.y > -0.99):
		message = "full push should clamp to -1, move was %s" % touch.move
	if message.is_empty() and (touch.buttons() & InputCmd.SPRINT) == 0:
		message = "pushing the stick fully forward should sprint"
	touch.handle_touch(0, LEFT, false)
	if message.is_empty() and touch.move != Vector2.ZERO:
		message = "releasing the stick should stop movement"
	touch.free()
	return message


func test_right_side_drag_looks_without_moving() -> String:
	var touch := TouchControls.new()
	var seen: Array = []
	touch.look.connect(func(relative: Vector2) -> void: seen.append(relative))
	touch.handle_touch(1, RIGHT, true)
	touch.handle_drag(1, RIGHT + Vector2(30.0, -10.0), Vector2(30.0, -10.0))
	var message := ""
	if seen.size() != 1 or seen[0] != Vector2(30.0, -10.0):
		message = "right-side drag should report look movement, got %s" % [seen]
	elif touch.move != Vector2.ZERO or touch.buttons() != 0:
		message = "looking should not move or press buttons"
	touch.free()
	return message


func test_fire_button_holds_fire_and_still_looks() -> String:
	var touch := TouchControls.new()
	var seen: Array = []
	touch.look.connect(func(relative: Vector2) -> void: seen.append(relative))
	touch.handle_touch(2, FIRE, true)
	var message := ""
	if (touch.buttons() & InputCmd.FIRE) == 0:
		message = "touching FIRE should fire"
	touch.handle_drag(2, FIRE + Vector2(-20.0, 5.0), Vector2(-20.0, 5.0))
	if message.is_empty() and seen.size() != 1:
		message = "dragging from FIRE should also turn the view"
	touch.handle_touch(2, FIRE, false)
	if message.is_empty() and (touch.buttons() & InputCmd.FIRE) != 0:
		message = "releasing FIRE should stop firing"
	touch.free()
	return message


func test_move_look_and_fire_work_together() -> String:
	var touch := TouchControls.new()
	touch.handle_touch(0, LEFT, true)
	touch.handle_drag(0, LEFT + Vector2(80.0, 0.0), Vector2(80.0, 0.0))
	touch.handle_touch(1, FIRE, true)
	touch.handle_touch(2, JUMP, true)
	var bits := touch.buttons()
	var message := ""
	if touch.move.x < 0.99:
		message = "stick should still read full right with other fingers down"
	elif (bits & InputCmd.FIRE) == 0 or (bits & InputCmd.JUMP) == 0:
		message = "fire and jump should both be pressed, bits were %d" % bits
	# 한 손가락을 떼어도 나머지는 유지된다.
	touch.handle_touch(1, FIRE, false)
	if message.is_empty() and ((touch.buttons() & InputCmd.FIRE) != 0 or touch.move.x < 0.99):
		message = "releasing FIRE should not affect the stick"
	touch.free()
	return message


func test_aim_toggles_and_weapon_button_counts_taps() -> String:
	var touch := TouchControls.new()
	touch.handle_touch(0, AIM, true)
	touch.handle_touch(0, AIM, false)
	var message := ""
	if (touch.buttons() & InputCmd.AIM) == 0:
		message = "tapping AIM should keep aiming after release"
	touch.handle_touch(0, AIM, true)
	touch.handle_touch(0, AIM, false)
	if message.is_empty() and (touch.buttons() & InputCmd.AIM) != 0:
		message = "tapping AIM again should stop aiming"
	touch.handle_touch(0, WEAPON, true)
	touch.handle_touch(0, WEAPON, false)
	touch.handle_touch(0, WEAPON, true)
	touch.handle_touch(0, WEAPON, false)
	if message.is_empty() and touch.take_weapon_steps() != 2:
		message = "two taps on the weapon button should give two steps"
	if message.is_empty() and touch.take_weapon_steps() != 0:
		message = "weapon steps should reset after being read"
	touch.free()
	return message


func test_pause_button_and_release_all() -> String:
	var touch := TouchControls.new()
	var paused: Array = []
	touch.pause_pressed.connect(func() -> void: paused.append(true))
	touch.handle_touch(0, PAUSE, true)
	var message := ""
	if paused.size() != 1:
		message = "tapping the pause button should request a pause"
	touch.handle_touch(1, FIRE, true)
	touch.handle_touch(2, LEFT, true)
	touch.handle_drag(2, LEFT + Vector2(0.0, -80.0), Vector2(0.0, -80.0))
	touch.release_all()
	if message.is_empty() and (touch.buttons() != 0 or touch.move != Vector2.ZERO):
		message = "release_all should clear held buttons and the stick"
	touch.free()
	return message


func test_score_button_holds_the_scoreboard_action() -> String:
	# 게임에서는 game/core/input_setup.gd가 등록한다. 테스트 실행기에는 없으므로 직접 만든다.
	if not InputMap.has_action("scoreboard"):
		InputMap.add_action("scoreboard")
	var touch := TouchControls.new()
	touch.handle_touch(3, SCORE, true)
	var held := Input.is_action_pressed("scoreboard")
	touch.handle_touch(3, SCORE, false)
	var released := not Input.is_action_pressed("scoreboard")
	touch.free()
	if not held:
		return "holding TAB should press the scoreboard action"
	if not released:
		return "letting go of TAB should release the scoreboard action"
	return ""


func test_flash_and_melee_buttons_tap_their_bits() -> String:
	var touch := TouchControls.new()
	touch.handle_touch(4, FLASH, true)
	touch.handle_touch(4, FLASH, false)
	touch.handle_touch(5, MELEE, true)
	touch.handle_touch(5, MELEE, false)
	var bits := touch.buttons()
	touch.free()
	if (bits & InputCmd.TACTICAL) == 0:
		return "tapping FLASH should throw a flashbang"
	if (bits & InputCmd.MELEE) == 0:
		return "tapping MELEE should swing"
	return ""


func test_streak_buttons_tap_their_bits() -> String:
	var touch := TouchControls.new()
	touch.handle_touch(6, UAV, true)
	touch.handle_touch(6, UAV, false)
	var first := touch.buttons()
	touch.handle_touch(7, COUNTER_UAV, true)
	var second := touch.buttons()
	touch.handle_touch(8, AIRSTRIKE, true)
	var third := touch.buttons()
	touch.free()
	if (third & InputCmd.STREAK_3) == 0:
		return "tapping the airstrike button should use streak 3"
	if (first & InputCmd.STREAK_1) == 0 or (first & InputCmd.STREAK_2) != 0:
		return "tapping the UAV button should use streak 1 only"
	if (second & InputCmd.STREAK_2) == 0:
		return "tapping the counter-UAV button should use streak 2"
	return ""


func test_crouch_button_stays_down_until_tapped_again() -> String:
	var touch := TouchControls.new()
	_tap(touch, CROUCH)
	_wait(touch)
	var down := touch.buttons()
	_tap(touch, CROUCH)
	_wait(touch)
	var up := touch.buttons()
	_tap(touch, CROUCH)
	_tap(touch, "jump")
	_wait(touch)
	var after_jump := touch.buttons()
	touch.free()
	if (down & InputCmd.CROUCH) == 0:
		return "one tap on CROUCH should keep crouching"
	if (up & InputCmd.CROUCH) != 0:
		return "a second tap on CROUCH should stand up"
	if (after_jump & InputCmd.CROUCH) != 0:
		return "jumping should stand up"
	return ""


func test_crouch_while_sprinting_slides_and_does_not_stick() -> String:
	var touch := TouchControls.new()
	_tap(touch, CROUCH)
	touch.handle_touch(0, LEFT, true)
	touch.handle_drag(0, LEFT + Vector2(0.0, -200.0), Vector2(0.0, -200.0))
	_wait(touch)
	var ran := touch.buttons()
	_tap(touch, CROUCH)
	var slid := touch.buttons()
	_wait(touch)
	var after := touch.buttons()
	touch.free()
	if (ran & InputCmd.SPRINT) == 0 or (ran & InputCmd.CROUCH) != 0:
		return "pushing the stick to sprint should stand up and run"
	if (slid & InputCmd.CROUCH) == 0:
		return "tapping CROUCH while sprinting should slide"
	if (after & InputCmd.CROUCH) != 0:
		return "the slide should not leave the player crouched"
	return ""


func test_crouch_can_be_set_to_hold() -> String:
	var before: Variant = Options.value("touch_crouch")
	Options.store("touch_crouch", "hold")
	var touch := TouchControls.new()
	var at := _at(touch, CROUCH)
	touch.handle_touch(3, at, true)
	_wait(touch)
	var held := touch.buttons()
	touch.handle_touch(3, at, false)
	_wait(touch)
	var let_go := touch.buttons()
	touch.free()
	Options.store("touch_crouch", before)
	if (held & InputCmd.CROUCH) == 0 or (let_go & InputCmd.CROUCH) != 0:
		return "with Hold, crouching should last exactly as long as the finger"
	return ""


## 누르고 있어야 신관이 타고(weapon_controller.gd), 끌면 던질 곳과 공습 자리를 겨눈다.
func test_holding_a_throw_keeps_it_pressed_and_aims() -> String:
	var bits := {
		"grenade": InputCmd.GRENADE, "tactical": InputCmd.TACTICAL, "streak_3": InputCmd.STREAK_3,
	}
	for button: String in bits:
		var touch := TouchControls.new()
		var seen: Array = []
		touch.look.connect(func(relative: Vector2) -> void: seen.append(relative))
		var at := _at(touch, button)
		touch.handle_touch(3, at, true)
		_wait(touch)
		var held := touch.buttons()
		touch.handle_drag(3, at + Vector2(15.0, 0.0), Vector2(15.0, 0.0))
		touch.handle_touch(3, at, false)
		_wait(touch)
		var let_go := touch.buttons()
		touch.free()
		if (held & int(bits[button])) == 0:
			return "holding %s should keep it pressed" % button
		if seen.size() != 1:
			return "dragging from %s should aim" % button
		if (let_go & int(bits[button])) != 0:
			return "letting go of %s should release it" % button
	return ""


## 폭탄을 놓고 해체하려면 몇 초 동안 눌려 있어야 한다(bomb_rules.gd).
func test_a_thumb_on_reload_can_plant_the_bomb() -> String:
	var touch := TouchControls.new()
	var at := _at(touch, "reload")
	touch.handle_touch(3, at, true)
	var held := 0.0
	while held < BombRules.PLANT_TIME and (touch.buttons() & InputCmd.RELOAD) != 0:
		touch._process(0.1)
		held += 0.1
	touch.handle_touch(3, at, false)
	_wait(touch)
	var let_go := touch.buttons()
	touch.free()
	if held < BombRules.PLANT_TIME:
		return "holding RELOAD lasted only %.1f s, the bomb needs %.1f" % [held, BombRules.PLANT_TIME]
	return "" if (let_go & InputCmd.RELOAD) == 0 else "letting go should stop planting"


## 뛰면서 도는 데 손가락이 하나 더 들지 않는다. 가만히 누를 때의 떨림으로는 돌지 않는다.
func test_dragging_from_any_combat_button_turns_the_view() -> String:
	for button: String in ["jump", "crouch", "melee", "weapon", "reload", "aim"]:
		var touch := TouchControls.new()
		var seen: Array = []
		touch.look.connect(func(relative: Vector2) -> void: seen.append(relative))
		var at := _at(touch, button)
		touch.handle_touch(3, at, true)
		touch.handle_drag(3, at + Vector2(4.0, 0.0), Vector2(4.0, 0.0))
		var trembled := seen.size()
		touch.handle_drag(3, at + Vector2(24.0, 0.0), Vector2(20.0, 0.0))
		touch.free()
		if trembled != 0:
			return "a resting thumb on %s should not turn the view" % button
		if seen != [Vector2(20.0, 0.0)]:
			return "dragging from %s should turn the view, got %s" % [button, seen]
	return ""


func test_automatic_fire_is_off_until_chosen() -> String:
	var touch := TouchControls.new()
	var shots := _auto_shots(touch, Vector3(0.0, 0.0, -10.0), true, 60)
	touch.free()
	return "" if shots == 0 else "it fired %d times without being turned on" % shots


func test_automatic_fire_needs_the_crosshair_on_the_body() -> String:
	Options.store("touch_autofire", true)
	# [적의 가슴 자리, 연발인지, 무기가 근접 무기인지, 60틱 동안 누른 틱 수의 최소와 최대]
	var rows := [
		[Vector3(0.0, 0.0, -10.0), true, false, 50, 56], [Vector3(0.2, 0.3, -10.0), true, false, 50, 56],
		[Vector3(0.8, 0.0, -10.0), true, false, 0, 0], [Vector3(0.0, 1.0, -10.0), true, false, 0, 0],
		[Vector3(0.0, 0.0, 10.0), true, false, 0, 0], [Vector3(0.0, 0.0, -40.0), true, false, 0, 0],
		[Vector3(0.0, 0.0, -10.0), false, false, 25, 28], [Vector3(0.0, 0.0, -1.0), true, true, 0, 0],
	]
	var message := ""
	for row: Array in rows:
		var touch := TouchControls.new()
		var shots := _auto_shots(touch, row[0], row[1], 60, row[2])
		touch.free()
		if message.is_empty() and (shots < int(row[3]) or shots > int(row[4])):
			message = "enemy at %s (automatic %s, blade %s): fired on %d of 60 ticks" % [
				row[0], row[1], row[2], shots]
	Options.store("touch_autofire", false)
	return message


## 앞을 보고 선 채로 ticks틱 동안 자동 발사가 발사 단추를 누른 틱 수.
func _auto_shots(touch: TouchControls, enemy: Vector3, automatic: bool, ticks: int,
		blade := false) -> int:
	var gun := FakeGun.new()
	gun.data = {"automatic": automatic, "blade": blade}
	# 설정을 읽게 한다.
	touch.places()
	var shots := 0
	for tick in ticks:
		if touch.auto_shot(Vector3.ZERO, 0.0, 0.0, [enemy], gun):
			shots += 1
	return shots


func _at(touch: TouchControls, button: String) -> Vector2:
	return touch.places()[button][0]


func _tap(touch: TouchControls, button: String) -> void:
	touch.handle_touch(9, _at(touch, button), true)
	touch.handle_touch(9, _at(touch, button), false)


## 짧게 누른 것이 끝날 만큼 시간을 보낸다.
func _wait(touch: TouchControls) -> void:
	touch._process(TouchControls.TAP_HOLD_TIME + 0.05)


class FakeGun:
	extends RefCounted
	var data := {}
