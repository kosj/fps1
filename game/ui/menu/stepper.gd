extends HBoxContainer
## 숫자를 - 와 + 로 고르는 칸(봇 수 등). 손가락으로 누르기 좋은 크기다. 끝에 닿은 쪽 단추는 꺼진다.
## name_it을 부르면 숫자 바로 밑에 무엇의 수인지 적는다(위에 제목을 둘 자리가 없는 낮은 화면).

signal value_changed(value: float)

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")

var min_value := 1.0
var max_value := 11.0
var value := 5.0:
	set(wanted):
		var before := value
		value = clampf(wanted, min_value, max_value)
		_show()
		if value != before:
			value_changed.emit(value)

var _less: Button
var _more: Button
var _number: Label
var _middle: VBoxContainer


func _init(minimum: float, maximum: float, start: float) -> void:
	add_theme_constant_override("separation", 2)
	min_value = minimum
	max_value = maximum
	_less = _button("minus", -1.0)
	add_child(_less)
	_number = UiStyle.label("", UiStyle.SIZE_L, Color.WHITE, UiStyle.FONT_BOLD)
	_number.custom_minimum_size.x = 44.0
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_middle = UiStyle.column(-4)
	_middle.alignment = BoxContainer.ALIGNMENT_CENTER
	_middle.add_child(_number)
	add_child(_middle)
	_more = _button("plus", 1.0)
	add_child(_more)
	value = start


func name_it(text: String) -> void:
	var label := UiStyle.caption(text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_middle.add_child(label)


func _button(sign_name: String, by: float) -> Button:
	var node := Button.new()
	node.theme_type_variation = "SegmentButton"
	node.text = "+" if sign_name == "plus" else "-"
	node.add_theme_font_size_override("font_size", UiStyle.SIZE_L)
	node.custom_minimum_size = Vector2(maxf(UiScreen.row_height(), 42.0), UiScreen.row_height())
	node.pressed.connect(func() -> void: value += by)
	return node


func _show() -> void:
	if _number == null or _more == null:
		return
	_number.text = str(int(value))
	_less.disabled = value <= min_value
	_more.disabled = value >= max_value
