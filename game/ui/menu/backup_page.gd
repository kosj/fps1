extends VBoxContainer
## CAREER의 BACKUP 탭: 기록을 코드로 복사하고, 다른 기기나 예전에 적어 둔 코드를 붙여 넣어 되돌린다.
## 붙여 넣으면 무엇이 들었는지 먼저 보여 주고, 단추를 한 번 더 눌러야 지금 기록과 바꾼다.
## 코드의 모양은 game/match/save_code.gd가 정한다.

## 기록을 되돌렸다. 메뉴가 이름과 레벨을 새로 그려야 한다.
signal restored

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const SaveCode := preload("res://game/match/save_code.gd")
const CareerPages := preload("res://game/ui/menu/career_pages.gd")

var code_view: LineEdit
var code_edit: LineEdit
var load_button: Button

var _status: Label
var _found := {}


func _init(room: float) -> void:
	add_theme_constant_override("separation", 12)
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_plate("Keep your progress",
		"Your level lives only on this device. Copy the code and keep it somewhere safe.",
		_copy_line(room)))
	add_child(_plate("Load a code",
		"Paste a code from another device. It replaces the progress on this one.",
		_load_line(room)))
	_status = MenuKit.note("", UiStyle.TEXT)
	add_child(_status)


## 붙여 넣은 글자를 읽어 무엇이 들었는지 보인다.
func read_code(text: String) -> void:
	_found = SaveCode.decode(text)
	load_button.disabled = _found.is_empty()
	if text.strip_edges().is_empty():
		_status.text = ""
	elif _found.is_empty():
		_say("That is not a complete save code", UiStyle.enemy())
	else:
		_say("This code holds: %s" % SaveCode.describe(_found), UiStyle.ACCENT)


func _plate(title: String, about: String, line: Control) -> Control:
	var panel := CareerPages.card()
	var column := UiStyle.column(7)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(column)
	column.add_child(UiStyle.caption(title, UiStyle.ACCENT, UiStyle.SIZE_S))
	column.add_child(MenuKit.note(about, UiStyle.TEXT_DIM, UiStyle.SIZE_XS))
	column.add_child(line)
	return panel


func _copy_line(room: float) -> Control:
	var line: BoxContainer = UiStyle.row(8) if room >= 480.0 else UiStyle.column(6)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	code_view = _field("")
	code_view.editable = false
	code_view.text = SaveCode.make()
	line.add_child(code_view)
	var copy := MenuKit.icon_button("COPY CODE", "copy")
	copy.custom_minimum_size.y = UiScreen.tap(40.0)
	copy.pressed.connect(func() -> void:
		code_view.text = SaveCode.make()
		DisplayServer.clipboard_set(code_view.text)
		_say("Copied. Paste it into a note or a message to yourself.", UiStyle.GOOD))
	line.add_child(copy)
	return line


func _load_line(room: float) -> Control:
	var line: BoxContainer = UiStyle.row(8) if room >= 480.0 else UiStyle.column(6)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	code_edit = _field("Paste a save code here")
	code_edit.text_changed.connect(read_code)
	line.add_child(code_edit)
	load_button = MenuKit.icon_button("LOAD IT", "check", "PrimaryButton")
	load_button.custom_minimum_size.y = UiScreen.tap(40.0)
	load_button.disabled = true
	load_button.pressed.connect(func() -> void:
		SaveCode.restore(_found)
		restored.emit())
	line.add_child(load_button)
	return line


static func _field(hint: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.max_length = SaveCode.MAX_LENGTH
	field.custom_minimum_size.y = UiScreen.tap(40.0)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.set_meta("may_trim", true)
	return field


func _say(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
