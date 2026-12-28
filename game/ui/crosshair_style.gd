extends RefCounted
## 조준선 모양(설정의 HUD 탭). 경기의 조준선(game/ui/crosshair.gd)과 설정 화면의 미리보기가 같은 그림을 쓴다.
## 값은 설정이 바뀌었을 때만 다시 읽는다.

const Options := preload("res://game/core/options.gd")
const Settings := preload("res://game/core/settings.gd")
const COLORS := {
	"white": Color(1.0, 1.0, 1.0), "green": Color(0.35, 1.0, 0.4), "cyan": Color(0.3, 0.95, 1.0),
	"yellow": Color(1.0, 0.94, 0.25), "magenta": Color(1.0, 0.45, 0.95),
	"orange": Color(1.0, 0.62, 0.15),
}
const SHAPES := {"cross": "Cross", "tee": "T-shape", "circle": "Circle", "dot": "Dot only"}
const LINE_LENGTH := 9.0

static var _shape := "cross"
static var _size := 1.0
static var _width := 2.0
static var _color := Color.WHITE
static var _dot := true
static var _revision := -1


static func refresh() -> void:
	if _revision == Settings.revision:
		return
	_revision = Settings.revision
	_shape = str(Options.value("crosshair_shape"))
	_size = float(Options.value("crosshair_size"))
	_width = float(Options.value("crosshair_width"))
	_color = COLORS[str(Options.value("crosshair_color"))]
	_dot = Options.on("crosshair_dot")


## 고른 색. 산탄 원처럼 따로 그리는 조준선도 같은 색을 쓴다.
static func tint(alpha: float) -> Color:
	refresh()
	return Color(_color, 0.95 * alpha)


## center에 조준선을 그린다. gap은 퍼짐으로 벌어진 거리(px), alpha는 진하기.
## 밝은 하늘과 눈밭에서도 보이도록 어두운 테두리를 먼저 그린다.
static func draw(canvas: CanvasItem, center: Vector2, gap: float, alpha: float) -> void:
	var color := tint(alpha)
	var shade := Color(0.0, 0.0, 0.0, 0.55 * alpha)
	var reach := LINE_LENGTH * _size
	if _shape == "circle":
		var radius := gap + reach * 0.5
		canvas.draw_arc(center, radius, 0.0, TAU, 40, shade, _width + 2.0, true)
		canvas.draw_arc(center, radius, 0.0, TAU, 40, color, _width, true)
	elif _shape != "dot":
		var directions := [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]
		if _shape == "cross":
			directions.append(Vector2.UP)
		for direction: Vector2 in directions:
			var start := center + direction * gap
			canvas.draw_line(
				start - direction, start + direction * (reach + 1.0), shade, _width + 2.0)
		for direction: Vector2 in directions:
			var start := center + direction * gap
			canvas.draw_line(start, start + direction * reach, color, _width)
	if _dot or _shape == "dot":
		var spot := maxf(_width * 0.75, 1.2) * (1.6 * _size if _shape == "dot" else 1.0)
		canvas.draw_circle(center, spot + 1.0, shade)
		canvas.draw_circle(center, spot, color)
