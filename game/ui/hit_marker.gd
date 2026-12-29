extends RefCounted
## 조준점에 뜨는 맞힘 표시와, 켰을 때(설정의 HUD 탭) 그 옆에 뜨는 피해 숫자. 조준선(crosshair.gd)이 들고 그린다.
## 모양이 뜻을 나누고 색은 거들기만 한다:
## - 빗금 넷: 맞혔다. 준 피해만큼 길고 굵고 오래 간다(game/combat/hit_cue.gd). 헤드샷은 호박색.
## - 빗금 끝에 파란 가로대: 방탄복에 맞았다. 아직 몇 발 더 버틴다.
## - 회색 마름모: 닿았지만 막혔다(방금 리스폰한 적). 다른 적을 노리라는 뜻.
## - 적 색 테두리와 고리: 쓰러뜨렸다. 헤드샷 킬은 호박색 고리가 하나 더 있다.

const HitCue := preload("res://game/combat/hit_cue.gd")
const Options := preload("res://game/core/options.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const COLOR := Color(1.0, 1.0, 1.0)
const HEADSHOT_COLOR := Color(1.0, 0.85, 0.3)
## 체력 막대(hud/health_bar.gd)의 방탄복 색과 같다.
const ARMOR_COLOR := Color(0.42, 0.75, 1.0)
const BLOCKED_COLOR := Color(0.72, 0.74, 0.77)
## 가장 약하게 맞혔을 때와 가장 세게 맞혔을 때의 시간(초), 빗금의 안쪽과 바깥쪽 끝, 굵기(px).
const TIME := Vector2(0.18, 0.3)
const NEAR := Vector2(6.0, 8.0)
const FAR := Vector2(12.5, 21.0)
const WIDTH := Vector2(2.2, 3.6)
## 킬 표시는 더 오래, 크게 튀어나왔다가 제 크기로 줄어든다.
const KILL_TIME := 0.45
const KILL_POP := 0.6
const BLOCKED_TIME := 0.2
## 이 사이(초)에 이어진 것은 한 번으로 친다: 산탄 여러 알, 폭발 하나에 맞은 여러 사람.
const SAME := 0.05
## 표시가 떠 있는 동안 조준선이 옅어지는 정도. 십자와 빗금이 겹쳐 별처럼 보이지 않게 한다.
const FADE := 0.62
const DIAGONALS := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]
const NUMBER_AT := Vector2(26.0, -12.0)

var killed := false
var headshot := false
var armored := false
var blocked := false
## 맞힌 세기(0~1).
var weight := 0.0
## 이어서 맞힌 피해의 합.
var total := 0.0

var _left := 0.0
var _time := 0.0
var _age := INF
var _number_left := 0.0
## 보일 숫자. 설정에서 꺼 두었으면 비어 있다.
var _number := ""
var _ended := false


## 킬 표시의 크기 배율. left는 남은 시간의 비율(1에서 0으로).
static func kill_scale(left: float) -> float:
	var pop := clampf((left - 0.6) / 0.4, 0.0, 1.0)
	return 1.0 + KILL_POP * pop * pop


func hit(is_headshot: bool, is_kill: bool, dealt: float, is_armored: bool) -> void:
	# 폭발 하나가 한 사람을 쓰러뜨리고 다른 사람을 스쳤으면 킬이 보여야 한다.
	var same := _age < SAME and not blocked
	killed = is_kill or (same and killed)
	headshot = is_headshot or (same and headshot)
	armored = is_armored or (same and armored)
	weight = maxf(HitCue.weight(dealt), weight if same else 0.0)
	blocked = false
	_begin(KILL_TIME if killed else lerpf(TIME.x, TIME.y, weight))
	if _number_left <= 0.0 or (_ended and not same):
		total = 0.0
	total += dealt
	_ended = killed
	_number_left = HitCue.SUM_TIME
	_number = str(roundi(total)) if Options.on("damage_numbers") else ""


## 막혔다. 방금 다른 것을 보였으면(산탄의 다른 알) 그대로 두고 거짓을 돌려준다.
func block() -> bool:
	if _age < SAME:
		return false
	blocked = true
	killed = false
	headshot = false
	armored = false
	weight = 0.0
	_begin(BLOCKED_TIME)
	return true


func tick(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)
	_number_left = maxf(_number_left - delta, 0.0)
	_age += delta


func showing() -> bool:
	return _left > 0.0


## 조준선의 진하기에 곱할 값.
func lines_alpha() -> float:
	return 1.0 - FADE * minf(_left / _time * 2.0, 1.0) if _left > 0.0 else 1.0


