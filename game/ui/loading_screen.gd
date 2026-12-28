extends CanvasLayer
## 맵을 바꾸는 동안 덮는 화면: 맵 사진, 이름, 경기 방식과 목표, 도움말 한 줄.
## 웹에서는 맵 파일을 받는 정도를, 그 밖에는 짓는 동안의 멈춤을 가린다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const Catalog := preload("res://maps/catalog.gd")
const PICTURE := "res://game/ui/maps/%s.jpg"
const FADE := 0.25
const TIPS := [
	"Sprint, then crouch to slide. You can shoot while sliding.",
	"Jump at a ledge to climb it.",
	"Reload behind cover. Switching to the pistol is faster than reloading.",
	"Unsuppressed shots show you on the enemy minimap.",
	"Three kills without dying calls in a UAV.",
	"Aim down sights before the fight, not during it.",
	"Flash grenades do little to an enemy who looks away.",
	"Hold the zone that opens a new angle, not only the nearest one.",
	"A headshot does more damage with every gun.",
]

## 0보다 작으면 받을 것이 없다는 뜻이라 막대를 보이지 않는다.
var progress := -1.0:
	set(value):
		progress = value
		if _bar != null:
			_bar.visible = value >= 0.0 and value < 1.0
			_bar.value = value

var _root: Control
var _bar: ProgressBar


## heading은 맵 이름 아래에 보이는 줄(경기 방식). 비워도 된다.
func setup(map_name: String, heading: String) -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var back := ColorRect.new()
	back.color = UiStyle.INK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	if ResourceLoader.exists(PICTURE % map_name):
		var picture := TextureRect.new()
		picture.texture = load(PICTURE % map_name)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.modulate = Color(0.55, 0.55, 0.55)
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(picture)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.position = Vector2(64.0, -56.0)
	column.add_theme_constant_override("separation", 6)
	_root.add_child(column)
	column.add_child(_line(Catalog.title_of(map_name).to_upper(), 56, Color.WHITE))
	if not heading.is_empty():
		column.add_child(_line(heading, 22, UiStyle.ACCENT))
	column.add_child(_line(TIPS[randi() % TIPS.size()], 18, Color(1.0, 1.0, 1.0, 0.8)))
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(420.0, 6.0)
	_bar.visible = false
	column.add_child(_bar)


func close() -> void:
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE)
	tween.tween_callback(queue_free)


func _line(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
