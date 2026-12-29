extends RefCounted
## 터치 단추의 자리와 크기 계산(그리기와 입력은 touch_controls.gd, 옮기기는 menu/touch_editor.gd).
## - 기본 자리는 오른쪽 아래 모서리에서 잰 거리다. 높이 480(가로 휴대폰)보다 낮은 화면에서는 함께 줄어든다.
## - 단추 크기 설정은 반지름을 그대로, 간격은 조금만 키워 서로 겹치지 않게 한다.
## - 왼손잡이면 전투 단추를 좌우로 뒤집고 스틱을 오른쪽에 둔다. 위쪽 단추(일시 정지 등)는 그대로다.
## - 플레이어가 옮긴 자리는 같은 좌표로 저장하고, 기기가 바뀌어도 화면 밖으로 나가지 않게 당긴다.
##   가로로 들 때와 세로로 들 때의 자리를 따로 저장한다(기본 배치부터 다르다).

const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const SAVED := "touch/moved"
const SAVED_TALL := "touch/moved_tall"
const FULL_HEIGHT := 480.0
## 이보다 좁으면 킬스트릭 칸을 둘째 줄로 내린다(가운데 점수판과 겹치지 않게). 세로 화면에서는
## 오른쪽 끝에 위아래로 놓는다.
const ONE_ROW_WIDTH := 960.0
## 이름 -> [모서리에서의 거리, 반지름]. Call of Duty Mobile의 기본 배치를 참고했다.
const ACTIONS := {
	"fire": [Vector2(120.0, 130.0), 66.0], "aim": [Vector2(250.0, 75.0), 44.0],
	"jump": [Vector2(75.0, 265.0), 44.0], "crouch": [Vector2(225.0, 205.0), 42.0],
	"reload": [Vector2(350.0, 58.0), 38.0], "weapon": [Vector2(178.0, 300.0), 38.0],
	"grenade": [Vector2(320.0, 158.0), 38.0], "tactical": [Vector2(405.0, 132.0), 34.0],
	"melee": [Vector2(300.0, 262.0), 36.0], "ping": [Vector2(100.0, 353.0), 32.0],
}
## 세로로 든 화면: 두 엄지가 가까우므로 오른쪽 절반에 위아래로 길게 놓는다.
const ACTIONS_TALL := {
	"fire": [Vector2(98.0, 232.0), 62.0], "aim": [Vector2(218.0, 186.0), 42.0],
	"jump": [Vector2(62.0, 356.0), 42.0], "crouch": [Vector2(214.0, 288.0), 40.0],
	"reload": [Vector2(160.0, 106.0), 36.0], "weapon": [Vector2(160.0, 380.0), 36.0],
	"grenade": [Vector2(62.0, 112.0), 36.0], "tactical": [Vector2(248.0, 92.0), 33.0],
	"melee": [Vector2(256.0, 382.0), 34.0], "ping": [Vector2(62.0, 447.0), 32.0],
}
## 위쪽 줄: 이름 -> 오른쪽 끝에서의 순서.
const TOP := {"pause": 0, "score": 1, "streak_3": 2, "streak_2": 3, "streak_1": 4}
const TOP_RADIUS := 28.0
const TOP_STEP := 62.0
## 노치 때문에 화면이 조금 낮아져도 위쪽 단추는 이 반지름(CSS 44 px의 절반)을 지킨다.
const TOP_LEAST := 27.5
const TOP_EDGE := Vector2(38.0, 36.0)


## 지금 설정대로의 배치. 이름 -> [중심, 반지름].
static func current(area: Vector2) -> Dictionary:
	return compute(area, float(Options.value("touch_size")), Options.on("touch_left"),
		moved(is_tall(area)))


static func is_tall(area: Vector2) -> bool:
	return area.y > area.x


## area는 단추를 놓을 수 있는 크기(안전 영역 안), places는 플레이어가 이 방향으로 들고 옮긴 자리.
static func compute(
	area: Vector2, button_size := 1.0, left_handed := false, places := {}
) -> Dictionary:
	var shrink := shrink_for(area)
	var layout := {}
	var rows := _add_top(layout, area, shrink)
	var table := ACTIONS_TALL if is_tall(area) else ACTIONS
	var spread := 1.0 + (button_size - 1.0) * 0.42
	# 가장 높은 단추가 위쪽 줄에 닿으면 전체를 그만큼 줄인다.
	var highest := 0.0
	for button: String in table:
		highest = maxf(highest, table[button][0].y * spread + float(table[button][1]) * button_size)
	var fit := minf(1.0, (area.y - rows - 6.0) / (highest * shrink))
	for button: String in table:
		var radius := float(table[button][1]) * button_size * shrink * fit
		var reach: Vector2 = table[button][0] * spread * shrink * fit
		if places.has(button):
			reach = places[button] * shrink
		var center := area - reach
		if left_handed:
			center.x = reach.x
		layout[button] = [keep_inside(center, radius, area), radius]
	return layout


