extends Control
## 능력치 한 줄: 이름, 막대, 실제 수치. 부착물로 달라진 만큼은 막대 끝에 초록(좋아짐)이나 빨강(나빠짐)으로.

const UiStyle := preload("res://game/ui/ui_style.gd")
const NAME_WIDTH := 78.0
const VALUE_WIDTH := 76.0

var _title := ""
var _value := 0.0
var _base := 0.0
var _text := ""


## value와 base(부착물이 없을 때)는 0~1, text는 보일 수치.
func _init(title: String, value: float, base: float, text: String) -> void:
	_title = title
	_value = value
	_base = base
	_text = text
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(NAME_WIDTH + VALUE_WIDTH + 60.0, 22.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _draw() -> void:
	var font := UiStyle.FONT_BOLD
	var line := size.y / 2.0
	draw_string(font, Vector2(0.0, line + 5.0), _title, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS,
		UiStyle.TEXT_DIM)
	var track := Rect2(NAME_WIDTH, line - 3.0, size.x - NAME_WIDTH - VALUE_WIDTH, 6.0)
	draw_rect(track, Color(1, 1, 1, 0.14))
	var low := minf(_value, _base)
	draw_rect(Rect2(track.position, Vector2(track.size.x * low, 6.0)), UiStyle.TEXT)
	if absf(_value - _base) > 0.005:
		var better := _value > _base
		draw_rect(Rect2(track.position + Vector2(track.size.x * low, 0.0),
			Vector2(track.size.x * absf(_value - _base), 6.0)),
			UiStyle.GOOD if better else UiStyle.ENEMY)
	var wide := font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS).x
	draw_string(font, Vector2(size.x - wide, line + 5.0), _text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_XS, UiStyle.TEXT)
