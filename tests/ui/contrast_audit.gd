extends RefCounted
## 글자와 바탕의 밝기 대비를 잰다(WCAG 2.1. layout_audit.gd가 쓴다). 찾는 것:
## - 보통 글자가 바탕과 4.5:1이 안 됨, 큰 글자(30, 굵으면 24부터)와 아이콘이 3:1이 안 됨
## 화면을 그리는 차례대로 훑으며 글자 밑에 깔린 판, 막(그라데이션), 그림의 색을 겹쳐 바탕색을 구한다.
## 그림과 3D 장면은 무엇이 비칠지 모르므로 가장 나쁜 경우인 흰색에 가까운 색(BRIGHT)으로 친다.
## 끈 단추(disabled)와 스크립트가 직접 그리는 것(_draw)은 보지 않는다. 직접 그린 판 위의 글자는
## 그 칸에 set_meta("backs", 색)을 달아 바탕을 알려 준다.

const UiStyle := preload("res://game/ui/ui_style.gd")
## 밝은 하늘이나 눈밭.
const BRIGHT := Color(0.92, 0.94, 0.96)
const TEXT_RATIO := 4.5
const LARGE_RATIO := 3.0
const LARGE := 30
const LARGE_BOLD := 24
## 이보다 가는 외곽선은 글자를 살리지 못한다.
const OUTLINE := 3

## 그림 → 바탕이 비치는 그림인지.
static var _icons := {}

var problems := PackedStringArray()

## 캔버스 층(layer) → 그리는 차례대로의 [컨트롤, 보이는 칸, 겹친 투명도].
var _layers := {}
## 지금까지 그린 것: [칸, Callable(점) → Color].
var _paints: Array = []


func check(root: Node, screen: Rect2) -> PackedStringArray:
	problems.clear()
	_layers.clear()
	_paints.clear()
	_collect(root, 0, screen, 1.0)
	var order: Array = _layers.keys()
	order.sort()
	for layer: int in order:
		for item: Array in _layers[layer]:
			_look(item[0], item[1], item[2])
	return problems


## 두 색(불투명)의 대비. 1(같음)부터 21(검정과 하양)까지.
static func ratio(a: Color, b: Color) -> float:
	var first := _luminance(a) + 0.05
	var second := _luminance(b) + 0.05
	return maxf(first, second) / minf(first, second)


