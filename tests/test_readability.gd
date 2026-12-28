extends RefCounted
## 화면을 보고 바로 알아야 하는 것들: 글자 대비, 팀 색, 낮은 체력 경고, 점수판과 결과 화면의 수.

const Options := preload("res://game/core/options.gd")
const Contrast := preload("res://tests/ui/contrast_audit.gd")
const HealthBar := preload("res://game/ui/hud/health_bar.gd")
const Scoreboard := preload("res://game/ui/hud/scoreboard.gd")
const ResultCard := preload("res://game/ui/hud/performance.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const WorldLabels := preload("res://game/ui/hud/world_labels.gd")


func test_contrast_is_measured_like_wcag() -> String:
	var rows := [
		[Color.BLACK, Color.WHITE, 21.0], [Color.WHITE, Color.WHITE, 1.0],
		[Color("767676"), Color.WHITE, 4.54], [Color("ff0000"), Color.WHITE, 4.0],
	]
	for row: Array in rows:
		var got := Contrast.ratio(row[0], row[1])
		if absf(got - float(row[2])) > 0.02:
			return "%s on %s gave %.2f, expected %.2f" % [row[0], row[1], got, row[2]]
	if Contrast.needed(16, true, false) != 4.5 or Contrast.needed(32, false, false) != 3.0:
		return "small text needs 4.5:1, large text 3:1"
	return ""


## 색약 조합에서도 적 색과 우리 편 색의 글자가 어두운 판 위에서 읽혀야 한다.
func test_team_colours_can_be_read_in_every_palette() -> String:
	var before: Variant = Options.value("palette")
	var message := ""
	for palette: String in Options.ALL["palette"][2]:
		Options.store("palette", palette)
		for color: Color in [UiStyle.ally(), UiStyle.enemy()]:
			var got := Contrast.ratio(color, Color(0.05, 0.055, 0.07))
			if got < 4.5:
				message = "%s: %s is only %.1f:1 on a dark panel" % [palette, color, got]
	Options.store("palette", before)
	return message


func test_low_health_stays_on_screen_and_grows() -> String:
	if HealthBar.alarm(1.0) != 0.0 or HealthBar.alarm(0.5) != 0.0 or HealthBar.alarm(0.0) != 0.0:
		return "a healthy or dead player should see no warning"
	var hurt := HealthBar.alarm(0.3)
	var nearly := HealthBar.alarm(0.05)
	if hurt < 0.2 or nearly <= hurt:
		return "the warning should show at 30 %% and grow by 5 %%: %.2f, %.2f" % [hurt, nearly]
	if HealthBar.alarm(0.05, true) >= nearly or HealthBar.alarm(0.05, true) <= 0.0:
		return "reduced flashes should soften the warning, not remove it"
	return ""


func test_scoreboard_header_shows_the_match_score() -> String:
	if Scoreboard.header_total([4, 3], 0) != 4 or Scoreboard.header_total([4, 3], 1) != 3:
		return "the header should repeat the score that decided the match"
	return "" if Scoreboard.header_total([], 0) == -1 else "no score, no number"


func test_result_tells_where_the_xp_came_from() -> String:
	var got := ResultCard.xp_split([["KILL", 4, 400], ["VICTORY", 1, 500], ["HEADSHOT", 2, 100],
		["DOUBLE KILL", 1, 50], ["REVENGE", 1, 50], ["CAPTURE", 1, 200], ["CHALLENGE", 1, 700]])
	var wanted := [["MATCH", 500], ["KILLS", 500], ["OBJECTIVE", 200], ["CHALLENGES", 700],
		["MEDALS", 100]]
	if got != wanted:
		return "split was %s" % [got]
	return "" if ResultCard.xp_split([]).is_empty() else "no XP, no lines"


## 나를 쓰러뜨린 적의 표시는 화면 밖으로 나가도 그쪽 가장자리에 다 보인다. 안에 있으면 그대로다.
func test_the_killer_marker_stays_on_the_screen() -> String:
	var area := Vector2(720.0, 1560.0)
	var wide := 80.0
	var inside := Vector2(300.0, 500.0)
	if WorldLabels.kept_inside(inside, wide, area) != inside:
		return "a marker on the screen moved"
	for at: Vector2 in [Vector2(-900.0, 500.0), Vector2(5000.0, -40.0), Vector2(3.0, 9000.0)]:
		var got := WorldLabels.kept_inside(at, wide, area)
		if got.x < wide * 0.5 or got.x > area.x - wide * 0.5 or got.y < 40.0 or got.y > area.y:
			return "%s was drawn at %s, partly off the screen" % [at, got]
	return ""


## 도움과 방식의 목표는 메달이 아니라 제 묶음에 든다.
func test_assists_and_goals_are_not_counted_as_medals() -> String:
	var got := ResultCard.xp_split([["ASSIST", 2, 100], ["WAVE CLEARED", 1, 150],
		["ROUND WON", 1, 150], ["NEXT TIER", 3, 75], ["SURVIVED", 2, 80]])
	return "" if got == [["KILLS", 100], ["OBJECTIVE", 455]] else "split into %s" % [got]
