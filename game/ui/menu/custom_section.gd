extends VBoxContainer
## 시작 화면의 CUSTOM 판: 커스텀 게임(Call of Duty의 사설 경기)의 규칙을 고른다.
## - 왼쪽: 미리 만든 규칙(개인전, 건 게임, 생존 ...)과 내 규칙을 저장하는 칸 셋(SAVE RULES).
## - 오른쪽: 방식과 맵, 네 묶음(MATCH, PLAYERS, COMBAT, WEAPONS)의 규칙 줄. 줄마다 < 값 > 로 바꾸고,
##   기본값과 다른 값은 호박색이다. 지금 방식에서 뜻이 없는 규칙은 흐리게 하고 눌리지 않는다.
## - 아래: 규칙을 글자로 줄인 공유 코드(붙여 넣으면 그 규칙이 된다)와 START.
## 휴대폰(compact)에서는 미리 만든 규칙이 위쪽 한 줄로 간다. 규칙은 game/match/custom_rules.gd.

signal start_requested(rules: CustomRules)

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const LAST_KEY := "custom/last"
const SLOT_KEY := "custom/slot_%d"
const SLOTS := 3
const VALUE_WIDTH := 176.0

## 지금 고른 규칙.
var rules: CustomRules
var start_button: Button
var code_edit: LineEdit

var _compact := false
var _presets: Array = []
var _slots: Array = []
var _tabs: Array = []
var _pages: Array = []
## 규칙 이름 -> [줄, 값 글자, 버튼들].
var _rows := {}
var _title: Label
var _summary: Label
var _about: Label
var _status: Label
## 저장할 칸(0부터).
var _slot := 0


func _init(compact: bool) -> void:
	_compact = compact
	add_theme_constant_override("separation", 6 if compact else 10)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var saved: CustomRules = CustomCode.decode(str(Settings.read(LAST_KEY, "")))
	rules = saved if saved != null else CustomPresets.rules(0)
	var editor := _editor()
	if compact:
		add_child(_preset_strip())
		add_child(editor)
	else:
		var row := UiStyle.row(18)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(row)
		row.add_child(_preset_column())
		row.add_child(editor)
	add_child(_bottom_row())
	_show_tab(0)
	refresh()


## 규칙을 통째로 바꾼다(미리 만든 규칙, 저장 칸, 공유 코드, 주소창의 ?custom=).
func load_rules(wanted: CustomRules) -> void:
	rules = wanted.copy()
	rules.custom = true
	refresh()


## 화면의 모든 글자와 상태를 지금 규칙에 맞춘다.
func refresh() -> void:
	var preset := CustomPresets.find(rules)
	for index in _presets.size():
		(_presets[index] as Button).set_pressed_no_signal(index == preset)
	for key: String in _rows:
		var row: Array = _rows[key]
		var works := rules.applies(key)
		(row[0] as Control).modulate.a = 1.0 if works else 0.35
		(row[1] as Label).text = rules.label(key)
		(row[1] as Label).add_theme_color_override("font_color",
			UiStyle.TEXT if rules.is_default(key) else UiStyle.ACCENT)
		for button: Button in row[2]:
			button.disabled = not works
	var code := CustomCode.encode(rules)
	if not code_edit.has_focus():
		code_edit.text = code
	Settings.write(LAST_KEY, code)
	_title.text = str(CustomPresets.PRESETS[preset][0]) if preset >= 0 else "YOUR RULES"
	_about.text = str(CustomPresets.PRESETS[preset][2]) if preset >= 0 else _changes_text()
	_summary.text = _teams_text()
	for index in SLOTS:
		_refresh_slot(index)


## 직접 바꾼 규칙이면 설명 대신 바꾼 규칙을 나열한다.
func _changes_text() -> String:
	var parts: Array = rules.changes().map(func(row: Array) -> String:
		return "%s %s" % [row[0], str(row[1]).to_lower()])
	return "Standard rules" if parts.is_empty() else ", ".join(PackedStringArray(parts))