static func _luminance(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b


## 읽히려면 넘어야 하는 대비.
static func needed(font_size: int, bold: bool, icon: bool) -> float:
	var large := font_size >= (LARGE_BOLD if bold else LARGE)
	return LARGE_RATIO if large or icon else TEXT_RATIO


func _collect(node: Node, layer: int, clip: Rect2, alpha: float) -> void:
	if node is CanvasLayer:
		if not (node as CanvasLayer).visible:
			return
		layer = (node as CanvasLayer).layer
	var control := node as Control
	if control != null:
		alpha *= control.modulate.a
		if not control.visible or alpha < 0.05:
			return
		if not _layers.has(layer):
			_layers[layer] = []
		(_layers[layer] as Array).append([control, clip, alpha * control.self_modulate.a])
		if control.clip_contents or control is ScrollContainer:
			clip = clip.intersection(control.get_global_rect())
	for child in node.get_children():
		if not child is Window:
			_collect(child, layer, clip, alpha)


## 컨트롤 하나: 먼저 자기 판을 깔고, 글자가 있으면 그 밑의 색과 견준다.
func _look(control: Control, clip: Rect2, alpha: float) -> void:
	var rect := control.get_global_rect().intersection(clip)
	if not rect.has_area():
		return
	_paint(control, rect, alpha)
	if control is Label and not (control as Label).text.is_empty():
		var label := control as Label
		var font := label.get_theme_font("font")
		var size := label.get_theme_font_size("font_size")
		if label.label_settings != null:
			return
		if label.get_theme_constant("outline_size") >= OUTLINE:
			return
		_judge(control, rect, label.get_theme_color("font_color"), alpha,
			needed(size, font != UiStyle.FONT_BODY, font == UiStyle.FONT_ICONS))
	elif control is Button and not (control as Button).text.is_empty():
		var button := control as Button
		if not button.disabled:
			var state := "font_pressed_color" if button.button_pressed else "font_color"
			_judge(control, rect, button.get_theme_color(state), alpha,
				needed(button.get_theme_font_size("font_size"), true, false))
	elif control is LineEdit:
		var empty := (control as LineEdit).text.is_empty()
		_judge(control, rect, control.get_theme_color(
			"font_placeholder_color" if empty else "font_color"), alpha, TEXT_RATIO)


func _paint(control: Control, rect: Rect2, alpha: float) -> void:
	if control.has_meta("backs"):
		_add_flat(rect, control.get_meta("backs"), alpha)
	elif control is ColorRect:
		_add_flat(rect, (control as ColorRect).color, alpha)
	elif control is TextureRect:
		_add_picture(control as TextureRect, rect, alpha)
	var style: StyleBox = null
	if control is Button:
		var button := control as Button
		style = button.get_theme_stylebox("disabled" if button.disabled
			else ("pressed" if button.button_pressed else "normal"))
	elif control is PanelContainer or control is Panel or control is ScrollContainer:
		style = control.get_theme_stylebox("panel")
	elif control is LineEdit:
		style = control.get_theme_stylebox("normal")
	if style is StyleBoxFlat and (style as StyleBoxFlat).draw_center:
		_add_flat(rect, (style as StyleBoxFlat).bg_color, alpha)


func _add_flat(rect: Rect2, color: Color, alpha: float) -> void:
	var seen := Color(color, color.a * alpha)
	if seen.a > 0.0:
		_paints.append([rect, func(_at: Vector2) -> Color: return seen])


## 그라데이션은 그 자리의 색으로, 다른 그림은 밝은 색으로 친다.
func _add_picture(node: TextureRect, rect: Rect2, alpha: float) -> void:
	var texture := node.texture as GradientTexture2D
	if node.texture == null:
		return
	if texture == null:
		if not _is_icon(node.texture):
			_add_flat(rect, BRIGHT * Color(node.modulate * node.self_modulate, 1.0), alpha)
		return
	var whole := node.get_global_rect()
	_paints.append([rect, func(at: Vector2) -> Color:
		var part := (at - whole.position) / whole.size
		var along := texture.fill_to - texture.fill_from
		var offset := (part - texture.fill_from).dot(along) / along.length_squared()
		if texture.fill == GradientTexture2D.FILL_RADIAL:
			offset = part.distance_to(texture.fill_from) / along.length()
		var color := texture.gradient.sample(clampf(offset, 0.0, 1.0))
		color *= node.modulate * node.self_modulate
		return Color(color, color.a * alpha)])


## 바탕이 비치는 그림(총 옆모습 같은 아이콘). 글자를 덮을 만큼 크지 않다.
static func _is_icon(texture: Texture2D) -> bool:
	if not _icons.has(texture):
		var image := texture.get_image()
		if image != null and image.is_compressed():
			image.decompress()
		_icons[texture] = image == null or image.detect_alpha() != Image.ALPHA_NONE
	return _icons[texture]


func _judge(control: Control, rect: Rect2, color: Color, alpha: float, least: float) -> void:
	color *= Color(control.modulate * control.self_modulate, 1.0)
	color.a *= alpha
	var worst := 99.0
	for share: float in [0.1, 0.5, 0.9]:
		var back := _behind(rect.position + rect.size * Vector2(share, 0.5))
		worst = minf(worst, ratio(back.blend(color), back))
	if worst < least:
		var text := "%s has contrast %.1f:1, needs %.1f:1" % [
			_describe(control), worst, least]
		if not problems.has(text):
			problems.append(text)


func _behind(at: Vector2) -> Color:
	var color := BRIGHT
	for paint: Array in _paints:
		if (paint[0] as Rect2).has_point(at):
			color = color.blend((paint[1] as Callable).call(at))
	return Color(color, 1.0)


static func _describe(control: Control) -> String:
	var text := str(control.get("text"))
	if control is LineEdit and text.is_empty():
		text = (control as LineEdit).placeholder_text
	return "%s '%s'" % [control.get_class(), text.left(28).c_escape()]
