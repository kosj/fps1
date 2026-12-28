extends Control
## 조준선 둘레의 경고: 맞은 방향의 붉은 호와, 가까이 떨어진 수류탄 쪽을 가리키는 화살표.
## 값은 조준선(crosshair.gd)의 damage_marks와 grenade_marks를 읽는다.
## 어디서 맞았는지는 다른 무엇보다 먼저 보여야 하므로 HUD 칸들 위에 그리고, 고리는 점수판 아래에서
## 끝나도록 화면 높이에 맞춰 줄인다(fit).

const Crosshair := preload("res://game/ui/crosshair.gd")
const DAMAGE_RADIUS := 120.0
const GRENADE_RADIUS := 96.0
## 화면이 아무리 낮아도 조준선과 섞이지 않게 이만큼은 떨어진다.
const LEAST := 44.0
## 호의 굵기 절반과 화살표 끝이 반지름 밖으로 나가는 길이.
const ARC_REACH := 6.0
const ARROW_REACH := 34.0
## 점수판과의 틈.
const GAP := 4.0
const GRENADE_COLOR := Color(1.0, 0.62, 0.12)

var damage_radius := DAMAGE_RADIUS
var grenade_radius := GRENADE_RADIUS

var _crosshair: Crosshair
var _drawn := false


func _init(crosshair: Crosshair) -> void:
	_crosshair = crosshair
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## [피격 호, 수류탄 표시]의 반지름. half는 화면 높이의 절반, under는 점수판이 끝나는 높이.
static func radii(half: float, under: float) -> Vector2:
	var room := half - under - GAP
	return Vector2(clampf(room - ARC_REACH, LEAST, DAMAGE_RADIUS),
		clampf(room - ARROW_REACH, LEAST, GRENADE_RADIUS))


func fit(half: float, under: float) -> void:
	var found := radii(half, under)
	damage_radius = found.x
	grenade_radius = found.y


func _process(_delta: float) -> void:
	visible = _crosshair.visible
	var any := not (_crosshair.damage_marks.is_empty() and _crosshair.grenade_marks.is_empty())
	if any or _drawn:
		queue_redraw()
	_drawn = any


func _draw() -> void:
	var center := size / 2.0
	for mark: Array in _crosshair.damage_marks:
		_draw_damage(center, mark)
	for mark: Array in _crosshair.grenade_marks:
		_draw_grenade(center, mark)


## 맞은 방향의 붉은 호. 크게 맞을수록 넓고 두껍다.
func _draw_damage(center: Vector2, mark: Array) -> void:
	var strength := float(mark[2]) if mark.size() > 2 else 0.5
	var middle := float(mark[0]) - PI / 2.0
	var half := lerpf(0.16, 0.42, strength)
	var color := Color(1.0, 0.15, 0.1, lerpf(0.6, 0.95, strength) * float(mark[1]))
	draw_arc(center, damage_radius, middle - half, middle + half, 16, color,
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
	var at := center + direction * grenade_radius
	draw_circle(at, 15.0 * scale_by, shade)
	draw_circle(at + Vector2(0.0, 2.5) * scale_by, 6.0 * scale_by, color)
	draw_rect(Rect2(at + Vector2(-2.5, -8.0) * scale_by, Vector2(5.0, 5.0) * scale_by), color)
	draw_line(at + Vector2(2.0, -7.0) * scale_by, at + Vector2(7.0, -1.0) * scale_by, color, 2.0)
	var tip := at + direction * 27.0 * scale_by
	var base := at + direction * 18.0 * scale_by
	draw_colored_polygon(PackedVector2Array([
		tip, base + across * 8.0 * scale_by, base - across * 8.0 * scale_by]), color)
