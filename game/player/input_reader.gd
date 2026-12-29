extends RefCounted
## 키보드·마우스·게임패드의 상태를 한 틱의 버튼 비트와 시선 움직임으로 바꾼다(game/player/player.gd가 쓴다).
## - 정조준·앉기·달리기는 설정에 따라 누르는 동안(hold) 또는 누를 때마다(toggle) 켜진다.
##   패드에서는 앉기와 달리기가 늘 toggle이다(왼쪽 스틱을 누른 채 밀기는 힘들다).
## - 달리면 켜 둔 정조준과 앉기가 풀리고, 뛰어오르면 앉기가 풀린다.
## - 오른쪽 스틱은 시선이다. 가장자리로 갈수록 빨라지고, 조준 보조는 터치 조작과 같은 것을 쓴다.
## - 시선 감도 설정 가운데 터치와 조준경의 것도 여기서 읽어 둔다(마우스 감도는 player.gd에 있다).

const InputCmd := preload("res://game/player/input_cmd.gd")
const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
const AimAssist := preload("res://game/player/aim_assist.gd")
const CallInput := preload("res://game/player/call_input.gd")
const BITS := {
	"jump": InputCmd.JUMP, "sprint": InputCmd.SPRINT, "crouch": InputCmd.CROUCH,
	"fire": InputCmd.FIRE, "aim": InputCmd.AIM, "reload": InputCmd.RELOAD,
	"grenade": InputCmd.GRENADE, "tactical": InputCmd.TACTICAL, "melee": InputCmd.MELEE,
	"streak_1": InputCmd.STREAK_1, "streak_2": InputCmd.STREAK_2, "streak_3": InputCmd.STREAK_3,
}
const LATCHED := ["aim", "crouch", "sprint"]
## 스틱을 끝까지 밀었을 때 도는 속도(라디안/초)와 가장자리로 갈수록 가팔라지는 정도.
const PAD_TURN := Vector2(4.4, 2.9)
const PAD_CURVE := 1.8
## 마우스가 한 번에 이만큼(px) 움직여야 마우스를 쓰는 것으로 본다.
const MOUSE_WAKE := 2.0

## 팀 신호 단추(핑과 말 바퀴).
var calls := CallInput.new()
## 위아래 시선을 뒤집으면 -1.
var pitch_sign := 1.0

var _modes := {}
var _latched := {}
var _was_down := {}
var _pad_speed := 1.0
var _pad_deadzone := 0.12
var _pad_assist := true
var _touch_assist := 1.0
var _touch_speed := 1.0
var _scope_speed := 1.0
var _revision := -1


func _init() -> void:
	refresh()


## 설정이 바뀌었으면 다시 읽는다. 매 틱 불러도 가볍다.
func refresh() -> void:
	if _revision == Settings.revision:
		return
	_revision = Settings.revision
	for action: String in LATCHED:
		_modes[action] = str(Options.value(action))
	pitch_sign = -1.0 if Options.on("invert_y") else 1.0
	_pad_speed = float(Options.value("pad_speed"))
	_pad_deadzone = float(Options.value("pad_deadzone"))
	_pad_assist = Options.on("pad_assist")
	_touch_assist = float(AimAssist.STRENGTH[str(Options.value("touch_assist"))])
	_touch_speed = float(Options.value("touch_speed"))
	_scope_speed = float(Options.value("scope_speed"))


static func on_pad() -> bool:
	return InputSetup.device == InputSetup.PAD


## 터치 조작처럼 조준 보조를 받는지.
func assisted() -> bool:
	return on_pad() and _pad_assist


## 조준 보조의 세기(0~1). 터치는 따로 정한다.
func assist_strength(touching: bool) -> float:
	refresh()
	if touching:
		return _touch_assist
	return 1.0 if assisted() else 0.0


## 화면을 끌 때의 감도 배율.
func touch_speed() -> float:
	refresh()
	return _touch_speed


## 정조준한 동안의 감도 배율. 조준경을 보는 총은 정조준 감도에 조준경 감도를 더 곱한다.
func aim_speed(ads: float, scoped: bool) -> float:
	refresh()
	return ads * _scope_speed if scoped else ads


