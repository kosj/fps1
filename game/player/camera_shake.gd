extends RefCounted
## 화면 흔들림. 폭발과 피격이 충격(trauma, 0~1)을 쌓고, 흔들림 크기는 충격의 제곱이라
## 작은 충격은 거의 안 보이고 큰 충격만 세게 흔든다. 조준(쏘는 방향)은 건드리지 않고 카메라만 흔든다.
## 총에 맞으면 흔들림 대신 맞은 쪽에서 밀려나듯 한 번 툭 꺾였다가 돌아온다(punch): 한 발마다 느껴지되
## 떨리지 않아 계속 겨눌 수 있다.

## 충격이 가득일 때 흔들리는 각도(도): 상하, 좌우, 기울기.
const MAX_ANGLES := Vector3(1.5, 1.2, 2.2)
## 충격이 1초에 줄어드는 양.
const DECAY := 1.9
## 폭발이 이 거리(m) 안이면 화면이 흔들린다.
const BLAST_RANGE := 15.0
## 적의 탄이 귓가를 스칠 때의 충격(가장 가까울 때).
const PASS_TRAUMA := 0.12
## 맞았을 때 꺾이는 각도(도): 권총 한 발쯤의 약한 피해와 60 이상의 큰 피해.
const PUNCH_SMALL := 0.4
const PUNCH_BIG := 0.65
const PUNCH_FULL := 60.0
## 꺾이고 돌아오는 빠르기(1/초). 꺾이는 데 0.05초, 돌아오는 데 0.3초쯤 걸린다.
const PUNCH_RISE := 40.0
const PUNCH_FALL := 9.0
## 여러 발이 겹쳐도 이보다(도) 더 꺾이지 않는다.
const PUNCH_LIMIT := 1.0
## 목표를 따라가는 사이에 풀리는 몫. 위의 두 빠르기에서 목표를 이만큼 키워야 정점이 정한 각도가 된다.
const PUNCH_GAIN := 1.5
## 떨리는 빠르기(라디안/초). 축마다 달라야 같은 무늬가 되풀이되지 않는다.
const SPEEDS := Vector3(47.0, 39.0, 31.0)

var trauma := 0.0

var _time := 0.0
## 꺾여 갈 각도와 지금 꺾인 각도(도): 상하, 좌우, 기울기.
var _punch_goal := Vector3.ZERO
var _punch := Vector3.ZERO


func add(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## 폭발까지의 거리(m)에 따른 충격. 발밑이면 가득, BLAST_RANGE 밖이면 0.
static func blast_trauma(distance: float) -> float:
	return clampf(1.0 - distance / BLAST_RANGE, 0.0, 1.0)


## 총에 맞았다. away는 화면에서 본, 탄이 날아가는 쪽(x: 오른쪽이 +, y: 앞쪽이 +. 길이 1), lost는 잃은 체력.
## 앞에서 맞으면 고개가 들리고, 뒤에서 맞으면 숙이고, 옆에서 맞으면 반대쪽으로 돌며 기운다.
func punch(away: Vector2, lost: float) -> void:
	var degrees := lerpf(PUNCH_SMALL, PUNCH_BIG, clampf((lost - 20.0) / PUNCH_FULL, 0.0, 1.0))
	var side := clampf(away.x, -1.0, 1.0)
	var back := clampf(-away.y, -1.0, 1.0)
	var turn := Vector3(0.35 + 0.65 * back, -0.8 * side, -0.9 * side).normalized()
	_punch_goal = (_punch_goal + turn * degrees * PUNCH_GAIN).limit_length(PUNCH_LIMIT * PUNCH_GAIN)


## 한 프레임 진행하고 카메라에 더할 회전(라디안)을 돌려준다.
func update(delta: float) -> Vector3:
	var turn := _follow_punch(delta)
	if trauma <= 0.0:
		return turn
	_time += delta
	trauma = maxf(trauma - DECAY * delta, 0.0)
	var wave := Vector3(
		sin(_time * SPEEDS.x) + 0.5 * sin(_time * SPEEDS.x * 1.7 + 1.0),
		sin(_time * SPEEDS.y + 2.0) + 0.5 * sin(_time * SPEEDS.y * 1.6),
		sin(_time * SPEEDS.z + 4.0) + 0.5 * sin(_time * SPEEDS.z * 1.9 + 3.0)
	) / 1.5
	var size := MAX_ANGLES * trauma * trauma
	return turn + Vector3(deg_to_rad(size.x), deg_to_rad(size.y), deg_to_rad(size.z)) * wave


func _follow_punch(delta: float) -> Vector3:
	if _punch_goal == Vector3.ZERO and _punch == Vector3.ZERO:
		return Vector3.ZERO
	_punch = _punch.lerp(_punch_goal, 1.0 - exp(-PUNCH_RISE * delta))
	_punch_goal *= exp(-PUNCH_FALL * delta)
	if _punch_goal.length() < 0.004 and _punch.length() < 0.004:
		_punch_goal = Vector3.ZERO
		_punch = Vector3.ZERO
	return Vector3(deg_to_rad(_punch.x), deg_to_rad(_punch.y), deg_to_rad(_punch.z))
