extends PanelContainer
## 결과 화면의 내 성적: 순위, 점수·킬·데스·목표·메달, 이번 판 경험치와 어디서 얻었는지, 레벨 진행,
## 이번 판에 풀린 것과 끝낸 과제, 다음에 풀리는 것.
## 자리가 넉넉하면 세로 카드, 낮거나 좁은 화면에서는 가로 띠다. 띠도 같은 것을 모두 보여 준다.
## 카드에서는 얻은 것(경험치, 레벨, 풀린 것)이 성적보다 위에 있다. 잘리면 안 되는 것이 먼저다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Armory := preload("res://game/weapons/armory.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const Progression := preload("res://game/core/progression.gd")
const CARD_WIDTH := 316.0
const MAX_CHALLENGES := 2
## 경험치 내역의 묶음과 거기 드는 이유(xp_tracker.gd). 어디에도 없는 이유는 메달이다.
const XP_GROUPS := {
	"MATCH": ["VICTORY", "MATCH"], "KILLS": ["KILL", "HEADSHOT", "ASSIST"],
	"OBJECTIVE": ["CAPTURE", "HARDPOINT", "KILL CONFIRMED", "KILL DENIED", "WAVE CLEARED",
		"ROUND WON", "NEXT TIER", "SURVIVED"],
	"CHALLENGES": ["CHALLENGE"], "MEDALS": [],
}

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


## 경험치 내역을 몇 묶음으로 줄인다: [[묶음 이름, 경험치], ...]. 0인 묶음은 뺀다.
## sources는 xp_tracker.gd의 report가 준 [이유, 횟수, 경험치]의 목록.
static func xp_split(sources: Array) -> Array:
	var sums := {}
	for source: Array in sources:
		var home := "MEDALS"
		for group: String in XP_GROUPS:
			if source[0] in XP_GROUPS[group]:
				home = group
		sums[home] = int(sums.get(home, 0)) + int(source[2])
	var found: Array = []
	for group: String in XP_GROUPS:
		if int(sums.get(group, 0)) > 0:
			found.append([group, sums[group]])
	return found


func _build_card(info: Dictionary, career: Dictionary) -> void:
	custom_minimum_size.x = CARD_WIDTH
	var column := UiStyle.column(9)
	add_child(column)
	column.add_child(_rank(info, career, 52))
	if not str(career.get("title", "")).is_empty():
		column.add_child(UiStyle.caption(career["title"], UiStyle.ACCENT, UiStyle.SIZE_XS))
	var gains := _gains(career)
	if not career.is_empty():
		column.add_child(_progress(career))
	for gain in gains:
		column.add_child(gain)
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
	var split := xp_split(career.get("sources", []))
	if not split.is_empty():
		var list := GridContainer.new()
		list.columns = 2
		list.add_theme_constant_override("h_separation", 20)
		list.add_theme_constant_override("v_separation", 0)
		list.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(list)
		for part: Array in split:
			var line := _xp_part(part)
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			list.add_child(line)
	# 얻은 것이 많으면 카드가 화면을 넘지 않게 다음 것은 뺀다(CAREER에 늘 있다).
	var next: Dictionary = career.get("next", {})
	if not next.is_empty() and gains.size() < 2:
		column.add_child(_next(next))


func _build_strip(info: Dictionary, career: Dictionary) -> void:
	custom_minimum_size.x = 0.0
	var split := room < 580.0
	var rows := UiStyle.column(5)
	add_child(rows)
	var holder: BoxContainer = UiStyle.column(4) if split else UiStyle.row(18)
	rows.add_child(holder)
	var line := UiStyle.row(6 if room < 640.0 else (10 if room < 700.0 else 20))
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
	# 아랫줄: 경험치 내역, 그리고 풀린 것과 끝낸 과제. 둘 다 없을 때만 다음에 풀리는 것을 쓴다.
	var below: BoxContainer = UiStyle.column(4) if split else UiStyle.row(18)
	rows.add_child(below)
	var parts := HFlowContainer.new()
	parts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parts.add_theme_constant_override("h_separation", 14)
	for part: Array in xp_split(career.get("sources", [])):
		parts.add_child(_xp_part(part))
	if parts.get_child_count() > 0:
		below.add_child(parts)
	else:
		parts.free()
	var gains := _gains(career)
	var next: Dictionary = career.get("next", {})
	if gains.is_empty() and not next.is_empty():
		gains.append(MenuKit.trimmed(UiStyle.label("Next: %s, %d XP to go" % [next["title"],
			next["xp_left"]], UiStyle.SIZE_XS, UiStyle.TEXT, UiStyle.FONT_BOLD), true))
	if gains.is_empty():
		return
	var news := UiStyle.column(2)
	news.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	below.add_child(news)
	for gain in gains:
		news.add_child(gain)


## 경험치 내역 한 칸: 묶음 이름과 얻은 양.
static func _xp_part(part: Array) -> HBoxContainer:
	var line := UiStyle.row(6)
	line.add_child(UiStyle.caption(part[0], UiStyle.TEXT_DIM, UiStyle.SIZE_XS))
	line.add_child(UiStyle.label("+%d" % int(part[1]), UiStyle.SIZE_XS, UiStyle.ACCENT,
		UiStyle.FONT_BOLD))
	return line


## 이번 판에 풀린 것과 끝낸 과제의 줄들.
static func _gains(career: Dictionary) -> Array[Control]:
	var lines: Array[Control] = []
	var opened: Array = (career.get("unlocked", []) as Array).map(Progression.reward_title)
	if not opened.is_empty():
		lines.append(_gain("Unlocked: " + ", ".join(PackedStringArray(opened)), ""))
	for done: Array in (career.get("challenges", []) as Array).slice(-MAX_CHALLENGES):
		lines.append(_gain(str(done[0]), "+%d" % int(done[1])))
	return lines


static func _gain(text: String, amount: String) -> Control:
	var line := UiStyle.row(8)
	# 배치 검사(tests/ui/ui_screens.gd)가 스크롤하지 않아도 보이는지 확인한다.
	line.set_meta("reward", text)
	line.add_child(UiStyle.icon("check", UiStyle.SIZE_S, UiStyle.GOOD))
	line.add_child(MenuKit.trimmed(UiStyle.label(text, UiStyle.SIZE_S, Color.WHITE,
		UiStyle.FONT_BOLD), true))
	if not amount.is_empty():
		line.add_child(UiStyle.label(amount, UiStyle.SIZE_S, UiStyle.ACCENT, UiStyle.FONT_BOLD))
	return line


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
