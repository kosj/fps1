extends Control
## 접속 상태 경고. 스냅샷이 늦거나 핑이 높을 때만 미니맵 바로 아래 구역 이름(area_label.gd)을 덮고 나온다.
## 총이 빗나간 것이 내 탓인지 회선 탓인지 알 수 있게 한다. 혼자 하는 판에서는 나오지 않는다.
## 잠깐 나왔다 사라지며 깜박이지 않게, 좋아진 뒤에도 HOLD초 동안 남는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const HEIGHT := 20.0
## 새 스냅샷이 이만큼(초) 오지 않으면 늦은 것, 끊긴 것으로 본다. 스냅샷은 초당 30번 온다.
const LATE := 0.25
const LOST := 1.0
## 왕복 지연이 이만큼(밀리초)이면 높다고 알린다.
const HIGH_PING := 200
const HOLD := 2.0
const ICON_ROOM := 20.0

var state := ""

## 서버가 잰 내 왕복 지연(밀리초). 모르면 음수.
var _ping := -1
var _minimap: Control
var _hold := 0.0


func _init(minimap: Control = null) -> void:
	_minimap = minimap
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## 지금 상태: 끊김 "lost", 늦음 "late", 높은 핑 "slow", 괜찮으면 빈 글자. late는 마지막 스냅샷 뒤로 지난 시간(초).
static func judge(late: float, round_trip: int) -> String:
	if late >= LOST:
		return "lost"
	if late >= LATE:
		return "late"
	return "slow" if round_trip >= HIGH_PING else ""


static func text_of(shown: String, round_trip: int) -> String:
	match shown:
		"lost":
			return "NO CONNECTION"
		"late":
			return "CONNECTION LATE"
		"slow":
			return "HIGH PING  %d" % round_trip
	return ""


## 매 틱 마지막 스냅샷 뒤로 지난 시간과 핑을 받는다. 더 나쁜 상태는 바로, 좋아진 것은 잠시 뒤에 보인다.
func follow(late: float, ping: int, delta: float) -> void:
	_ping = ping
	var now := judge(late, ping)
	var order := ["", "slow", "late", "lost"]
	_hold = maxf(_hold - delta, 0.0)
	if order.find(now) >= order.find(state) or _hold <= 0.0:
		if now != state:
			state = now
			queue_redraw()
		if not now.is_empty():
			_hold = HOLD
	visible = not state.is_empty()


func _process(_delta: float) -> void:
	if _minimap == null or not visible:
		return
	position = _minimap.position + Vector2(0.0, _minimap.size.y)
	size = Vector2(_minimap.size.x, HEIGHT)
	queue_redraw()


func _draw() -> void:
	if size.x < 20.0:
		return
	var color := UiStyle.ENEMY if state == "lost" else UiStyle.ACCENT
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.03, 0.02, 0.95))
	draw_rect(Rect2(Vector2.ZERO, Vector2(3.0, size.y)), color)
	var glyph := UiStyle.glyph("triangle-exclamation" if state == "lost" else "wifi")
	draw_string(UiStyle.FONT_ICONS, Vector2(7.0, 14.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		color)
	var text := text_of(state, _ping)
	var font := UiStyle.FONT_BOLD
	var room := size.x - ICON_ROOM - 8.0
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS).x
	var points := int(UiStyle.SIZE_XS * minf(room / maxf(wide, 1.0), 1.0))
	draw_string(font, Vector2(ICON_ROOM + 4.0, HEIGHT * 0.5 + points * 0.36), text,
		HORIZONTAL_ALIGNMENT_LEFT, room, points, Color.WHITE)
