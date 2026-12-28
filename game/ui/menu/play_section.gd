extends VBoxContainer
## 시작 화면의 PLAY 판: 경기 방식 카드, 맵 카드(사진 위에 이름), 아래에 봇 수와 난이도, START MATCH.
## 카드 부분만 스크롤되고 START MATCH는 언제나 화면에 보인다. 고른 값은 설정에 저장해 다음에 그대로 보인다.
## 사격장(PRACTICE)은 넓은 화면에서는 경기 방식 줄의 오른쪽 끝에, 휴대폰에서는 START MATCH 옆에 있다.
## 처음 하는 사람에게는 맨 위에서 한 번 권한다(_offer).

signal start_requested(options: Dictionary)
## 사격장으로 가려고 할 때.
signal range_requested

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const Progression := preload("res://game/core/progression.gd")
const AssetPack := preload("res://game/core/asset_pack.gd")
const Catalog := preload("res://maps/catalog.gd")
const Stepper := preload("res://game/ui/menu/stepper.gd")
const TeamPicture := preload("res://game/ui/menu/team_picture.gd")
const OptionRows := preload("res://game/ui/menu/option_rows.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Playlist := preload("res://game/match/playlist.gd")
## 경기 방식 카드: [값, 이름, 아이콘, 설명, 좁은 화면용 짧은 설명]. %d는 봇 수에 맞춘 목표 점수.
const MODES := [
	["tdm", "TEAM DEATHMATCH", "skull", "First team to %d kills", "First to %d kills"],
	["dom", "DOMINATION", "flag", "Hold zones A, B and C. First to %d", "Hold zones to %d"],
	["kc", "KILL CONFIRMED", "tags", "Collect dog tags. First to %d", "%d dog tags"],
	["hp", "HARDPOINT", "bullseye", "Hold the moving zone. First to %d", "Moving zone to %d"],
	["ffa", "FREE-FOR-ALL", "person-rifle", "No teams. First to %d kills", "No teams, %d kills"],
	["gun", "GUN GAME", "ranking-star", "Every kill, a new weapon. %d tiers", "%d weapon tiers"],
	["bomb", "SEARCH & DESTROY", "bomb", "Plant or defuse. First to %d rounds", "Bomb, %d rounds"],
]
## 맵 카드의 한 줄 소개.
const MAP_NOTES := {
	"depot": "Containers, open lanes", "compound": "Mud-brick, close quarters",
	"outpost": "Snow base, three lanes", "harbor": "Foggy dock, central shed",
	"refinery": "Evening tanks and pipes",
}
const THUMBS := "res://game/ui/maps/%s.jpg"
## 사격장을 권했는지.
const OFFERED := "menu/range_offered"
const DEFAULT_BOTS := 9
const DEFAULT_BOTS_MOBILE := 5

var play_button: Button
var range_button: Button
## 처음 하는 사람에게 사격장을 권하는 줄. 이미 권했으면 null.
var offer: Control
var bot_count: Stepper

var _modes := ButtonGroup.new()
var _maps := ButtonGroup.new()
var _difficulty := Settings.difficulty()
var _teams: TeamPicture
## 방식 -> [설명 글자, 목표 점수가 들어갈 문구].
var _goals := {}
var _short := false
var _room := 0.0


## canvas는 화면 크기, room은 이 판의 안쪽 너비.
func _init(canvas: Vector2, room: float) -> void:
	_short = UiScreen.is_short(canvas)
	_room = room
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 8 if _short else 14)
	if wants_offer():
		offer = _inset(_offer())
		add_child(offer)
	var parts := MenuKit.scroll_column(6 if _short else 8)
	add_child(parts[0])
	var cards: VBoxContainer = parts[1]
	range_button = _range_button()
	if not _short:
		cards.add_child(_mode_line())
	cards.add_child(_mode_grid())
	if not _short:
		cards.add_child(UiStyle.spacer(0.0, 4.0))
		cards.add_child(UiStyle.caption("Map"))
	cards.add_child(_map_grid())
	add_child(_inset(_footer()))
	_show_teams()
	_modes.pressed.connect(func(_card: BaseButton) -> void: _show_teams())
	# 고른 맵을 미리 받아 두어 START를 누르면 곧바로 시작하게 한다(웹).
	_maps.pressed.connect(func(_card: BaseButton) -> void: AssetPack.prefetch(selected_map()))
	AssetPack.prefetch(selected_map())


