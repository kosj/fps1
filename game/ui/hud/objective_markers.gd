extends Control
## 거점과 하드포인트가 어느 쪽 몇 m에 있는지 화면에 겹쳐 보인다.
## - 화면 안에 있으면 그 자리 위에 글자 칸과 거리. 가까우면(NEAR) 거리와 가장자리 표시를 빼고, 거점 안에
##   서면(INSIDE) 바닥 표시와 배지로 충분하니 지운다.
## - 화면 밖이면 가장자리 고리 위에 붙이고 방향을 가리키는 화살표를 단다. 고리는 타원이고, 터치 단추가
##   있으면 단추를 피한 모양이다(marker_ring.gd).
## - 조준선 가까이에서는 옅어지고 거리를 빼, 사격을 가리지 않는다. 조준 중에는 그 둘레에서 아예 사라진다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const MarkerRing := preload("res://game/ui/hud/marker_ring.gd")
const NEAR := 9.0
const INSIDE := 4.5
const LIFT := 3.0
const TILE := 24.0
const FADE_RADIUS := 90.0
## 조준선에서 이만큼 안이면 거리(m)를 적지 않는다. 칸 아래에 붙어 십자선을 가로지른다.
const METERS_RADIUS := 48.0
## 조준선 위에서 남는 진하기: 허리에서 쏠 때와 다 조준했을 때.
const CENTER_ALPHA := Vector2(0.14, 0.0)
## 단추가 없는 화면에서 고리의 반지름(화면 절반에 대한 비율).
const OVAL := Vector2(0.74, 0.66)
## 가장자리에 붙은 표시끼리 떨어져 있어야 하는 거리(칸과 그 아래 거리 글자).
const APART := Vector2(40.0, 48.0)

## 각 항목은 [글자, 위치(Vector3), 색, 차지됐는지]. 미니맵이 받은 것과 같다.
var spots: Array = []
## 터치 단추를 피한 고리의 반지름들(marker_ring.gd). 비어 있으면 OVAL을 쓴다.
var ring := PackedFloat32Array()
## 정조준한 정도(0~1).
var aim_blend := 0.0
## 이번에 그린 표시들의 자리. 팀 신호의 표시(call_marks.gd)가 피해 간다.
var taken: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if not spots.is_empty() or has_meta("drawn"):
		queue_redraw()


## 월드 위치가 보일 자리: [화면 좌표, 가장자리에 붙였는지]. seen은 카메라가 구한 화면 좌표.
## radii(marker_ring.gd)가 있으면 타원 대신 그 고리에 붙인다.
static func pin(seen: Vector2, behind: bool, area: Vector2, oval: Vector2,
		radii := PackedFloat32Array()) -> Array:
	var half := area * 0.5
	var from := seen - half
	if behind:
		# 뒤에 있는 것은 좌우가 뒤집혀 나오므로 되돌리고, 늘 아래쪽 가장자리로 보낸다.
		from = Vector2(-from.x, absf(from.y) + area.y)
	var length := (from / (half * oval)).length()
	if not radii.is_empty():
		length = from.length() / MarkerRing.radius_at(radii, from)
	if length <= 1.0 and not behind:
		return [seen, false]
	return [half + from / maxf(length, 0.001), true]


## 카메라의 옆면(깊이 0)에 놓인 점은 화면 좌표가 없어 엔진이 오류를 낸다. 그런 점만 살짝 앞으로 옮긴다.
## eye는 카메라의 자리와 방향, near는 그 카메라가 보기 시작하는 거리.
static func off_plane(eye: Transform3D, near: float, world: Vector3) -> Vector3:
	var ahead := -eye.basis.z
	if absf(ahead.dot(world - eye.origin)) > near:
		return world
	return world + ahead * near * 2.5


## 겹치는 가장자리 표시를 위아래로 떼어 놓는다(같은 쪽에 있는 거점 둘이 한 자리에 붙는다).
## taken은 이미 놓은 자리들. 화면 위쪽이면 아래로, 아래쪽이면 위로 밀되, 조준선에 가까워지면 반대로 민다.
static func clear_of(at: Vector2, taken: Array, area: Vector2) -> Vector2:
	var step := APART.y if at.y < area.y * 0.5 else -APART.y
	var placed := at
	for attempt in taken.size():
		for other: Vector2 in taken:
			var gap := (placed - other).abs()
			if gap.x < APART.x and gap.y < APART.y:
				placed.y = other.y + step
				if placed.distance_to(area * 0.5) < FADE_RADIUS:
					placed.y = other.y - step
	return placed


## 화면 안에 있는 표시의 진하기. away는 조준선에서 떨어진 거리.
static func strength(away: float, aimed: float) -> float:
	var clear := clampf(away / FADE_RADIUS, 0.0, 1.0)
	return lerpf(lerpf(CENTER_ALPHA.x, CENTER_ALPHA.y, aimed), 0.9, clear * clear)


func _draw() -> void:
	set_meta("drawn", true)
	taken.clear()
	if spots.is_empty():
		remove_meta("drawn")
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for spot: Array in spots:
		var world := off_plane(camera.global_transform, camera.near,
			spot[1] + Vector3.UP * LIFT)
		var distance := camera.global_position.distance_to(spot[1])
		if distance < INSIDE:
			continue
		var seen := camera.unproject_position(world)
		var behind := camera.is_position_behind(world)
		var placed := pin(seen, behind, size, OVAL, ring)
		if placed[1] and distance < NEAR:
			continue
		var at: Vector2 = clear_of(placed[0], taken, size) if placed[1] else placed[0]
		taken.append(at)
		_draw_spot(at, bool(placed[1]), spot, distance)


func _draw_spot(at: Vector2, edge: bool, spot: Array, distance: float) -> void:
	var from_center := at - size * 0.5
	var alpha := 0.95 if edge else strength(from_center.length(), aim_blend)
	if alpha <= 0.01:
		return
	var color: Color = spot[2]
	var tile := Rect2(at - Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE))
	draw_rect(tile.grow(2.0), Color(0.0, 0.0, 0.0, 0.6 * alpha))
	draw_rect(tile, Color(color, 0.85 * alpha) if bool(spot[3]) else Color(0.1, 0.11, 0.13, alpha))
	draw_rect(tile, Color(1.0, 1.0, 1.0, 0.75 * alpha), false, 2.0)
	var font := UiStyle.FONT_BOLD
	var letter := str(spot[0])
	var wide := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_text(at + Vector2(-wide * 0.5, 6.0), letter, 17, alpha)
	if edge or from_center.length() > METERS_RADIUS and distance >= NEAR:
		var meters := "%d m" % roundi(distance)
		wide = font.get_string_size(meters, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS).x
		_text(at + Vector2(-wide * 0.5, TILE * 0.5 + 16.0), meters, UiStyle.SIZE_XS, alpha)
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
