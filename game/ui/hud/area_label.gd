extends Control
## 미니맵 바로 아래의 구역 이름(콜아웃). 내가 선 곳의 이름을 맵(arena_base.callout_at)에서 읽어 보인다.
## 사람들이 말로 자리를 알릴 때 쓰는 이름이라 벽의 글자, 하드포인트 알림과 같은 말이다.
## 이름이 작은 미니맵보다 길면 글자를 줄이지 않고 판을 오른쪽으로 늘린다. 구역이 바뀌면 잠깐 밝아졌다가 가라앉는다. 미니맵이 숨으면 함께 숨는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const HEIGHT := 20.0
## 구역 이름을 다시 묻는 간격(초)과, 바뀐 이름이 밝게 보이는 시간(초).
const ASK_EVERY := 0.2
const FRESH_TIME := 1.6
## 카메라(눈)에서 발까지의 어림(m). 위층과 아래층의 이름이 다른 곳이 있다.
const EYE := 1.5

var text := ""
var _minimap: Control
var _wait := 0.0
var _fresh := 0.0
var _wide := 0.0


func _init(minimap: Control = null) -> void:
	_minimap = minimap
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if _minimap == null:
		return
	position = _minimap.position + Vector2(0.0, _minimap.size.y)
	size = Vector2(maxf(_minimap.size.x, _wide + 12.0), HEIGHT)
	modulate.a = _minimap.modulate.a
	visible = _minimap.visible and not text.is_empty()
	_wait -= delta
	if _fresh > 0.0:
		_fresh = maxf(_fresh - delta, 0.0)
		queue_redraw()
	if _wait <= 0.0:
		_wait = ASK_EVERY
		var camera := get_viewport().get_camera_3d()
		var map := get_tree().get_first_node_in_group(&"arena")
		if camera != null:
			show_name(name_at(map, camera.global_position + Vector3.DOWN * EYE))


## 이 자리의 구역 이름. 이름 없는 자리나 구역이 없는 맵이면 빈 글자.
static func name_at(map: Node, feet: Vector3) -> String:
	if map == null or not map.has_method("callout_at"):
		return ""
	return map.call("callout_at", feet)


## 이름 없는 틈을 지날 때는 앞의 이름을 그대로 둔다(문턱마다 깜박이지 않게).
func show_name(found: String) -> void:
	if found.is_empty() or found == text:
		return
	text = found
	_fresh = FRESH_TIME
	_wide = UiStyle.FONT_BOLD.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS).x
	queue_redraw()


func _draw() -> void:
	if text.is_empty() or size.x < 20.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), UiStyle.HUD_PANEL)
	var color := UiStyle.TEXT.lerp(UiStyle.ACCENT, clampf(_fresh / FRESH_TIME, 0.0, 1.0))
	draw_string(UiStyle.FONT_BOLD, Vector2(6.0, HEIGHT * 0.5 + UiStyle.SIZE_XS * 0.36), text,
		HORIZONTAL_ALIGNMENT_CENTER, size.x - 12.0, UiStyle.SIZE_XS, color)