## 이 입력으로 터치 조작을 켜거나(1) 끌지(-1), 그대로 둘지(0). 화면을 만지면 켜지고, 자판·마우스·패드를 쓰면
## 꺼진다(터치 노트북에서 화면을 한 번 건드려도 마우스로 계속할 수 있다). 휴대폰의 음량 키 같은 것에
## 단추가 사라지지 않게, 휴대폰에서는 패드로만 끈다.
static func touch_change(event: InputEvent, on: bool, mode: String, mobile: bool) -> int:
	var used := InputSetup.device_of(event)
	if not on:
		return 1 if event is InputEventScreenTouch and mode != "off" else 0
	if used == InputSetup.PAD:
		return -1
	var motion := event as InputEventMouseMotion
	var real := event.is_pressed() or motion != null and motion.relative.length() > MOUSE_WAKE
	return -1 if used == InputSetup.KEYS and real and mode != "on" and not mobile else 0


## 켜 둔 정조준·앉기·달리기를 모두 끈다(죽음, 일시 정지).
func release() -> void:
	_latched.clear()


## 팀 신호 단추를 누르거나 뗐으면 넘겨준다. 신호 단추의 입력이었으면 true.
func take_call(event: InputEvent) -> bool:
	if event.is_action_pressed("ping"):
		calls.press()
	elif event.is_action_released("ping"):
		calls.release()
	else:
		return false
	return true


## 이번 틱의 움직임. 키는 대각선 길이를 맞추고, 왼쪽 스틱은 기운 만큼.
func move() -> Vector2:
	var keys := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if not on_pad():
		return keys
	var pushed := shape(_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y), _pad_deadzone, 1.0)
	return pushed if pushed.length() > keys.length() else keys


## 이번 틱의 버튼 비트. moving은 move()의 결과.
func buttons(moving: Vector2) -> int:
	refresh()
	var down := {}
	for action: String in BITS:
		down[action] = Input.is_action_pressed(action)
	return resolve(down, moving, on_pad())


## 눌린 버튼(down)과 움직임으로 비트를 정한다. 켜고 끄는 상태를 기억하므로 틱마다 한 번만 부른다.
func resolve(down: Dictionary, moving: Vector2, pad: bool) -> int:
	if bool(down.get("sprint", false)) and not bool(_was_down.get("sprint", false)):
		_latched.erase("aim")
		_latched.erase("crouch")
	var bits := 0
	for action: String in BITS:
		var held := bool(down.get(action, false))
		if action in LATCHED:
			held = _latch(action, held, pad)
		if held:
			bits |= int(BITS[action])
	if (bits & InputCmd.JUMP) != 0:
		_latched.erase("crouch")
	# 앞으로 가지 않으면 켜 둔 달리기를 끈다. auto는 앞으로 가는 동안 늘 달린다.
	if moving.y > -0.1:
		_latched.erase("sprint")
	elif str(_modes["sprint"]) == "auto" and (bits & (InputCmd.AIM | InputCmd.FIRE)) == 0:
		bits |= InputCmd.SPRINT
	return bits


func _latch(action: String, held: bool, pad: bool) -> bool:
	var pressed := held and not bool(_was_down.get(action, false))
	_was_down[action] = held
	var toggles := str(_modes[action]) == "toggle" or (pad and action != "aim")
	if not toggles:
		return held
	if pressed:
		_latched[action] = not _latched.get(action, false)
	return bool(_latched.get(action, false))


## 오른쪽 스틱의 시선 움직임(라디안: 오른쪽이 +x, 아래가 +y). zoom은 정조준 배율, slow는 조준 보조의 감속.
func look(delta: float, zoom: float, slow: float) -> Vector2:
	if not on_pad():
		return Vector2.ZERO
	var stick := shape(_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y), _pad_deadzone, PAD_CURVE)
	if calls.point(stick):
		return Vector2.ZERO
	return stick * PAD_TURN * _pad_speed * zoom * slow * delta


static func _stick(across: JoyAxis, down: JoyAxis) -> Vector2:
	return Vector2(Input.get_joy_axis(0, across), Input.get_joy_axis(0, down))


## 스틱 값에서 가운데 죽은 구역을 빼고 0~1로 다시 편 뒤 곡선을 준다. 방향은 그대로다.
static func shape(stick: Vector2, deadzone: float, curve: float) -> Vector2:
	var reach := stick.length()
	if reach <= deadzone:
		return Vector2.ZERO
	var amount := clampf((reach - deadzone) / (0.95 - deadzone), 0.0, 1.0)
	return stick / reach * pow(amount, curve)


## 패드를 짧게 떨게 한다(맞았을 때, 쏠 때). 설정에서 끌 수 있다.
static func rumble(weak: float, strong: float, seconds: float) -> void:
	if on_pad() and Options.on("vibration"):
		Input.start_joy_vibration(0, weak, strong, seconds)
