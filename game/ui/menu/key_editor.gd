extends VBoxContainer
## 키 바꾸기 표: 동작마다 키보드·마우스 칸과 게임패드 칸. 칸을 누르고 새 키를 누르면 바뀐다.
## 다른 동작이 쓰던 키를 고르면 두 동작의 키를 맞바꾸고 그 사실을 알린다(told). Esc는 취소.

signal told(message: String)
signal changed

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const WAITING := "PRESS..."

var _slots := {}
var _waiting: Button
var _wide := true


func _init(wide: bool) -> void:
	_wide = wide
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_PASS
	for group: Array in KeyBindings.GROUPS:
		add_child(_heading(group[0]))
		for row: Array in group[1]:
			add_child(_row(row[0], row[1]))
	var reset := Button.new()
	reset.text = "RESET ALL KEYS"
	reset.custom_minimum_size.y = UiScreen.row_height()
	reset.size_flags_horizontal = Control.SIZE_SHRINK_END
	reset.pressed.connect(func() -> void:
		KeyBindings.reset()
		_refresh()
		told.emit("All keys are back to their defaults."))
	add_child(reset)
	_refresh()


## 지금 새 키를 기다리는 중인지(이때 화면을 닫는 Esc를 먼저 먹는다).
func is_waiting() -> bool:
	return _waiting != null


func _input(event: InputEvent) -> void:
	if _waiting == null or not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_stop()
		return
	var action := str(_waiting.get_meta("action"))
	var kind := int(_waiting.get_meta("kind"))
	var code := KeyBindings.code_of(event, kind)
	if code.is_empty():
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	assign(action, code, kind)
	_stop()


## 키를 정하고 결과를 알린다.
func assign(action: String, code: String, kind := KeyBindings.KEYBOARD) -> void:
	var swapped := KeyBindings.bind(action, code, kind)
	var name := KeyBindings.text(code)
	if swapped == "!":
		told.emit("%s is reserved for the pause menu." % name)
	elif swapped.is_empty():
		told.emit("%s is now %s." % [KeyBindings.title(action), name])
	else:
		told.emit("%s is now %s. %s took %s." % [KeyBindings.title(action), name,
			KeyBindings.title(swapped), KeyBindings.label(swapped, kind)])
	_refresh()
	changed.emit()


func _stop() -> void:
	_waiting = null
	_refresh()


func _refresh() -> void:
	for action: String in _slots:
		for kind in 2:
			var button: Button = _slots[action][kind]
			button.text = KeyBindings.label(action, kind)
			button.button_pressed = false


func _listen(button: Button) -> void:
	_refresh()
	_waiting = button
	button.text = WAITING
	button.button_pressed = true
	told.emit("Press the new key, or Esc to cancel.")


func _heading(text: String) -> Control:
	var row := UiStyle.row(8)
	row.custom_minimum_size.y = 34.0
	var name_label := UiStyle.caption(text, UiStyle.ACCENT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	row.add_child(name_label)
	for icon_name: String in ["keyboard", "gamepad"]:
		var mark := UiStyle.icon(icon_name, UiStyle.SIZE_S, UiStyle.TEXT_DIM)
		mark.custom_minimum_size.x = _slot_width()
		mark.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		row.add_child(mark)
	return row


func _row(action: String, title: String) -> Control:
	var panel := UiStyle.panel(UiStyle.margins(UiStyle.box(Color(1, 1, 1, 0.035)), 12, 2))
	var row := UiStyle.row(8)
	panel.add_child(row)
	var name_label := UiStyle.label(title, UiStyle.SIZE_S)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_label)
	var pair: Array = []
	for kind in 2:
		var button := Button.new()
		button.theme_type_variation = "SegmentButton"
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(_slot_width(), UiScreen.row_height() - 6.0)
		button.clip_text = true
		button.set_meta("action", action)
		button.set_meta("kind", kind)
		button.disabled = action in KeyBindings.LOCKED
		button.pressed.connect(_listen.bind(button))
		row.add_child(button)
		pair.append(button)
	_slots[action] = pair
	return panel


func _slot_width() -> float:
	return 130.0 if _wide else 92.0
