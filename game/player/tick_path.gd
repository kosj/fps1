extends RefCounted
## 물리 틱(60 Hz)마다만 움직이는 몸을 화면 프레임마다 부드럽게 따라가는 계산. 봇 경기의 병사(remote_avatar.gd)와
## 내 카메라(player.gd)가 쓴다.
## 120 Hz나 144 Hz 화면에서는 틱 사이의 프레임에 몸이 멈춰 있다. 프레임마다 잰 빠르기는 0과 두 배 사이를 오가,
## 떨어지는 동안 착지음이 거듭 나고 걷는 발소리가 달리는 소리로 났다. 여기서는 틱 단위로만 빠르기를 잰다.

## 한 틱에 이보다 멀리(m) 가면 걸은 것이 아니라 옮겨진 것(리스폰)이다.
const JUMP := 1.5
## 이보다 느린 화면(초)은 틱마다 한 번쯤 그리므로 틱 사이를 메우지 않는다(메우면 한 틱 늦게 보이기만 한다).
const SLOW_FRAME := 1.0 / 75.0

## 한 틱 동안 간 빠르기(m/s).
var velocity := Vector3.ZERO

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _started := false


## 틱이 끝난 자리를 적는다.
func step(at: Vector3, ticks_per_second: float) -> void:
	var moved := at - _to
	if not _started or moved.length() > JUMP:
		restart(at)
		return
	_from = _to
	_to = at
	velocity = moved * ticks_per_second


func restart(at: Vector3) -> void:
	_from = at
	_to = at
	velocity = Vector3.ZERO
	_started = true


## 몸이 걷지 않고 옮겨졌다(예측 보정). 지나온 길도 함께 옮긴다.
func shift(by: Vector3) -> void:
	_from += by
	_to += by


## 이번 프레임이 마지막 틱에서 다음 틱까지의 어디쯤인지(0~1).
static func fraction(delta: float) -> float:
	return 1.0 if delta > SLOW_FRAME else Engine.get_physics_interpolation_fraction()


## 지금 보일 자리. part는 fraction이 돌려준 값.
func shown(part: float) -> Vector3:
	return _from.lerp(_to, clampf(part, 0.0, 1.0))
