extends RefCounted
## 생존(협동). 사람과 아군 봇(0팀)이 물결처럼 몰려오는 적 봇(1팀)을 막는다.
## Call of Duty: Modern Warfare 3의 서바이벌처럼 물결을 정리하면 잠깐 쉬고 더 센 물결이 온다.
## - 물결마다 나올 적의 수가 늘고(FIRST_WAVE + PER_WAVE씩), 한 번에 싸우는 수는 적 봇 수까지다.
## - 물결이 갈수록 봇이 똑똑해진다(쉬움 -> 보통 -> 어려움 -> 베테랑).
## - RUSH_EVERY번째 물결은 가까이 붙는 총을 들고 빨리 달리고, BOSS_EVERY번째 물결은 저거넛이 이끈다.
## - 쉬는 동안 쓰러진 우리 편이 돌아오고 체력과 수류탄이 채워진다.
## - 사람이 모두 목숨을 다 쓰면 지고, 정한 수의 물결을 막으면 이긴다.
## 점수판의 왼쪽은 막은 물결, 오른쪽은 남은 적이다. 노드와 무관한 계산이라 단위 테스트할 수 있다.

const Attachments := preload("res://game/weapons/attachments.gd")
const DEFAULT_WAVES := 10
const FIRST_WAVE := 5
const PER_WAVE := 3
const FIRST_BREAK := 6.0
const BREAK_TIME := 10.0
## 적이 차례로 들어오는 간격(초).
const ENTRY_GAP := 0.8
const RUSH_EVERY := 3
const BOSS_EVERY := 5
const RUSH_SPEED := 1.2
const BOSS_HEALTH := 650.0
const BOSS_SPEED := 0.72
const PLAYERS := 0
const ENEMIES := 1

## 지금(또는 다음) 물결 번호. 1부터 센다.
var wave := 1
## 막은 물결 수.
var cleared := 0
## 쉬는 시간이면 남은 초, 싸우는 중이면 0.
var break_left := FIRST_BREAK
## 이번 물결에서 아직 들어오지 않은 적.
var waiting := 0
var _boss_waiting := false
var _entry_left := 0.0


static func wave_size(number: int) -> int:
	return FIRST_WAVE + PER_WAVE * (number - 1)


static func is_boss_wave(number: int) -> bool:
	return number % BOSS_EVERY == 0


static func is_rush_wave(number: int) -> bool:
	return number % RUSH_EVERY == 0 and not is_boss_wave(number)


static func difficulty_for(number: int) -> String:
	if number <= 2:
		return "easy"
	if number <= 5:
		return "normal"
	return "hard" if number <= 8 else "veteran"


func fighting() -> bool:
	return break_left <= 0.0


## 판을 시작할 때: 적은 모두 대기실로(죽은 상태로) 보낸다.
func begin(peers: Dictionary) -> void:
	wave = 1
	cleared = 0
	break_left = FIRST_BREAK
	waiting = 0
	for id: int in peers:
		if int(peers[id]["team"]) == ENEMIES:
			peers[id]["player"].alive = false
			peers[id]["respawn"] = 0.0


## 한 틱. 쉬는 시간이 끝나면 물결을 시작하고, 적이 모두 쓰러지면 물결을 끝낸다.
## 물결을 막아 낸 순간이면 true.
func tick(peers: Dictionary, delta: float) -> bool:
	if break_left > 0.0:
		break_left -= delta
		if break_left <= 0.0:
			break_left = 0.0
			waiting = wave_size(wave)
			_boss_waiting = is_boss_wave(wave)
			_entry_left = 0.0
		return false
	_entry_left = maxf(_entry_left - delta, 0.0)
	if remaining(peers) > 0:
		return false
	cleared = wave
	wave += 1
	break_left = BREAK_TIME
	return true


## 남은 적(들어올 적과 살아 있는 적).
func remaining(peers: Dictionary) -> int:
	var standing := 0
	for id: int in peers:
		if int(peers[id]["team"]) == ENEMIES and peers[id]["player"].alive:
			standing += 1
	return standing + waiting


## 적 봇이 지금 들어와도 되는지. 되면 이번 물결의 몫을 하나 쓰고, 능력치를 정해 준다.
func admit(entry: Dictionary, index: int) -> bool:
	if not fighting() or waiting <= 0 or _entry_left > 0.0:
		return false
	waiting -= 1
	_entry_left = ENTRY_GAP
	_arm(entry, index)
	return true


## 물결에 맞춰 적을 무장시킨다: 첫 자리는 보스 물결의 저거넛, 돌격 물결은 짧은 총과 빠른 발.
func _arm(entry: Dictionary, index: int) -> void:
	var player = entry["player"]
	entry["boss"] = _boss_waiting
	entry["max_health"] = 0.0
	entry["primary"] = entry.get("wanted", entry["primary"])
	player.speed_scale = float(entry.get("base_speed", 1.0))
	if entry["bot"] != null:
		entry["bot"].set_difficulty(difficulty_for(wave))
	if _boss_waiting:
		_boss_waiting = false
		entry["max_health"] = BOSS_HEALTH + 100.0 * (float(wave) / BOSS_EVERY - 1.0)
		entry["primary"] = Attachments.pack(0, Attachments.build_code(0, 2, 1))
		player.speed_scale *= BOSS_SPEED
	elif is_rush_wave(wave):
		entry["primary"] = 1 if index % 2 == 0 else 2
		player.speed_scale *= RUSH_SPEED


## 클라이언트에 보낼 상태: [물결, 쉬는 시간(초), 남은 적, 보스 물결인지, 돌격 물결인지].
func status(peers: Dictionary) -> Array:
	return [
		wave, snappedf(break_left, 0.1), remaining(peers), is_boss_wave(wave), is_rush_wave(wave),
	]
