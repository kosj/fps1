extends VBoxContainer
## 시작 화면의 CAREER 판. 위에는 내 카드(레벨, 이름, 칭호, 명함, 경험치), 아래는 탭 다섯:
## 레벨마다의 보상, 도전 과제, 전적, 무기 레벨, 저장 코드(backup_page.gd). 나머지 탭은 career_pages.gd가 만든다.

## 저장 코드로 기록을 되돌렸다. 메뉴를 새로 그려야 한다.
signal restored

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const Progression := preload("res://game/core/progression.gd")
const Names := preload("res://game/core/names.gd")
const CareerData := preload("res://game/ui/menu/career_data.gd")
const CareerPages := preload("res://game/ui/menu/career_pages.gd")
const BackupPage := preload("res://game/ui/menu/backup_page.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const CardArt := preload("res://game/ui/card_art.gd")
## 이름 칸이 모두 드는 그룹(위쪽의 내 카드와 CAREER 판에 하나씩 있다).
const NAME_FIELDS := &"name_fields"
const TABS := ["REWARDS", "CHALLENGES", "RECORD", "WEAPONS", "BACKUP"]

var name_edit: LineEdit

var _short := false
var _room := 0.0
var _tabs: Array = []
var _page: VBoxContainer
var _scroll: ScrollContainer


func _init(canvas: Vector2, room: float, tab := 0) -> void:
	_short = UiScreen.is_short(canvas)
	_room = room
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 8 if _short else 14)
	add_child(_level_card())
	var row := UiStyle.row(2)
	add_child(row)
	var group := ButtonGroup.new()
	for index in TABS.size():
		var button := Button.new()
		button.theme_type_variation = "TabButton"
		button.text = TABS[index]
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = UiScreen.tap(36.0)
		if room < 520.0:
			MenuKit.tighten(button)
		button.pressed.connect(show_tab.bind(index))
		row.add_child(button)
		_tabs.append(button)
	var parts := MenuKit.scroll_column(10 if _short else 16)
	_scroll = parts[0]
	_page = parts[1]
	add_child(_scroll)
	show_tab(tab)


func show_tab(index: int) -> void:
	(_tabs[index] as Button).button_pressed = true
	MenuKit.clear(_page)
	_scroll.scroll_vertical = 0
	var inner := _room - 14.0
	match index:
		0:
			_page.add_child(CareerPages.reward_track(inner, _short))
			_page.add_child(CareerPages.xp_sources(inner))
		1:
			CareerPages.challenges(_page, inner, CareerData.summary())
		2:
			CareerPages.record(_page, inner, CareerData.summary())
		3:
			CareerPages.weapons(_page, inner, CareerData.summary())
		4:
			var backup := BackupPage.new(inner)
			backup.restored.connect(restored.emit)
			_page.add_child(backup)


## 이름 칸. 메뉴의 이름표와 CAREER에 하나씩 있어서, 한쪽을 고치면 다른 쪽도 따라 바뀐다.
static func name_field() -> LineEdit:
	var field := LineEdit.new()
	field.add_to_group(NAME_FIELDS)
	field.text = Names.saved()
	field.custom_minimum_size.y = UiScreen.tap(36.0)
	field.max_length = Names.MAX_LENGTH
	field.placeholder_text = "Your name"
	field.tooltip_text = "The name other players see"
	field.text_changed.connect(func(text: String) -> void:
		var clean := Names.sanitize(text)
		if not clean.is_empty():
			Settings.write(Names.KEY, clean)
		# 다른 이름 칸도 같은 이름을 보이게 한다.
		if field.is_inside_tree():
			for other: LineEdit in field.get_tree().get_nodes_in_group(NAME_FIELDS):
				if other != field:
					other.text = text)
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
	var need := int(progress[1])
	return CareerPages.bar(float(progress[0]) if need > 0 else 1.0, float(maxi(need, 1)), height)


