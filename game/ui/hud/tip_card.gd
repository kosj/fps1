extends PanelContainer
## 처음 하는 사람에게 보이는 한 줄 팁(무엇을 언제 보일지는 hint_rules.gd). 누를 키를 자판 모양으로 붙인다.
## 한 번에 하나, 한 번만. 다 봤거나 설정에서 껐으면 아무 일도 하지 않는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const HintRules := preload("res://game/ui/hud/hint_rules.gd")
const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
## 팁 사이에 쉬는 시간(초).
const PAUSE := 1.2

## 쓸 수 있는 너비(hud_layout.gd가 정한다). 더 길면 줄을 바꾼다.
var room := 600.0
## 다른 것이 같은 자리를 쓰는 동안 숨는다(시간도 흐르지 않는다).
var yields := false

var _row: HBoxContainer
var _text: Label
var _hint := ""
## 떠 있는 팁을 만들 때 받은 [state, mode]. 장치가 바뀌면 이것으로 다시 만든다.
var _shown_for := []
var _shown := 0.0
var _rest := 1.0
var _seen := {}
var _on := true
var _revision := -1
var _moved := 0.0
var _sprinted := 0.0
var _alive_for := 0.0
var _fired := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := UiStyle.stripe_box(Color(0.03, 0.035, 0.045, 0.88), UiStyle.ACCENT, 3)
	add_theme_stylebox_override("panel", UiStyle.margins(style, 14, 6))
	_row = UiStyle.row(5)
	add_child(_row)
	_text = UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT)
	visible = false


func _ready() -> void:
	InputSetup.follow_device(self, _on_device_changed)


## 키보드와 패드를 바꿔 쥐면 떠 있는 팁의 키 이름도 바꾼다.
func _on_device_changed() -> void:
	if not _hint.is_empty() and not _shown_for.is_empty():
		_fill(_shown_for[0], _shown_for[1])


## 매 프레임 부른다. state는 player가 채운 것(hud.gd의 _tip_state).
func tick(delta: float, state: Dictionary, mode: String) -> void:
	if _revision != Settings.revision:
		_revision = Settings.revision
		_on = Options.on("hints")
		_seen = HintRules.seen()
	if not _on or _seen.size() >= HintRules.ORDER.size():
		visible = false
		return
	_learn(delta, state)
	if _hint.is_empty():
		_rest -= delta
		if _rest <= 0.0:
			_show(HintRules.pick(state, _seen), state, mode)
		return
	visible = not yields
	if yields:
		return
	_shown += delta
	modulate.a = clampf(_shown * 5.0, 0.0, 1.0)
	if HintRules.is_done(_hint, state, _shown):
		_seen[_hint] = true
		HintRules.remember(_hint)
		_hint = ""
		_rest = PAUSE
		visible = false


## 살아 있는 동안 해 본 것을 쌓아 state에 더한다.
func _learn(delta: float, state: Dictionary) -> void:
	if bool(state.get("dead", false)):
		_alive_for = 0.0
		_sprinted = 0.0
	else:
		_alive_for += delta
	var speed := float(state.get("speed", 0.0))
	_moved += speed * delta
	if bool(state.get("sprint", false)):
		_sprinted += delta
	_fired = _fired or bool(state.get("firing", false))
	state["moved"] = _moved
	state["sprinting"] = _sprinted
	state["seconds"] = _alive_for
	state["fired"] = _fired


func _show(hint: String, state: Dictionary, mode: String) -> void:
	if hint.is_empty():
		return
	_hint = hint
	_shown = 0.0
	_shown_for = [state, mode]
	_fill(state, mode)
	modulate.a = 0.0
	visible = true


## 팁의 키 그림과 글. 지금 쓰는 장치에 맞춘다.
func _fill(state: Dictionary, mode: String) -> void:
	var device: String = InputSetup.device
	if bool(state.get("touch", false)):
		device = "touch"
	var parts := HintRules.text(_hint, device, mode, int(state.get("streak", 0)))
	for child in _row.get_children():
		_row.remove_child(child)
		if child != _text:
			child.queue_free()
	for key: String in parts[0]:
		_row.add_child(KeyCap.new(key))
	_text.text = parts[1]
	_row.add_child(_text)
	var keys := 0.0
	for child: Control in _row.get_children():
		if child != _text:
			keys += child.get_combined_minimum_size().x + 5.0
	MenuKit.wrap(_text, room - keys - 32.0)
