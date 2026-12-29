extends RefCounted
## 키 설정. 동작마다 키보드·마우스 하나와 게임패드 하나를 두고, 바꾼 것만 저장한다.
## 키는 글자로 적는다: "key:87"(물리 키), "mouse:1"(마우스 버튼), "pad:0"(패드 버튼),
## "axis:5"(패드 축을 민 것, 오른쪽 트리거). 빈 글자면 정한 키가 없다.
## 화면에 보이는 키 이름, 겹치는 키 찾기, 입력 액션 등록을 모두 여기서 한다.

const Settings := preload("res://game/core/settings.gd")
const KEYBOARD := 0
const PAD := 1

## 묶음과 동작: [묶음 이름, [[동작, 화면 이름, 키보드·마우스, 패드], ...]].
const GROUPS := [
	["MOVEMENT", [
		["move_forward", "Move forward", "key:87", ""],
		["move_back", "Move back", "key:83", ""],
		["move_left", "Move left", "key:65", ""],
		["move_right", "Move right", "key:68", ""],
		["sprint", "Sprint", "key:4194325", "pad:7"],
		["jump", "Jump / climb", "key:32", "pad:0"],
		["crouch", "Crouch / slide", "key:4194326", "pad:1"],
	]],
	["COMBAT", [
		["fire", "Fire", "mouse:1", "axis:5"],
		["aim", "Aim down sights", "mouse:2", "axis:4"],
		["reload", "Reload", "key:82", "pad:2"],
		["melee", "Melee", "key:86", "pad:8"],
		["grenade", "Lethal (frag, sticky)", "key:71", "pad:10"],
		["tactical", "Tactical (flash, smoke)", "key:70", "pad:9"],
		["weapon_1", "Primary weapon", "key:49", ""],
		["weapon_2", "Sidearm", "key:50", ""],
		["weapon_next", "Swap weapon", "key:81", "pad:3"],
		["ping", "Ping (hold: quick phrases)", "key:69", "pad:12"],
	]],
	["KILLSTREAKS AND SCREENS", [
		["streak_1", "Killstreak 1", "key:51", "pad:13"],
		["streak_2", "Killstreak 2", "key:52", "pad:11"],
		["streak_3", "Killstreak 3", "key:53", "pad:14"],
		["scoreboard", "Scoreboard", "key:4194306", "pad:4"],
		["pause", "Pause", "key:4194305", "pad:6"],
	]],
]
## 브라우저에서만 다른 기본값: Ctrl을 누른 채 W를 누르면 탭이 닫힌다(페이지가 막을 수 없다).
const WEB_DEFAULTS := {"crouch": "key:67"}
## 감도 조절처럼 바꾸지 않는 키.
const FIXED := {"sens_down": "key:45", "sens_up": "key:61"}
## 바꿀 수 없는 동작(브라우저가 Esc로 마우스를 풀어 주므로 일시 정지는 늘 Esc다).
const LOCKED := ["pause"]
const MOUSE_NAMES := {1: "LMB", 2: "RMB", 3: "MMB", 8: "MOUSE 4", 9: "MOUSE 5"}
const PAD_NAMES := {
	0: "A", 1: "B", 2: "X", 3: "Y", 4: "VIEW", 6: "MENU", 7: "L3", 8: "R3", 9: "LB", 10: "RB",
	11: "D-UP", 12: "D-DOWN", 13: "D-LEFT", 14: "D-RIGHT",
}
const AXIS_NAMES := {4: "LT", 5: "RT"}
const SHORT_KEYS := {
	KEY_SHIFT: "SHIFT", KEY_CTRL: "CTRL", KEY_ALT: "ALT", KEY_SPACE: "SPACE", KEY_TAB: "TAB",
	KEY_ESCAPE: "ESC", KEY_CAPSLOCK: "CAPS", KEY_ENTER: "ENTER", KEY_BACKSPACE: "BACKSPACE",
	KEY_UP: "UP", KEY_DOWN: "DOWN", KEY_LEFT: "LEFT", KEY_RIGHT: "RIGHT",
}
## 트리거를 이만큼 당기면 누른 것으로 본다.
const TRIGGER := 0.35


## 모든 동작 이름.
static func actions() -> Array:
	var names: Array = []
	for group: Array in GROUPS:
		for row: Array in group[1]:
			names.append(row[0])
	return names


static func title(action: String) -> String:
	return str(_row(action)[1])


static func default_code(action: String, kind := KEYBOARD) -> String:
	if kind == KEYBOARD and WEB_DEFAULTS.has(action) and OS.has_feature("web"):
		return WEB_DEFAULTS[action]
	return str(_row(action)[2 + kind])


## 지금 정해진 키(코드 글자).
static func code(action: String, kind := KEYBOARD) -> String:
	if action in LOCKED:
		return default_code(action, kind)
	return str(Settings.read(_key(action, kind), default_code(action, kind)))


