extends PanelContainer
## 키 하나를 그린 작은 자판 모양(도움말, 팁, 킬스트릭 칸).
## of_action으로 만들면 글자가 정해 둔 키를 따르고, 키보드와 패드를 바꿔 쥘 때마다 스스로 바뀐다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const InputSetup := preload("res://game/core/input_setup.gd")

var _label: Label
var _action := ""


func _init(text := "", size := UiStyle.SIZE_XS) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := UiStyle.box(Color(0.93, 0.95, 0.97), Color(0.55, 0.59, 0.65), 0, 3)
	style.border_width_bottom = 2
	add_theme_stylebox_override("panel", UiStyle.margins(style, 7, 1))
	_label = UiStyle.label(text, size, Color(0.07, 0.08, 0.1), UiStyle.FONT_BOLD)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size.x = 12.0
	add_child(_label)


## 이 동작에 정해 둔 키를 늘 따라가는 자판.
static func of_action(action: String, size := UiStyle.SIZE_XS) -> PanelContainer:
	var made := new(key_of(action), size)
	made._action = action
	return made


func _ready() -> void:
	if not _action.is_empty():
		InputSetup.follow_device(self, refresh)


## 동작에 정해 둔 키를 다시 읽는다(키를 바꿨을 때).
func refresh() -> void:
	set_text(key_of(_action))


func set_text(text: String) -> void:
	if _label.text != text:
		_label.text = text


## 동작에 정해 둔 키 이름. 패드를 쓰는 중이면 패드 단추 이름.
static func key_of(action: String) -> String:
	var pad := InputSetup.device == InputSetup.PAD
	return KeyBindings.label(action, KeyBindings.PAD if pad else KeyBindings.KEYBOARD)
