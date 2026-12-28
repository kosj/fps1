extends "res://game/ui/loading_screen.gd"
## 서버에 접속하는 동안 덮는 화면(game/net/connector.gd가 띄운다): 무엇을 기다리는지, 지난 시간, BACK 단추.
## 접속이 길어지면 마우스를 풀어 BACK을 누를 수 있게 하고, 접속되면 다시 잡는다.

signal cancelled

## 이 시간(초)이 지나도 접속되지 않으면 서버가 쉬다가 깨어나는 중으로 본다.
const SLOW := 6.0
## 쉬던 서버가 깨어나는 데 걸리는 보통 시간(초).
const WAKE := 60.0
const RELEASE := 2.0

var _released := false


func _ready() -> void:
	setup("harbor", "Online")
	layer = 30
	_title.text = "JOINING THE SERVER"
	if not UiScreen.is_short(UiScreen.view(self)):
		_title.add_theme_font_size_override("font_size",
			40 if UiScreen.is_narrow(UiScreen.view(self)) else 64)
	_tip.text = ""
	var back := MenuKit.icon_button("BACK", "chevron-left")
	var inset := UiScreen.insets(self)
	back.position = Vector2(maxf(inset.x, 16.0) + 4.0, maxf(inset.y, 12.0) + 4.0)
	back.pressed.connect(cancelled.emit)
	MenuKit.first_focus(back)
	_root.add_child(back)


## 기다린 시간(초)에 맞춰 글과 막대를 고친다.
func show_wait(seconds: float) -> void:
	if seconds > RELEASE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_released = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if seconds <= SLOW:
		_tip.text = "Connecting"
		return
	_title.text = "WAKING THE SERVER"
	_tip.text = "The server rests when nobody plays. It is usually ready within a minute (%d s)." \
		% int(seconds)
	# 언제 끝날지는 알 수 없으므로 끝까지 차지 않고 점점 느려진다.
	progress = 1.0 - exp(-seconds / (WAKE * 0.5))


## 접속됐다. 풀어 준 마우스를 다시 잡는다.
func done() -> void:
	visible = false
	if _released:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
