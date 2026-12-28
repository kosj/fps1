extends Node
## 입력 액션을 코드로 등록하고(키는 game/core/key_bindings.gd), 지금 쓰는 입력 장치를 지켜본다.
## 자동 로드 하나뿐이다. 화면은 device를 보고 안내 문구를 키 이름, 패드 버튼, 터치 중에서 고른다.
## 게임패드나 방향 키로 메뉴를 다룰 수 있게, 초점이 없을 때 방향을 누르면 첫 단추에 초점을 준다.

signal device_changed

const KeyBindings := preload("res://game/core/key_bindings.gd")
const KEYS := "keys"
const PAD := "pad"
const TOUCH := "touch"
const NAVIGATION := ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]
## 스틱을 이만큼 밀어야 패드를 쓰는 것으로 본다(가만히 둔 스틱의 떨림은 무시한다).
const STICK_WAKE := 0.5

## 마지막으로 쓴 장치.
static var device := KEYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	KeyBindings.apply()


func _input(event: InputEvent) -> void:
	var used := device_of(event)
	if not used.is_empty() and used != device:
		device = used
		device_changed.emit()
	for action: String in NAVIGATION:
		if event.is_action_pressed(action):
			_focus_something()
			return


## 쓰는 장치가 바뀔 때마다 node의 call을 부른다(키 이름을 그린 화면이 다시 그리게).
## node가 트리에 있어야 한다. 자동 로드가 없는 단위 테스트에서는 아무 일도 하지 않는다.
static func follow_device(node: Node, call: Callable) -> void:
	var setup := node.get_node_or_null(^"/root/InputSetup")
	if setup != null and not setup.is_connected(&"device_changed", call):
		setup.connect(&"device_changed", call)


## 입력이 온 장치. 알 수 없거나 무시할 입력이면 빈 글자.
static func device_of(event: InputEvent) -> String:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return TOUCH
	if event is InputEventJoypadButton:
		return PAD
	if event is InputEventJoypadMotion:
		return PAD if absf((event as InputEventJoypadMotion).axis_value) > STICK_WAKE else ""
	if event is InputEventKey:
		return KEYS
	# 터치는 흉내 낸 마우스 입력으로도 들어온다.
	if event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		return KEYS
	return ""


## 초점이 없으면 화면에 보이는 첫 단추(없으면 켜 둔 단추)에 초점을 준다.
func _focus_something() -> void:
	var viewport := get_viewport()
	if viewport.gui_get_focus_owner() != null:
		return
	var first: Control = null
	for node in get_tree().get_nodes_in_group(&"menu_focus"):
		var control := node as Control
		if control != null and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
			first = control
	if first != null:
		first.grab_focus()
