extends PanelContainer
## 사격장의 위 가운데 칸(점수판 자리): 조작을 익히는 단계의 목록과 지금 할 일, 다 하면 START MATCH.
## 단계의 규칙과 글은 drill_rules.gd, 한 일을 세는 것은 game/match/range_course.gd.
## - 넓으면 단계 이름을 모두 적고, 좁으면(휴대폰) 번호 칸으로 줄이고 지금 할 단계의 이름만 적는다.
## - 전에 다 해 봤거나 팁을 끈 사람에게는 경기 시작 단추만 보인다.
## - 마우스를 잡고 조작하는 중에는 단추를 누를 수 없으므로 Enter(패드는 점수판 단추)로도 시작한다.

signal start_requested

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const DrillRules := preload("res://game/ui/hud/drill_rules.gd")
const HintRules := preload("res://game/ui/hud/hint_rules.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const Options := preload("res://game/core/options.gd")
## 이보다 넓으면 단계 이름을 모두 적는다.
const WIDE := 640.0
const TILE := 24.0
## 방금 한 단계를 초록색으로 보여 주는 시간(초).
const PRAISE := 0.8

## 쓸 수 있는 너비(hud_layout.gd가 정한다).
var room := 600.0:
	set(value):
		if absf(value - room) > 1.0:
			room = value
			_build()
## 화면 단추로 조작하는 중인지(hud.gd가 정한다).
var touch := false:
	set(value):
		if value != touch:
			touch = value
			_build()

var _seen := {}
## 지금 적어 둔 단계와, 방금 해서 칭찬하는 중인 단계.
var _step := ""
var _praised := ""
var _praise_left := 0.0
var _short_form := false
var _begun := false
var _style: StyleBoxFlat
var _button: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style = UiStyle.stripe_box(Color(0.03, 0.035, 0.045, 0.88), UiStyle.ACCENT, 3)
	add_theme_stylebox_override("panel", UiStyle.margins(_style, 14, 7))
	_short_form = DrillRules.was_finished() or not Options.on("hints")
	_step = "" if _short_form else str(DrillRules.STEPS[0])
	_build()


func _ready() -> void:
	InputSetup.follow_device(self, _build)


## 다 했는지(또는 전에 다 해 봤는지). 이때 경기 시작 단추가 보인다.
func is_finished() -> bool:
	return _step.is_empty() and _praised.is_empty()


## 지금 권하는 단계(없으면 빈 글자).
func step() -> String:
	return _step


## 플레이어가 한 일을 받는다(range_course.gd가 매 틱 부른다).
func follow(seen: Dictionary, delta: float) -> void:
	if _praise_left > 0.0:
		_praise_left -= delta
		if _praise_left <= 0.0:
			_praised = ""
			_build()
	if _short_form:
		return
	if DrillRules.count_done(seen) == DrillRules.count_done(_seen):
		return
	for done: String in DrillRules.COVERS:
		if DrillRules.is_done(done, seen) and not DrillRules.is_done(done, _seen):
			HintRules.remember(DrillRules.COVERS[done])
	_seen = seen.duplicate()
	var next := DrillRules.current(_seen)
	if next != _step:
		_praised = _step
		_praise_left = PRAISE
		_step = next
	if next.is_empty():
		DrillRules.finish()
	_build()


## 경기를 시작한다(단추, Enter, 패드 단추, 일시 정지 화면). 두 번 눌러도 한 번만 알린다.
func start() -> void:
	if _begun:
		return
	_begun = true
	start_requested.emit()


func _input(event: InputEvent) -> void:
	# 엄지로 스틱을 잡고 있으면 둘째 손가락은 마우스로 흉내 내지지 않아 단추가 눌리지 않는다.
	var tap := event as InputEventScreenTouch
	if tap != null and tap.pressed and _button != null and _button.is_visible_in_tree() \
			and _button.get_global_rect().has_point(tap.position):
		get_viewport().set_input_as_handled()
		start()


func _unhandled_input(event: InputEvent) -> void:
	if _button == null or not _button.is_visible_in_tree():
		return
	var key := event as InputEventKey
	var pressed := key != null and key.pressed and not key.echo \
		and key.keycode in [KEY_ENTER, KEY_KP_ENTER]
	if event is InputEventJoypadButton and event.is_action_pressed("scoreboard"):
		pressed = true
	if pressed:
		get_viewport().set_input_as_handled()
		start()


func _device() -> String:
	return "touch" if touch else InputSetup.device.replace("touch", "keys")


func _build() -> void:
	MenuKit.clear(self)
	_button = null
	_style.border_color = UiStyle.GOOD if not _praised.is_empty() else UiStyle.ACCENT
	var column := UiStyle.column(6)
	add_child(column)
	if not _short_form:
		column.add_child(_tiles())
	if is_finished():
		column.add_child(_ending())
	else:
		column.add_child(_instruction(_praised if not _praised.is_empty() else _step))


## 단계 목록. 한 것은 초록 표시, 지금 할 것은 호박색, 남은 것은 흐리게.
func _tiles() -> Control:
	var row := UiStyle.row(12 if room >= WIDE else 5)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for index in DrillRules.STEPS.size():
		var step_name: String = DrillRules.STEPS[index]
		var done := DrillRules.is_done(step_name, _seen)
		var color := UiStyle.GOOD if done else (UiStyle.ACCENT if step_name == _step
			else UiStyle.TEXT_DIM)
		var item := UiStyle.row(6)
		var tile := UiStyle.panel(UiStyle.box(Color(color, 0.18), color, 1))
		tile.custom_minimum_size = Vector2(TILE, TILE)
		var mark := UiStyle.icon("check", UiStyle.SIZE_XS, color) if done \
			else UiStyle.label(str(index + 1), UiStyle.SIZE_XS, color, UiStyle.FONT_BOLD)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.add_child(mark)
		item.add_child(tile)
		if room >= WIDE:
			item.add_child(UiStyle.label(DrillRules.TITLES[step_name], UiStyle.SIZE_XS, color,
				UiStyle.FONT_BOLD))
		row.add_child(item)
	return row


## 지금 할 일 한 줄: 누를 키와 문구. 막 해냈으면 그 말을 초록색 표시와 함께 잠깐 둔다.
func _instruction(shown: String) -> Control:
	var row := UiStyle.row(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var parts := DrillRules.text(shown, _device())
	var used := 0.0
	if not _praised.is_empty():
		row.add_child(UiStyle.icon("check", UiStyle.SIZE_M, UiStyle.GOOD))
	for key: String in parts[0]:
		row.add_child(KeyCap.new(key))
	for child: Control in row.get_children():
		used += child.get_combined_minimum_size().x + 6.0
	var text := UiStyle.label(parts[1], UiStyle.SIZE_S, UiStyle.TEXT)
	row.add_child(text)
	MenuKit.wrap(text, room - used - 32.0)
	return row


func _ending() -> Control:
	var narrow := room < WIDE
	var line: BoxContainer = UiStyle.column(6) if narrow and not _short_form else UiStyle.row(12)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	var said := "PRACTICE" if _short_form else "That is everything. Keep practising, or"
	if not (narrow and _short_form):
		var text := UiStyle.label("You are ready." if narrow else said, UiStyle.SIZE_S,
			UiStyle.TEXT, UiStyle.FONT_BOLD if _short_form else null)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(text)
	_button = MenuKit.icon_button("START MATCH", "play", "PrimaryButton")
	_button.custom_minimum_size.y = UiScreen.tap(40.0)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.focus_mode = Control.FOCUS_NONE
	_button.pressed.connect(start)
	var press := UiStyle.row(10)
	press.alignment = BoxContainer.ALIGNMENT_CENTER
	press.add_child(_button)
	line.add_child(press)
	if not touch:
		press.add_child(KeyCap.new("ENTER" if _device() == "keys"
			else KeyBindings.label("scoreboard", KeyBindings.PAD)))
	return line
