extends RefCounted
## 감쇠 스프링. 뷰모델 반동과 흔들림처럼 목표값으로 부드럽게 돌아가는 움직임에 쓴다.
## 밀어 넣는 방법이 둘이다: add_impulse는 속도를 주어 천천히 부풀고(시선을 따라 늘어지는 총), shove는 정한 시간 안에
## 그 거리만큼 곧장 밀어낸 뒤 놓는다(반동: 두 프레임 안에 튀고, 놓인 자리에서 돌아온다).

const MAX_STEP := 1.0 / 120.0

var value := Vector3.ZERO
var velocity := Vector3.ZERO
var stiffness := 120.0
var damping := 18.0

## 밀어내는 중인 빠르기(1초에)와 남은 시간(초).
var _shove := Vector3.ZERO
var _shove_left := 0.0


func _init(p_stiffness: float = 120.0, p_damping: float = 18.0) -> void:
	stiffness = p_stiffness
	damping = p_damping


## 1초에 몇 번 흔들리는지(Hz)와 감쇠비(1보다 작으면 제자리를 지나쳤다 돌아온다)로 정한다.
func tune(frequency: float, ratio: float) -> void:
	var pace := TAU * frequency
	stiffness = pace * pace
	damping = 2.0 * ratio * pace


func add_impulse(impulse: Vector3) -> void:
	velocity += impulse


## seconds 동안 by만큼 밀어낸다. 앞에서 밀던 것이 남았으면 합친다.
func shove(by: Vector3, seconds: float) -> void:
	seconds = maxf(seconds, 0.001)
	_shove = (_shove * _shove_left + by) / seconds
	_shove_left = seconds


func reset() -> void:
	value = Vector3.ZERO
	velocity = Vector3.ZERO
	_shove_left = 0.0


## 프레임 시간이 길어도 발산하지 않도록 작은 단계로 나눠 적분한다.
func update(target: Vector3, delta: float) -> Vector3:
	var remaining := minf(delta, 0.25)
	while remaining > 0.0:
		var step := minf(remaining, MAX_STEP)
		if _shove_left > 0.0:
			step = minf(step, _shove_left)
			value += _shove * step
			_shove_left -= step
		var accel := (target - value) * stiffness - velocity * damping
		velocity += accel * step
		value += velocity * step
		remaining -= step
	return value
