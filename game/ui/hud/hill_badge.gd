extends Control
## 하드포인트 칸(점수 막대 아래): 열린 하드포인트의 글자와 상태, 옮기기까지 남은 시간.
## 글자 칸은 점수를 얻는 팀 색(아군 파랑, 적 빨강), 경합이면 깜박이는 호박색, 아무도 없으면 어둡게.
## 옮기기 10초 전부터는 다음 자리를 함께 보인다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const BOX := 32.0

var _letter := "B"
var _status := "NEUTRAL"
var _fill := Color(0.04, 0.045, 0.055, 0.92)
var _contested := false
var _seconds := 0
var _fraction := 1.0
var _next := ""
var _pulse := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(176.0, BOX + 5.0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## letter: 열린 자리(없으면 빈 문자열이면 열리기 전), status: 상태 문구, fill: 글자 칸 색,
## seconds: 옮기기(또는 열리기)까지 남은 초, fraction: 남은 비율, next: 예고된 다음 자리(없으면 "").
func set_state(
	letter: String, status: String, fill: Color, contested: bool,
	seconds: int, fraction: float, next: String
) -> void:
	_letter = letter
	_status = status
	_fill = fill
	_contested = contested
	_seconds = seconds
	_fraction = clampf(fraction, 0.0, 1.0)
	_next = next
	queue_redraw()


func _process(delta: float) -> void:
	if _contested and visible:
		_pulse = fmod(_pulse + delta * 6.0, TAU)
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.HUD_PANEL)
	var box := Rect2(Vector2.ZERO, Vector2(BOX, BOX))
	var fill := _fill
	if _contested:
		fill = Color(UiStyle.ACCENT, 0.55 + 0.35 * sin(_pulse))
	draw_rect(box, fill)
	draw_rect(box, Color(1.0, 1.0, 1.0, 0.55), false, 2.0)
	# 남은 시간 막대: 글자 칸 바로 아래.
	draw_rect(Rect2(0.0, BOX + 1.0, BOX * _fraction, 3.0), UiStyle.ACCENT)
	var bold := UiStyle.FONT_BOLD
	var letter_size := int(BOX * 0.6)
	var shown := _letter if not _letter.is_empty() else "?"
	var width := bold.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, letter_size).x
	var at := Vector2((BOX - width) * 0.5, (BOX + letter_size * 0.72) * 0.5)
	draw_string_outline(bold, at, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, letter_size, 3,
		Color(0.0, 0.0, 0.0, 0.6))
	draw_string(bold, at, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, letter_size, Color.WHITE)
	var left := BOX + 7.0
	var status_color := UiStyle.ACCENT if _contested else UiStyle.TEXT
	_text(Vector2(left, 14.0), _status, 14, status_color)
	var clock := "%d:%02d" % [_seconds / 60, _seconds % 60]
	_text(Vector2(left, 31.0), clock, 15, UiStyle.TEXT)
	if not _next.is_empty():
		var clock_width := bold.get_string_size(clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_text(Vector2(left + clock_width + 9.0, 31.0), "NEXT " + _next, 14, UiStyle.ACCENT)


func _text(at: Vector2, text: String, font_size: int, color: Color) -> void:
	var bold := UiStyle.FONT_BOLD
	draw_string_outline(bold, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3,
		Color(0.0, 0.0, 0.0, 0.7))
	draw_string(bold, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
