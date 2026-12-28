extends PanelContainer
## 점수판: 왼쪽 내 팀, 오른쪽 적 팀. 팀마다 색 띠 머리글(이름과 점수 합계),
## 줄마다 이름·점수·킬·데스와 방식별 목표 기록(점령 CAPS, 군번줄 TAGS, 하드포인트 TIME).
## 점수가 높은 순이다. 내 줄은 호박색 띠, 봇은 이름 뒤에 작은 BOT 표시.

const UiStyle := preload("res://game/ui/ui_style.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const HEADERS := ["YOUR TEAM", "ENEMY"]
const COLUMN_WIDTH := 250.0
## 목표 칸이 있으면 이만큼 넓힌다.
const OBJECTIVE_WIDTH := 46.0
const SCORE_WIDTH := 52.0
const NUMBER_WIDTH := 30.0

var compact := false
## 개인전: 팀을 나누지 않고 순위대로 왼쪽부터 두 줄에 나눠 싣는다.
var solo := false

var _columns: Array = []
var _hash := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var style := UiStyle.box(Color(0.03, 0.035, 0.045, 0.86), UiStyle.LINE, 1)
	add_theme_stylebox_override("panel", UiStyle.margins(style, 14, 12))
	var row := UiStyle.row(22)
	add_child(row)
	for side in 2:
		var column := UiStyle.column(2)
		column.custom_minimum_size = Vector2(COLUMN_WIDTH, 0.0)
		row.add_child(column)
		_columns.append(column)


## lines의 각 항목은 [팀, 이름, 킬, 데스, 나인지, 봇인지, 점수, 목표]. 점수와 목표가 없으면
## (예전 서버) 킬로 점수를 셈한다. objective는 목표 칸 머리글이고 비어 있으면 칸이 없다.
func set_lines(lines: Array, own_team: int, objective := "") -> void:
	var content_hash := [lines, own_team, compact, objective, solo].hash()
	if content_hash == _hash:
		return
	_hash = content_hash
	var headings := ["PLAYER", "SCORE", "K", "D"]
	if not objective.is_empty():
		headings.append(objective)
	var ranked := lines.duplicate()
	ranked.sort_custom(func(a: Array, b: Array) -> bool:
		return _score(a) > _score(b) or (_score(a) == _score(b) and int(a[2]) > int(b[2])))
	var half := ceili(ranked.size() / 2.0)
	for side in 2:
		var team := own_team if side == 0 else 1 - own_team
		var column: VBoxContainer = _columns[side]
		column.custom_minimum_size.x = COLUMN_WIDTH + (0.0 if objective.is_empty() else OBJECTIVE_WIDTH)
		for child in column.get_children():
			column.remove_child(child)
			child.queue_free()
		var members: Array = ranked.filter(func(line: Array) -> bool: return int(line[0]) == team)
		if solo:
			members = ranked.slice(0, half) if side == 0 else ranked.slice(half)
			var ranks := "RANK 1 - %d" % half
			if side == 1:
				ranks = "RANK %d - %d" % [half + 1, maxi(ranked.size(), half + 1)]
			column.add_child(_header(ranks, -1, UiStyle.ACCENT))
		else:
			var total := 0
			for line: Array in members:
				total += _score(line)
			var color := UiStyle.ally() if side == 0 else UiStyle.enemy()
			column.add_child(_header(HEADERS[side], total, color))
		column.add_child(_row(headings, false, false, -1, true))
		for index in members.size():
			var line: Array = members[index]
			var cells := [str(line[1]), str(_score(line)), str(line[2]), str(line[3])]
			if not objective.is_empty():
				cells.append(_objective_text(line, objective))
			column.add_child(_row(cells, bool(line[4]), bool(line[5]) if line.size() > 5 else false,
				index, false))


## 줄의 점수(lines 칸 6). 없으면 킬마다 100.
static func _score(line: Array) -> int:
	if line.size() > MatchScore.ROW_SCORE:
		return int(line[MatchScore.ROW_SCORE])
	return MatchScore.row_score([0, 0, line[2], line[3]])


## 목표 칸 글자. 하드포인트 시간은 1:05처럼 분과 초로.
static func _objective_text(line: Array, objective: String) -> String:
	var value := int(line[MatchScore.ROW_OBJECTIVE]) if line.size() > MatchScore.ROW_OBJECTIVE else 0
	if objective == MatchScore.objective_title("hp"):
		return "%d:%02d" % [value / 60, value % 60]
	return str(value)


func _header(title: String, score: int, color: Color) -> Control:
	var style := UiStyle.stripe_box(Color(color, 0.22), color, 4)
	var plate := UiStyle.panel(UiStyle.margins(style, 10, 3 if compact else 5))
	var row := UiStyle.row(8)
	plate.add_child(row)
	var title_label := UiStyle.label(title, UiStyle.SIZE_M if compact else UiStyle.SIZE_L,
		Color.WHITE, UiStyle.display_font())
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_label)
	if score < 0:
		return plate
	var total := UiStyle.label(str(score), UiStyle.SIZE_M if compact else UiStyle.SIZE_L, color,
		UiStyle.FONT_DISPLAY)
	row.add_child(total)
	return plate


func _row(cells: Array, me: bool, bot: bool, index: int, heading: bool) -> Control:
	var back := Color(1, 1, 1, 0.05 if index % 2 == 0 else 0.02)
	var style := UiStyle.box(Color(0, 0, 0, 0) if heading else back)
	if me:
		style = UiStyle.stripe_box(Color(UiStyle.ACCENT, 0.16), UiStyle.ACCENT, 3)
	var plate := UiStyle.panel(UiStyle.margins(style, 10, 0 if compact else 2))
	var row := UiStyle.row(6)
	plate.add_child(row)
	var font_size := UiStyle.SIZE_S if compact else UiStyle.SIZE_M
	for index_cell in cells.size():
		var text: String = cells[index_cell]
		var label: Label
		if heading:
			label = UiStyle.caption(text, UiStyle.TEXT_FAINT, 11)
		else:
			var color := Color.WHITE if me else UiStyle.TEXT
			if index_cell == 1:
				color = Color.WHITE
			elif index_cell == 3 and not me:
				color = UiStyle.TEXT_DIM
			label = UiStyle.label(text, font_size, color, UiStyle.FONT_BOLD)
		if index_cell == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.clip_text = true
			row.add_child(label)
			if bot:
				row.add_child(UiStyle.caption("BOT", UiStyle.TEXT_FAINT, 10))
		else:
			var width := NUMBER_WIDTH
			if index_cell == 1:
				width = SCORE_WIDTH
			elif index_cell == 4:
				width = OBJECTIVE_WIDTH
			label.custom_minimum_size = Vector2(width, 0.0)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(label)
	return plate
