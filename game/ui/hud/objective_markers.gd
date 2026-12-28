extends Control
## 거점과 하드포인트가 어느 쪽 몇 m에 있는지 화면에 겹쳐 보인다.
## - 화면 안에 있으면 그 자리 위에 글자 칸과 거리. 가까우면(NEAR) 바닥 표시만으로 충분하니 지운다.
## - 화면 밖이면 가장자리 타원 위에 붙이고 방향을 가리키는 화살표를 단다.
## - 조준선 가까이에서는 옅어져 사격을 가리지 않는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const NEAR := 9.0
const LIFT := 3.0
const TILE := 24.0
const FADE_RADIUS := 90.0
const REACH := Vector3(0.74, 0.74, 0.66)
## 가장자리에 붙은 표시끼리 떨어져 있어야 하는 거리(칸과 그 아래 거리 글자).
const APART := Vector2(40.0, 48.0)

## 각 항목은 [글자, 위치(Vector3), 색, 차지됐는지]. 미니맵이 받은 것과 같다.
var spots: Array = []
## 표시를 붙일 타원의 반지름(화면 절반에 대한 비율): 왼쪽, 오른쪽, 위아래.
## 휴대폰에서는 단추 밑에 깔리지 않게 좁아진다(hud_layout.gd).
var reach := REACH


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if not spots.is_empty() or has_meta("drawn"):
		queue_redraw()


## 월드 위치가 보일 자리: [화면 좌표, 가장자리에 붙였는지]. seen은 카메라가 구한 화면 좌표.
static func pin(seen: Vector2, behind: bool, area: Vector2, oval: Vector2) -> Array:
	var half := area * 0.5
	var from := seen - half
	if behind:
		# 뒤에 있는 것은 좌우가 뒤집혀 나오므로 되돌리고, 늘 아래쪽 가장자리로 보낸다.
		from = Vector2(-from.x, absf(from.y) + area.y)
	var limits := half * oval
	var length := (from / limits).length()
	if length <= 1.0 and not behind:
		return [seen, false]
	return [half + from / maxf(length, 0.001), true]


## 겹치는 가장자리 표시를 위아래로 떼어 놓는다(같은 쪽에 있는 거점 둘이 한 자리에 붙는다).
## taken은 이미 놓은 자리들. 화면 위쪽이면 아래로, 아래쪽이면 위로 민다.
static func clear_of(at: Vector2, taken: Array, area: Vector2) -> Vector2:
	var step := APART.y if at.y < area.y * 0.5 else -APART.y
	var placed := at
	for attempt in taken.size():
		for other: Vector2 in taken:
			var gap := (placed - other).abs()
			if gap.x < APART.x and gap.y < APART.y:
				placed.y = other.y + step
	return placed


func _draw() -> void:
	set_meta("drawn", true)
	if spots.is_empty():
		remove_meta("drawn")
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var taken: Array = []
	for spot: Array in spots:
		var world: Vector3 = spot[1] + Vector3.UP * LIFT
		var distance := camera.global_position.distance_to(spot[1])
		if distance < NEAR:
			continue
		var seen := camera.unproject_position(world)
		var behind := camera.is_position_behind(world)
		# 뒤에 있는 것은 좌우가 뒤집혀 나온다(pin이 되돌린다).
		var oval := Vector2(
			reach.y if (seen.x > size.x * 0.5) != behind else reach.x, reach.z)
		var placed := pin(seen, behind, size, oval)
		var at: Vector2 = clear_of(placed[0], taken, size) if placed[1] else placed[0]
		taken.append(at)
		_draw_spot(at, bool(placed[1]), spot, distance)


func _draw_spot(at: Vector2, edge: bool, spot: Array, distance: float) -> void:
	var from_center := at - size * 0.5
	var clearness := clampf(from_center.length() / FADE_RADIUS, 0.0, 1.0)
	var alpha := 0.95 if edge else lerpf(0.3, 0.9, clearness)
	var color: Color = spot[2]
	var tile := Rect2(at - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE))
	draw_rect(tile.grow(2.0), Color(0.0, 0.0, 0.0, 0.6 * alpha))
	draw_rect(tile, Color(color, 0.85 * alpha) if bool(spot[3]) else Color(0.1, 0.11, 0.13, alpha))
	draw_rect(tile, Color(1.0, 1.0, 1.0, 0.75 * alpha), false, 2.0)
	var font := UiStyle.FONT_BOLD
	var letter := str(spot[0])
	var wide := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(at + Vector2(-wide * 0.5, 6.0), letter, 17, alpha)
	var meters := "%d m" % roundi(distance)
	wide = font.get_string_size(meters, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_text(at + Vector2(-wide * 0.5, TILE * 0.5 + 16.0), meters, 14, alpha)
	if edge:
		var way := from_center.normalized()
		var side := way.orthogonal() * 7.0
		var tip := at + way * (TILE * 0.5 + 14.0)
		var base := at + way * (TILE * 0.5 + 6.0)
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]),
			Color(1.0, 1.0, 1.0, 0.9 * alpha))


func _text(at: Vector2, text: String, font_size: int, alpha: float) -> void:
	draw_string_outline(UiStyle.FONT_BOLD, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5,
		Color(0.0, 0.0, 0.0, 0.8 * alpha))
	draw_string(UiStyle.FONT_BOLD, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(1.0, 1.0, 1.0, alpha))
