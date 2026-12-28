extends Control
## 게임 이름 표시(로고). 첫 글자 I를 호박색 강철 빔의 단면으로 그리고 나머지는 흰 Anton 글자로 붙인다.
## 이름은 프로젝트 설정(application/config/name)에서 읽는다. I로 시작하지 않는 이름이면 빔 없이 글자만 쓴다.
## 메뉴와 불러오는 화면이 함께 쓴다. 웹 페이지(tools/web/shell.html)와 아이콘도 같은 빔을 쓴다.

const UiStyle := preload("res://game/ui/ui_style.gd")
## Anton의 대문자 높이(글자 크기에 대한 비율).
const CAP := 0.859
## 빔의 치수(대문자 높이에 대한 비율): 너비, 위아래 판의 두께, 가운데 기둥의 두께, 안쪽 모서리를 채운 크기.
const BEAM := Vector4(0.45, 0.15, 0.19, 0.045)
## 빔과 다음 글자의 간격(대문자 높이에 대한 비율).
const KERN := 0.055

var font_size := 48

var _text := ""
var _beam := true


static func game_title() -> String:
	return str(ProjectSettings.get_setting("application/config/name")).to_upper()


func _init(size_px: int) -> void:
	font_size = size_px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text = game_title()
	_beam = _text.begins_with("I")
	if _beam:
		_text = _text.substr(1)
	custom_minimum_size = Vector2(ceilf(_start() + UiStyle.display_font().get_string_size(
		_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x), _cap())


func _cap() -> float:
	return roundf(font_size * CAP)


## 빔 다음 글자가 시작하는 자리.
func _start() -> float:
	return roundf(_cap() * (BEAM.x + KERN)) if _beam else 0.0


## 빔의 단면. 왼쪽 위가 (0, 0), 높이가 tall인 자리에 맞춘 꼭짓점들.
static func beam_points(tall: float) -> PackedVector2Array:
	var wide := roundf(tall * BEAM.x)
	var flange := maxf(roundf(tall * BEAM.y), 2.0)
	var web := maxf(roundf(tall * BEAM.z), 2.0)
	var fillet := tall * BEAM.w
	var left := roundf((wide - web) * 0.5)
	var right := left + web
	return PackedVector2Array([
		Vector2.ZERO, Vector2(wide, 0.0), Vector2(wide, flange), Vector2(right + fillet, flange),
		Vector2(right, flange + fillet), Vector2(right, tall - flange - fillet),
		Vector2(right + fillet, tall - flange), Vector2(wide, tall - flange), Vector2(wide, tall),
		Vector2(0.0, tall), Vector2(0.0, tall - flange), Vector2(left - fillet, tall - flange),
		Vector2(left, tall - flange - fillet), Vector2(left, flange + fillet),
		Vector2(left - fillet, flange), Vector2(0.0, flange),
	])


func _draw() -> void:
	if _beam:
		draw_colored_polygon(beam_points(_cap()), UiStyle.ACCENT)
	draw_string(UiStyle.display_font(), Vector2(_start(), _cap()), _text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
