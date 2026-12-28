extends RefCounted
## 수류탄 던지기 동작의 시간표. 버튼을 누르면 WIND초 동안 팔을 뒤로 젖히고, 버튼을 놓으면
## SWING초 뒤에 손을 놓는다. 짧게 누르면 예전처럼 누른 뒤 RELEASE초에 나간다.
## 젖힌 채로 누르고 있으면 세열 수류탄은 신관이 타서(cooked) 그만큼 빨리 터지고, FUSE초를 다 쓰면
## 손에서 터진다. 나머지(점착 폭탄, 섬광탄, 연막탄)는 들고만 있고 신관은 타지 않는다.
## 플레이어 틱에서 같은 순서로 돌기 때문에 서버와 클라이언트의 예측이 같은 틱에 손을 놓는다
## (놓는 순간의 시선 방향으로 날아간다).

enum Phase { IDLE, WIND_UP, HOLD, SWING_OUT, RECOVERING }

## 팔을 젖히는 시간과 앞으로 휘둘러 놓기까지의 시간.
const WIND := 0.22
const SWING := 0.08
const RELEASE := WIND + SWING
## 손을 놓은 뒤 팔을 거두기까지(총을 쓸 수 없다).
const RECOVER := 0.32
## 세열 수류탄의 신관(초). 놓은 뒤 남은 시간은 FUSE - cooked.
const FUSE := 3.2
## 틱 간격을 여러 번 더할 때 생기는 소수점 오차.
const EPSILON := 0.0001

## 지금 던지는 것(game/match/field_kit.gd의 이름).
var kind := ""
## 신관이 손에서 탄 시간(초).
var cooked := 0.0

var _phase := Phase.IDLE
var _left := 0.0


func busy() -> bool:
	return _phase != Phase.IDLE


## 팔을 젖힌 채 들고 있는지(화면의 팔을 그 자세로 세워 둔다).
func holding() -> bool:
	return _phase == Phase.HOLD


## 새로 던지기 시작한다. 이미 던지는 중이면 false.
func start(new_kind: String) -> bool:
	if busy():
		return false
	kind = new_kind
	cooked = 0.0
	_phase = Phase.WIND_UP
	_left = WIND
	return true


## 한 틱 진행한다. held는 던지기 버튼을 아직 누르고 있는지.
## 이번 틱에 손을 놓았으면(또는 손에서 터졌으면) 종류를, 아니면 빈 글자를 돌려준다.
func tick(delta: float, held := false) -> String:
	match _phase:
		Phase.IDLE:
			return ""
		Phase.HOLD:
			if kind == "frag":
				cooked = minf(cooked + delta, FUSE)
			if cooked >= FUSE - EPSILON:
				return _let_go()
			if held:
				return ""
			_phase = Phase.SWING_OUT
			_left = SWING
	_left -= delta
	if _left > EPSILON:
		return ""
	match _phase:
		Phase.WIND_UP:
			_phase = Phase.HOLD if held else Phase.SWING_OUT
			_left += SWING
		Phase.SWING_OUT:
			return _let_go()
		Phase.RECOVERING:
			_phase = Phase.IDLE
	return ""


## 죽으면 던지던 수류탄은 사라진다.
func cancel() -> void:
	_phase = Phase.IDLE
	_left = 0.0
	cooked = 0.0


func _let_go() -> String:
	_phase = Phase.RECOVERING
	_left = RECOVER
	return kind
