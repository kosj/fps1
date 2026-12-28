extends RefCounted
## 설정 화면의 한 줄(이름, 조작, 값)을 만드는 부품. 줄에 올라가거나 초점이 오면 described로 설명을 알린다.
## 줄은 모두 같은 높이와 같은 조작 칸 너비를 써서, 어느 탭이든 오른쪽 조작이 한 줄로 맞는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const Options := preload("res://game/core/options.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const READOUT_WIDTH := 56.0

## 설명을 받을 함수(이름, 설명). 비어 있으면 알리지 않는다.
var on_describe := Callable()
## 설정이 바뀔 때마다 부를 함수(설정 이름).
var on_change := Callable()
## 조작 칸의 너비(좁은 화면에서는 줄인다).
var control_width := 330.0


## 묶음 제목.
func heading(text: String) -> Control:
	var box := MarginContainer.new()
	box.add_theme_constant_override("margin_top", 10)
	box.add_theme_constant_override("margin_bottom", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(UiStyle.caption(text, UiStyle.ACCENT, UiStyle.SIZE_XS))
	return box


## 한 줄의 뼈대. control은 오른쪽 칸을 채운다.
func line(caption: String, help: String, control: Control, readout: Label = null) -> PanelContainer:
	var panel := PanelContainer.new()
	var calm := UiStyle.margins(UiStyle.box(Color(1, 1, 1, 0.035)), 12, 3)
	var lit := UiStyle.margins(UiStyle.stripe_box(Color(1, 1, 1, 0.09), UiStyle.ACCENT, 3), 12, 3)
	panel.add_theme_stylebox_override("panel", calm)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.custom_minimum_size.y = UiScreen.row_height()
	var row := UiStyle.row(12)
	panel.add_child(row)
	var name_label := UiStyle.label(caption, UiStyle.SIZE_S, UiStyle.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.custom_minimum_size.x = 96.0
	row.add_child(name_label)
	var room := control_width
	if readout != null:
		room -= READOUT_WIDTH + 12.0
	control.custom_minimum_size.x = room
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	if readout != null:
		readout.custom_minimum_size.x = READOUT_WIDTH
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(readout)
	var light := func(on: bool) -> void:
		panel.add_theme_stylebox_override("panel", lit if on else calm)
		if on and on_describe.is_valid():
			on_describe.call(caption, help)
	panel.mouse_entered.connect(light.bind(true))
	panel.mouse_exited.connect(func() -> void:
		if not Rect2(Vector2.ZERO, panel.size).has_point(panel.get_local_mouse_position()):
			light.call(false))
	for node: Control in _focusable(control):
		node.focus_entered.connect(light.bind(true))
		node.focus_exited.connect(light.bind(false))
	return panel


## 슬라이더 줄. limits는 (최소, 최대, 간격), show(값)은 오른쪽 글자, apply(값)은 바뀔 때마다.
## late면 손을 놓았을 때만 apply를 부른다(UI 크기처럼 끄는 동안 화면이 움직이면 안 되는 값).
func slider(
	caption: String, help: String, limits: Vector3, value: float, show: Callable, apply: Callable,
	late := false
) -> PanelContainer:
	var bar := HSlider.new()
	bar.min_value = limits.x
	bar.max_value = limits.y
	bar.step = limits.z
	bar.value = value
	bar.custom_minimum_size.y = 30.0
	bar.scrollable = false
	var readout := UiStyle.label(show.call(value), UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD)
	bar.value_changed.connect(func(changed: float) -> void:
		readout.text = show.call(changed)
		if not late or not bar.has_meta("dragging"):
			apply.call(changed))
	if late:
		bar.drag_started.connect(func() -> void: bar.set_meta("dragging", true))
		bar.drag_ended.connect(func(_moved: bool) -> void:
			bar.remove_meta("dragging")
			apply.call(bar.value))
	return line(caption, help, bar, readout)


## 켜고 끄는 줄.
func toggle(caption: String, help: String, on: bool, apply: Callable) -> PanelContainer:
	return choice(caption, help, [[false, "OFF"], [true, "ON"]], on, apply)


## 몇 가지 중 하나를 고르는 줄. choices는 [값, 글자] 목록.
func choice(
	caption: String, help: String, choices: Array, current: Variant, apply: Callable
) -> PanelContainer:
	return line(caption, help, segments(choices, current, apply))


## 이어 붙인 선택 단추.
static func segments(choices: Array, current: Variant, apply: Callable) -> HBoxContainer:
	var row := UiStyle.row(2)
	var group := ButtonGroup.new()
	for item: Array in choices:
		var button := Button.new()
		button.theme_type_variation = "SegmentButton"
		button.toggle_mode = true
		button.button_group = group
		button.text = str(item[1]).to_upper()
		button.button_pressed = item[0] == current
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = UiScreen.row_height() - 6.0
		button.set_meta("value", item[0])
		button.toggled.connect(func(on: bool) -> void:
			if on:
				apply.call(item[0]))
		row.add_child(button)
	return row


## game/core/options.gd에 있는 설정 한 줄. names는 고르는 값마다 보일 글자(참거짓과 슬라이더에는 필요 없다).
func option(key: String, caption: String, help: String, names: Array = []) -> PanelContainer:
	var spec: Array = Options.ALL[key]
	var apply := func(value: Variant) -> void:
		Options.store(key, value)
		if on_change.is_valid():
			on_change.call(key)
	if spec[2] is Vector3:
		var show := percent if (spec[2] as Vector3).z < 0.5 else pixels
		return slider(caption, help, spec[2], float(Options.value(key)), show, apply)
	if spec[1] is bool:
		return toggle(caption, help, Options.on(key), apply)
	var choices: Array = []
	for index in names.size():
		choices.append([spec[2][index], names[index]])
	return choice(caption, help, choices, Options.value(key), apply)


static func percent(value: float) -> String:
	return "%d%%" % roundi(value * 100.0)


static func pixels(value: float) -> String:
	return "%.1f" % value


static func _focusable(node: Node) -> Array:
	var found: Array = []
	if node is Control and (node as Control).focus_mode != Control.FOCUS_NONE:
		found.append(node)
	for child in node.get_children():
		found.append_array(_focusable(child))
	return found
