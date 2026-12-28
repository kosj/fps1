extends RefCounted
## 경기 화면(hud.gd) 부품의 자리. 데스크톱과 터치 두 가지이고, 노치와 둥근 모서리(안전 영역)를 피한다.
## - 데스크톱: 왼쪽 위 미니맵과 킬 로그, 왼쪽 아래 체력, 오른쪽 아래 킬스트릭과 탄약, 가운데 아래 사망 카드·팁.
## - 터치: 왼쪽 위 미니맵(작게)과 킬 로그, 아래 가운데에 체력과 탄약 한 줄(단추가 없는 자리),
##   팁은 위 가운데 묶음 안. 오른쪽과 왼쪽 아래는 단추와 스틱이 쓴다.
## 위 가운데 묶음(점수판, 알림)은 두 배치가 같다. 화면 크기나 조작이 바뀔 때마다 arrange를 다시 부른다.

const UiScreen := preload("res://game/ui/ui_screen.gd")
const EDGE := 22.0
const TOUCH_EDGE := 14.0
const MINIMAP_SIDE := 176.0
const TOUCH_MINIMAP_SIDE := 118.0
## 이보다 낮은 터치 화면에서는 미니맵과 체력 칸을 더 줄인다.
const LOW_HEIGHT := 420.0


## parts는 hud.gd의 부품 이름 -> 노드. canvas는 화면 크기, inset은 안전 영역(왼쪽, 위, 오른쪽, 아래).
static func arrange(parts: Dictionary, canvas: Vector2, inset: Vector4, touch: bool) -> void:
	var edge := TOUCH_EDGE if touch else EDGE
	var left := maxf(inset.x, edge)
	var right := maxf(inset.z, edge)
	var top := maxf(inset.y, edge if not touch else 10.0)
	var bottom := maxf(inset.w, edge if not touch else 6.0)
	var short := UiScreen.is_short(canvas)
	var side := MINIMAP_SIDE
	if touch or short:
		side = TOUCH_MINIMAP_SIDE if canvas.y >= LOW_HEIGHT else 96.0
	parts["minimap"].set_side(side)
	place(parts["top"], Control.PRESET_CENTER_TOP, Vector2(0.0, maxf(inset.y, 6.0)))
	place(parts["fps"], Control.PRESET_TOP_LEFT, Vector2(left, maxf(top - 20.0, 0.0)))
	place(parts["minimap"], Control.PRESET_TOP_LEFT, Vector2(left, top))
	place(parts["feed"], Control.PRESET_TOP_LEFT, Vector2(left, top + side + 8.0))
	parts["feed"].max_lines = 3 if touch else (4 if short else 5)
	var lift := canvas.y * (0.17 if short else 0.2)
	place(parts["banner"], Control.PRESET_CENTER_TOP, Vector2(0.0, lift))
	parts["health"].compact = touch
	parts["ammo"].set_compact(touch)
	parts["death"].compact = short
	if touch:
		place(parts["health"], Control.PRESET_CENTER_BOTTOM, Vector2(-4.0, -bottom), -1)
		place(parts["ammo"], Control.PRESET_CENTER_BOTTOM, Vector2(4.0, -bottom), 1)
		place(parts["death"], Control.PRESET_CENTER_BOTTOM, Vector2(0.0, -bottom - 46.0))
		return
	place(parts["health"], Control.PRESET_BOTTOM_LEFT, Vector2(left, -bottom))
	place(parts["ammo"], Control.PRESET_BOTTOM_RIGHT, Vector2(-right, -bottom))
	place(parts["streaks"], Control.PRESET_BOTTOM_RIGHT, Vector2(-right, -bottom - 100.0))
	var clear := 14.0 if short else 64.0
	place(parts["death"], Control.PRESET_CENTER_BOTTOM, Vector2(0.0, -bottom - clear))
	place(parts["tip"], Control.PRESET_CENTER_BOTTOM, Vector2(0.0, -bottom - clear))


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