## 다음 레벨까지 남은 양을 글로.
static func xp_text() -> String:
	var progress := Progression.progress_in_level(Progression.saved_xp())
	if int(progress[1]) == 0:
		return "Top level reached"
	return "%d / %d XP" % [progress[0], progress[1]]


## 레벨, 이름과 칭호, 경험치 막대와 다음에 풀리는 것.
func _level_card() -> Control:
	var panel := CareerPages.card()
	var row := UiStyle.row(14 if _short else 18)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(row)
	var badge := level_badge(60.0 if _short else 84.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var info: BoxContainer = UiStyle.row(18) if _room >= 640.0 else UiStyle.column(6)
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	# 이름 아래에 칭호와 명함. 낮은 화면(눕힌 휴대폰)에서만 한 줄이다.
	var stacked := not _short
	var who: BoxContainer = UiStyle.column(6) if stacked else UiStyle.row(6)
	who.mouse_filter = Control.MOUSE_FILTER_PASS
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.custom_minimum_size.x = (250.0 if stacked else 390.0) if _room >= 640.0 else 0.0
	info.add_child(who)
	name_edit = name_field()
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_child(name_edit)
	var titles := Progression.earned_rewards("title", Progression.saved_level())
	if not titles.is_empty():
		var pickers := UiStyle.row(6)
		who.add_child(pickers)
		pickers.add_child(_title_picker(titles))
		var cards := Progression.earned_rewards("card", Progression.saved_level())
		if not cards.is_empty():
			pickers.add_child(_card_picker(cards))
	var progress := UiStyle.column(6)
	progress.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(progress)
	var line := UiStyle.row(8)
	progress.add_child(line)
	line.add_child(MenuKit.trimmed(UiStyle.label("Level %d" % Progression.saved_level(),
		UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD)))
	line.add_child(UiStyle.label(xp_text(), UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	progress.add_child(xp_bar(8.0))
	var next := CareerData.next_unlock(Progression.saved_xp())
	if not next.is_empty() and (_room >= 640.0 or not _short):
		progress.add_child(MenuKit.trimmed(UiStyle.label("%s at level %d, %d XP to go"
			% [next["title"], next["level"], next["xp_left"]],
			UiStyle.SIZE_XS, UiStyle.TEXT_DIM), true))
	return panel


## 얻은 칭호 가운데 하나를 고르는 단추(누를 때마다 다음 것). 점수판과 결과 화면에서 모두에게 보인다.
func _title_picker(titles: Array) -> Button:
	var button := Button.new()
	button.theme_type_variation = "SegmentButton"
	button.custom_minimum_size = Vector2(150.0, UiScreen.tap(32.0))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = "Press to change your title. Other players see it."
	var choices := [""] + titles
	var show_title := func() -> void:
		var now := CareerData.title()
		button.text = now if not now.is_empty() else "NO TITLE"
	button.pressed.connect(func() -> void:
		var at := choices.find(CareerData.title())
		Settings.write(CareerData.TITLE_KEY, choices[(at + 1) % choices.size()])
		show_title.call())
	show_title.call()
	return button


## 얻은 명함 가운데 하나를 고르는 단추(누를 때마다 다음 것). 나에게 쓰러진 사람의 화면과 상위 3명에 깔린다.
func _card_picker(cards: Array) -> Button:
	var button := Button.new()
	button.theme_type_variation = "SegmentButton"
	button.custom_minimum_size = Vector2(84.0, UiScreen.tap(32.0))
	button.tooltip_text = "Press to change your calling card. Players you kill see it."
	var choices := [""] + cards
	var show_card := func() -> void:
		MenuKit.clear(button)
		button.text = "NO CARD" if CareerData.card().is_empty() else ""
		var patch := CardArt.swatch(CareerData.card())
		patch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		button.add_child(patch)
	button.pressed.connect(func() -> void:
		var at := choices.find(CareerData.card())
		Settings.write(CallingCard.CARD_KEY, choices[(at + 1) % choices.size()])
		show_card.call())
	show_card.call()
	return button
