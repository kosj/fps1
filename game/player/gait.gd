extends RefCounted
## 다리의 걸음을 고르는 계산(노드 없음): 움직이는 쪽과 빠르기로 동작 하나, 그 재생 속도, 보폭의 배율, 골반을 돌릴
## 각도를 정한다. 비스듬히 갈 때는 골반을 가는 쪽으로 돌리고 등뼈를 되돌려 가슴은 겨눈 쪽을 본다(body_motion.gd).
## 동작마다 발이 땅을 미는 빠르기를 재어 두었으므로(merge_character.py가 찍는다) 발이 미끄러지지 않는다: 실제
## 빠르기와의 차이를 재생 속도와 보폭이 나눠 맡고, 남는 어긋남은 legs.gd가 발을 땅에 붙여 없앤다.

## 동작마다 발이 땅을 미는 빠르기(m/s, 1.8 m 키).
const SPEEDS := {
	"walk_f": 1.21, "walk_b": 0.88, "walk_l": 1.02, "walk_r": 1.08,
	"run_f": 2.78, "run_b": 2.46, "run_l": 2.22, "run_r": 2.58,
	"low_f": 2.20, "low_b": 1.26, "low_l": 1.85, "low_r": 2.09,
	"sprint": 4.57,
}
## 이보다 느리면(m/s) 서 있는 것이다.
const STILL := 0.45
## 걷기와 달리기의 경계(m/s): 총을 겨눈 사람은 더 빨라도 걷는다. 경계에서 떨지 않게 폭을 둔다.
const JOG := 2.0
const JOG_AIMING := 3.5
const EDGE := 0.3
const SPRINT := 6.1
## 앞으로 치는 각도(라디안): 여기까지는 앞걸음에 골반을 돌리고, 그 너머는 옆걸음이다. 뒤도 같다.
const FRONT := 1.02
const TURN_EDGE := 0.14
## 빠르기의 차이 가운데 재생 속도가 맡는 몫(지수)과 그 한계, 보폭의 한계.
const RATE_SHARE := 0.62
const RATES := Vector2(0.72, 1.5)
const STRIDES := Vector2(0.55, 1.8)

var clip := "idle"
var rate := 1.0
var stride := 1.0
## 골반을 돌릴 각도(라디안, 위에서 보아 왼쪽이 +).
var warp := 0.0

var _was_sprint := false
var _last_side := "f"
var _jogging := false


## local은 아바타 기준 수평 속도(x 오른쪽, y 뒤). 서 있으면 거짓.
func choose(local: Vector2, low: bool, aiming: bool) -> bool:
	var speed := local.length()
	if speed <= STILL:
		clip = "crouch_idle" if low else "idle"
		rate = 1.0
		stride = 1.0
		warp = 0.0
		return false
	# 0이 앞, 오른쪽이 +.
	var angle := atan2(local.x, -local.y)
	var side := _side(angle)
	clip = _tier(speed, low, aiming) + "_" + side
	if clip == "run_f" and not low and speed > SPRINT - (EDGE if _was_sprint else 0.0):
		clip = "sprint"
	_was_sprint = clip == "sprint"
	var straight: float = {"f": 0.0, "b": PI, "l": -PI / 2.0, "r": PI / 2.0}[side]
	warp = -wrapf(angle - straight, -PI, PI)
	var ratio: float = speed / float(SPEEDS[clip])
	rate = clampf(pow(ratio, RATE_SHARE), RATES.x, RATES.y)
	stride = clampf(ratio / rate, STRIDES.x, STRIDES.y)
	return true


## 다리를 풀지 않는 먼 병사의 재생 속도: 보폭을 못 늘리는 만큼 더 빨리 걷는다.
func plain_rate() -> float:
	return clampf(rate * stride, 0.6, 1.9)


func _side(angle: float) -> String:
	var turned := absf(angle)
	var made := "l" if angle < 0.0 else "r"
	if turned < FRONT + (TURN_EDGE if _last_side == "f" else 0.0):
		made = "f"
	elif turned > PI - FRONT - (TURN_EDGE if _last_side == "b" else 0.0):
		made = "b"
	_last_side = made
	return made


func _tier(speed: float, low: bool, aiming: bool) -> String:
	if low:
		_jogging = false
		return "low"
	var edge := JOG_AIMING if aiming else JOG
	_jogging = speed > edge - (EDGE if _jogging else 0.0)
	return "run" if _jogging else "walk"


## 되풀이하는 걸음은 모두 왼발이 가장 앞에 있을 때 시작하고 두 주기가 들어 있다. from 동작의 어디(초)에서
## 갈아타면 같은 발을 딛고 이어지는지.
static func matched(at: float, from_length: float, to_length: float) -> float:
	var cycle := fposmod(at / maxf(from_length, 0.001) * 2.0, 1.0)
	return cycle * 0.5 * to_length
