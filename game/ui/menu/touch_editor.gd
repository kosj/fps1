extends CanvasLayer
## 터치 단추 자리 바꾸기: 실제 크기의 단추를 끌어 옮긴다. 다른 단추를 덮는 자리에 놓으면 빨갛게 보이고
## 손을 떼면 원래 자리로 돌아간다. 옮긴 자리는 바로 저장한다(game/ui/touch_layout.gd).
## 가로로 들고 연 자리와 세로로 들고 연 자리는 따로 저장하고, RESET은 지금 든 방향만 되돌린다.

signal closed

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Options := preload("res://game/core/options.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")

var _preview: TouchControls
var _marks: Control
var _held := ""
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _blocked := false


func _ready() -> void:
	layer = 60
	var back := MenuKit.shade(self, Color(0.05, 0.06, 0.075, 1.0))
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview = TouchControls.new()
	_preview.labels = true
	_preview.preview = true
	add_child(_preview)
	_marks = Control.new()
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.gui_input.connect(_on_input)
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	var box := UiStyle.column(8)
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var inset := UiScreen.insets(self)
	box.position = Vector2(inset.x + 18.0, inset.y + 14.0)
	add_child(box)
	box.add_child(UiStyle.label("MOVE THE BUTTONS", UiStyle.SIZE_L, Color.WHITE,
		UiStyle.display_font()))
	# 세로로 들면 위쪽 단추 두 줄 옆이라 글이 좁게 접힌다.
	var text := MenuKit.note("Drag a button to its new place. Upright and sideways are kept apart.",
		UiStyle.TEXT_DIM, UiStyle.SIZE_S)
	text.custom_minimum_size.x = minf(UiScreen.view(self).x - inset.x - inset.z - 190.0, 330.0)
	box.add_child(text)
	var row := UiStyle.row(8)
	box.add_child(row)
	var done := MenuKit.icon_button("DONE", "check", "PrimaryButton")
	done.pressed.connect(close)
	MenuKit.first_focus(done)
	row.add_child(done)
	var reset := MenuKit.icon_button("RESET", "rotate-left")
	reset.pressed.connect(func() -> void: TouchLayout.store({}, _is_tall()))
	row.add_child(reset)


func _is_tall() -> bool:
	return TouchLayout.is_tall(_preview.size)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	closed.emit()
	queue_free()


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index != MOUSE_BUTTON_LEFT:
			return
		if click.pressed:
			_grab(click.position - _preview.position)
		else:
			_drop()
	elif event is InputEventMouseMotion and not _held.is_empty():
		move_to((event as InputEventMouseMotion).position - _preview.position)
	_marks.queue_redraw()


func _grab(at: Vector2) -> void:
	var layout := _preview.places()
	for button: String in TouchLayout.ACTIONS:
		if at.distance_to(layout[button][0]) <= float(layout[button][1]):
			_held = button
			_from = layout[button][0]
			_at = _from


## 잡은 단추를 옮긴다.
func move_to(at: Vector2) -> void:
	var layout := _preview.places()
	_at = TouchLayout.keep_inside(at, float(layout[_held][1]), _preview.size)
	_blocked = not TouchLayout.overlapping(layout, _held, _at).is_empty()
	layout[_held][0] = _at


func _drop() -> void:
	if _held.is_empty():
		return
	if _blocked:
		_preview.places()[_held][0] = _from
	else:
		var moved := TouchLayout.moved(_is_tall())
		moved[_held] = TouchLayout.reach_of(_at, _preview.size, Options.on("touch_left"))
		TouchLayout.store(moved, _is_tall())
	_held = ""
	_blocked = false


func _draw_marks() -> void:
	if _held.is_empty():
		return
	var radius := float(_preview.places()[_held][1]) + 6.0
	_marks.draw_arc(_at + _preview.position, radius, 0.0, TAU, 48,
		UiStyle.ENEMY if _blocked else UiStyle.GOOD, 4.0, true)
