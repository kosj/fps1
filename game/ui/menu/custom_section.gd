extends VBoxContainer
## 시작 화면의 CUSTOM 판: 커스텀 게임(Call of Duty의 사설 경기)의 규칙을 고른다. 넓은 화면은 세 칸이다.
## - 왼쪽: 미리 만든 규칙(개인전, 건 게임, 생존 ...)과 내 규칙을 저장하는 칸 셋.
## - 가운데: 방식과 맵, 네 묶음(MATCH, PLAYERS, COMBAT, WEAPONS)의 규칙 줄. 줄마다 < 값 > 로 바꾸고,
##   기본값과 다른 값은 호박색이다. 지금 방식에서 뜻이 없는 규칙은 흐리게 하고 눌리지 않는다.
## - 오른쪽: 요약. 맵 사진, 이름, 몇 대 몇인지 그림, 기본 규칙과 다른 점, 공유 코드, RANDOM, START.
## 좁거나 낮은 화면에서는 미리 만든 규칙이 위쪽 한 줄로, 요약이 한 줄로 줄고 START는 아래에 고정된다.
## 규칙은 game/match/custom_rules.gd, 무작위 규칙은 custom_random.gd.

signal start_requested(rules: CustomRules)

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const AssetPack := preload("res://game/core/asset_pack.gd")
const Settings := preload("res://game/core/settings.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const CustomRandom := preload("res://game/ui/menu/custom_random.gd")
const TeamPicture := preload("res://game/ui/menu/team_picture.gd")
const THUMBS := "res://game/ui/maps/%s.jpg"
## 규칙 줄들이 쓰는 높이(1280x720 기준).
const EDITOR_HEIGHT := 420.0
## 낮고 넓은 화면(가로 휴대폰)은 규칙을 두 줄로 나란히 놓아 한 번에 두 배로 보인다.
const TWO_COLUMNS := 760.0
const LAST_KEY := "custom/last"
const SLOT_KEY := "custom/slot_%d"
const SLOTS := 3
const SHARE_LINK := "%s?custom=%s"

## 지금 고른 규칙.
var rules: CustomRules
var start_button: Button
var code_edit: LineEdit
var random_button: Button

## 세 칸을 나란히 놓을 수 있는 화면인지, 낮은 화면인지.
var _wide := true
var _short := false
var _room := 0.0
var _presets: Array = []
var _slots: Array = []
var _tabs: Array = []
var _pages: Array = []
## 규칙 이름 -> [줄, 값 글자, 버튼들].
var _rows := {}
var _title: Label
var _about: Label
var _teams: TeamPicture
var _map_picture: TextureRect
var _changes: VBoxContainer
var _status: Label
## 고른 저장 칸(0부터). 아직 고르지 않았으면 -1이고, 저장하면 첫 빈칸에 들어간다.
var _slot := -1
var _rng := RandomNumberGenerator.new()


func _init(canvas: Vector2, room: float) -> void:
	_short = UiScreen.is_short(canvas)
	_wide = room >= 860.0 and not _short
	_room = room
	_rng.randomize()
	add_theme_constant_override("separation", 6 if _short else 12)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var saved: CustomRules = CustomCode.decode(str(Settings.read(LAST_KEY, "")))
	rules = saved if saved != null else CustomPresets.rules(0)
	if _wide:
		var row := UiStyle.row(18)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		add_child(row)
		row.add_child(_preset_column())
		row.add_child(_editor())
		row.add_child(_summary_column())
	else:
		add_child(_preset_strip())
		add_child(_summary_line())
		add_child(_editor())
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
	if preset >= 0:
		_show_preset.call_deferred(_presets[preset])
	for key: String in _rows:
		var row: Array = _rows[key]
		var works := rules.applies(key)
		(row[0] as Control).modulate.a = 1.0 if works else 0.55
		(row[1] as Label).text = rules.label(key)
		var changed: bool = works and not rules.is_default(key) and not key in ["mode", "map"]
		(row[1] as Label).add_theme_color_override("font_color",
			UiStyle.ACCENT if changed else UiStyle.TEXT)
		for button: Button in row[2]:
			button.disabled = not works
	var code := CustomCode.encode(rules)
	if not code_edit.has_focus():
		code_edit.text = code
	Settings.write(LAST_KEY, code)
	_title.text = str(CustomPresets.PRESETS[preset][0]) if preset >= 0 else "YOUR RULES"
	_teams.set_teams(int(rules.value("allies")), int(rules.value("enemies")), rules.is_solo())
	_show_changes(str(CustomPresets.PRESETS[preset][2]) if preset >= 0 else "")
	# 고른 맵을 미리 받아 둔다(웹).
	AssetPack.prefetch(str(rules.value("map")))
	if _map_picture != null:
		var path := THUMBS % str(rules.value("map"))
		_map_picture.texture = load(path) if ResourceLoader.exists(path) else null
	for index in SLOTS:
		_refresh_slot(index)


## 고른 규칙이 목록의 보이는 곳에 오게 스크롤한다.
func _show_preset(button: Button) -> void:
	var node: Node = button.get_parent()
	while node != null and not node is ScrollContainer:
		node = node.get_parent()
	if node != null and button.is_visible_in_tree():
		(node as ScrollContainer).ensure_control_visible(button)


## 값의 이름을 문장 속에 쓰는 모양으로(FREE-FOR-ALL → Free-for-all).
func _sentence(key: String) -> String:
	var text := rules.label(key)
	return text.left(1) + text.substr(1).to_lower()


## 기본 규칙과 다른 점. 넓은 화면은 두 칸짜리 표, 좁은 화면은 한 줄.
func _show_changes(about: String) -> void:
	var rows: Array = rules.changes()
	var place := "%s on %s" % [_sentence("mode"), _sentence("map")]
	if not _wide:
		var parts: Array = rows.map(func(row: Array) -> String:
			return "%s %s" % [row[0], str(row[1]).to_lower()])
		_about.text = place + ("  ·  " + ", ".join(PackedStringArray(parts)) if rows else "")
		return
	_about.text = about if not about.is_empty() else place
	MenuKit.clear(_changes)
	if rows.is_empty():
		_changes.add_child(MenuKit.note("Standard rules. Change any value in the middle."))
	for row: Array in rows:
		var line := UiStyle.row(8)
		line.add_child(MenuKit.trimmed(UiStyle.label(str(row[0]), UiStyle.SIZE_S, UiStyle.TEXT_DIM)))
		line.add_child(UiStyle.label(str(row[1]), UiStyle.SIZE_S, UiStyle.ACCENT, UiStyle.FONT_BOLD))
		_changes.add_child(line)


# ---------------------------------------------------------------- 왼쪽(좁으면 위): 미리 만든 규칙


func _preset_column() -> Control:
	var column := UiStyle.column(8)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.custom_minimum_size.x = 214.0
	column.add_child(UiStyle.caption("Ready to play"))
	var parts := MenuKit.scroll_column(4)
	column.add_child(parts[0])
	for index in CustomPresets.PRESETS.size():
		parts[1].add_child(_preset_button(index))
	var head := UiStyle.row(4)
	var caption := UiStyle.caption("My rules")
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(caption)
	head.add_child(_save_button())
	column.add_child(head)
	column.add_child(_slot_row())
	return column


func _preset_strip() -> Control:
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.custom_minimum_size.y = UiScreen.tap(42.0)
	var row := UiStyle.row(6)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(row)
	for index in CustomPresets.PRESETS.size():
		row.add_child(_preset_button(index))
	row.add_child(_slot_row())
	row.add_child(_save_button())
	return scroll


func _preset_button(index: int) -> Button:
	var preset: Array = CustomPresets.PRESETS[index]
	var button := Button.new()
	button.theme_type_variation = "CardButton"
	button.toggle_mode = true
	button.tooltip_text = preset[2]
	button.custom_minimum_size = Vector2(0.0, UiScreen.tap(36.0 if _wide else 42.0))
	button.pressed.connect(func() -> void: load_rules(CustomPresets.rules(index)))
	var row := UiStyle.row(9)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	var icon := UiStyle.icon(preset[1], UiStyle.SIZE_S, UiStyle.ACCENT)
	icon.custom_minimum_size.x = 22.0
	row.add_child(icon)
	var title := UiStyle.label(preset[0], UiStyle.SIZE_S, Color.WHITE, UiStyle.FONT_BOLD)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	if not _wide:
		# 줄이 스크롤되므로 글자 너비만큼 자리를 잡아 준다.
		button.custom_minimum_size.x = 56.0 + UiStyle.FONT_BOLD.get_string_size(
			preset[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_S).x
	_presets.append(button)
	return button


func _save_button() -> Button:
	var save := Button.new()
	save.text = "SAVE"
	save.theme_type_variation = "GhostButton"
	save.tooltip_text = "Keep these rules in the selected slot, or the first empty one"
	save.custom_minimum_size.y = UiScreen.tap(30.0)
	save.pressed.connect(_save_slot)
	return save


## 내 규칙을 저장하는 칸들. 누르면 그 칸을 고르고, 들어 있는 규칙이 있으면 불러온다.
func _slot_row() -> Control:
	var row := UiStyle.row(4)
	var group := ButtonGroup.new()
	for index in SLOTS:
		var button := Button.new()
		button.theme_type_variation = "SegmentButton"
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = index == _slot
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(60.0 if _wide else 74.0, UiScreen.tap(36.0))
		button.pressed.connect(_open_slot.bind(index))
		row.add_child(button)
		_slots.append(button)
	return row


func _saved_in(index: int) -> CustomRules:
	return CustomCode.decode(str(Settings.read(SLOT_KEY % (index + 1), "")))


## 칸에는 번호와, 들어 있으면 방식의 머리글자를 넣는다("1  TDM"). 빈칸은 번호만 흐리게 쓴다.
func _refresh_slot(index: int) -> void:
	var saved := _saved_in(index)
	var button: Button = _slots[index]
	button.text = str(index + 1)
	if saved != null:
		button.text += "  " + str(saved.value("mode")).to_upper()
	button.tooltip_text = "Empty slot" if saved == null else CustomCode.encode(saved)
	button.set_pressed_no_signal(index == _slot)


func _open_slot(index: int) -> void:
	_slot = index
	var saved := _saved_in(index)
	if saved != null:
		load_rules(saved)
	else:
		_say("Slot %d is empty. Press SAVE to fill it." % (index + 1), UiStyle.TEXT_DIM)


func _save_slot() -> void:
	if _slot < 0:
		var free := range(SLOTS).filter(func(at: int) -> bool: return _saved_in(at) == null)
		_slot = 0 if free.is_empty() else int(free[0])
	Settings.write(SLOT_KEY % (_slot + 1), CustomCode.encode(rules))
	_refresh_slot(_slot)
	_say("Saved in slot %d" % (_slot + 1))


# ---------------------------------------------------------------- 가운데: 규칙 줄


func _editor() -> Control:
	var column := UiStyle.column(4 if _short else 8)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tabs := UiStyle.row(2)
	column.add_child(tabs)
	var group := ButtonGroup.new()
	for index in CustomRules.GROUPS.size():
		var tab := Button.new()
		tab.theme_type_variation = "TabButton"
		tab.text = CustomRules.GROUPS[index]
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = UiScreen.tap(36.0)
		tab.pressed.connect(_show_tab.bind(index))
		tabs.add_child(tab)
		_tabs.append(tab)
	var parts := MenuKit.scroll_column(0)
	column.add_child(parts[0])
	for group_name: String in CustomRules.GROUPS:
		var page := GridContainer.new()
		page.columns = 2 if _short and _room >= TWO_COLUMNS else 1
		page.add_theme_constant_override("h_separation", 6)
		page.add_theme_constant_override("v_separation", 4)
		page.mouse_filter = Control.MOUSE_FILTER_PASS
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fields: Array = CustomRules.fields_in(group_name)
		for field: Array in fields:
			var row := _rule_row(field)
			# 규칙이 적은 탭은 줄을 키워 아래가 비지 않게 한다.
			if _wide and not _short:
				row.custom_minimum_size.y = clampf(EDITOR_HEIGHT / fields.size() - 4.0,
					UiScreen.row_height(), 60.0)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			page.add_child(row)
		parts[1].add_child(page)
		_pages.append(page)
	return column


func _show_tab(index: int) -> void:
	for at in _pages.size():
		(_pages[at] as Control).visible = at == index
		(_tabs[at] as Button).button_pressed = at == index


func _rule_row(field: Array) -> Control:
	var key := str(field[0])
	var style := UiStyle.box(Color(1.0, 1.0, 1.0, 0.045))
	var plate := UiStyle.panel(UiStyle.margins(style, 12, 2))
	plate.mouse_filter = Control.MOUSE_FILTER_PASS
	plate.custom_minimum_size.y = UiScreen.row_height()
	var row := UiStyle.row(4)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	plate.add_child(row)
	var title := UiStyle.label(str(field[3]), UiStyle.SIZE_S, UiStyle.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_constant_override("line_spacing", -3)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var before := _arrow("chevron-left", key, -1)
	row.add_child(before)
	var value := UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD)
	value.custom_minimum_size.x = 144.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(value)
	var after := _arrow("chevron-right", key, 1)
	row.add_child(after)
	_rows[key] = [plate, value, [before, after]]
	return plate


func _arrow(icon_name: String, key: String, by: int) -> Button:
	var button := Button.new()
	button.theme_type_variation = "SegmentButton"
	button.text = UiStyle.glyph(icon_name)
	button.add_theme_font_override("font", UiStyle.FONT_ICONS)
	button.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
	button.custom_minimum_size = Vector2(UiScreen.cell_height(), UiScreen.cell_height())
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func() -> void:
		rules.step(key, by)
		refresh())
	return button


# ---------------------------------------------------------------- 오른쪽(좁으면 위와 아래): 요약과 시작


func _summary_column() -> Control:
	var style := UiStyle.cut_box(Color(0, 0, 0, 0.35), 16, UiStyle.LINE, 1)
	var panel := UiStyle.panel(UiStyle.margins(style, 0, 0))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.custom_minimum_size.x = 250.0
	var column := UiStyle.column(0)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(column)
	_map_picture = MenuKit.picture(null, Vector2(0.0, 84.0), true)
	column.add_child(_map_picture)
	var pad := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 14 if side in ["left", "right"] else 10)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(pad)
	var text := UiStyle.column(6)
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_child(text)
	_title = MenuKit.trimmed(
		UiStyle.label("", UiStyle.SIZE_L + 2, Color.WHITE, UiStyle.display_font()))
	text.add_child(_title)
	_about = MenuKit.note("")
	text.add_child(_about)
	_teams = TeamPicture.new()
	text.add_child(_teams)
	text.add_child(UiStyle.caption("Different from standard"))
	var parts := MenuKit.scroll_column(2)
	_changes = parts[1]
	(parts[0] as Control).custom_minimum_size.y = 40.0
	text.add_child(parts[0])
	_status = MenuKit.trimmed(UiStyle.label("", UiStyle.SIZE_XS, UiStyle.GOOD))
	_status.custom_minimum_size.y = 18.0
	text.add_child(_status)
	text.add_child(UiStyle.caption("Rules code"))
	var share := UiStyle.row(4)
	share.add_child(_code_field())
	share.add_child(_copy_button())
	text.add_child(share)
	var actions := UiStyle.row(6)
	random_button = _random_button()
	actions.add_child(random_button)
	start_button = _start("START")
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(start_button)
	text.add_child(actions)
	return panel


