extends Control
## 양 팀 인원을 사람 그림으로 보인다: 왼쪽은 나(호박색)와 우리 편, 오른쪽은 적. 개인전이면 나와 모두.
## 숫자만으로는 감이 오지 않는 "몇 대 몇"을 한눈에 보여 준다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const STEP := 15.0
const BODY := 20
## VS 가운데에서 첫 사람까지.
const GAP := 26.0

var _friends := 0
var _enemies := 0
var _solo := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(200.0, 46.0)


## friends는 나를 뺀 우리 편 수.
func set_teams(friends: int, enemies: int, solo := false) -> void:
	_friends = friends
	_enemies = enemies
	_solo = solo
	queue_redraw()


func _draw() -> void:
	var font := UiStyle.FONT_ICONS
	var glyph := UiStyle.glyph("user")
	var own := 1 + (0 if _solo else _friends)
	# 두 편이 칸 안에 다 들어가게 VS를 많은 쪽의 반대로 민다. 그래도 넘치면 사람 사이를 좁힌다.
	var step := minf(STEP, (size.x - GAP * 2.0 - 6.0) / maxf(own + _enemies, 1.0))
	var most := maxf(size.x - GAP - 4.0 - step * _enemies, GAP + step * own)
	var middle := clampf(size.x / 2.0, GAP + step * own, most)
	var baseline := 20.0
	for index in own:
		var color := UiStyle.own() if index == 0 else UiStyle.ally()
		draw_string(font, Vector2(middle - GAP - step * (index + 1), baseline), glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1, BODY - 4, color)
	for index in _enemies:
		draw_string(font, Vector2(middle + GAP + step * index, baseline), glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1, BODY - 4, UiStyle.enemy())
	_center("VS", Vector2(middle, baseline - 1.0), UiStyle.TEXT_DIM)
	_center("YOU" if _solo else "%d" % own, Vector2(middle - GAP - step * own / 2.0, 42.0),
		UiStyle.TEXT)
	_center("%d" % _enemies, Vector2(middle + GAP + step * _enemies / 2.0, 42.0), UiStyle.TEXT)


func _center(text: String, at: Vector2, color: Color) -> void:
	var wide := UiStyle.FONT_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(UiStyle.FONT_BOLD, at - Vector2(wide / 2.0, 0.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
