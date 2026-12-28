extends RefCounted
## 지금 얼마나 시끄러운지를 어림한다. 소리를 트는 쪽(내 총은 player_audio.gd, 남의 총과 폭발은 world_sound.gd)이
## 귀에 들리는 크기를 hear()로 알리면, 아나운서가 그만큼만 게임 소리를 낮추고 제 목소리를 키운다. 혼자 쏘는
## 동안에는 조금, 셋이 쏘고 폭발까지 겹치면 많이. 줄이기 전의 크기로 재므로 줄인 뒤에도 값이 흔들리지 않는다.
## 노드를 모르는 순수 계산이라 단위 테스트한다(tests/test_din.gd).

## 기억하는 소리 수. 모자라면 가장 먼저 잊힐 것부터 바꾼다.
const SLOTS := 24
## 소리 하나를 이만큼(초) 그대로 치고, 그 뒤로는 초마다 FALL dB씩 잊는다.
const HOLD := 0.3
const BLAST_HOLD := 0.9
const FALL := 40.0
const SILENCE := -60.0
## 내가 혼자 연사할 때의 크기와 그때 줄일 양, 거기서 1 dB 시끄러워질 때마다 더 줄일 양.
## 말소리가 300~4000 Hz에서 5~7 dB 앞서도록 잰 값이다(tools/audio/check_levels.py의 under_voice, under_own).
const BURST := -2.2
const BURST_DUCK := 3.0
const SLOPE := 0.7
const LEAST := 1.5
const MOST := 10.0
## 아나운서의 음량: 조용할 때 CALM_DB, 싸움이 BURST보다 LOUDER dB 시끄러우면 FIGHT_DB.
const CALM_DB := -3.0
const FIGHT_DB := -1.0
const LOUDER := 9.0

var _loud := PackedFloat32Array()
var _until := PackedFloat32Array()


func _init() -> void:
	_loud.resize(SLOTS)
	_until.resize(SLOTS)
	_until.fill(-100.0)


## now(초)에 db로 들린 소리 하나.
func hear(db: float, now: float, hold := HOLD) -> void:
	var place := 0
	for index in range(1, SLOTS):
		if _until[index] < _until[place]:
			place = index
	_loud[place] = db
	_until[place] = now + hold


## 지금 겹쳐 들리는 소리의 크기(dB). 아무것도 없으면 SILENCE.
func level(now: float) -> float:
	var power := 0.0
	for index in SLOTS:
		var late := now - _until[index]
		if late < 1.5:
			power += pow(10.0, (_loud[index] - FALL * maxf(late, 0.0)) / 10.0)
	return SILENCE if power <= 0.0 else maxf(10.0 * log(power) / log(10.0), SILENCE)


## 말하는 동안 내 총을 줄일 양(dB).
static func duck(loud: float) -> float:
	return clampf(BURST_DUCK + (loud - BURST) * SLOPE, LEAST, MOST)


## 아나운서의 음량(dB).
static func voice_db(loud: float) -> float:
	return lerpf(CALM_DB, FIGHT_DB, clampf((loud - BURST) / LOUDER, 0.0, 1.0))
