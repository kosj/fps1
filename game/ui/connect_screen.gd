extends "res://game/ui/loading_screen.gd"
## 서버에 접속하는 동안 덮는 화면(game/net/connector.gd가 띄운다): 무엇을 기다리는지, 지난 시간, BACK 단추.
## 접속이 길어지면 마우스를 풀어 BACK을 누를 수 있게 하고, 접속되면 다시 잡는다.
## 경기 중에 끊겨 다시 붙는 동안에도 덮는다(show_return).

## 이 시간(초)이 지나도 접속되지 않으면 서버가 쉬다가 깨어나는 중으로 본다.
const SLOW := 6.0
## 쉬던 서버가 깨어나는 데 걸리는 보통 시간(초).
const WAKE := 60.0
const RELEASE := 2.0
## 서버가 끊긴 사람의 자리를 맡아 두는 시간(game/net/seats.gd의 KEEP).
const SEAT := 60.0

var _released := false


func _ready() -> void:
	setup("harbor", "Online")
	layer = 30
	_title.text = "JOINING THE SERVER"
	if not UiScreen.is_short(UiScreen.view(self)):
		_title.add_theme_font_size_override("font_size",
			40 if UiScreen.is_narrow(UiScreen.view(self)) else 64)
	_tip.text = ""
	offer_back()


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


## 경기 중에 끊겼다: 다시 붙어 보는 중이다. restarting이면 서버가 새 버전으로 바뀌는 중이다.
func show_return(seconds: float, restarting: bool) -> void:
	if not visible:
		visible = true
		progress = -1.0
		_title.text = "SERVER RESTARTING" if restarting else "RECONNECTING"
	if seconds > RELEASE and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_released = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if restarting:
		_tip.text = "A new version is going up. You will be back in a moment (%d s)." % int(seconds)
	elif seconds < SEAT:
		_tip.text = "The connection dropped. Your seat and score are kept (%d s)." % int(seconds)
	else:
		_tip.text = "Still trying (%d s). Your XP is saved." % int(seconds)


## 접속됐다. 풀어 준 마우스를 다시 잡는다.
func done() -> void:
	visible = false
	if _released:
		_released = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
