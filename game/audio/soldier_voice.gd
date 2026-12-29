extends RefCounted
## 싸우는 사람들의 목소리: 맞으면 신음하고, 쓰러지면 비명을 지르고, 우리 편은 장전과 수류탄과 적을 잡은 것을 짧게
## 외친다. 여기서는 누가 어떤 목소리로 언제 입을 여는지만 정한다. 트는 일은 remote_audio.gd와 player_audio.gd가,
## 파일과 크기는 sound_table.gd의 LINES와 WORLD(cry, call)가 맡는다.
## 여럿이 싸울 때 말이 쏟아지지 않게 사람마다, 말마다, 모두 합쳐서 간격을 둔다. 신음은 발소리처럼 맞은 자리를
## 알려 주므로 외치는 말보다 자주 나지만 짧다.
## 노드를 모르는 순수 계산이라 단위 테스트한다(tests/test_soldier_voice.gd).

const Table := preload("res://game/audio/sound_table.gd")
## 누구나 내는 소리. 나머지는 말이다.
const CRIES := ["hurt", "death"]
## 입을 열 확률. 늘 똑같이 하면 기계처럼 들린다.
const CHANCE := {"hurt": 0.7, "death": 0.8, "reload": 0.55, "grenade": 0.9, "down": 0.5}
## 한 사람의 신음 사이, 여러 사람의 신음 사이, 비명 사이의 간격(초). 비명은 신음의 간격을 따지지 않는다.
const HURT_GAP := 1.5
const CROWD_GAP := 0.5
const DEATH_GAP := 0.2
## 말 사이의 간격(초): 모두 합쳐서, 같은 말끼리, 한 사람이.
const CALL_GAP := 2.5
const SAME_GAP := 7.0
const PERSON_GAP := 9.0
## 이름마다 목소리의 높낮이를 이만큼(비율)까지 바꿔, 목소리 셋으로도 여러 사람이 있는 것처럼 들리게 한다.
const PITCH := 0.06

var _hurt := -INF
var _died := -INF
var _called := -INF
## 말 → 마지막으로 한 때(초), 사람 → [마지막 신음, 마지막 말].
var _lines := {}
var _people := {}


## who(사람의 번호)가 now(초)에 line을 해도 되는지. 되면 한 것으로 적는다. roll은 0~1의 주사위.
func allows(who: int, line: String, now: float, roll := 0.0) -> bool:
	if roll >= float(CHANCE[line]):
		return false
	var own: Array = _people.get(who, [-INF, -INF])
	if line == "death":
		if now - _died < DEATH_GAP:
			return false
		_died = now
	elif line == "hurt":
		if now - _hurt < CROWD_GAP or now - float(own[0]) < HURT_GAP:
			return false
		_hurt = now
		own[0] = now
	else:
		if now - _called < CALL_GAP or now - float(_lines.get(line, -INF)) < SAME_GAP \
				or now - float(own[1]) < PERSON_GAP:
			return false
		_called = now
		_lines[line] = now
		own[1] = now
	if _people.size() > 64:
		_people.clear()
	_people[who] = own
	return true


## 이름으로 정한 [목소리(Table.VOICES의 차례), 높낮이]. 같은 사람은 판이 바뀌어도 같은 목소리다.
## String.hash()를 3으로 나눈 나머지는 마지막 글자만 따라가 한 목소리로 몰리므로 쓰지 않는다.
static func of(person: String) -> Array:
	var bytes := person.md5_buffer()
	return [bytes[0] % Table.VOICES.size(), 1.0 + PITCH * (bytes[1] / 127.5 - 1.0)]