## 아직 아무 경기도 해 보지 않았고 권한 적도 없는지.
static func wants_offer() -> bool:
	return Progression.saved_xp() == 0 and not bool(Settings.read(OFFERED, false))


## 권하는 줄: 왜 가 볼 만한지 한 줄과 단추 둘. 어느 단추든(START MATCH도) 누르면 다시 나오지 않는다.
func _offer() -> Control:
	var narrow := _room < 700.0
	var style := UiStyle.stripe_box(Color(UiStyle.ACCENT, 0.12), UiStyle.ACCENT, 4)
	var plate := UiStyle.panel(UiStyle.margins(style, 14, 5 if _short else 8))
	plate.mouse_filter = Control.MOUSE_FILTER_PASS
	var line: BoxContainer = UiStyle.column(6) if narrow else UiStyle.row(12)
	plate.add_child(line)
	var text := UiStyle.column(-1)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	text.add_child(UiStyle.label("FIRST TIME HERE?", UiStyle.SIZE_M, Color.WHITE,
		UiStyle.display_font()))
	text.add_child(MenuKit.note("Learn the controls on targets that do not shoot back.",
		UiStyle.TEXT, UiStyle.SIZE_XS))
	var buttons := UiStyle.row(8)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	line.add_child(buttons)
	var later := MenuKit.button("NOT NOW", "GhostButton")
	later.pressed.connect(_dismiss)
	buttons.add_child(later)
	var go := MenuKit.icon_button("TRY THE RANGE", "bullseye")
	go.pressed.connect(_on_range)
	buttons.add_child(go)
	return plate


func _dismiss() -> void:
	Settings.write(OFFERED, true)
	if offer != null:
		offer.visible = false
	range_button.visible = true


func _on_range() -> void:
	_dismiss()
	range_requested.emit()


func selected_mode() -> String:
	return str(_modes.get_pressed_button().get_meta("value", "tdm"))


func selected_map() -> String:
	return str(_maps.get_pressed_button().get_meta("value", "depot"))


func selected_difficulty() -> String:
	return _difficulty


func _on_play() -> void:
	var options := {
		"bots": int(bot_count.value), "mode": selected_mode(),
		"difficulty": selected_difficulty(), "map": selected_map(),
	}
	Settings.write(Settings.BOT_COUNT, options["bots"])
	Settings.write(Settings.GAME_MODE, options["mode"])
	Settings.write(Settings.DIFFICULTY, options["difficulty"])
	Settings.write(Settings.MAP, options["map"])
	_dismiss()
	start_requested.emit(options)


