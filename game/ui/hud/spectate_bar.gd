extends PanelContainer
## 관전하는 동안 화면 아래 가운데에 뜨는 띠: 지금 보고 있는 우리 편의 이름과, 앞뒤 사람으로 넘기는 키.
## 터치에서는 양쪽 화살표 단추로 넘긴다. 자리는 스스로 정한다(안전 영역을 피한 아래 가운데).
## 관전을 다루는 것은 game/net/death_view.gd다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const HudLayout := preload("res://game/ui/hud/hud_layout.gd")
const EDGE := 22.0

## 터치 단추로 넘긴 수(-1은 앞 사람). take_step이 읽고 0으로 되돌린다.
var _step := 0
var _title: Label
var _name: Label
var _keys: Array = []
var _arrows: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiStyle.box(Color(0.03, 0.035, 0.045, 0.88))
	style.border_width_top = 3
	style.border_color = UiStyle.ally()
	add_theme_stylebox_override("panel", UiStyle.margins(style, 16, 7))
	var line := UiStyle.row(14)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(line)
	var text := UiStyle.column(-2)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.custom_minimum_size.x = 190.0
	_title = UiStyle.caption("SPECTATING", UiStyle.TEXT_DIM, UiStyle.SIZE_XS)
	_name = UiStyle.label("", UiStyle.SIZE_L, UiStyle.ally(), UiStyle.display_font())
	for label: Label in [_title, _name]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.add_child(label)
	_arrows = [_arrow("chevron-left", -1), _arrow("chevron-right", 1)]
	_keys = [_key("aim", "PREV"), _key("fire", "NEXT")]
	for node: Control in [_arrows[0], _keys[0], text, _keys[1], _arrows[1]]:
		line.add_child(node)


func _ready() -> void:
	get_viewport().size_changed.connect(_settle)
	_settle()


## title은 왜 보고 있는지(ELIMINATED, OUT OF LIVES), others는 넘겨 볼 다른 사람이 있는지.
func show_watched(title: String, watched: String, color: Color, others: bool, touch: bool) -> void:
	_title.text = "%s  ·  SPECTATING" % title
	_name.text = watched
	_name.add_theme_color_override("font_color", color)
	for arrow: Control in _arrows:
		arrow.visible = touch and others
	for key: Control in _keys:
		key.visible = not touch and others


## 터치 단추로 넘기라고 한 쪽. 읽으면 지워진다.
func take_step() -> int:
	var step := _step
	_step = 0
	return step


func _arrow(icon_name: String, step: int) -> Button:
	var button := Button.new()
	button.text = UiStyle.glyph(icon_name)
	button.add_theme_font_override("font", UiStyle.FONT_ICONS)
	button.add_theme_font_size_override("font_size", UiStyle.SIZE_L)
	button.custom_minimum_size = Vector2.ONE * UiScreen.tap(50.0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: _step = step)
	return button


static func _key(action: String, text: String) -> Control:
	var pair := UiStyle.row(6)
	pair.alignment = BoxContainer.ALIGNMENT_CENTER
	pair.add_child(KeyCap.of_action(action))
	pair.add_child(UiStyle.caption(text, UiStyle.TEXT, UiStyle.SIZE_XS))
	return pair


func _settle() -> void:
	var inset := UiScreen.insets(self)
	HudLayout.place(self, Control.PRESET_CENTER_BOTTOM, Vector2(0.0, -maxf(inset.w, EDGE)))
