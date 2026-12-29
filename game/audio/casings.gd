extends RefCounted
## 내 총이 뱉은 탄피가 언제 바닥에 떨어져 어떤 소리를 내는지 정한다. 트는 일은 player_audio.gd가 한다.
## 연사하는 동안에는 총소리에 묻혀 들리지 않으므로 자리만 차지한다. 그래서 총이 멈춘 뒤에 떨어지는 것만 낸다.
## 노드를 모르는 순수 계산이라 단위 테스트한다(tests/test_casings.gd).

## 총에서 튀어나와 바닥에 닿기까지(초)와 그 흔들림. 1.4 m 높이에서 조금 위로 튀었다 떨어진다.
const FALL := 0.58
const JITTER := 0.06
## 떨어지는 간격(초)과, 한꺼번에 공중에 있는 것으로 칠 수.
const GAP := 0.14
const MOST := 3
## 마지막으로 쏜 뒤 이만큼(초)은 지나야 들린다.
const CLEAR := 0.2
## 총(sound_table.gd의 GEAR)마다 탄피의 높낮이: 큰 탄피일수록 낮다. 없는 총(리볼버와 칼)은 쏠 때 뱉지 않는다.
const PITCH := {"smg": 1.12, "pistol": 1.12, "rifle": 1.0, "lmg": 0.94, "dmr": 0.9,
	"sniper": 0.8, "shotgun": 0.78}
## 바닥의 재질(surface_sound.gd) → sound_table.gd의 CASINGS.
const FLOORS := {
	"concrete": "hard", "metal": "hard", "wood": "wood", "dirt": "soft", "snow": "soft"}

## 공중에 있는 탄피마다 떨어지기까지 남은 시간(초).
var _left: Array[float] = []
var _since := 0.0


## 한 발 쐈다. wait는 탄피가 나오기까지의 시간(초): 펌프와 노리쇠를 손으로 넘기는 총은 넘길 때 나온다.
## fall을 주면 화면에 보이는 탄피가 바닥에 닿는 때이고, 음수면 어림한다.
func fired(wait := 0.0, fall := -1.0) -> void:
	_since = 0.0
	var at := fall if fall >= 0.0 else wait + FALL + randf_range(-JITTER, JITTER)
	if _left.size() == MOST:
		_left.remove_at(0)
	if _left.is_empty() or at - _left[-1] >= GAP:
		_left.append(at)


## 시간을 보낸다. 들리는 탄피가 떨어졌으면 true.
func advance(delta: float) -> bool:
	if _left.is_empty():
		return false
	_since += delta
	for index in _left.size():
		_left[index] -= delta
	if _left[0] > 0.0:
		return false
	_left.remove_at(0)
	return _since >= CLEAR


## 어떤 소리로 낼지: [CASINGS의 열쇠, 높낮이]. 탄피가 없는 총이면 빈 배열.
## 산탄의 탄피는 플라스틱이라 쇳소리가 아니라 나무를 두드리는 것 같은 소리가 난다.
static func sound(gun: String, surface: String) -> Array:
	if not PITCH.has(gun):
		return []
	var kind: String = FLOORS.get(surface, "hard")
	return ["wood" if gun == "shotgun" and kind == "hard" else kind, PITCH[gun]]
