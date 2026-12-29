extends PanelContainer
## 폭탄전의 안내: 자리에 서면 "[R] HOLD TO PLANT", 누르고 있으면 PLANTING과 채워지는 막대. 우리 편이 하고
## 있으면 그것도 알린다. 터치 화면에서는 재장전 단추가 PLANT/DEFUSE로 바뀐다(job, touch_controls.gd).
## 화면 가운데 아래에 스스로 자리를 잡는다. 언제 보일지는 bomb_view.gd가 정한다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const HudLayout := preload("res://game/ui/hud/hud_layout.gd")
const Settings := preload("res://game/core/settings.gd")
## 화면 가운데에서 아래로 내려오는 거리(화면 높이에 대한 비율).
const DROP := 0.17
## 조준점을 가리지 않게 적어도 이만큼은 떨어진다.
const CLEAR := 62.0
const WIDTH := 170.0
## 눕힌 터치 화면에서는 오른쪽 단추들을 피해 왼쪽으로 비킨다(화면 너비에 대한 비율). 세운 화면에서는
## 단추가 없는 조준점 위에 놓는다.
const TOUCH_SIDE := 0.145

## 내가 지금 할 수 있거나 하고 있는 일("PLANT", "DEFUSE", 없으면 빈 글자).
var job := ""

var _key: Control
var _text: Label
var _bar := ProgressBar.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var style := UiStyle.box(Color(0.03, 0.035, 0.045, 0.82))
	add_theme_stylebox_override("panel", UiStyle.margins(style, 14, 7))
	var column := UiStyle.column(5)
	column.custom_minimum_size.x = WIDTH
	add_child(column)
	var line := UiStyle.row(8)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(line)
	_key = KeyCap.of_action("reload")
	line.add_child(_key)
	_text = UiStyle.caption("", UiStyle.TEXT, UiStyle.SIZE_S)
	line.add_child(_text)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size.y = 6.0
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("background", UiStyle.box(Color(1.0, 1.0, 1.0, 0.16)))
	_bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.ACCENT))
	column.add_child(_bar)


func _ready() -> void:
	get_viewport().size_changed.connect(_settle)
	_settle()


## attacking이면 놓기, 아니면 해체. able은 내가 지금 할 수 있는 자리인지, who는 누가 하고 있는지
## (0 아무도, 1 나, 2 우리 편), done은 끝난 정도(0~1).
func show_job(attacking: bool, able: bool, who: int, done: float) -> void:
	visible = able or who > 0
	var verb := "PLANT" if attacking else "DEFUSE"
	job = verb if who == 1 or able and who == 0 else ""
	if not visible:
		return
	var touch := Settings.touch_enabled()
	_key.visible = who == 0 and not touch
	_bar.visible = who > 0
	_bar.value = done
	match who:
		0:
			_text.text = ("HOLD %s" if touch else "HOLD TO %s") % verb
		1:
			_text.text = "PLANTING" if attacking else "DEFUSING"
		_:
			_text.text = "TEAMMATE %s" % ("PLANTING" if attacking else "DEFUSING")


func _settle() -> void:
	var view := UiScreen.view(self)
	var down := maxf(view.y * DROP, CLEAR)
	if not Settings.touch_enabled():
		HudLayout.place(self, Control.PRESET_CENTER, Vector2(0.0, down))
	elif view.x > view.y:
		HudLayout.place(self, Control.PRESET_CENTER, Vector2(-view.x * TOUCH_SIDE, down))
	else:
		HudLayout.place(self, Control.PRESET_CENTER, Vector2(0.0, -down))
