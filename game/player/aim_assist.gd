extends RefCounted
## 터치 조작용 조준 보조. 마우스보다 정밀도가 낮은 엄지 조작을 보완한다.
## - 감속: 조준선이 적 근처에 있으면 시선 이동이 느려져 지나치지 않게 한다.
## - 당김: 적이 조준선 가까이에 있으면 시선이 적 쪽으로 천천히 끌린다. 정확히 맞추면 멈춘다.
## 벽 너머의 적에게는 작동하지 않도록, 보이는 적만 넘겨받는다.
## 세기는 설정(touch_assist)이 정한다: 끔, 약하게(절반), 보통. 끄고 켜는 패드 설정은 input_reader.gd가 본다.

## 이 각도(라디안) 안에 들어온 적에게만 작동한다. 0.105는 약 6도.
const CONE := 0.105
## 이 각도 안이면 이미 조준된 것으로 보고 더 당기지 않는다.
const INNER := 0.012
const MAX_RANGE := 45.0
const SLOWDOWN := 0.5
const PULL_SPEED := 0.9
const STRENGTH := {"off": 0.0, "low": 0.5, "normal": 1.0}
## 자동 발사가 "조준선이 적 위에 있다"고 보는 몸통의 반 너비와 가슴에서 위아래로 잰 높이(m).
const BODY_WIDE := 0.28
const BODY_TALL := 0.45
## 자동 발사가 쏘는 거리(m): 지향 사격과 정조준.
const HIP_REACH := 18.0
const AIM_REACH := 60.0


## [시선 감도 배율, yaw 당김 속도(rad/s), pitch 당김 속도(rad/s)]를 돌려준다.
## targets는 보이는 적들의 가슴 위치, strength는 세기(0이면 돕지 않는다).
static func evaluate(
	eye: Vector3, yaw: float, pitch: float, targets: Array, strength := 1.0
) -> Array:
	var best := CONE
	var best_yaw := 0.0
	var best_pitch := 0.0
	var found := false
	for target: Vector3 in targets:
		var offset := target - eye
		var distance := offset.length()
		if distance > MAX_RANGE or distance < 0.5:
			continue
		var yaw_error := angle_difference(yaw, atan2(-offset.x, -offset.z))
		var pitch_error := atan2(offset.y, Vector2(offset.x, offset.z).length()) - pitch
		var miss := sqrt(yaw_error * yaw_error + pitch_error * pitch_error)
		if miss < best:
			best = miss
			best_yaw = yaw_error
			best_pitch = pitch_error
			found = true
	if not found or strength <= 0.0:
		return [1.0, 0.0, 0.0]
	var closeness := (1.0 - best / CONE) * strength
	var slow := lerpf(1.0, SLOWDOWN, closeness)
	if best <= INNER:
		return [slow, 0.0, 0.0]
	var pull := PULL_SPEED * closeness
	return [slow, clampf(best_yaw * 4.0, -pull, pull), clampf(best_pitch * 4.0, -pull, pull)]


## 조준선이 보이는 적의 몸통 위에 있는지(자동 발사). 당김과 달리 정말로 겹쳐야 참이다.
static func on_body(eye: Vector3, yaw: float, pitch: float, targets: Array, reach: float) -> bool:
	for target: Vector3 in targets:
		var offset := target - eye
		var distance := offset.length()
		if distance > reach or distance < 0.5:
			continue
		var flat := Vector2(offset.x, offset.z).length()
		var yaw_error := angle_difference(yaw, atan2(-offset.x, -offset.z))
		var pitch_error := atan2(offset.y, flat) - pitch
		if absf(tan(yaw_error)) * flat < BODY_WIDE and absf(yaw_error) < 1.0 \
				and absf(tan(pitch_error)) * distance < BODY_TALL and absf(pitch_error) < 1.0:
			return true
	return false
