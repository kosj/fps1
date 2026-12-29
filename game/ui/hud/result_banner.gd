extends VBoxContainer
## 판이 끝났을 때의 머리 부분: 큰 VICTORY / DEFEAT / DRAW, 양 팀 점수, 상위 3명(1등은 MVP).
## 낮은 화면(compact)에서는 글자를 줄이고 상위 3명은 뺀다(점수판에 순서대로 있다). 720 높이의 창(low)도
## 상위 3명을 빼서, 이번 판에 얻은 것(performance.gd)이 스크롤 없이 보이게 한다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const CardArt := preload("res://game/ui/card_art.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const TITLES := {"victory": "VICTORY", "defeat": "DEFEAT", "draw": "DRAW"}

var compact := false
var low := false
## 상위 3명 칸이 쓸 수 있는 너비.
var podium_room := 900.0

var _head: BoxContainer
var _title: Label
var _mine: Label
var _theirs: Label
var _dash: Label
var _podium: HBoxContainer
var _podium_hash := 0
var _wide := 214.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)
	_head = UiStyle.row(30)
	_head.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_head)
	_title = UiStyle.label("", 92, UiStyle.ACCENT, UiStyle.display_font())
	_head.add_child(_title)
	var scores := UiStyle.row(12)
	scores.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head.add_child(scores)
	_mine = UiStyle.label("0", UiStyle.SIZE_XXL, UiStyle.ally(), UiStyle.FONT_DISPLAY)
	_dash = UiStyle.label("-", UiStyle.SIZE_XL, UiStyle.TEXT_DIM, UiStyle.FONT_DISPLAY)
	_dash.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_theirs = UiStyle.label("0", UiStyle.SIZE_XXL, UiStyle.enemy(), UiStyle.FONT_DISPLAY)
	for label: Label in [_mine, _dash, _theirs]:
		scores.add_child(label)
	_podium = UiStyle.row(8)
	_podium.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_podium)


## outcome은 victory, defeat, draw.
## podium은 상위 인원 [[이름, 아군인지, 점수, 킬, 데스, 나인지, 명함], ...](점수 순).
func show_result(outcome: String, mine: int, theirs: int, podium: Array = []) -> void:
	var color := UiStyle.TEXT
	if outcome == "victory":
		color = UiStyle.ACCENT
	elif outcome == "defeat":
		color = UiStyle.enemy()
	_title.text = str(TITLES.get(outcome, outcome.to_upper()))
	_title.add_theme_color_override("font_color", color)
	_title.add_theme_font_size_override("font_size", 36 if compact else (56 if low else 92))
	_mine.text = str(mine)
	_theirs.text = str(theirs)
	for label: Label in [_mine, _theirs]:
		label.add_theme_font_size_override("font_size", 28 if compact else (40 if low else 56))
	_show_podium([] if compact or low else podium)


func _show_podium(podium: Array) -> void:
	var content_hash := podium.hash()
	if content_hash == _podium_hash:
		return
	_podium_hash = content_hash
	for child in _podium.get_children():
		_podium.remove_child(child)
		child.queue_free()
	_podium.visible = not podium.is_empty()
	_wide = clampf((podium_room - 20.0) / 3.0, 150.0, 230.0)
	for index in podium.size():
		_podium.add_child(_card(index, podium[index]))


## 한 사람 칸: 위에 순위(1등은 별과 MVP, 호박색 테두리), 이름(팀 색, 나는 흰색), 점수와 킬/데스.
## 사람이면 레벨과 칭호가 한 줄 더 붙고, 고른 명함이 뒤에 깔린다.
func _card(index: int, entry: Array) -> Control:
	var team_color := UiStyle.ally() if bool(entry[1]) else UiStyle.enemy()
	var me := bool(entry[5])
	var back := Color(0.2, 0.155, 0.06, 0.92) if me else Color(0.03, 0.035, 0.045, 0.88)
	var border := UiStyle.ACCENT if index == 0 else UiStyle.LINE
	var style := UiStyle.box(back, border, 2 if index == 0 else 1)
	var plate := UiStyle.panel(UiStyle.margins(style, 14, 7))
	plate.custom_minimum_size = Vector2(_wide, 0.0)
	var badge := CallingCard.unpack(int(entry[6]) if entry.size() > 6 else 0)
	plate.draw.connect(func() -> void:
		CardArt.paint(plate, Rect2(Vector2.ZERO, plate.size).grow(-2.0), badge["card"]))
	var column := UiStyle.column(0)
	plate.add_child(column)
	var top := UiStyle.row(6)
	column.add_child(top)
	var rank_color := UiStyle.ACCENT if index == 0 else UiStyle.TEXT_DIM
	top.add_child(UiStyle.label("#%d" % (index + 1), UiStyle.SIZE_M, rank_color, UiStyle.FONT_DISPLAY))
	if index == 0:
		top.add_child(UiStyle.icon("star", UiStyle.SIZE_XS, UiStyle.ACCENT))
		top.add_child(UiStyle.caption("MVP", UiStyle.ACCENT, UiStyle.SIZE_XS))
	var name_label := UiStyle.label(str(entry[0]), UiStyle.SIZE_M, Color.WHITE if me else team_color,
		UiStyle.FONT_BOLD)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.set_meta("may_trim", true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	if int(badge["level"]) > 0:
		var about := "LEVEL %d" % badge["level"]
		if not str(badge["title"]).is_empty():
			about += "  ·  " + str(badge["title"])
		column.add_child(UiStyle.caption(about, UiStyle.TEXT, UiStyle.SIZE_XS))
	column.add_child(UiStyle.caption("%d pts  ·  %d K  %d D" % [
		int(entry[2]), int(entry[3]), int(entry[4])], UiStyle.TEXT_DIM, UiStyle.SIZE_XS))
	return plate
