extends RefCounted
## 팀 신호 단추 하나(키보드 E, 패드 아래 방향, 터치의 확성기)를 핑과 네 가지 말로 나눈다. 화면 없이 테스트할 수 있는
## 순수 상태다.
## - 짧게 눌렀다 떼면 핑. HOLD초 넘게 누르고 있으면 말 네 가지의 바퀴(hud/call_wheel.gd)가 열린다.
## - 바퀴가 열려 있는 동안 마우스나 오른쪽 스틱은 시선 대신 바퀴를 가리킨다. 떼면 가리킨 말을 보내고, 가운데면
##   아무것도 보내지 않는다.
## - 터치는 단추에서 그대로 밀면 기다리지 않고 바퀴가 열린다.

## 고른 것: team_calls.gd의 PING(0)이나 말의 차례(1~4: 위, 오른쪽, 아래, 왼쪽).
signal chosen(what: int)

const PING := 0
const HOLD := 0.22
## 이만큼(px) 움직여야 한쪽을 고른 것이고, 가리킨 자리는 이보다 멀리 가지 않는다(되돌리기 쉽게).
const PICK := 16.0
const REACH := 44.0
## 터치 단추에서 이만큼 밀면 바퀴가 바로 열린다. 누르다 조금 미끄러진 것은 핑이다.
const FLICK := 26.0
## 스틱을 이만큼 밀어야 고른 것이다.
const STICK := 0.5

## 지금 팀 신호를 쓸 수 있는지(개인전, 사격장, 메뉴에서는 꺼 둔다). team_radio.gd가 정한다.
var enabled := false:
	set(value):
		enabled = value
		if not value:
			cancel()

var _down := false
var _open := false
var _held := 0.0
var _at := Vector2.ZERO


func press() -> void:
	if enabled:
		cancel()
		_down = true


func release() -> void:
	if not _down:
		return
	var what := pick() if _open else PING
	var nothing := _open and what == PING
	cancel()
	if not nothing:
		chosen.emit(what)


## 보내지 않고 그만둔다(일시 정지, 판이 끝남).
func cancel() -> void:
	_down = false
	_open = false
	_held = 0.0
	_at = Vector2.ZERO


## 매 프레임. 오래 누르고 있으면 바퀴를 연다.
func tick(delta: float) -> void:
	if _down and not _open:
		_held += delta
		_open = _held >= HOLD


func is_open() -> bool:
	return _open


## 마우스가 움직였다. 바퀴가 받았으면 true(시선은 돌지 않는다).
func steer(relative: Vector2) -> bool:
	if _open:
		_at = (_at + relative).limit_length(REACH)
	return _open


## 터치 단추에서 손가락을 밀었다.
func drag(relative: Vector2) -> void:
	if not _down:
		return
	_at = (_at + relative).limit_length(REACH)
	_open = _open or _at.length() >= FLICK


## 오른쪽 스틱. 바퀴가 받았으면 true. 놓으면 고른 것을 그대로 둔다(엄지를 떼고 단추를 떼어도 된다).
func point(stick: Vector2) -> bool:
	if _open and stick.length() >= STICK:
		_at = stick.normalized() * REACH
	return _open


## 가리킨 말의 차례(1~4). 가운데면 0.
func pick() -> int:
	if _at.length() < PICK:
		return PING
	if absf(_at.y) >= absf(_at.x):
		return 1 if _at.y < 0.0 else 3
	return 2 if _at.x > 0.0 else 4
