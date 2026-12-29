extends PanelContainer
## 점수판: 왼쪽 내 팀, 오른쪽 적 팀. 팀마다 색 띠 머리글(이름과 경기 점수, 위의 점수 막대와 같은 수),
## 줄마다 이름·점수·킬·데스·도움과 방식별 목표 기록(점령 CAPS, 군번줄 TAGS, 하드포인트 TIME).
## 접속한 사람이 있는 판에서는 끝에 핑(왕복 지연, 밀리초)이 붙는다. 봇의 핑은 없다.
## 점수가 높은 순이다. 내 줄은 밝은 띠, 봇은 이름 뒤에 작은 로봇 표시, 사람은 이름 앞에 레벨과 밑에 칭호.
## 쓸 수 있는 너비(room)가 모자라면 칸을 줄이고, 세로 화면에서는 두 팀을 위아래로 쌓는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const HEADERS := ["YOUR TEAM", "ENEMY"]
const COLUMN_WIDTH := 334.0
const MIN_COLUMN := 246.0
const GAP := 18.0
const PADDING := 14.0
const OBJECTIVE_WIDTH := 44.0
const SCORE_WIDTH := 48.0
const PING_WIDTH := 38.0
## 핑이 이만큼(밀리초)부터 노란색, 붉은색이다.
const PING_WARN := 120
const PING_BAD := 200
const NUMBER_WIDTH := 24.0
const PING_AT := 9
const BADGE_AT := 10
const LEVEL_WIDTH := 20.0
## 이름 칸이 이보다 좁으면 칭호를 적지 않는다(가장 긴 칭호가 잘린다).
const TITLE_WIDTH := 116.0

var compact := false
## 개인전: 팀을 나누지 않고 순위대로 왼쪽부터 두 줄에 나눠 싣는다.
var solo := false
## 경기 점수 [내 팀, 적]. 비어 있으면 머리글에 수를 쓰지 않는다. 사람 점수의 합이 아니라 승패를 정한 수다
## (합을 쓰면 VICTORY 4 - 3 아래에 400과 1000이 나와 진 것처럼 보인다).
var totals: Array = []
## 점수판이 쓸 수 있는 너비.
var room := 700.0

var _box: BoxContainer
var _columns: Array = []
var _hash := 0
var _titled := true
var _style: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style = UiStyle.box(Color(0.03, 0.035, 0.045, 0.92), UiStyle.LINE, 1)
	add_theme_stylebox_override("panel", UiStyle.margins(_style, PADDING, 12))
	_box = BoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	for side in 2:
		var column := UiStyle.column(2)
		_box.add_child(column)
		_columns.append(column)


## lines의 각 항목은 [팀, 이름, 킬, 데스, 나인지, 봇인지, 점수, 목표, 도움, 핑, 명함]. 점수와 목표가 없으면
## (예전 서버) 킬로 점수를 셈한다. objective는 목표 칸 머리글이고 비어 있으면 칸이 없다.
func set_lines(lines: Array, own_team: int, objective := "") -> void:
	var content_hash := [lines, own_team, compact, objective, solo, room, totals].hash()
	if content_hash == _hash:
		return
	_hash = content_hash
	# 긴 머리글(BOMBS)이 옆 칸의 A에 붙어 "A BOMBS"로 읽히지 않게 띄운다.
	var room_for := maxf(OBJECTIVE_WIDTH, UiStyle.caps_font().get_string_size(objective,
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS).x + 10.0)
	var headings := ["PLAYER", "SCORE", "K", "D", "A"]
	var widths := [0.0, SCORE_WIDTH, NUMBER_WIDTH, NUMBER_WIDTH, NUMBER_WIDTH]
	if not objective.is_empty():
		headings.append(objective)
		widths.append(room_for)
	var pings := lines.any(func(line: Array) -> bool: return ping_of(line) >= 0)
	if pings:
		headings.append("PING")
		widths.append(PING_WIDTH)
	var ranked := lines.duplicate()
	ranked.sort_custom(func(a: Array, b: Array) -> bool:
		return _score(a) > _score(b) or (_score(a) == _score(b) and int(a[2]) > int(b[2])))
	var width := _arrange((0.0 if objective.is_empty() else room_for)
		+ (PING_WIDTH + 5.0 if pings else 0.0))
	# 줄의 여백, 레벨, 로봇 표시와 그 사이.
	var taken := LEVEL_WIDTH + UiStyle.SIZE_XS + 30.0
	for cell: float in widths:
		taken += cell + 5.0
	_titled = not compact and width - taken >= TITLE_WIDTH
	var half := ceili(ranked.size() / 2.0)
	for side in 2:
		var team := own_team if side == 0 else 1 - own_team
		var column: VBoxContainer = _columns[side]
		column.custom_minimum_size.x = width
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
			var color := UiStyle.ally() if side == 0 else UiStyle.enemy()
			column.add_child(_header(HEADERS[side], header_total(totals, side), color))
		column.add_child(_row(headings, widths, [], -1))
		for index in members.size():
			var line: Array = members[index]
			var cells := [str(line[1]), str(_score(line)), str(line[2]), str(line[3]),
				str(MatchScore.row_assists(line))]
			if not objective.is_empty():
				cells.append(_objective_text(line, objective))
			if pings:
				cells.append(str(ping_of(line)) if ping_of(line) >= 0 else "")
			var row := _row(cells, widths, line, index)
			column.add_child(row)
			_add_badge(row.get_child(0), CallingCard.unpack(_badge_of(line)))


