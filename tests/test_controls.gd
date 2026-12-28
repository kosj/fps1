extends RefCounted
## 키 설정, 누르기 방식(hold/toggle), 게임패드 스틱, 설정 값 검사.

const KeyBindings := preload("res://game/core/key_bindings.gd")
const InputReader := preload("res://game/player/input_reader.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const FORWARD := Vector2(0.0, -1.0)


func test_every_action_has_its_own_key() -> String:
	KeyBindings.reset()
	for kind: int in [KeyBindings.KEYBOARD, KeyBindings.PAD]:
		var seen := {}
		for action: String in KeyBindings.actions():
			var code := KeyBindings.code(action, kind)
			if code.is_empty():
				continue
			if seen.has(code):
				return "%s and %s share %s" % [seen[code], action, code]
			seen[code] = action
	return ""


func test_rebinding_reaches_the_input_map_and_swaps_conflicts() -> String:
	KeyBindings.reset()
	var swapped := KeyBindings.bind("reload", "key:70")
	var message := ""
	if swapped != "tactical":
		message = "taking F from the flashbang should report the swap, got '%s'" % swapped
	elif KeyBindings.code("tactical") != "key:82":
		message = "the flashbang should get the old reload key, has %s" % KeyBindings.code("tactical")
	else:
		var press := InputEventKey.new()
		press.physical_keycode = KEY_F
		press.pressed = true
		if not press.is_action_pressed("reload") or press.is_action_pressed("tactical"):
			message = "pressing F should now reload and not throw a flashbang"
	KeyBindings.reset()
	if message.is_empty() and KeyBindings.code("reload") != "key:82":
		message = "reset should give reload its R back"
	return message


func test_escape_stays_pause() -> String:
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	if not KeyBindings.code_of(escape).is_empty():
		return "Esc must not be offered as a key for another action"
	if KeyBindings.bind("pause", "key:80") != "!" or KeyBindings.code("pause") != "key:4194305":
		return "the pause key must stay on Esc"
	return ""


func test_toggle_modes_latch_and_release() -> String:
	var kept := [Settings.read("input/aim_mode", null), Settings.read("input/crouch_mode", null)]
	Options.store("aim", "toggle")
	Options.store("crouch", "toggle")
	var reader := InputReader.new()
	var message := ""
	var first := reader.resolve({"aim": true}, Vector2.ZERO, false)
	var after := reader.resolve({}, Vector2.ZERO, false)
	if (first & InputCmd.AIM) == 0 or (after & InputCmd.AIM) == 0:
		message = "a tap should keep aiming in toggle mode"
	var running := reader.resolve({"sprint": true}, FORWARD, false)
	if message.is_empty() and (running & InputCmd.AIM) != 0:
		message = "starting to sprint should end a toggled aim"
	reader.resolve({"crouch": true}, Vector2.ZERO, false)
	var low := reader.resolve({}, Vector2.ZERO, false)
	var jump := reader.resolve({"jump": true}, Vector2.ZERO, false)
	var stood := reader.resolve({}, Vector2.ZERO, false)
	if message.is_empty() and (low & InputCmd.CROUCH) == 0:
		message = "a tap should keep crouching in toggle mode"
	if message.is_empty() and ((stood & InputCmd.CROUCH) != 0 or (jump & InputCmd.JUMP) == 0):
		message = "jumping should stand up from a toggled crouch"
	reader.resolve({"aim": true}, Vector2.ZERO, false)
	reader.release()
	if message.is_empty() and reader.resolve({"aim": true}, Vector2.ZERO, false) & InputCmd.AIM:
		message = "dying should end a toggled aim until the button is pressed again"
	for pair: Array in [["input/aim_mode", kept[0]], ["input/crouch_mode", kept[1]]]:
		if pair[1] == null:
			Settings.forget(pair[0])
		else:
			Settings.write(pair[0], pair[1])
	return message


func test_hold_mode_follows_the_button() -> String:
	var reader := InputReader.new()
	reader.set("_modes", {"aim": "hold", "crouch": "hold", "sprint": "hold"})
	var down := reader.resolve({"aim": true, "fire": true}, Vector2.ZERO, false)
	var up := reader.resolve({}, Vector2.ZERO, false)
	if down != (InputCmd.AIM | InputCmd.FIRE):
		return "holding aim and fire should give exactly those bits, got %d" % down
	return "" if up == 0 else "letting go should clear every bit, got %d" % up


func test_pad_sprint_ends_when_the_stick_lets_go() -> String:
	var reader := InputReader.new()
	reader.set("_modes", {"aim": "hold", "crouch": "hold", "sprint": "hold"})
	reader.resolve({"sprint": true}, FORWARD, true)
	if (reader.resolve({}, FORWARD, true) & InputCmd.SPRINT) == 0:
		return "clicking the stick once should keep sprinting on a gamepad"
	reader.resolve({}, Vector2.ZERO, true)
	if (reader.resolve({}, FORWARD, true) & InputCmd.SPRINT) != 0:
		return "sprint should end when the stick returns to the middle"
	return ""


func test_auto_sprint_yields_to_aiming() -> String:
	var reader := InputReader.new()
	reader.set("_modes", {"aim": "hold", "crouch": "hold", "sprint": "auto"})
	if (reader.resolve({}, FORWARD, false) & InputCmd.SPRINT) == 0:
		return "auto sprint should run whenever you move forward"
	if (reader.resolve({"aim": true}, FORWARD, false) & InputCmd.SPRINT) != 0:
		return "auto sprint must not block aiming"
	if (reader.resolve({}, Vector2(1.0, 0.0), false) & InputCmd.SPRINT) != 0:
		return "auto sprint must not start sideways"
	return ""


func test_stick_shape() -> String:
	if InputReader.shape(Vector2(0.1, 0.0), 0.12, 1.8) != Vector2.ZERO:
		return "a resting stick must not turn the view"
	var full := InputReader.shape(Vector2(0.0, -1.0), 0.12, 1.8)
	if absf(full.length() - 1.0) > 0.001 or full.y > 0.0:
		return "a full push should give full speed in the same direction, got %s" % full
	var half := InputReader.shape(Vector2(0.5, 0.0), 0.12, 1.8).x
	if half < 0.1 or half > 0.45:
		return "half a push should be a fine adjustment, got %.2f" % half
	return ""


func test_options_reject_bad_values() -> String:
	if Options.clean("aim", "sideways") != "hold":
		return "an unknown aim mode should fall back to hold"
	if Options.clean("crosshair_size", 99.0) != 2.0:
		return "a crosshair size above the limit should be clamped"
	if Options.clean("crosshair_size", "big") != 1.0:
		return "a text where a number belongs should give the default"
	if Options.clean("invert_y", 1) != false:
		return "a number is not a switch"
	return ""
