extends Control
## 설정 화면 오른쪽의 미리보기: 조준선과 팀 색(맵 사진 위에), 그 밖의 탭에서는 큰 아이콘.

const UiStyle := preload("res://game/ui/ui_style.gd")
const CrosshairStyle := preload("res://game/ui/crosshair_style.gd")
const PICTURE := preload("res://game/ui/maps/outpost.jpg")
const ICONS := {
	"controls": "computer-mouse", "keys": "keyboard", "touch": "hand-pointer", "video": "eye",
	"audio": "volume-high", "credits": "heart",
}

var _topic := "controls"


func _init() -> void:
	custom_minimum_size = Vector2(0.0, 150.0)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_topic(topic: String) -> void:
	_topic = topic
	queue_redraw()


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	if _topic != "hud":
		draw_rect(area, Color(1, 1, 1, 0.03))
		var glyph := UiStyle.glyph(str(ICONS.get(_topic, "gear")))
		var wide := UiStyle.FONT_ICONS.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 58).x
		draw_string(UiStyle.FONT_ICONS, Vector2((size.x - wide) / 2.0, size.y / 2.0 + 20.0), glyph,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Color(1, 1, 1, 0.2))
		return
	# 맵 사진 가운데 부분을 칸에 맞춰 깐다(밝은 눈밭과 어두운 벽이 함께 보여 조준선을 비교하기 좋다).
	# 칸이 사진보다 길쭉하면 옆을 자른다(사진 밖까지 읽으면 가장자리 줄이 번져 보인다).
	var picture := PICTURE.get_size()
	var part := size * minf(picture.x / size.x, picture.y / size.y)
	draw_texture_rect_region(PICTURE, area, Rect2((picture - part) / 2.0, part))
	CrosshairStyle.draw(self, size / 2.0 + Vector2(0.0, -8.0), 9.0, 1.0)
	var names := [["ALLY", UiStyle.ally()], ["YOU", UiStyle.own()], ["ENEMY", UiStyle.enemy()]]
	var step := size.x / names.size()
	for index in names.size():
		var tag := Rect2(step * index + 4.0, size.y - 30.0, step - 8.0, 24.0)
		draw_rect(tag, UiStyle.HUD_PANEL)
		draw_rect(Rect2(tag.position, Vector2(4.0, tag.size.y)), names[index][1])
		draw_string(UiStyle.FONT_BOLD, tag.position + Vector2(10.0, 17.0), names[index][0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, names[index][1])