## 좁은 화면의 요약: 이름과 바뀐 규칙 한 줄, 오른쪽에 몇 대 몇.
func _summary_line() -> Control:
	var row := UiStyle.row(10)
	var text := UiStyle.column(0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	_title = MenuKit.trimmed(UiStyle.label("", UiStyle.SIZE_M, Color.WHITE, UiStyle.display_font()))
	text.add_child(_title)
	_about = MenuKit.trimmed(UiStyle.label("", UiStyle.SIZE_XS, UiStyle.TEXT_DIM), true)
	text.add_child(_about)
	_teams = TeamPicture.new()
	_teams.custom_minimum_size.x = 216.0
	row.add_child(_teams)
	return row


func _bottom_row() -> Control:
	var stacked := _room < 600.0
	var box := UiStyle.column(4)
	_status = MenuKit.trimmed(UiStyle.label("", UiStyle.SIZE_XS, UiStyle.GOOD))
	_status.visible = false
	box.add_child(_status)
	var row := UiStyle.row(6)
	box.add_child(row)
	var label := UiStyle.caption("Code")
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	row.add_child(_code_field())
	row.add_child(_copy_button())
	random_button = _random_button()
	row.add_child(random_button)
	start_button = _start("START CUSTOM GAME" if stacked or _room > 760.0 else "START")
	if stacked:
		box.add_child(start_button)
	else:
		row.add_child(start_button)
	return box


func _code_field() -> LineEdit:
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "Paste a code"
	code_edit.custom_minimum_size = Vector2(96.0, UiScreen.tap(40.0))
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.select_all_on_focus = true
	code_edit.tooltip_text = "These rules as a code. Paste a friend's code to load theirs."
	code_edit.add_theme_font_size_override("font_size", UiStyle.SIZE_S)
	code_edit.text_changed.connect(_on_code_typed)
	code_edit.focus_exited.connect(refresh)
	return code_edit


func _copy_button() -> Button:
	var copy := MenuKit.icon_button("COPY LINK" if OS.has_feature("web") else "COPY", "copy")
	copy.custom_minimum_size.y = UiScreen.tap(40.0)
	copy.pressed.connect(_on_copy)
	return copy


func _random_button() -> Button:
	var button := MenuKit.icon_button("RANDOM", "dice")
	button.tooltip_text = "Roll a new set of rules"
	button.custom_minimum_size.y = UiScreen.tap(48.0 if _wide else 40.0)
	button.pressed.connect(func() -> void:
		load_rules(CustomRandom.roll(_rng))
		_say("Rolled %s" % _sentence("mode").to_lower()))
	return button


func _start(text: String) -> Button:
	var button := MenuKit.icon_button(text, "play", "PrimaryButton")
	button.custom_minimum_size.y = UiScreen.tap(48.0 if _wide else 40.0)
	button.pressed.connect(func() -> void: start_requested.emit(rules.copy()))
	return button


func _on_code_typed(text: String) -> void:
	var typed: CustomRules = CustomCode.decode(text)
	if typed != null:
		load_rules(typed)
		_say("Rules loaded from the code")
	else:
		_say("That is not a valid code", UiStyle.enemy())


func _on_copy() -> void:
	DisplayServer.clipboard_set(share_text(rules))
	_say("Copied. Send it to a friend.")


## 친구에게 보낼 글자: 웹에서는 그 규칙이 펼쳐지는 주소, 앱에서는 코드.
static func share_text(shared: CustomRules) -> String:
	var code := CustomCode.encode(shared)
	if not OS.has_feature("web"):
		return code
	var page := str(JavaScriptBridge.eval("location.origin + location.pathname", true))
	return SHARE_LINK % [page, code]


func _say(text: String, color := UiStyle.GOOD) -> void:
	_status.text = text
	_status.visible = true
	_status.add_theme_color_override("font_color", color)
