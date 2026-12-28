extends RefCounted
## 경기 화면(hud.gd) 부품의 자리. 데스크톱과 터치 두 가지이고, 노치와 둥근 모서리(안전 영역)를 피한다.
## - 데스크톱: 왼쪽 위 미니맵과 킬 로그, 왼쪽 아래 체력, 오른쪽 아래 킬스트릭과 탄약, 가운데 아래 사망 카드·팁.
## - 터치: 왼쪽 위 미니맵(작게)과 킬 로그, 아래에 체력과 탄약 한 줄과 팁(단추를 피한 자리).
##   오른쪽과 왼쪽 아래는 단추와 스틱이 쓴다. 세로 화면은 미니맵을 알림 밑으로 내린다.
## 위 가운데 묶음(점수판, 알림)은 두 배치가 같다. 화면 크기나 조작이 바뀔 때마다 arrange를 다시 부른다.

const UiScreen := preload("res://game/ui/ui_screen.gd")
const ObjectiveMarkers := preload("res://game/ui/hud/objective_markers.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const AreaLabel := preload("res://game/ui/hud/area_label.gd")
const EDGE := 22.0
const TOUCH_EDGE := 14.0
const MINIMAP_SIDE := 176.0
const TOUCH_MINIMAP_SIDE := 118.0
## 이보다 낮은 화면에서는 미니맵을 더 줄인다.
const LOW_HEIGHT := 420.0
## 이보다 좁은 화면에서는 데스크톱도 체력과 탄약을 작은 배치로 보인다.
const SMALL_WIDTH := 1000.0
## 터치의 체력과 탄약 줄 높이.
const STRIP := 38.0
## 점수판(거점 줄 포함) 아래, 알림과 팁이 놓이는 띠.
const NOTICE_TOP := 118.0
const NOTICE_HEIGHT := 62.0
## 점수와 방식 줄의 높이, 두 줄짜리 팁의 높이, FPS 글의 너비.
const SCORE_HEIGHT := 84.0
const TIP_HEIGHT := 54.0
const FPS_WIDTH := 116.0
## 거점 방향 표시가 단추에서 떨어져 있어야 하는 거리(칸 절반과 화살표).
const MARKER_ROOM := 36.0


## parts는 hud.gd의 부품 이름 -> 노드. canvas는 화면 크기, inset은 안전 영역(왼쪽, 위, 오른쪽, 아래).
## buttons는 터치 단추의 자리(touch_layout.gd의 배치를 화면 좌표로 옮긴 것). 터치가 아니면 비어 있다.
static func arrange(
	parts: Dictionary, canvas: Vector2, inset: Vector4, buttons: Dictionary
) -> void:
	var touch := not buttons.is_empty()
	var tall := canvas.y > canvas.x
	var edge := TOUCH_EDGE if touch else EDGE
	var left := maxf(inset.x, edge)
	var right := maxf(inset.z, edge)
	var top := maxf(inset.y, 10.0 if touch else edge)
	var bottom := maxf(inset.w, 6.0 if touch else edge)
	var side := MINIMAP_SIDE
	if touch or UiScreen.is_short(canvas):
		side = TOUCH_MINIMAP_SIDE if canvas.y >= LOW_HEIGHT else 96.0
	var small := is_small(canvas, touch)
	parts["minimap"].set_side(side)
	parts["feed"].max_lines = 5 if not small else (3 if canvas.y >= LOW_HEIGHT else 2)
	parts["notices"].low = canvas.y < LOW_HEIGHT
	parts["health"].compact = small
	parts["ammo"].set_compact(small)
	parts["streaks"].compact = small
	parts["death"].compact = UiScreen.is_short(canvas)
	parts["death"].room = canvas.x - left - right
	# 작은 화면에서 죽으면 체력과 탄약을 감추므로 그 자리를 쓴다.
	place(parts["death"], Control.PRESET_CENTER_BOTTOM,
		Vector2(0.0, -bottom - (0.0 if small else 64.0)))
	if touch:
		_arrange_touch(parts, canvas, Vector4(left, inset.y, right, bottom), buttons)
	else:
		place(parts["top"], Control.PRESET_CENTER_TOP, Vector2(0.0, maxf(inset.y, 6.0)))
		place(parts["fps"], Control.PRESET_TOP_LEFT, Vector2(left, maxf(top - 20.0, 0.0)))
		place(parts["health"], Control.PRESET_BOTTOM_LEFT, Vector2(left, -bottom))
		place(parts["ammo"], Control.PRESET_BOTTOM_RIGHT, Vector2(-right, -bottom))
		place(parts["streaks"], Control.PRESET_BOTTOM_RIGHT,
			Vector2(-right, -bottom - (STRIP + 6.0 if small else 100.0)))
		place(parts["tip"], Control.PRESET_CENTER_BOTTOM,
			Vector2(0.0, -bottom - (0.0 if small else 64.0)))
		parts["notices"].room = canvas.x - 2.0 * (left + side + 12.0)
		parts["tip"].room = canvas.x - 2.0 * (right + 6.0
			+ parts["streaks"].get_combined_minimum_size().x)
	# 세로 화면은 위가 좁고 아래로 길어 미니맵을 점수판과 알림 밑에, 킬 기록을 그 옆에 둔다.
	if tall:
		top += NOTICE_TOP + NOTICE_HEIGHT
	place(parts["minimap"], Control.PRESET_TOP_LEFT, Vector2(left, top))
	place(parts["feed"], Control.PRESET_TOP_LEFT,
		Vector2(left + side + 8.0, top) if tall else Vector2(left, top + side + AreaLabel.HEIGHT + 8.0))


## 체력과 탄약을 작은 띠로 보이는 화면인지.
static func is_small(canvas: Vector2, touch: bool) -> bool:
	return touch or canvas.x < SMALL_WIDTH


## 터치: 체력과 탄약은 아래 띠에서 단추가 없는 구간에 나란히, 팁은 그 위에(세로 화면은 점수판 아래),
## 알림은 점수판 아래에서 단추 사이에.
static func _arrange_touch(
	parts: Dictionary, canvas: Vector2, edge: Vector4, buttons: Dictionary
) -> void:
	var tall := canvas.y > canvas.x
	var middle := canvas.x * 0.5
	var limits := Vector2(edge.x, canvas.x - edge.z)
	var floor_y := canvas.y - edge.w
	var span := TouchLayout.free_span(buttons, floor_y - STRIP, floor_y, middle, limits)
	var health: float = parts["health"].get_combined_minimum_size().x
	var wide: float = health + 6.0 + parts["ammo"].get_combined_minimum_size().x
	var start := clampf(middle - wide * 0.5, span.x, maxf(span.y - wide, span.x))
	place(parts["health"], Control.PRESET_BOTTOM_LEFT, Vector2(start, -edge.w))
	place(parts["ammo"], Control.PRESET_BOTTOM_LEFT, Vector2(start + health + 6.0, -edge.w))
	# FPS는 엄지가 덮는 왼쪽 아래 모서리에.
	var raised := STRIP + 4.0 if start < edge.x + FPS_WIDTH else 0.0
	place(parts["fps"], Control.PRESET_BOTTOM_LEFT, Vector2(edge.x, -edge.w - raised))
	# 점수판은 위쪽 단추 줄과 나란히 놓이므로 남은 자리의 가운데로 옮긴다.
	var above := TouchLayout.free_span(buttons, edge.y, edge.y + SCORE_HEIGHT, middle, limits)
	var center := middle
	if tall:
		center = (above.x + above.y) * 0.5
	place(parts["top"], Control.PRESET_CENTER_TOP, Vector2(center - middle, maxf(edge.y, 6.0)))
	var under := edge.y + NOTICE_TOP
	above = TouchLayout.free_span(buttons, under, under + NOTICE_HEIGHT, middle, limits)
	parts["notices"].room = 2.0 * minf(center - above.x, above.y - center)
	if tall:
		parts["tip"].room = parts["notices"].room
		return
	var strip := start + wide * 0.5
	var low := floor_y - STRIP - 6.0
	span = TouchLayout.free_span(buttons, low - TIP_HEIGHT, low, strip, limits)
	parts["tip"].room = 2.0 * minf(strip - span.x, span.y - strip)
	place(parts["tip"], Control.PRESET_CENTER_BOTTOM, Vector2(strip - middle, -edge.w - STRIP - 6.0))


## 거점 방향 표시가 붙는 타원(objective_markers.gd의 reach). 터치 단추가 있으면 그 안쪽으로 좁힌다.
static func marker_reach(buttons: Dictionary, canvas: Vector2) -> Vector3:
	if buttons.is_empty():
		return ObjectiveMarkers.REACH
	var middle := canvas * 0.5
	var limits := Vector2(0.0, canvas.x)
	var tall := 0.3 if canvas.y > canvas.x else 0.42
	var half := middle.y * tall
	var span := TouchLayout.free_span(buttons, middle.y - half, middle.y + half, middle.x, limits)
	return Vector3(
		clampf((middle.x - span.x - MARKER_ROOM) / middle.x, 0.2, 0.55),
		clampf((span.y - middle.x - MARKER_ROOM) / middle.x, 0.2, 0.55), tall)


## 앵커 한 곳에 붙이고, 그 앵커를 기준으로 offset만큼 옮긴다. 크기는 내용을 따르고 화면 안쪽으로 자란다.
## side를 주면 가운데 앵커에서도 왼쪽(-1)이나 오른쪽(1)으로만 자란다.
static func place(node: Control, preset: Control.LayoutPreset, offset: Vector2, side := 0) -> void:
	node.set_anchors_preset(preset)
	var x := Control.GROW_DIRECTION_BOTH
	var y := Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_TOP_LEFT, Control.PRESET_BOTTOM_LEFT] or side > 0:
		x = Control.GROW_DIRECTION_END
	elif preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT] or side < 0:
		x = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_TOP_LEFT, Control.PRESET_TOP_RIGHT, Control.PRESET_CENTER_TOP]:
		y = Control.GROW_DIRECTION_END
	elif preset != Control.PRESET_CENTER:
		y = Control.GROW_DIRECTION_BEGIN
	node.grow_horizontal = x
	node.grow_vertical = y
	node.offset_left = offset.x
	node.offset_right = offset.x
	node.offset_top = offset.y
	node.offset_bottom = offset.y