func _grid(columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	return grid


func _mode_grid() -> Control:
	var grid := _grid(3 if _room >= 700.0 else 2)
	var saved := str(Settings.read(Settings.GAME_MODE, "tdm"))
	for mode: Array in MODES:
		grid.add_child(_mode_card(mode, mode[0] == saved))
	if _modes.get_pressed_button() == null:
		_modes.get_buttons()[0].button_pressed = true
	return grid


func _mode_card(mode: Array, on: bool) -> Button:
	var card := MenuKit.card_toggle(_modes, mode[0], on)
	card.custom_minimum_size.y = UiScreen.tap(50.0 if _short else 62.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := UiStyle.row(9 if _short else 12)
	MenuKit.fill(card, row, 10, 4 if _short else 6)
	var icon := UiStyle.icon(mode[2], UiStyle.SIZE_M if _short else UiStyle.SIZE_L + 4, UiStyle.ACCENT)
	icon.custom_minimum_size.x = 22.0 if _short else 30.0
	row.add_child(icon)
	var text := UiStyle.column(0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var small := _short or _room < 480.0
	var title := UiStyle.label(mode[1], UiStyle.SIZE_S if small else UiStyle.SIZE_M + 1,
		Color.WHITE, UiStyle.display_font())
	text.add_child(MenuKit.trimmed(title))
	var about := MenuKit.note(mode[4] if _short else mode[3], UiStyle.TEXT_DIM, UiStyle.SIZE_XS)
	_goals[mode[0]] = [about, mode[4] if _short else mode[3]]
	text.add_child(MenuKit.trimmed(about) if _short else about)
	if _short:
		about.autowrap_mode = TextServer.AUTOWRAP_OFF
	return card


func _map_grid() -> Control:
	var names := Catalog.names()
	var titles := Catalog.titles()
	var columns := names.size()
	if _room < 540.0:
		columns = 2
	elif _room < 700.0:
		columns = 3
	var grid := _grid(columns)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var saved := str(Settings.read(Settings.MAP, "depot"))
	for index in names.size():
		grid.add_child(_map_card(names[index], titles[index], names[index] == saved))
	if _maps.get_pressed_button() == null:
		_maps.get_buttons()[0].button_pressed = true
	return grid


## 맵 카드: 사진이 카드를 가득 채우고, 아래쪽 어두운 띠에 이름과 한 줄 소개가 놓인다.
func _map_card(map_name: String, title: String, on: bool) -> Button:
	var card := MenuKit.card_toggle(_maps, map_name, on)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 92.0 if _short else 150.0
	card.clip_contents = false
	var path := THUMBS % map_name
	var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
	var picture := MenuKit.picture(texture, Vector2.ZERO, true)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	card.add_child(picture)
	var ink := UiStyle.box(Color(0.02, 0.025, 0.03, 0.82), Color(), 0, 0)
	var band := UiStyle.panel(UiStyle.margins(ink, 9, 4 if _short else 7))
	band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	band.grow_vertical = Control.GROW_DIRECTION_BEGIN
	band.offset_left = 3.0
	band.offset_right = -3.0
	band.offset_top = -3.0
	band.offset_bottom = -3.0
	card.add_child(band)
	var text := UiStyle.column(0)
	band.add_child(text)
	var head := UiStyle.row(6)
	text.add_child(head)
	head.add_child(MenuKit.trimmed(UiStyle.label(title.to_upper(),
		UiStyle.SIZE_S if _short else UiStyle.SIZE_M, Color.WHITE, UiStyle.display_font())))
	var mark := UiStyle.icon("check", UiStyle.SIZE_S, UiStyle.ACCENT)
	mark.visible = on
	card.toggled.connect(func(pressed: bool) -> void: mark.visible = pressed)
	head.add_child(mark)
	if not _short:
		text.add_child(MenuKit.note(str(MAP_NOTES.get(map_name, "")), UiStyle.TEXT_DIM,
			UiStyle.SIZE_XS))
	return card


func _range_button() -> Button:
	var button := MenuKit.icon_button("PRACTICE", "bullseye")
	button.tooltip_text = "Targets at 10 to 60 m, no time limit"
	button.custom_minimum_size.y = UiScreen.tap(36.0)
	button.pressed.connect(_on_range)
	return button


## 사격장 단추를 아래 줄에 둘 자리가 없는 넓은 화면인지(아래 줄에 고를 것이 모두 펼쳐진다).
func _range_on_top() -> bool:
	return not _short and _room >= 700.0


## "Game mode" 줄. 넓은 화면에서는 오른쪽 끝에 사격장 단추가 있다(위에서 권하는 동안은 숨긴다).
func _mode_line() -> Control:
	var line := UiStyle.row(8)
	var title := UiStyle.caption("Game mode")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_END
	line.add_child(title)
	if _range_on_top():
		range_button.visible = offer == null
		line.add_child(range_button)
	return line


## 아래 줄: 봇 수와 몇 대 몇인지(낮은 화면에서는 뺀다), 난이도, 사격장, START MATCH. 좁으면 두 줄로 접힌다.
func _footer() -> Control:
	var stacked := _room < 700.0
	# 낮고 좁은 화면에서는 사이를 좁혀 START MATCH의 글자가 다 들어가게 한다.
	var tight := _room < 780.0
	var footer: BoxContainer = UiStyle.column(8) if stacked else UiStyle.row(10 if tight else 22)
	var options := UiStyle.row(14 if tight else 22)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(options)
	var narrow := _room < 540.0
	var fallback := DEFAULT_BOTS_MOBILE if Settings.is_mobile() else DEFAULT_BOTS
	bot_count = Stepper.new(1.0, 11.0, float(Settings.read(Settings.BOT_COUNT, fallback)))
	bot_count.value_changed.connect(func(_value: float) -> void: _show_teams())
	options.add_child(_titled("Bots", bot_count))
	if _short:
		bot_count.name_it("Bots")
	_teams = TeamPicture.new()
	_teams.custom_minimum_size.x = 132.0 if stacked and not narrow else 162.0
	_teams.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	_teams.size_flags_vertical = Control.SIZE_SHRINK_END
	# 낮은 화면에는 그림이 들어갈 자리가 없다.
	_teams.visible = not _short
	options.add_child(_teams)
	var levels := OptionRows.segments([["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"],
		["veteran", "Veteran"]], _difficulty, func(level: String) -> void: _difficulty = level)
	var difficulty := _titled("Difficulty", levels)
	difficulty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(footer if narrow else options).add_child(difficulty)
	if _short and _room < 860.0 and not stacked:
		# 자리가 모자라면 그림만 둔다.
		range_button.custom_minimum_size.x = UiScreen.tap(50.0)
		range_button.find_children("*", "Label", true, false)[1].visible = false
	play_button = MenuKit.icon_button("START MATCH", "play", "PrimaryButton")
	play_button.custom_minimum_size = Vector2(0.0, UiScreen.tap(50.0 if _short else 58.0))
	if not stacked:
		play_button.custom_minimum_size.x = 250.0 if _room > 840.0 \
			else (182.0 if tight else 206.0)
	play_button.size_flags_vertical = Control.SIZE_SHRINK_END
	play_button.pressed.connect(_on_play)
	MenuKit.first_focus(play_button)
	if not stacked:
		if not _range_on_top():
			range_button.size_flags_vertical = Control.SIZE_SHRINK_END
			footer.add_child(range_button)
		footer.add_child(play_button)
		return footer
	var last := UiStyle.row(8)
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	range_button.custom_minimum_size.y = play_button.custom_minimum_size.y
	last.add_child(range_button)
	last.add_child(play_button)
	footer.add_child(last)
	return footer


## 스크롤되는 카드와 양 끝이 맞게 같은 여백을 둔다(menu_kit.gd의 scroll_column).
static func _inset(content: Control) -> Control:
	var edge := MarginContainer.new()
	edge.mouse_filter = Control.MOUSE_FILTER_PASS
	edge.add_theme_constant_override("margin_left", 4)
	edge.add_theme_constant_override("margin_right", 12)
	edge.add_child(content)
	return edge


func _titled(title: String, content: Control) -> VBoxContainer:
	var column := UiStyle.column(3)
	if not _short:
		column.add_child(UiStyle.caption(title))
	else:
		column.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(content)
	return column


func _show_teams() -> void:
	var total := int(bot_count.value) + 1
	if selected_mode() in Playlist.SOLO:
		_teams.set_teams(0, total - 1, true)
	else:
		_teams.set_teams(ceili(total / 2.0) - 1, floori(total / 2.0))
	# 목표 점수는 인원에 따라 달라진다.
	for mode: String in _goals:
		(_goals[mode][0] as Label).text = str(_goals[mode][1]) % MatchRules.score_limit_for(
			mode, total)
