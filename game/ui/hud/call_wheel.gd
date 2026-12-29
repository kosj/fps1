extends Control
## 정해진 말 네 가지를 고르는 바퀴. 신호 단추를 누르고 있는 동안 조준선 둘레의 위, 오른쪽, 아래, 왼쪽에 하나씩
## 나온다. 고르는 셈은 game/player/call_input.gd에 있고 여기서는 그리기만 한다. 가운데는 비워 두어 앞이 보인다.

const CallInput := preload("res://game/player/call_input.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const TILE := Vector2(154.0, 40.0)
## 조준선에서 위아래 칸과 좌우 칸의 가운데까지.
const REACH := Vector2(116.0, 78.0)
const WAYS := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]

## 내 단추의 상태. team_radio.gd가 잇는다.
var input: CallInput

var _shown := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 1


func is_shown() -> bool:
	return _shown >= 0


func _process(delta: float) -> void:
	if input == null:
		return
	input.tick(delta)
	var now := input.pick() if input.is_open() else -1
	if now != _shown:
		_shown = now
		queue_redraw()


func _draw() -> void:
	if _shown < 0:
		return
	var middle := size * 0.5
	for index in WAYS.size():
		var on := _shown == index + 1
		var rect := Rect2(middle + WAYS[index] * REACH - TILE * 0.5, TILE)
		draw_style_box(UiStyle.box(UiStyle.ACCENT if on else UiStyle.HUD_PANEL,
			UiStyle.LINE_STRONG, 1, 4), rect)
		var look: Array = TeamCalls.LOOKS[TeamCalls.PHRASES[index]]
		var ink := UiStyle.ACCENT_DARK if on else UiStyle.TEXT
		var icon := UiStyle.glyph(str(look[1]))
		var font := UiStyle.FONT_BOLD
		var wide := font.get_string_size(look[0], HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_S).x
		var from := rect.get_center() + Vector2(-(wide + 24.0) * 0.5, 6.0)
		draw_string(UiStyle.FONT_ICONS, from, icon, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
		draw_string(font, from + Vector2(24.0, 0.0), look[0], HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_S, ink)
