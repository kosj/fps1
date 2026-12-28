extends RefCounted
## 화면 흔들림. 폭발과 피격이 충격(trauma, 0~1)을 쌓고, 흔들림 크기는 충격의 제곱이라
## 작은 충격은 거의 안 보이고 큰 충격만 세게 흔든다. 조준(쏘는 방향)은 건드리지 않고 카메라만 흔든다.

## 충격이 가득일 때 흔들리는 각도(도): 상하, 좌우, 기울기.
const MAX_ANGLES := Vector3(1.5, 1.2, 2.2)
## 충격이 1초에 줄어드는 양.
const DECAY := 1.9
## 폭발이 이 거리(m) 안이면 화면이 흔들린다.
const BLAST_RANGE := 15.0
## 적의 탄이 귓가를 스칠 때의 충격(가장 가까울 때).
const PASS_TRAUMA := 0.12
## 떨리는 빠르기(라디안/초). 축마다 달라야 같은 무늬가 되풀이되지 않는다.
const SPEEDS := Vector3(47.0, 39.0, 31.0)

var trauma := 0.0

var _time := 0.0


func add(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


## 폭발까지의 거리(m)에 따른 충격. 발밑이면 가득, BLAST_RANGE 밖이면 0.
static func blast_trauma(distance: float) -> float:
	return clampf(1.0 - distance / BLAST_RANGE, 0.0, 1.0)


## 총에 맞아 잃은 체력에 따른 충격.
static func hurt_trauma(lost: float) -> float:
	return clampf(lost / 160.0, 0.08, 0.45)


## 한 프레임 진행하고 카메라에 더할 회전(라디안)을 돌려준다.
func update(delta: float) -> Vector3:
	if trauma <= 0.0:
		return Vector3.ZERO
	_time += delta
	trauma = maxf(trauma - DECAY * delta, 0.0)
	var wave := Vector3(
		sin(_time * SPEEDS.x) + 0.5 * sin(_time * SPEEDS.x * 1.7 + 1.0),
		sin(_time * SPEEDS.y + 2.0) + 0.5 * sin(_time * SPEEDS.y * 1.6),
		sin(_time * SPEEDS.z + 4.0) + 0.5 * sin(_time * SPEEDS.z * 1.9 + 3.0)
	) / 1.5
	var size := MAX_ANGLES * trauma * trauma
	return Vector3(deg_to_rad(size.x), deg_to_rad(size.y), deg_to_rad(size.z)) * wave
