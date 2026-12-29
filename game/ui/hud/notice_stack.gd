extends VBoxContainer
## 점수판 아래의 짧은 알림. 한 번에 하나씩 차례로 보이고, 밀리면 조금 빨리 넘긴다.
## 제목이 있으면(LEVEL UP) 두 줄짜리 큰 판으로 띄운다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const TIME := 2.2
## 다음 알림이 기다릴 때 보이는 시간.
const BUSY_TIME := 1.2
const BIG_TIME := 3.4
const MAX_WAITING := 4

## 점수판이 열려 있는 동안 감춘다. 그동안은 시간도 흐르지 않아 닫은 뒤에 마저 보인다.
var muted := false
## 쓸 수 있는 너비(hud_layout.gd가 정한다). 더 길면 줄을 바꾼다.
var room := 600.0
## 낮은 화면이면 제목 줄 없이 한 줄만 보인다(조준선을 덮지 않게).
var low := false

var _panel: PanelContainer
var _heading: Label
var _text: Label
var _waiting: Array = []
var _shown := ""
var _age := 0.0
var _left := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 위의 목표 줄이 넓어도 제 글만큼만 자리를 차지한다.
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(_panel)
	var column := UiStyle.column(0)
	_panel.add_child(column)
	_heading = UiStyle.caption("", UiStyle.ACCENT, UiStyle.SIZE_XS)
	_text = UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.caps_font())
	for label: Label in [_heading, _text]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	visible = false


func push(text: String, heading := "") -> void:
	var line := text.to_upper()
	if line == _shown and _left > 0.0:
		_left = maxf(_left, TIME)
		return
	if _waiting.any(func(item: Array) -> bool: return item[0] == line):
		return
	_waiting.append([line, heading])
	if _waiting.size() > MAX_WAITING:
		_waiting.pop_front()
	if _left <= 0.0:
		_next()


## 지금 보이는 글(테스트와 화면 읽기용).
func current() -> String:
	return _shown if _left > 0.0 else ""


func _process(delta: float) -> void:
	if muted or _left <= 0.0:
		modulate.a = 0.0 if muted else 1.0
		return
	_age += delta
	_left -= delta
	if not _waiting.is_empty() and _heading.text.is_empty() and _age > BUSY_TIME:
		_left = 0.0
	if _left <= 0.0:
		_next()
	modulate.a = minf(clampf(_age * 8.0, 0.0, 1.0), clampf(_left * 4.0, 0.0, 1.0))


## 한 줄에 들어가는 가장 큰 글자. 두 줄로 접히면 좁은 화면에서 단추에 닿는다.
static func _one_line(font: Font, text: String, width: float) -> int:
	for font_size: int in [UiStyle.SIZE_L, UiStyle.SIZE_M, UiStyle.SIZE_S]:
		if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
			return font_size
	return UiStyle.SIZE_S


func _next() -> void:
	visible = not _waiting.is_empty()
	if _waiting.is_empty():
		_shown = ""
		return
	var item: Array = _waiting.pop_front()
	_shown = item[0]
	var big := not str(item[1]).is_empty()
	_text.text = _shown
	_heading.text = str(item[1]).to_upper()
	_heading.visible = big and not low
	var font: Font = UiStyle.display_font() if big else UiStyle.caps_font()
	_text.add_theme_font_override("font", font)
	_text.add_theme_font_size_override("font_size",
		UiStyle.SIZE_S if low or not big else _one_line(font, _shown, room - 34.0))
	MenuKit.wrap(_text, room - 34.0)
	var style := UiStyle.box(UiStyle.HUD_PANEL)
	if big:
		style = UiStyle.stripe_box(Color(0.03, 0.035, 0.045, 0.9), UiStyle.ACCENT, 4)
	_panel.add_theme_stylebox_override("panel", UiStyle.margins(style, 16, 4))
	_age = 0.0
	_left = BIG_TIME if big else TIME