## 사람의 줄: 이름 앞에 레벨, 이름 밑에 칭호(낮은 화면에서는 레벨만).
func _add_badge(row: HBoxContainer, badge: Dictionary) -> void:
	if int(badge["level"]) == 0:
		return
	var level := UiStyle.label(str(badge["level"]), UiStyle.SIZE_XS, UiStyle.ACCENT, UiStyle.FONT_BOLD)
	level.custom_minimum_size.x = LEVEL_WIDTH
	level.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var name_label := row.get_child(0)
	row.add_child(level)
	row.move_child(level, 0)
	if not _titled or str(badge["title"]).is_empty():
		return
	var who := UiStyle.column(-5)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.remove_child(name_label)
	who.add_child(name_label)
	who.add_child(MenuKit.trimmed(
		UiStyle.caption(badge["title"], UiStyle.TEXT_DIM, UiStyle.SIZE_XS)))
	row.add_child(who)
	row.move_child(who, 1)


## 머리글에 쓸 수(side 0은 내 팀). 경기 점수를 모르면 -1(쓰지 않는다).
static func header_total(scores: Array, side: int) -> int:
	return int(scores[side]) if side < scores.size() else -1


## 두 팀을 나란히 또는 위아래로 놓고, 한 팀 칸의 너비를 돌려준다. extra는 목표 칸 너비.
func _arrange(extra: float) -> float:
	var padding := 8.0 if compact else PADDING
	UiStyle.margins(_style, padding, 6.0 if compact else 12.0)
	var gap := 10.0 if compact else GAP
	var inner := room - padding * 2.0
	_box.vertical = (inner - gap) * 0.5 < MIN_COLUMN + extra
	_box.add_theme_constant_override("separation", 8 if _box.vertical else int(gap))
	var share := inner if _box.vertical else (inner - gap) * 0.5
	return minf(share, (COLUMN_WIDTH + extra) * (1.4 if _box.vertical else 1.0))


## 줄의 점수(lines 칸 6). 없으면 킬마다 100.
static func _score(line: Array) -> int:
	if line.size() > MatchScore.ROW_SCORE:
		return int(line[MatchScore.ROW_SCORE])
	return MatchScore.row_score([0, 0, line[2], line[3]])


## 줄의 핑(밀리초). 봇이거나 모르면 -1.
static func ping_of(line: Array) -> int:
	return int(line[PING_AT]) if line.size() > PING_AT else -1


static func _badge_of(line: Array) -> int:
	return int(line[BADGE_AT]) if line.size() > BADGE_AT else 0


## 목표 칸 글자. 하드포인트 시간은 1:05처럼 분과 초로.
static func _objective_text(line: Array, objective: String) -> String:
	var value := int(line[MatchScore.ROW_OBJECTIVE]) if line.size() > MatchScore.ROW_OBJECTIVE else 0
	if objective == MatchScore.objective_title("hp"):
		return "%d:%02d" % [value / 60, value % 60]
	return str(value)


func _header(title: String, score: int, color: Color) -> Control:
	var style := UiStyle.stripe_box(Color(color, 0.24), color, 4)
	var plate := UiStyle.panel(UiStyle.margins(style, 10, 1 if compact else 5))
	var row := UiStyle.row(8)
	plate.add_child(row)
	var title_label := UiStyle.label(title, UiStyle.SIZE_S if compact else UiStyle.SIZE_L,
		Color.WHITE, UiStyle.display_font())
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title_label)
	if score < 0:
		return plate
	var total := UiStyle.label(str(score), UiStyle.SIZE_S if compact else UiStyle.SIZE_L, Color.WHITE,
		UiStyle.FONT_DISPLAY)
	row.add_child(total)
	return plate


## 한 줄. widths는 칸마다의 너비, line은 그 사람(lines의 한 항목)이고 비어 있으면 머리글 줄이다.
func _row(cells: Array, widths: Array, line: Array, index: int) -> Control:
	var heading := line.is_empty()
	var me := not heading and bool(line[4])
	var bot := line.size() > 5 and bool(line[5])
	var back := Color(1, 1, 1, 0.06 if index % 2 == 0 else 0.02)
	var style := UiStyle.box(Color(0, 0, 0, 0) if heading else back)
	if me:
		style = UiStyle.stripe_box(Color(UiStyle.own(), 0.14), UiStyle.own(), 3)
	var plate := UiStyle.panel(UiStyle.margins(style, 8 if compact else 10,
		-1 if compact else (0 if heading else (1 if _titled else 2))))
	var row := UiStyle.row(5)
	plate.add_child(row)
	var font_size := UiStyle.SIZE_S if compact else UiStyle.SIZE_M
	for index_cell in cells.size():
		var text: String = cells[index_cell]
		var label: Label
		if heading:
			label = UiStyle.caption(text, UiStyle.TEXT_DIM, UiStyle.SIZE_XS)
		else:
			var color := Color.WHITE if me or index_cell == 1 else UiStyle.TEXT
			if index_cell > 4 and widths[index_cell] == PING_WIDTH and ping_of(line) >= PING_WARN:
				color = UiStyle.ENEMY.lightened(0.3) if ping_of(line) >= PING_BAD else UiStyle.ACCENT
			label = UiStyle.label(text, font_size, color, UiStyle.FONT_BOLD)
		if index_cell == 0:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.clip_text = true
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.set_meta("may_trim", true)
			row.add_child(label)
			if bot:
				row.add_child(UiStyle.icon("robot", UiStyle.SIZE_XS, UiStyle.TEXT_FAINT))
		else:
			label.custom_minimum_size = Vector2(widths[index_cell], 0.0)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(label)
	return plate