func _teams_text() -> String:
	var enemies := int(rules.value("enemies"))
	var changed := rules.changes().size()
	var tail := "  ·  %d RULE%s CHANGED" % [changed, "" if changed == 1 else "S"]
	if rules.is_solo():
		return "YOU VS %d%s" % [enemies, tail]
	return "%d VS %d%s" % [int(rules.value("allies")) + 1, enemies, tail]


# ---------------------------------------------------------------- 왼쪽(휴대폰은 위): 미리 만든 규칙


func _preset_column() -> Control:
	var column := UiStyle.column(4)
	column.custom_minimum_size.x = 236.0
	for index in CustomPresets.PRESETS.size():
		column.add_child(_preset_button(index))
	column.add_child(UiStyle.spacer(0.0, 0.0, false))
	column.add_child(_slot_head())
	column.add_child(_slot_row())
	return column


func _preset_strip() -> Control:
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size.y = 42.0
	var row := UiStyle.row(6)
	scroll.add_child(row)
	for index in CustomPresets.PRESETS.size():
		row.add_child(_preset_button(index))
	row.add_child(_slot_row())
	row.add_child(_slot_head())
	return scroll


func _preset_button(index: int) -> Button:
	var preset: Array = CustomPresets.PRESETS[index]
	var button := Button.new()
	button.theme_type_variation = "CardButton"
	button.toggle_mode = true
	button.tooltip_text = preset[2]
	button.custom_minimum_size = Vector2(0.0, 40.0 if _compact else 30.0)
	button.pressed.connect(func() -> void: load_rules(CustomPresets.rules(index)))
	var row := UiStyle.row(9)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.add_child(UiStyle.icon(preset[1], UiStyle.SIZE_S, UiStyle.ACCENT))
	var title := UiStyle.label(preset[0], UiStyle.SIZE_S, Color.WHITE, UiStyle.FONT_BOLD)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	if _compact:
		# 줄이 스크롤되므로 글자 너비만큼 자리를 잡아 준다.
		button.custom_minimum_size.x = 50.0 + UiStyle.FONT_BOLD.get_string_size(
			preset[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_S).x
	_presets.append(button)
	return button


## "MY RULES"와 저장 버튼: 지금 규칙을 고른 칸에 넣는다.
func _slot_head() -> Control:
	var row := UiStyle.row(4)
	var caption := UiStyle.caption("My rules")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not _compact:
		row.add_child(caption)
	var save := Button.new()
	save.text = "SAVE RULES"
	save.theme_type_variation = "GhostButton"
	save.pressed.connect(_save_slot)
	row.add_child(save)
	return row


## 내 규칙을 저장하는 칸들. 누르면 그 칸을 고르고, 들어 있는 규칙이 있으면 불러온다.
func _slot_row() -> Control:
	var row := UiStyle.row(4)
	var group := ButtonGroup.new()
	for index in SLOTS:
		var button := Button.new()
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index == _slot
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(76.0, 0.0)
		button.clip_text = true
		button.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
		button.pressed.connect(_open_slot.bind(index))
		row.add_child(button)
		_slots.append(button)
	return row


func _saved_in(index: int) -> CustomRules:
	return CustomCode.decode(str(Settings.read(SLOT_KEY % (index + 1), "")))


func _refresh_slot(index: int) -> void:
	var saved := _saved_in(index)
	var button: Button = _slots[index]
	button.text = "EMPTY" if saved == null else saved.label("mode")
	button.tooltip_text = "" if saved == null else CustomCode.encode(saved)


func _open_slot(index: int) -> void:
	_slot = index
	var saved := _saved_in(index)
	if saved != null:
		load_rules(saved)
	else:
		_say("SLOT %d IS EMPTY, SAVE HERE" % (index + 1))


func _save_slot() -> void:
	Settings.write(SLOT_KEY % (_slot + 1), CustomCode.encode(rules))
	_refresh_slot(_slot)
	_say("SAVED TO SLOT %d" % (_slot + 1))


# ---------------------------------------------------------------- 오른쪽: 규칙 줄


func _editor() -> Control:
	var column := UiStyle.column(6 if _compact else 9)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var head := UiStyle.row(12)
	column.add_child(head)
	_title = UiStyle.label("", UiStyle.SIZE_L, Color.WHITE, UiStyle.display_font())
	head.add_child(_title)
	_summary = UiStyle.caption("", UiStyle.TEXT_DIM)
	_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_summary)
	_about = UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT_DIM)
	_about.clip_text = true
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_about)
	var tabs := UiStyle.row(4)
	column.add_child(tabs)
	var group := ButtonGroup.new()
	for index in CustomRules.GROUPS.size():
		var tab := Button.new()
		tab.text = CustomRules.GROUPS[index]
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show_tab.bind(index))
		tabs.add_child(tab)
		_tabs.append(tab)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var holder := UiStyle.column(0)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(holder)
	for group_name: String in CustomRules.GROUPS:
		var page := UiStyle.column(4)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for field: Array in CustomRules.fields_in(group_name):
			page.add_child(_rule_row(field))
		holder.add_child(page)
		_pages.append(page)
	return column


