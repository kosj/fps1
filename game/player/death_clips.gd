extends RefCounted
## 쓰러지는 동작을 고른다. 동작은 병사 모델에 들어 있는 모션 캡처(tools/asset_pipeline/merge_character.py의
## FALLS)이고, 몸이 밀려 나아가는 거리와 땅에 부딪혀 멎는 흔들림까지 담겨 있다.
## 맞은 쪽 반대로 쓰러지는 동작을 고르고, 남은 각도만큼 몸을 돌린다(fallen_body.gd).
## 방향은 아바타 기준이다(+X 오른쪽, -Z 앞).

## 동작마다 몸이 나아가는 쪽. 모델에서 잰 값과 맞는지는 test_soldier.gd가 확인한다.
const WAYS := {
	"back": Vector3(-0.28, 0.0, 0.96), "front": Vector3(0.24, 0.0, -0.97),
	"left": Vector3(-0.99, 0.0, 0.16), "right": Vector3(0.97, 0.0, 0.25),
	"head": Vector3(-0.04, 0.0, 1.0), "run": Vector3(-0.01, 0.0, -1.0),
	"low": Vector3(-0.41, 0.0, 0.91), "crumple": Vector3(0.33, 0.0, -0.94),
}
const LIBRARY := "fall_"
## 이보다 빨리 앞으로 달리다(m/s) 맞으면 달리던 기세로 고꾸라진다.
const RUNNING := 4.6
## 총이 오른손에 남아 있는 시간(초). 머리를 맞으면 바로 놓친다.
const GRIP := {"head": 0.10, "back": 0.30, "run": 0.34}
const USUAL_GRIP := 0.24


## push는 밀리는 쪽, velocity는 맞을 때의 속도(m/s). 둘 다 아바타 기준.
static func choose(push: Vector3, headshot: bool, low: bool, velocity: Vector3) -> String:
	var side := absf(push.x) > absf(push.z) * 1.2
	if low:
		var back: Vector3 = WAYS["low"]
		return "low" if back.dot(push) > (WAYS["crumple"] as Vector3).dot(push) else "crumple"
	if side:
		return "right" if push.x > 0.0 else "left"
	if velocity.z < -RUNNING and (push.z < 0.4 or not headshot):
		return "run"
	if push.z < 0.0:
		return "front"
	return "head" if headshot else "back"


## 고른 동작이 push 쪽으로 쓰러지게 몸을 돌릴 각도(라디안, 위에서 보아 왼쪽이 +). 너무 크게는 돌리지 않는다.
static func turn_to(clip: String, push: Vector3, limit: float) -> float:
	var way: Vector3 = WAYS[clip]
	if clip == "run":
		# 달리던 기세가 밀리는 쪽보다 세다.
		return 0.0
	return clampf(way.signed_angle_to(push, Vector3.UP), -limit, limit)


static func grip_time(clip: String) -> float:
	return GRIP.get(clip, USUAL_GRIP)
