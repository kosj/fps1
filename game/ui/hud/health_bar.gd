extends Control
## 체력: 숫자와 가로 막대. 맞으면 줄어든 부분이 흰 꼬리로 잠깐 남았다가 따라 줄고,
## 35% 아래에서는 빨갛게 깜빡인다. 보급으로 입은 방탄복(최대를 넘는 체력)은 막대 위에 겹쳐 보인다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const TRAIL_DELAY := 0.35
const TRAIL_SPEED := 0.7
const LOW := 0.35
const ARMOR_COLOR := Color(0.42, 0.75, 1.0)

## 터치의 작은 배치: 숫자와 막대를 한 줄에 놓는다.
var compact := false:
	set(value):
		compact = value
		custom_minimum_size = Vector2(176.0, 38.0) if value else Vector2(236.0, 52.0)
		queue_redraw()

var _plate := UiStyle.cut_box(UiStyle.HUD_PANEL, 10, Color(0, 0, 0, 0), 0)
var _fraction := 1.0
var _trail := 1.0
var _trail_wait := 0.0
var _value := 100
## 방탄복이 막대를 덮는 만큼(0~1).
var _armor := 0.0
var _blink := 0.0


## 체력이 낮은 동안 화면 가장자리에 남는 붉은 정도(0~1). LOW에서 옅게 시작해 0에 가까울수록 짙다.
## calm(번쩍임 줄이기)이면 절반쯤으로 줄인다.
static func alarm(fraction: float, calm := false) -> float:
	if fraction <= 0.0 or fraction > LOW:
		return 0.0
	return lerpf(0.62, 0.22, fraction / LOW) * (0.55 if calm else 1.0)


func _init() -> void:
	custom_minimum_size = Vector2(236.0, 52.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_health(health: float, max_health: float) -> void:
	var fraction := clampf(health / maxf(max_health, 1.0), 0.0, 1.0)
	if fraction < _fraction:
		_trail_wait = TRAIL_DELAY
	else:
		_trail = maxf(_trail, fraction)
	_fraction = fraction
	_armor = clampf(health / maxf(max_health, 1.0) - 1.0, 0.0, 1.0)
	_value = int(ceilf(health))
	queue_redraw()


func _process(delta: float) -> void:
	_blink = fmod(_blink + delta * 6.0, TAU)
	if _trail_wait > 0.0:
		_trail_wait -= delta
	elif _trail > _fraction:
		_trail = maxf(_trail - TRAIL_SPEED * delta, _fraction)
	if _trail > _fraction or _fraction <= LOW:
		queue_redraw()


func _draw() -> void:
	draw_style_box(_plate, Rect2(Vector2.ZERO, size))
	var low := _fraction <= LOW
	var color := UiStyle.TEXT
	if low:
		color = UiStyle.enemy().lerp(Color.WHITE, 0.25 + 0.25 * sin(_blink))
	var number := str(_value)
	var font_size := 22 if compact else 28
	var baseline := Vector2(12.0, 27.0 if compact else 31.0)
	draw_string(UiStyle.FONT_DISPLAY, baseline, number, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		color)
	var bar := Rect2(56.0, 15.0, size.x - 70.0, 8.0)
	if not compact:
		var wide := UiStyle.FONT_DISPLAY.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size).x
		draw_string(UiStyle.caps_font(), baseline + Vector2(wide + 7.0, 0.0), "HP",
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS, UiStyle.TEXT_DIM)
		bar = Rect2(12.0, size.y - 14.0, size.x - 24.0, 7.0)
	draw_rect(bar, Color(1.0, 1.0, 1.0, 0.16))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _trail, bar.size.y)), Color(1, 1, 1, 0.5))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _fraction, bar.size.y)), color)
	if _armor > 0.0:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _armor, bar.size.y)), ARMOR_COLOR)
	# 네 칸 눈금.
	for step in range(1, 4):
		var x := bar.position.x + bar.size.x * step / 4.0
		draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.7), 2.0)
