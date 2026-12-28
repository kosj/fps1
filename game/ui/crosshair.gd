extends Control
## 화면 가운데의 총격 정보: 조준선(퍼짐만큼 벌어진다), 산탄이 퍼지는 원, 히트마커와 킬 마커,
## 피격 방향, 발밑 수류탄 경고, 들고 있는 수류탄의 남은 신관, 저격 조준경.
## 벌어진 틈은 실제 퍼짐 각도와 같은 크기다(gap_pixels): 조준선 안쪽 어디로든 탄이 갈 수 있다.

const CrosshairStyle := preload("res://game/ui/crosshair_style.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const LINE_WIDTH := 2.0
const HIT_TIME := 0.18
## 킬 마커는 더 오래, 크게 튀어나왔다가 제 크기로 줄어든다.
const KILL_TIME := 0.45
const KILL_POP := 0.6
const HIT_COLOR := Color(1.0, 1.0, 1.0)
const HEADSHOT_COLOR := Color(1.0, 0.85, 0.3)
## 신관이 거의 탄 수류탄 고리의 색.
const DANGER_COLOR := Color(1.0, 0.25, 0.2)
const DAMAGE_RADIUS := 120.0
const GRENADE_RADIUS := 96.0
const GRENADE_COLOR := Color(1.0, 0.62, 0.12)
const COOK_RADIUS := 26.0
## 신관이 이만큼 타면 고리가 붉어진다(곧 손에서 터진다).
const COOK_DANGER := 0.7
const DIAGONALS := [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]

var spread_deg := 2.0
var aim_blend := 0.0
var fov := 80.0
## 산탄이 조준점 둘레로 퍼지는 각도(도). 0이면 원을 그리지 않는다.
var pellet_deg := 0.0
## 조준경을 쓰는 총을 정조준했을 때 1에 가까워진다. 조준경 화면(검은 테두리와 십자선)을 그린다.
var scope_blend := 0.0
## 조준경 안에 보일 남은 숨(0~1, 음수면 숨김)과 숨 참는 키(비면 막대만).
var breath := -1.0
var breath_key := ""

## 하드코어 규칙: 조준선을 그리지 않는다(히트마커와 조준경은 그린다).
var hide_lines := false
## 피격 방향 표시. 각 항목은 [화면 기준 각도(라디안, 0이 정면, 시계 방향), 불투명도, 세기(0~1)].
var damage_marks: Array = []
## 발밑의 수류탄: [화면 기준 각도, 가까운 정도(0~1), 터질 때까지 남은 시간(초)].
var grenade_marks: Array = []
## 들고 있는 수류탄의 신관이 탄 정도(0~1). 0이면 그리지 않는다.
var cook := 0.0

var _hit_left := 0.0
var _hit_time := HIT_TIME
var _hit_color := HIT_COLOR
var _killed := false
var _headshot := false


## 퍼짐 각도가 화면에서 차지하는 길이(픽셀). view_fov는 세로 시야각, height는 화면 높이.
static func gap_pixels(angle_deg: float, view_fov: float, height: float) -> float:
	var half := tan(deg_to_rad(clampf(view_fov, 1.0, 170.0)) * 0.5)
	return tan(deg_to_rad(clampf(angle_deg, 0.0, 80.0))) / half * height * 0.5


## 킬 마커의 크기 배율. left는 남은 시간의 비율(1에서 0으로).
static func kill_scale(left: float) -> float:
	var pop := clampf((left - 0.6) / 0.4, 0.0, 1.0)
	return 1.0 + KILL_POP * pop * pop


func flash_hit(headshot: bool, killed: bool) -> void:
	_hit_time = KILL_TIME if killed else HIT_TIME
	_hit_left = _hit_time
	_killed = killed
	_headshot = headshot
	_hit_color = HEADSHOT_COLOR if headshot and not killed else HIT_COLOR


func _process(delta: float) -> void:
	_hit_left = maxf(_hit_left - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var alpha := 1.0 - aim_blend
	if alpha > 0.01 and not hide_lines:
		_draw_lines(center, alpha)
	if scope_blend > 0.01:
		_draw_scope(center)
	for mark: Array in damage_marks:
		_draw_damage(center, mark)
	for mark: Array in grenade_marks:
		_draw_grenade(center, mark)
	if cook > 0.0:
		_draw_cook(center)
	if _hit_left > 0.0:
		_draw_hit(center)


## 조준선. 모양과 색은 설정을 따른다. 산탄은 대부분 안에 박히는 원을 그린다.
func _draw_lines(center: Vector2, alpha: float) -> void:
	if pellet_deg <= 0.0:
		CrosshairStyle.draw(
			self, center, maxf(gap_pixels(spread_deg, fov, size.y), 4.0), alpha)
		return
	var color := CrosshairStyle.tint(alpha)
	var shade := Color(0.0, 0.0, 0.0, 0.5 * alpha)
	var gap := gap_pixels(spread_deg + pellet_deg, fov, size.y)
	for side in 4:
		var from := side * PI * 0.5 + PI * 0.25 - 0.5
		draw_arc(center, gap, from, from + 1.0, 14, shade, LINE_WIDTH + 2.0)
		draw_arc(center, gap, from, from + 1.0, 14, color, LINE_WIDTH)
	draw_circle(center, 2.5, shade)
	draw_circle(center, 1.5, color)


## 맞은 방향의 붉은 호. 크게 맞을수록 넓고 두껍다.
func _draw_damage(center: Vector2, mark: Array) -> void:
	var strength := float(mark[2]) if mark.size() > 2 else 0.5
	var middle := float(mark[0]) - PI / 2.0
	var half := lerpf(0.16, 0.42, strength)
	var color := Color(1.0, 0.15, 0.1, lerpf(0.6, 0.95, strength) * float(mark[1]))
	draw_arc(center, DAMAGE_RADIUS, middle - half, middle + half, 16, color,
		lerpf(4.0, 11.0, strength))


## 수류탄 쪽을 가리키는 화살표와 수류탄 그림. 터질 때가 가까울수록 빨리 깜박인다.
func _draw_grenade(center: Vector2, mark: Array) -> void:
	var direction := Vector2.UP.rotated(float(mark[0]))
	var across := direction.orthogonal()
	var closeness := clampf(float(mark[1]), 0.0, 1.0)
	var left := maxf(float(mark[2]), 0.0)
	var beat := lerpf(40.0, 12.0, minf(left, 2.0) / 2.0)
	var pulse := 0.72 + 0.28 * sin(Time.get_ticks_msec() * 0.001 * beat)
	var color := Color(GRENADE_COLOR, pulse)
	var shade := Color(0.0, 0.0, 0.0, 0.55 * pulse)
	var scale_by := lerpf(0.85, 1.25, closeness)
	var at := center + direction * GRENADE_RADIUS
	draw_circle(at, 15.0 * scale_by, shade)
	draw_circle(at + Vector2(0.0, 2.5) * scale_by, 6.0 * scale_by, color)
	draw_rect(Rect2(at + Vector2(-2.5, -8.0) * scale_by, Vector2(5.0, 5.0) * scale_by), color)
	draw_line(at + Vector2(2.0, -7.0) * scale_by, at + Vector2(7.0, -1.0) * scale_by, color, 2.0)
	var tip := at + direction * 27.0 * scale_by
	var base := at + direction * 18.0 * scale_by
	draw_colored_polygon(PackedVector2Array([
		tip, base + across * 8.0 * scale_by, base - across * 8.0 * scale_by]), color)


## 들고 있는 수류탄의 남은 신관: 위에서부터 줄어드는 고리.
func _draw_cook(center: Vector2) -> void:
	var left := clampf(1.0 - cook, 0.0, 1.0)
	var color := DANGER_COLOR if cook > COOK_DANGER else GRENADE_COLOR
	draw_arc(center, COOK_RADIUS, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 0.4), 6.0)
	draw_arc(center, COOK_RADIUS, -PI / 2.0, -PI / 2.0 + TAU * left, 40, color, 3.5)


## 히트마커. 맞히면 흰 빗금 넷(헤드샷은 호박색). 쓰러뜨리면 흰 빗금에 적 색 테두리와 고리를 두른다:
## 붉은 옷 위에서도 흰 속이 보이고, 색을 못 갈라도 고리로 킬인지 안다. 헤드샷 킬은 호박색 고리가 하나 더 있다.
func _draw_hit(center: Vector2) -> void:
	var left := _hit_left / _hit_time
	var killed := _killed
	var alpha := minf(left * 1.6, 1.0) if killed else left
	var grow := kill_scale(left) if killed else 1.0
	var color := Color(_hit_color, alpha)
	var shade := Color(0.0, 0.0, 0.0, 0.5 * alpha)
	var near := 7.0 * grow
	var far := (19.0 if killed else 15.0) * grow
	var width := LINE_WIDTH + (1.0 if killed else 0.5)
	var edge := Color(UiStyle.enemy(), alpha)
	for direction: Vector2 in DIAGONALS:
		var unit := direction.normalized()
		if killed:
			draw_line(center + unit * (near - 2.5), center + unit * (far + 2.5), shade, width + 6.0)
			draw_line(center + unit * (near - 1.5), center + unit * (far + 1.5), edge, width + 3.5)
		else:
			draw_line(center + unit * (near - 1.0), center + unit * (far + 1.0), shade, width + 2.0)
		draw_line(center + unit * near, center + unit * far, color, width)
	if killed:
		_draw_ring(center, far + 6.0, edge, alpha)
		if _headshot:
			_draw_ring(center, far + 11.5, Color(HEADSHOT_COLOR, alpha), alpha)


func _draw_ring(center: Vector2, radius: float, color: Color, alpha: float) -> void:
	draw_arc(center, radius, 0.0, TAU, 40, Color(0.0, 0.0, 0.0, 0.5 * alpha), 5.0)
	draw_arc(center, radius, 0.0, TAU, 40, color, 2.5)


func _draw_scope(center: Vector2) -> void:
	var radius := size.y * 0.46
	var black := Color(0.0, 0.0, 0.0, scope_blend)
	# 원 바깥을 두꺼운 고리로 덮는다. 고리 두께를 화면 대각선보다 크게 잡아 모서리까지 가린다.
	var reach := size.length()
	draw_arc(center, radius + reach / 2.0, 0.0, TAU, 96, black, reach, true)
	draw_arc(center, radius, 0.0, TAU, 96, Color(0.0, 0.0, 0.0, scope_blend), 6.0, true)
	var line := Color(0.0, 0.0, 0.0, 0.9 * scope_blend)
	draw_line(center - Vector2(radius, 0.0), center + Vector2(radius, 0.0), line, 1.5)
	draw_line(center - Vector2(0.0, radius), center + Vector2(0.0, radius), line, 1.5)
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		draw_line(center + direction * radius * 0.35, center + direction * radius, line, 5.0)
	if breath >= 0.0:
		_draw_breath(center + Vector2(radius * 0.18, radius * 0.62))


## 남은 숨과, 숨을 참는 키. 저격총의 조준경 안에 보인다.
func _draw_breath(at: Vector2) -> void:
	# 밝은 벽과 어두운 바닥 어디에서나 읽히게 흰 글자에 짙은 테두리를 두른다.
	var ink := Color(UiStyle.TEXT, scope_blend)
	var back := Color(0.0, 0.0, 0.0, 0.75 * scope_blend)
	if not breath_key.is_empty():
		var text := "%s  HOLD BREATH" % breath_key
		draw_string_outline(UiStyle.FONT_BOLD, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_XS, 5, back)
		draw_string(UiStyle.FONT_BOLD, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS, ink)
	draw_rect(Rect2(at + Vector2(-2.0, 6.0), Vector2(124.0, 8.0)), back)
	draw_rect(Rect2(at + Vector2(0.0, 8.0), Vector2(120.0 * breath, 4.0)), ink)
