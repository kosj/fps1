extends VBoxContainer
## 시작 화면의 CAREER 판: 이름, 레벨과 경험치, 다음에 풀리는 것, 경험치를 얻는 방법.
## 전적과 도전 과제는 game/match/career.gd가 있으면 그 내용을 아래에 함께 보인다(_add_career).

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const Progression := preload("res://game/core/progression.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Names := preload("res://game/core/names.gd")

var name_edit: LineEdit

var _short := false
var _room := 0.0


func _init(canvas: Vector2, room: float) -> void:
	_short = UiScreen.is_short(canvas)
	_room = room
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var parts := MenuKit.scroll_column(10 if _short else 18)
	add_child(parts[0])
	var page: VBoxContainer = parts[1]
	page.add_child(_level_card())
	var body: BoxContainer = UiStyle.row(18) if room >= 640.0 else UiStyle.column(12)
	page.add_child(body)
	body.add_child(_unlock_card())
	body.add_child(_sources_card())


static func name_field() -> LineEdit:
	var field := LineEdit.new()
	field.text = Names.saved()
	field.custom_minimum_size.y = UiScreen.tap(36.0)
	field.max_length = Names.MAX_LENGTH
	field.placeholder_text = "Your name"
	field.tooltip_text = "The name other players see"
	field.text_changed.connect(func(text: String) -> void:
		var clean := Names.sanitize(text)
		if not clean.is_empty():
			Settings.write(Names.KEY, clean))
	return field


## 레벨 숫자가 든 호박색 칸.
static func level_badge(side: float) -> Control:
	var badge := UiStyle.panel(UiStyle.margins(UiStyle.cut_box(UiStyle.ACCENT, 8), 0, 0))
	badge.custom_minimum_size = Vector2(side, side)
	var level := UiStyle.label(str(Progression.saved_level()), int(side * 0.58),
		UiStyle.ACCENT_DARK, UiStyle.FONT_DISPLAY)
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(level)
	return badge


static func xp_bar(height := 6.0) -> ProgressBar:
	var progress := Progression.progress_in_level(Progression.saved_xp())
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = height
	bar.show_percentage = false
	bar.max_value = maxf(float(progress[1]), 1.0)
	bar.value = float(progress[0]) if int(progress[1]) > 0 else bar.max_value
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


## 다음 레벨까지 남은 양을 글로.
static func xp_text() -> String:
	var progress := Progression.progress_in_level(Progression.saved_xp())
	if int(progress[1]) == 0:
		return "Top level reached"
	return "%d / %d XP" % [progress[0], progress[1]]


## 다음에 풀리는 총: [무기 번호, 레벨]. 다 풀렸으면 빈 배열.
static func next_unlock(level: int) -> Array:
	for ahead in range(level + 1, Progression.MAX_LEVEL + 1):
		var found := Progression.unlocked_at(ahead)
		if not found.is_empty():
			return [int(found[0]), ahead]
	return []


func _card() -> Array:
	var panel := UiStyle.panel(UiStyle.margins(UiStyle.box(Color(1, 1, 1, 0.045)), 16, 12))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var column := UiStyle.column(8)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(column)
	return [panel, column]


func _level_card() -> Control:
	var parts := _card()
	var row := UiStyle.row(18)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	parts[1].add_child(row)
	row.add_child(level_badge(64.0 if _short else 84.0))
	var info := UiStyle.column(6)
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	name_edit = name_field()
	name_edit.custom_minimum_size = Vector2(0.0, UiScreen.tap(40.0))
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(name_edit)
	info.add_child(xp_bar(8.0))
	info.add_child(MenuKit.trimmed(UiStyle.label("Level %d  ·  %s"
		% [Progression.saved_level(), xp_text()], UiStyle.SIZE_S, UiStyle.TEXT_DIM)))
	return parts[0]


func _unlock_card() -> Control:
	var parts := _card()
	parts[1].add_child(UiStyle.caption("Next unlock", UiStyle.ACCENT))
	var next := next_unlock(Progression.saved_level())
	if next.is_empty():
		parts[1].add_child(MenuKit.note("Every weapon is yours. Well played.", UiStyle.TEXT))
		return parts[0]
	parts[1].add_child(MenuKit.picture(Armory.ICONS[next[0]],
		Vector2(140.0, 58.0 if _short else 100.0)))
	parts[1].add_child(UiStyle.label(Armory.title(next[0]).to_upper(), UiStyle.SIZE_L, Color.WHITE,
		UiStyle.display_font()))
	var missing := Progression.level_start(next[1]) - Progression.saved_xp()
	parts[1].add_child(MenuKit.note("%s at level %d, %d XP to go"
		% [Armory.ROLES[next[0]], next[1], maxi(missing, 0)]))
	return parts[0]


func _sources_card() -> Control:
	var parts := _card()
	parts[1].add_child(UiStyle.caption("Earning XP", UiStyle.ACCENT))
	var rows := [
		["Win a match", Progression.WIN_XP], ["Finish a match", Progression.LOSS_XP],
		["Capture a zone", Progression.CAPTURE_XP], ["Kill", Progression.KILL_XP],
		["Pick up a dog tag", Progression.CONFIRM_XP], ["Headshot bonus", Progression.HEADSHOT_XP],
	]
	for item: Array in rows:
		var row := UiStyle.row(8)
		row.add_child(MenuKit.trimmed(UiStyle.label(item[0], UiStyle.SIZE_S)))
		row.add_child(UiStyle.label("+%d" % item[1], UiStyle.SIZE_S, UiStyle.TEXT_DIM,
			UiStyle.FONT_BOLD))
		parts[1].add_child(row)
	return parts[0]
