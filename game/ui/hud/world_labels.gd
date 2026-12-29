extends Control
## 월드에 붙은 글자(world_label.gd)를 화면에 그린다.
## - 보이는 아군은 이름, 벽 뒤나 먼 아군은 작은 화살표. 조준선 가까이에서는 옅어진다.
## - 나를 쓰러뜨린 적은 해골과 이름(데스캠). 화면 옆으로 벗어나면 그쪽 가장자리에 붙인다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const WorldLabel := preload("res://game/ui/hud/world_label.gd")
const NAME_SIZE := UiStyle.SIZE_XS
const MARK_SIZE := 20
## 이보다 먼 아군은 이름 대신 화살표(m).
const NAME_RANGE := 45.0
const FADE_RADIUS := 80.0
## 조준선 바로 위의 이름이 옅어지는 정도. 더 옅으면 밝은 벽 앞에서 읽히지 않는다.
const NEAR_ALPHA := 0.6
const WORLD_MASK := 1
## 화면 가장자리에서 이만큼 벗어난 것까지 그린다(이름의 폭).
const OFF_SCREEN := 160.0
## 가장자리에 붙인 표시와 화면 끝 사이의 틈.
const EDGE_GAP := 10.0

var _next := 0
var _drawn := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if _drawn or get_tree().get_first_node_in_group(WorldLabel.GROUP) != null:
		queue_redraw()


## 한 틱에 하나씩 벽에 가렸는지 잰다(열한 명이면 약 0.2초마다 한 바퀴).
func _physics_process(_delta: float) -> void:
	var labels := get_tree().get_nodes_in_group(WorldLabel.GROUP)
	var camera := get_viewport().get_camera_3d()
	if labels.is_empty() or camera == null:
		return
	_next = (_next + 1) % labels.size()
	var label: WorldLabel = labels[_next]
	if label.through or not label.is_visible_in_tree():
		return
	var query := PhysicsRayQueryParameters3D.create(
		camera.global_position, label.global_position, WORLD_MASK)
	label.seen = camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## 어떻게 그릴지: "name", "arrow".
static func look(seen: bool, through: bool, distance: float) -> String:
	return "name" if through or seen and distance <= NAME_RANGE else "arrow"


## 폭이 wide인 표시(글자의 아래 가운데가 at)를 화면 안에 다 들어오게 옮긴 자리.
static func kept_inside(at: Vector2, wide: float, area: Vector2) -> Vector2:
	var side := minf(wide * 0.5 + EDGE_GAP, area.x * 0.5)
	var above := minf(MARK_SIZE * 2.0 + EDGE_GAP * 2.0, area.y * 0.5)
	return at.clamp(Vector2(side, above), area - Vector2(side, EDGE_GAP))


func _draw() -> void:
	_drawn = false
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for label: WorldLabel in get_tree().get_nodes_in_group(WorldLabel.GROUP):
		if not label.is_visible_in_tree() or label.text.is_empty():
			continue
		var world := label.global_position
		if camera.is_position_behind(world):
			continue
		var at := camera.unproject_position(world)
		# 화면 밖은 그리지 않는다. 카메라 바로 옆의 점은 좌표가 너무 커서 화살표가 찌그러져 오류가 난다.
		if label.icon.is_empty() and not Rect2(Vector2.ZERO, size).grow(OFF_SCREEN).has_point(at):
			continue
		_drawn = true
		var near := clampf(at.distance_to(size * 0.5) / FADE_RADIUS, 0.0, 1.0)
		var alpha := 1.0 if label.through else lerpf(NEAR_ALPHA, 0.95, near)
		if look(label.seen, label.through, camera.global_position.distance_to(world)) == "arrow":
			_draw_arrow(at, Color(label.color, alpha * 0.7))
		else:
			_draw_name(at, label, alpha)


func _draw_arrow(at: Vector2, color: Color) -> void:
	var shade := PackedVector2Array([
		at + Vector2(-7.0, -8.0), at + Vector2(7.0, -8.0), at + Vector2(0.0, 2.0)])
	draw_colored_polygon(shade, Color(0.0, 0.0, 0.0, 0.5 * color.a))
	draw_colored_polygon(PackedVector2Array([
		at + Vector2(-4.5, -6.5), at + Vector2(4.5, -6.5), at + Vector2(0.0, 0.0)]), color)


func _draw_name(at: Vector2, label: WorldLabel, alpha: float) -> void:
	var marked := not label.icon.is_empty()
	var font: Font = UiStyle.display_font() if marked else UiStyle.FONT_BOLD
	var font_size := MARK_SIZE if marked else NAME_SIZE
	var from := at
	if marked:
		var wide := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		from = kept_inside(at, wide, size)
	_text(from, label.text, font, font_size, Color(label.color, alpha))
	if marked:
		_text(from - Vector2(0.0, MARK_SIZE + 6.0), UiStyle.glyph(label.icon), UiStyle.FONT_ICONS,
			MARK_SIZE + 6, Color(label.color, alpha))


## 가운데를 맞춰 검은 테두리와 함께 쓴다.
func _text(at: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var from := at - Vector2(wide * 0.5, 0.0)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5,
		Color(0.0, 0.0, 0.0, 0.9 * color.a))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
