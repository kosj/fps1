extends VBoxContainer
## 판이 끝났을 때의 결과: 큰 VICTORY / DEFEAT / DRAW, 양 팀 점수, 이번 판 상위 3명(1등은 MVP),
## 이번 판 경험치, 다음 판 안내.

const UiStyle := preload("res://game/ui/ui_style.gd")
const TITLES := {"victory": "VICTORY", "defeat": "DEFEAT", "draw": "DRAW"}

var compact := false

var _title: Label
var _line: ColorRect
var _mine: Label
var _theirs: Label
var _scores: HBoxContainer
var _xp: Label
var _next: Label
var _podium: HBoxContainer
var _podium_hash := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 2)
	_title = UiStyle.label("", 96, UiStyle.ACCENT, UiStyle.display_font())
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_title.add_theme_constant_override("outline_size", 8)
	add_child(_title)
	_line = ColorRect.new()
	_line.custom_minimum_size = Vector2(160.0, 3.0)
	_line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_line)
	_scores = UiStyle.row(14)
	_scores.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_scores)
	_mine = UiStyle.label("0", UiStyle.SIZE_XXL, UiStyle.ally(), UiStyle.FONT_DISPLAY)
	_scores.add_child(_mine)
	_scores.add_child(UiStyle.label("-", UiStyle.SIZE_XL, UiStyle.TEXT_DIM, UiStyle.FONT_DISPLAY))
	_theirs = UiStyle.label("0", UiStyle.SIZE_XXL, UiStyle.enemy(), UiStyle.FONT_DISPLAY)
	_scores.add_child(_theirs)
	_podium = UiStyle.row(8)
	_podium.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_podium)
	_xp = UiStyle.label("", UiStyle.SIZE_M, UiStyle.ACCENT, UiStyle.caps_font())
	_xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_xp)
	_next = UiStyle.caption("NEXT MATCH STARTING SOON", UiStyle.TEXT_DIM, 12)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_next)


## outcome은 victory, defeat, draw. xp_line은 비어 있을 수 있다.
## podium은 상위 인원 [[이름, 아군인지, 점수, 킬, 데스, 나인지], ...](점수 순).
func show_result(
	outcome: String, mine: int, theirs: int, xp_line: String, podium: Array = []
) -> void:
	var color := UiStyle.TEXT
	if outcome == "victory":
		color = UiStyle.ACCENT
	elif outcome == "defeat":
		color = UiStyle.enemy()
	_title.text = str(TITLES.get(outcome, outcome.to_upper()))
	_title.add_theme_color_override("font_color", color)
	_title.add_theme_font_size_override("font_size", 64 if compact else 96)
	_line.color = color
	_mine.text = str(mine)
	_theirs.text = str(theirs)
	_xp.text = xp_line
	_xp.visible = not xp_line.is_empty()
	# 낮은 화면에서 상위 3명을 보일 때는 큰 점수 줄을 뺀다(위쪽 점수판에 같은 점수가 있다).
	_scores.visible = not (compact and not podium.is_empty())
	_show_podium(podium)


func _show_podium(podium: Array) -> void:
	var content_hash := [podium, compact].hash()
	if content_hash == _podium_hash:
		return
	_podium_hash = content_hash
	for child in _podium.get_children():
		_podium.remove_child(child)
		child.queue_free()
	_podium.visible = not podium.is_empty()
	for index in podium.size():
		_podium.add_child(_card(index, podium[index]))


## 한 사람 칸: 위에 순위(1등은 별과 MVP, 호박색 테두리), 이름(팀 색, 나는 흰색), 점수와 킬/데스.
func _card(index: int, entry: Array) -> Control:
	var team_color := UiStyle.ally() if bool(entry[1]) else UiStyle.enemy()
	var me := bool(entry[5])
	var back := Color(UiStyle.ACCENT, 0.16) if me else Color(0.03, 0.035, 0.045, 0.82)
	var border := UiStyle.ACCENT if index == 0 else UiStyle.LINE
	var style := UiStyle.box(back, border, 2 if index == 0 else 1)
	var plate := UiStyle.panel(UiStyle.margins(style, 12, 4 if compact else 7))
	plate.custom_minimum_size = Vector2(150.0 if compact else 176.0, 0.0)
	var column := UiStyle.column(0)
	plate.add_child(column)
	var top := UiStyle.row(6)
	column.add_child(top)
	var rank_color := UiStyle.ACCENT if index == 0 else UiStyle.TEXT_DIM
	top.add_child(UiStyle.label("#%d" % (index + 1), UiStyle.SIZE_M, rank_color, UiStyle.FONT_DISPLAY))
	if index == 0:
		top.add_child(UiStyle.icon("star", UiStyle.SIZE_S, UiStyle.ACCENT))
		top.add_child(UiStyle.caption("MVP", UiStyle.ACCENT, UiStyle.SIZE_S))
	var name_label := UiStyle.label(str(entry[0]), UiStyle.SIZE_S if compact else UiStyle.SIZE_M,
		Color.WHITE if me else team_color, UiStyle.FONT_BOLD)
	name_label.clip_text = true
	name_label.custom_minimum_size = Vector2(120.0, 0.0)
	column.add_child(name_label)
	var line := "%d  ·  %d / %d" % [int(entry[2]), int(entry[3]), int(entry[4])]
	column.add_child(UiStyle.caption(line, UiStyle.TEXT_DIM, UiStyle.SIZE_XS))
	return plate