func _show_tab(index: int) -> void:
	for at in _pages.size():
		(_pages[at] as Control).visible = at == index
		(_tabs[at] as Button).set_pressed_no_signal(at == index)


func _rule_row(field: Array) -> Control:
	var key := str(field[0])
	var style := UiStyle.box(Color(1.0, 1.0, 1.0, 0.045))
	var plate := UiStyle.panel(UiStyle.margins(style, 12, 2))
	plate.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := UiStyle.row(4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	plate.add_child(row)
	var title := UiStyle.label(str(field[3]), UiStyle.SIZE_M, UiStyle.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.clip_text = true
	row.add_child(title)
	var before := _arrow("chevron-left", key, -1)
	row.add_child(before)
	var value := UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD)
	value.custom_minimum_size.x = VALUE_WIDTH
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(value)
	var after := _arrow("chevron-right", key, 1)
	row.add_child(after)
	_rows[key] = [plate, value, [before, after]]
	return plate


func _arrow(icon_name: String, key: String, by: int) -> Button:
	var button := Button.new()
	button.text = UiStyle.glyph(icon_name)
	button.add_theme_font_override("font", UiStyle.FONT_ICONS)
	button.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
	button.custom_minimum_size = Vector2(44.0, 36.0 if _compact else 30.0)
	button.pressed.connect(func() -> void:
		rules.step(key, by)
		refresh())
	return button


# ---------------------------------------------------------------- 아래: 공유 코드와 시작


func _bottom_row() -> Control:
	var row := UiStyle.row(8)
	row.add_child(UiStyle.caption("Code"))
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "PASTE A CODE"
	code_edit.custom_minimum_size.x = 150.0
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	code_edit.select_all_on_focus = true
	code_edit.text_changed.connect(_on_code_typed)
	code_edit.focus_exited.connect(refresh)
	row.add_child(code_edit)
	var copy := Button.new()
	copy.text = "COPY LINK" if OS.has_feature("web") else "COPY"
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	copy.pressed.connect(_on_copy)
	row.add_child(copy)
	_status = UiStyle.caption("", UiStyle.GOOD)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_status)
	start_button = MenuKit.icon_button("START CUSTOM GAME", "play", "PrimaryButton")
	start_button.custom_minimum_size = Vector2(250.0, 44.0 if _compact else 50.0)
	start_button.pressed.connect(func() -> void: start_requested.emit(rules.copy()))
	row.add_child(start_button)
	return row


func _on_code_typed(text: String) -> void:
	var typed: CustomRules = CustomCode.decode(text)
	if typed != null:
		load_rules(typed)
		_say("CODE LOADED")
	else:
		_say("NOT A VALID CODE", UiStyle.enemy())


func _on_copy() -> void:
	var text := CustomCode.encode(rules)
	if OS.has_feature("web"):
		var page := str(JavaScriptBridge.eval("location.origin + location.pathname", true))
		text = "%s?custom=%s" % [page, text]
	DisplayServer.clipboard_set(text)
	_say("COPIED")


func _say(text: String, color := UiStyle.GOOD) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
