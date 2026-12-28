extends Control
## 던지는 장비와 킬스트릭의 그림. HUD의 칸, 터치 버튼, 로드아웃 화면이 함께 쓴다.
## 아이콘 글꼴에 있는 것은 글자로, 없는 것(연기, 카운터 UAV의 빗금, 두 대의 제트기)은 도형을 더해 그린다.

const UiStyle := preload("res://game/ui/ui_style.gd")
## 종류 → Font Awesome 이름(game/ui/ui_style.gd의 ICONS).
const GLYPHS := {
	"frag": "bomb", "sticky": "burst", "flash": "bolt",
	"uav": "wifi", "counter_uav": "wifi", "airstrike": "jet-fighter-up",
	"resupply": "shield-halved", "carpet": "jet-fighter-up",
}

var kind := "":
	set(value):
		kind = value
		queue_redraw()
var color := Color.WHITE:
	set(value):
		color = value
		queue_redraw()


func _init(p_kind := "", side := 20.0, p_color := Color.WHITE) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * side
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kind = p_kind
	color = p_color


func _draw() -> void:
	draw(self, kind, size * 0.5, minf(size.x, size.y) * 0.8, color)


## extent는 그림의 높이(글꼴 크기).
static func draw(
	canvas: CanvasItem, what: String, center: Vector2, extent: float, ink: Color
) -> void:
	match what:
		"smoke":
			_draw_cloud(canvas, center, extent, ink)
		"carpet":
			var step := Vector2(extent * 0.26, extent * 0.14)
			_draw_glyph(canvas, GLYPHS[what], center - step, extent * 0.72, ink)
			_draw_glyph(canvas, GLYPHS[what], center + step, extent * 0.72, ink)
		"counter_uav":
			_draw_glyph(canvas, GLYPHS[what], center, extent, ink)
			var reach := Vector2(-extent, extent) * 0.55
			canvas.draw_line(center + reach, center - reach, Color(0.0, 0.0, 0.0, 0.55), 5.0, true)
			canvas.draw_line(center + reach, center - reach, ink, 2.5, true)
		_:
			if GLYPHS.has(what):
				_draw_glyph(canvas, GLYPHS[what], center, extent, ink)


static func _draw_glyph(
	canvas: CanvasItem, icon: String, center: Vector2, extent: float, ink: Color
) -> void:
	var font := UiStyle.FONT_ICONS
	var glyph := UiStyle.glyph(icon)
	var font_size := int(extent)
	var glyph_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := center + Vector2(-glyph_size.x * 0.5,
		font.get_ascent(font_size) - glyph_size.y * 0.5)
	canvas.draw_string(font, baseline, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


## 뭉게구름. 반투명한 색에서도 겹친 데가 짙어지지 않게 한 다각형으로 그린다.
static func _draw_cloud(canvas: CanvasItem, center: Vector2, extent: float, ink: Color) -> void:
	var outline := PackedVector2Array()
	for lobe: Array in [[-0.3, 0.12, 0.24, 90, 250], [-0.06, -0.14, 0.31, 200, 330],
			[0.32, 0.1, 0.26, 290, 450]]:
		for step in 9:
			var turn := deg_to_rad(lerpf(lobe[3], lobe[4], step / 8.0))
			outline.append(center + (Vector2(lobe[0], lobe[1])
				+ Vector2(cos(turn), sin(turn)) * float(lobe[2])) * extent)
	canvas.draw_colored_polygon(outline, ink)
