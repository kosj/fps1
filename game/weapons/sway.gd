extends RefCounted
## 숨 때문에 흔들리는 조준점(저격총, weapon_data.gd의 sway_deg). 반동처럼 화면 주인의 시점에만 더한다:
## 탄은 늘 보이는 십자선으로 나가고, 서버는 그 시점으로 받은 입력을 판정한다.
## 달리기 단추를 누르고 있으면 숨을 참아 거의 멈춘다. BREATH초를 다 쓰면 숨이 차서, 다시 고를 때까지 더 흔들린다.

## 숨을 참을 수 있는 시간과, 바닥난 숨이 다시 차는 시간(초).
const BREATH := 3.5
const REFILL := 2.5
## 숨을 참을 때와 숨이 찰 때의 흔들림(보통을 1로).
const HELD := 0.12
const WINDED := 1.6
## 앉았을 때와 걸을 때 곱하는 값.
const LOW := 0.6
const WALKING := 1.7
## 흔들리는 정도가 바뀌는 빠르기(초당).
const EASE := 5.0

## 지금 시점에 더해져 있는 어긋남(도).
var offset := Vector2.ZERO
## 남은 숨(0~1)과, 숨이 찼는지.
var breath := 1.0
var winded := false

var _time := 0.0
var _strength := 0.0


## 한 프레임 진행하고 시점에 더할 변화량(도)을 돌려준다. width는 지금 자세의 흔들림 폭(도, 0이면 가라앉는다).
func update(delta: float, width: float, holding: bool) -> Vector2:
	var held := holding and width > 0.0 and not winded
	if held:
		breath = maxf(breath - delta / BREATH, 0.0)
		winded = breath <= 0.0
	else:
		breath = minf(breath + delta / REFILL, 1.0)
		winded = winded and breath < 1.0
	_time += delta
	var wanted := width * (HELD if held else (WINDED if winded else 1.0))
	_strength = lerpf(_strength, wanted, 1.0 - exp(-EASE * delta))
	var before := offset
	offset = _path(_time) * _strength
	return offset - before


## 숨쉬는 모양: 누운 8자에 느린 흐름을 더해 되풀이가 눈에 띄지 않는다. 길이는 대체로 1 안쪽이다.
static func _path(time: float) -> Vector2:
	return Vector2(
		sin(time * 1.15) * 0.62 + sin(time * 0.47 + 1.3) * 0.38,
		sin(time * 2.3 + 0.4) * 0.42 + sin(time * 0.71) * 0.4)