## 화면에 보일 키 이름. 정한 키가 없으면 "-".
static func label(action: String, kind := KEYBOARD) -> String:
	return text(code(action, kind))


static func text(code_text: String) -> String:
	var parts := code_text.split(":")
	if parts.size() != 2:
		return "-"
	var number := int(parts[1])
	match parts[0]:
		"mouse":
			return str(MOUSE_NAMES.get(number, "MOUSE %d" % number))
		"pad":
			return str(PAD_NAMES.get(number, "PAD %d" % number))
		"axis":
			return str(AXIS_NAMES.get(number, "AXIS %d" % number))
	return _key_text(number)


## 누른 입력을 코드 글자로. 정할 수 없는 입력(Esc, 마우스 움직임, 휠, 스틱)이면 빈 글자.
static func code_of(event: InputEvent, kind := KEYBOARD) -> String:
	if kind == PAD:
		if event is InputEventJoypadButton and event.is_pressed():
			return "pad:%d" % (event as InputEventJoypadButton).button_index
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			if motion.axis in AXIS_NAMES and motion.axis_value > 0.6:
				return "axis:%d" % motion.axis
		return ""
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key := event as InputEventKey
		var physical := key.physical_keycode if key.physical_keycode != 0 else key.keycode
		return "" if physical == KEY_ESCAPE else "key:%d" % physical
	if event is InputEventMouseButton and event.is_pressed():
		var button := (event as InputEventMouseButton).button_index
		return "mouse:%d" % button if button in MOUSE_NAMES else ""
	return ""


## 같은 키를 쓰는 다른 동작. 없으면 빈 글자.
static func holder(code_text: String, action: String, kind := KEYBOARD) -> String:
	if code_text.is_empty():
		return ""
	for other: String in actions():
		if other != action and code(other, kind) == code_text:
			return other
	return ""


## 키를 바꾼다. 다른 동작이 쓰던 키면 서로 맞바꿔 어느 동작도 키를 잃지 않게 하고,
## 맞바꾼 동작을 돌려준다(없으면 빈 글자). 바꿀 수 없으면 "!".
static func bind(action: String, code_text: String, kind := KEYBOARD) -> String:
	if action in LOCKED or code_text.is_empty():
		return "!"
	var other := holder(code_text, action, kind)
	if other in LOCKED:
		return "!"
	var before := code(action, kind)
	Settings.write(_key(action, kind), code_text)
	if not other.is_empty():
		Settings.write(_key(other, kind), before)
	apply()
	return other


## 모든 키를 처음 값으로.
static func reset() -> void:
	for action: String in actions():
		for kind: int in [KEYBOARD, PAD]:
			Settings.forget(_key(action, kind))
	apply()


## 지금 키를 입력 액션에 넣는다. 왼쪽 스틱은 언제나 움직임이다.
static func apply() -> void:
	for action: String in actions():
		var events: Array = [event_of(code(action, KEYBOARD)), event_of(code(action, PAD))]
		_register(action, events.filter(func(event: InputEvent) -> bool: return event != null))
	for action: String in FIXED:
		_register(action, [event_of(FIXED[action])])


static func event_of(code_text: String) -> InputEvent:
	var parts := code_text.split(":")
	if parts.size() != 2:
		return null
	var number := int(parts[1])
	match parts[0]:
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = number as Key
			return key
		"mouse":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = number as MouseButton
			return mouse
		"pad":
			var button := InputEventJoypadButton.new()
			button.device = -1
			button.button_index = number as JoyButton
			return button
		"axis":
			var axis := InputEventJoypadMotion.new()
			axis.device = -1
			axis.axis = number as JoyAxis
			axis.axis_value = 1.0
			return axis
	return null


static func _register(action: String, events: Array) -> void:
	if InputMap.has_action(action):
		InputMap.action_erase_events(action)
	else:
		InputMap.add_action(action)
	InputMap.action_set_deadzone(action, TRIGGER)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


static func _row(action: String) -> Array:
	for group: Array in GROUPS:
		for row: Array in group[1]:
			if row[0] == action:
				return row
	return [action, action, "", ""]


static func _key(action: String, kind: int) -> String:
	return ("bind/" if kind == KEYBOARD else "bind_pad/") + action


## 키 이름은 지금 자판 배열로 보인다(프랑스 자판이면 앞으로 가기가 Z). 브라우저는 배열을 알려 주지
## 않으므로 웹에서는 미국 자판의 이름이다.
static func _key_text(physical: int) -> String:
	if SHORT_KEYS.has(physical):
		return SHORT_KEYS[physical]
	var shown := physical
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		var mapped := DisplayServer.keyboard_get_label_from_physical(physical as Key)
		shown = mapped if mapped != KEY_NONE else physical
	return OS.get_keycode_string(shown as Key).to_upper()