func draw(canvas: CanvasItem, center: Vector2) -> void:
	if _number_left > 0.0 and not _number.is_empty():
		_draw_number(canvas, center)
	if _left <= 0.0:
		return
	var left := _left / _time
	if blocked:
		_draw_blocked(canvas, center, left)
	elif killed:
		_draw_kill(canvas, center, left)
	else:
		_draw_hit(canvas, center, minf(left * 1.3, 1.0))


func _begin(seconds: float) -> void:
	_time = seconds
	_left = seconds
	_age = 0.0


func _core() -> Color:
	if headshot:
		return HEADSHOT_COLOR
	return ARMOR_COLOR.lerp(COLOR, 0.35) if armored else COLOR


func _draw_hit(canvas: CanvasItem, center: Vector2, alpha: float) -> void:
	var near := lerpf(NEAR.x, NEAR.y, weight)
	var far := lerpf(FAR.x, FAR.y, weight)
	var width := lerpf(WIDTH.x, WIDTH.y, weight)
	var color := Color(_core(), alpha)
	var shade := Color(0.0, 0.0, 0.0, 0.5 * alpha)
	var plate := Color(ARMOR_COLOR, alpha)
	for direction: Vector2 in DIAGONALS:
		var unit := direction.normalized()
		var start := center + unit * near
		var end := center + unit * far
		canvas.draw_line(start - unit, end + unit, shade, width + 2.0)
		canvas.draw_line(start, end, color, width)
		if armored:
			var across := unit.orthogonal() * (4.0 + 2.0 * weight)
			var cap := end + unit * 2.0
			canvas.draw_line(cap - across * 1.2, cap + across * 1.2, shade, width + 2.5)
			canvas.draw_line(cap - across, cap + across, plate, width + 0.5)


## 쓰러뜨리면 흰 빗금에 적 색 테두리와 고리를 두른다: 붉은 옷 위에서도 흰 속이 보이고, 색을 못 갈라도 고리로 안다.
func _draw_kill(canvas: CanvasItem, center: Vector2, left: float) -> void:
	var alpha := minf(left * 1.6, 1.0)
	var grow := kill_scale(left)
	var near := 7.0 * grow
	var far := 19.0 * grow
	var shade := Color(0.0, 0.0, 0.0, 0.5 * alpha)
	var edge := Color(UiStyle.enemy(), alpha)
	for direction: Vector2 in DIAGONALS:
		var unit := direction.normalized()
		var start := center + unit * near
		var end := center + unit * far
		canvas.draw_line(start - unit * 2.5, end + unit * 2.5, shade, 9.0)
		canvas.draw_line(start - unit * 1.5, end + unit * 1.5, edge, 6.5)
		canvas.draw_line(start, end, Color(COLOR, alpha), 3.0)
	_draw_ring(canvas, center, far + 6.0, edge)
	if headshot:
		_draw_ring(canvas, center, far + 11.5, Color(HEADSHOT_COLOR, alpha))


func _draw_ring(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_arc(center, radius, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 0.5 * color.a), 5.0)
	canvas.draw_arc(center, radius, 0.0, TAU, 40, color, 2.5)


## 네 귀퉁이가 끊긴 마름모. 빗금과 어긋난 방향이라 회색을 못 갈라도 맞은 것과 다르다.
func _draw_blocked(canvas: CanvasItem, center: Vector2, left: float) -> void:
	var alpha := minf(left * 1.6, 1.0)
	var shade := Color(0.0, 0.0, 0.0, 0.55 * alpha)
	var color := Color(BLOCKED_COLOR, alpha)
	for direction: Vector2 in DIAGONALS:
		var unit := direction.normalized()
		var middle := center + unit * 11.0
		var across := unit.orthogonal() * 7.0
		canvas.draw_line(middle - across * 1.15, middle + across * 1.15, shade, 4.5)
		canvas.draw_line(middle - across, middle + across, color, 2.5)


func _draw_number(canvas: CanvasItem, center: Vector2) -> void:
	var alpha := minf(_number_left / HitCue.SUM_TIME * 2.5, 1.0)
	var at := center + NUMBER_AT
	canvas.draw_string_outline(UiStyle.FONT_BOLD, at, _number, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_L, 6, Color(0.0, 0.0, 0.0, 0.75 * alpha))
	canvas.draw_string(UiStyle.FONT_BOLD, at, _number, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_L, Color(_core(), alpha))
