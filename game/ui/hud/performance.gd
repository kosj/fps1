extends PanelContainer
## 결과 화면의 내 성적: 순위, 점수·킬·데스·목표·메달, 이번 판 경험치와 레벨 진행, 다음에 풀리는 것.
## 자리가 넉넉하면 세로 카드, 낮은 화면에서는 한두 줄 띠다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Armory := preload("res://game/weapons/armory.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const CARD_WIDTH := 316.0
const MAX_CHALLENGES := 2

var strip := false
var room := 600.0

var _hash := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## info는 hud.gd의 follow가 받은 것(row, rank, players, objective, medals, career). 칸은 늘 여섯이다.
func show_info(info: Dictionary) -> void:
	var row: Array = info.get("row", [])
	var career: Dictionary = info.get("career", {})
	var content_hash := [row, info.get("rank"), info.get("medals"), career, strip, room].hash()
	if content_hash == _hash or row.is_empty():
		visible = visible and not row.is_empty()
		return
	_hash = content_hash
	visible = true
	MenuKit.clear(self)
	var style := UiStyle.stripe_box(Color(0.05, 0.055, 0.07, 0.94), UiStyle.ACCENT, 4)
	add_theme_stylebox_override("panel", UiStyle.margins(style, 14 if strip else 18,
		5 if strip else 14))
	if strip:
		_build_strip(info, career)
	else:
		_build_card(info, career)


## 성적 칸들: [값, 이름].
static func stats(info: Dictionary) -> Array:
	var row: Array = info["row"]
	var kills := int(row[2])
	var deaths := int(row[3])
	var found: Array = [
		[str(int(row[6]) if row.size() > 6 else kills * 100), "SCORE"], [str(kills), "KILLS"],
		[str(deaths), "DEATHS"], [str(MatchScore.row_assists(row)), "ASSISTS"],
	]
	var objective := str(info.get("objective", ""))
	if not objective.is_empty() and row.size() > 7:
		var value := int(row[7])
		found.append(["%d:%02d" % [value / 60, value % 60] if objective == "TIME" else str(value),
			objective])
	else:
		found.append(["%.1f" % (kills / maxf(deaths, 1.0)), "K / D"])
	found.append([str(int(info.get("medals", 0))), "MEDALS"])
	return found


func _build_card(info: Dictionary, career: Dictionary) -> void:
	custom_minimum_size.x = CARD_WIDTH
	var column := UiStyle.column(12)
	add_child(column)
	column.add_child(_rank(info, career, 52))
	if not str(career.get("title", "")).is_empty():
		column.add_child(UiStyle.caption(career["title"], UiStyle.ACCENT, UiStyle.SIZE_XS))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item: Array in stats(info):
		var cell := _stat(item, UiStyle.SIZE_L + 4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
	column.add_child(grid)
	if career.is_empty():
		return
	column.add_child(_progress(career))
	var next: Dictionary = career.get("next", {})
	if not next.is_empty():
		column.add_child(_next(next))
	for done: Array in (career.get("challenges", []) as Array).slice(-MAX_CHALLENGES):
		var line := UiStyle.row(8)
		line.add_child(UiStyle.icon("check", UiStyle.SIZE_S, UiStyle.GOOD))
		line.add_child(MenuKit.trimmed(UiStyle.label(str(done[0]), UiStyle.SIZE_S), true))
		line.add_child(UiStyle.label("+%d" % int(done[1]), UiStyle.SIZE_S, UiStyle.ACCENT,
			UiStyle.FONT_BOLD))
		column.add_child(line)


func _build_strip(info: Dictionary, career: Dictionary) -> void:
	custom_minimum_size.x = 0.0
	var split := room < 580.0
	var holder: BoxContainer = UiStyle.column(4) if split else UiStyle.row(14)
	add_child(holder)
	var line := UiStyle.row(10 if room < 700.0 else 20)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(line)
	line.add_child(_rank(info, {}, 30))
	for item: Array in stats(info):
		var cell := _stat(item, UiStyle.SIZE_M)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(cell)
	if career.is_empty():
		return
	var side := _progress(career)
	side.custom_minimum_size.x = 0.0 if split else minf(room * 0.23, 260.0)
	holder.add_child(side)


## 순위와 이번 판 경험치.
func _rank(info: Dictionary, career: Dictionary, size: int) -> Control:
	var line := UiStyle.row(8)
	var rank := int(info.get("rank", 1))
	line.add_child(UiStyle.label("#%d" % rank, size,
		UiStyle.ACCENT if rank == 1 else Color.WHITE, UiStyle.display_font()))
	var total := UiStyle.caption("of %d" % int(info.get("players", 1)), UiStyle.TEXT_DIM,
		UiStyle.SIZE_XS)
	total.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(total)
	if career.is_empty():
		return line
	line.add_child(UiStyle.spacer(0.0, 0.0, true))
	var earned := UiStyle.label("+%d XP" % int(career["earned"]), UiStyle.SIZE_XL, UiStyle.ACCENT,
		UiStyle.display_font())
	earned.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(earned)
	return line


static func _stat(item: Array, size: int) -> Control:
	var column := UiStyle.column(-3)
	column.add_child(UiStyle.label(item[0], size, Color.WHITE, UiStyle.FONT_BOLD))
	column.add_child(UiStyle.caption(item[1], UiStyle.TEXT_DIM, UiStyle.SIZE_XS))
	return column


## 레벨과 경험치 막대.
func _progress(career: Dictionary) -> Control:
	var column := UiStyle.column(3)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var line := UiStyle.row(8)
	column.add_child(line)
	line.add_child(UiStyle.caption("Level %d" % int(career["level"]), Color.WHITE, UiStyle.SIZE_XS))
	line.add_child(UiStyle.spacer(0.0, 0.0, true))
	var progress: Array = career["progress"]
	var need := int(progress[1])
	var text := "%d / %d XP" % [progress[0], need] if need > 0 else "TOP LEVEL"
	if strip:
		text = "+%d XP" % int(career["earned"])
	line.add_child(UiStyle.label(text, UiStyle.SIZE_XS, UiStyle.ACCENT if strip else UiStyle.TEXT_DIM,
		UiStyle.FONT_BOLD))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6.0
	bar.max_value = maxf(need, 1.0)
	bar.value = float(progress[0]) if need > 0 else 1.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bar)
	return column


func _next(next: Dictionary) -> Control:
	var line := UiStyle.row(10)
	if int(next["weapon"]) >= 0:
		var picture := MenuKit.picture(Armory.ICONS[next["weapon"]], Vector2(84.0, 34.0))
		picture.self_modulate = Color(1.5, 1.52, 1.56)
		line.add_child(picture)
	var text := UiStyle.column(-2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(MenuKit.trimmed(UiStyle.label("Next: %s" % next["title"],
		UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD), true))
	text.add_child(UiStyle.label("Level %d, %d XP to go" % [next["level"], next["xp_left"]],
		UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	line.add_child(text)
	return line
