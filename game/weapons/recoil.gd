extends RefCounted
## 시점 반동. 쏘는 동안에는 킥이 쌓이기만 하고, 쏘기를 멈추면 원래 자리로 돌아온다.
## 그래서 연사는 눌러 줘야 하고, 끊어 쏘기에 뜻이 있다.
## 사용하는 쪽은 프레임마다 offset의 변화량만 시점에 더한다.
## 플레이어가 마우스로 반동을 거슬러 누른 만큼은 돌아올 몫에서 뺀다(absorb).
## 그래야 눌러서 맞춘 조준점이 쏘기를 멈춘 뒤 아래로 꺼지지 않는다.

const FOLLOW_SPEED := 30.0
## 마지막 킥 뒤 이 시간(초)이 지나야 돌아오기 시작한다. 연사 간격보다 길어야 한다.
const HOLD_TIME := 0.12

## 현재 시점 오프셋(도). x: 좌우, y: 상승.
var offset := Vector2.ZERO

var _target := Vector2.ZERO
var _since_kick := INF


func add_kick(kick_deg: Vector2) -> void:
	_target += kick_deg
	_since_kick = 0.0


## 목표 킥을 빠르게 따라가고, 쏘기를 멈추면 목표가 0으로 풀린다. 프레임 속도와 상관없이 같다.
func update(delta: float, recovery: float) -> Vector2:
	var recovering := clampf(_since_kick + delta - HOLD_TIME, 0.0, delta)
	_since_kick += delta
	_target *= exp(-recovery * recovering)
	offset = offset.lerp(_target, 1.0 - exp(-FOLLOW_SPEED * delta))
	return offset


## 플레이어가 시선을 change(도, x: 오른쪽이 +, y: 위가 +)만큼 움직였다.
## 반동을 거스른 몫을 돌아올 양에서 빼고, 뺀 양을 돌려준다.
func absorb(change: Vector2) -> Vector2:
	var used := Vector2.ZERO
	for axis in 2:
		if change[axis] * offset[axis] < 0.0:
			var amount := minf(absf(change[axis]), absf(offset[axis]))
			used[axis] = amount * signf(offset[axis])
	offset -= used
	_target -= used
	return used


func reset() -> void:
	offset = Vector2.ZERO
	_target = Vector2.ZERO
	_since_kick = INF