## 낮은 화면에서 단추를 줄이는 배율.
static func shrink_for(area: Vector2) -> float:
	return clampf(minf(area.x, area.y) / FULL_HEIGHT, 0.6, 1.0)


## 위쪽 줄(일시 정지, 점수판, 킬스트릭)을 넣고 그 줄의 아래 끝을 돌려준다.
static func _add_top(layout: Dictionary, area: Vector2, shrink: float) -> float:
	var one_row := area.x >= ONE_ROW_WIDTH * shrink and area.x > area.y
	var radius := maxf(TOP_RADIUS * shrink, minf(TOP_LEAST, TOP_STEP * shrink * 0.5 - 1.5))
	for button: String in TOP:
		var place := int(TOP[button])
		var line := 0
		if area.y > area.x and place >= 2:
			line = 5 - place
			place = 0
		elif not one_row and place >= 2:
			place -= 2
			line = 1
		var reach := Vector2(TOP_EDGE.x + TOP_STEP * place, TOP_EDGE.y + TOP_STEP * line) * shrink
		layout[button] = [Vector2(area.x - reach.x, reach.y), radius]
	return (TOP_EDGE.y + (0.0 if one_row else TOP_STEP)) * shrink + radius


static func keep_inside(center: Vector2, radius: float, area: Vector2) -> Vector2:
	return center.clamp(Vector2(radius, radius), (area - Vector2(radius, radius)).max(
		Vector2(radius, radius)))


## 높이 top부터 bottom까지의 띠에서 middle을 품은 빈 구간(왼쪽 끝, 오른쪽 끝). HUD가 단추를 피해 놓는 데 쓴다.
## limits는 화면이 허락하는 왼쪽과 오른쪽 끝, places는 current()의 결과를 화면 좌표로 옮긴 것.
static func free_span(places: Dictionary, top: float, bottom: float, middle: float,
		limits: Vector2) -> Vector2:
	var span := limits
	for button: String in places:
		var center: Vector2 = places[button][0]
		var radius := float(places[button][1]) + 4.0
		var away := maxf(maxf(top - center.y, center.y - bottom), 0.0)
		if away >= radius:
			continue
		var half := radius if TOP.has(button) else sqrt(radius * radius - away * away)
		if center.x > middle:
			span.y = minf(span.y, center.x - half)
		else:
			span.x = maxf(span.x, center.x + half)
	return span


## 가상 스틱의 기본 자리.
static func stick_home(area: Vector2, left_handed: bool) -> Vector2:
	var home := Vector2(area.x * 0.15, area.y * 0.68)
	if area.y > area.x:
		home = Vector2(area.x * 0.24, area.y - 250.0)
	return Vector2(area.x - home.x, home.y) if left_handed else home


## 그 자리를 누르면 스틱이 되는지(화면의 스틱 쪽 45 %).
static func is_stick_side(at: Vector2, area: Vector2, left_handed: bool) -> bool:
	return at.x > area.x * 0.55 if left_handed else at.x < area.x * 0.45


## 다른 단추와 겹치는지. 겹치면 그 단추 이름, 아니면 빈 글자.
static func overlapping(layout: Dictionary, button: String, center: Vector2) -> String:
	var radius := float(layout[button][1])
	for other: String in layout:
		if other != button:
			var room := radius + float(layout[other][1]) + 2.0
			if center.distance_to(layout[other][0]) < room:
				return other
	return ""


## 플레이어가 옮긴 자리(이름 -> 모서리에서의 거리). tall이면 세로로 들고 옮긴 것.
static func moved(tall := false) -> Dictionary:
	var saved: Variant = Settings.read(SAVED_TALL if tall else SAVED, {})
	var places := {}
	if saved is Dictionary:
		for button: Variant in saved:
			if ACTIONS.has(button) and saved[button] is Vector2 and saved[button].is_finite():
				places[button] = saved[button]
	return places


static func store(places: Dictionary, tall := false) -> void:
	Settings.write(SAVED_TALL if tall else SAVED, places)


## 두 방향 모두 기본 자리로.
static func reset() -> void:
	Settings.forget(SAVED)
	Settings.forget(SAVED_TALL)


## 화면의 자리를 저장할 거리로 바꾼다.
static func reach_of(center: Vector2, area: Vector2, left_handed: bool) -> Vector2:
	var reach := area - center
	if left_handed:
		reach.x = center.x
	return reach / shrink_for(area)
