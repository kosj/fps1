extends RefCounted
## 화면 하나의 컨트롤 트리를 훑어 배치 문제를 찾는다(tests/ui/ui_check.gd가 쓴다). 찾는 것:
## - 글자가 칸보다 길어 잘림(끝을 ...으로 줄이도록 정한 칸은 may_trim이 있어야 한다)
## - 화면 밖으로 나간 글자와 단추, 단추나 판 밖으로 삐져나온 내용
## - 단추 자신의 글자와 그 안에 넣은 글자가 겹쳐 그려짐
## - 서로 겹치는 단추·슬라이더·입력칸, 너무 작은 글자, 손가락으로 누르기에 작은 단추
## - 바탕과 밝기가 비슷해 읽기 어려운 글자(contrast_audit.gd)
## 스크롤 칸 안에서는 스크롤로 볼 수 있는 방향으로 넘치는 것은 괜찮다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const ContrastAudit := preload("res://tests/ui/contrast_audit.gd")
const SLACK := 1.5

## 휴대폰에서는 11 CSS px가 되는 크기로 올린다(ui_check.gd).
var min_font := 14
var min_target := 0.0
var problems := PackedStringArray()

var _screen := Rect2()
## 누를 수 있는 것: [이름, 보이는 사각형].
var _targets: Array = []


func check(root: Node, screen: Vector2) -> PackedStringArray:
	_screen = Rect2(Vector2.ZERO, screen)
	problems.clear()
	_targets.clear()
	_walk(root, _screen, _screen)
	for index in _targets.size():
		for other in index:
			var shared: Rect2 = (_targets[index][1] as Rect2).intersection(_targets[other][1])
			if shared.size.x > SLACK and shared.size.y > SLACK:
				_report("%s overlaps %s" % [_targets[index][0], _targets[other][0]])
	problems.append_array(ContrastAudit.new().check(root, _screen))
	return problems


## clip은 지금까지의 스크롤·자르기 칸, home은 내용이 들어 있어야 하는 칸(스크롤 방향으로는 끝없이 길다).
func _walk(node: Node, clip: Rect2, home: Rect2) -> void:
	var control := node as Control
	if control != null:
		if not control.visible or control.modulate.a < 0.05:
			return
		var rect := _rect(control)
		_check_control(control, rect, clip, home)
		if control is ScrollContainer:
			var scroll := control as ScrollContainer
			clip = clip.intersection(rect)
			home = rect
			if scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				home = Rect2(rect.position.x, -1.0e5, rect.size.x, 2.0e5)
			if scroll.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				home = Rect2(-1.0e5, home.position.y, 2.0e5, home.size.y)
		elif control is BaseButton or control is PanelContainer:
			home = home.intersection(rect) if home.intersects(rect) else rect
	elif node is CanvasLayer and not (node as CanvasLayer).visible:
		return
	for child in node.get_children():
		if not child is Window:
			_walk(child, clip, home)


static func _rect(control: Control) -> Rect2:
	return Rect2(control.global_position, control.size * control.get_global_transform().get_scale())


func _check_control(control: Control, rect: Rect2, clip: Rect2, home: Rect2) -> void:
	var name := describe(control)
	var target := (control is BaseButton or control is Slider or control is LineEdit)
	if (target or control is Label) and rect.has_area():
		if not home.grow(SLACK).encloses(rect) and not _is_empty(control):
			_report("%s leaves its space: %s not in %s" % [name, rect, home])
	if control is Label:
		_check_label(control as Label, name)
	elif control is Button:
		_check_button(control as Button, name)
	if target and control.focus_mode != Control.FOCUS_NONE:
		var seen := rect.intersection(clip)
		if seen.has_area():
			_targets.append([name, seen])
		if min_target > 0.0 and minf(rect.size.x, rect.size.y) < min_target - SLACK \
				and not control is Slider:
			_report("%s is too small to tap: %s" % [name, rect.size])


static func _is_empty(control: Control) -> bool:
	return control is Label and (control as Label).text.is_empty()


func _check_label(label: Label, name: String) -> void:
	if label.text.is_empty():
		return
	var font_size := label.get_theme_font_size("font_size")
	if font_size < min_font and label.get_theme_font("font") != UiStyle.FONT_ICONS:
		_report("%s uses a %d px font" % [name, font_size])
	if label.autowrap_mode != TextServer.AUTOWRAP_OFF:
		if label.get_visible_line_count() < label.get_line_count():
			_report("%s hides %d of %d lines" % [name,
				label.get_line_count() - label.get_visible_line_count(), label.get_line_count()])
		return
	var wide := label.get_theme_font("font").get_multiline_string_size(
		label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if wide > label.size.x + SLACK and not label.has_meta("may_trim"):
		_report("%s is cut: needs %d, has %d" % [name, wide, label.size.x])


func _check_button(button: Button, name: String) -> void:
	if button.text.is_empty():
		return
	var style := button.get_theme_stylebox("normal")
	var wide := button.get_theme_font("font").get_multiline_string_size(button.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	if wide + style.get_minimum_size().x > button.size.x + SLACK:
		_report("%s is cut: needs %d, has %d" % [name, wide + style.get_minimum_size().x,
			button.size.x])
	for label: Label in button.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and not label.text.is_empty():
			_report("%s draws its own text over the label \"%s\"" % [name, label.text])
			break


func _report(text: String) -> void:
	if not problems.has(text):
		problems.append(text)


## 사람이 찾을 수 있는 이름: 종류와 보이는 글자.
static func describe(control: Control) -> String:
	var text := ""
	for node: Node in [control] + control.find_children("*", "Label", true, false):
		if node.get("text") != null and str(node.get("text")).length() > 1:
			text = str(node.get("text")).left(28)
			break
	return "%s '%s'" % [control.get_class(), text if text else str(control.name)]
