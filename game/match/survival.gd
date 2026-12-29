extends RefCounted
## 생존(협동). 사람과 아군 봇(0팀)이 물결처럼 몰려오는 적 봇(1팀)을 막는다.
## Call of Duty: Modern Warfare 3의 서바이벌처럼 물결을 정리하면 잠깐 쉬고 더 센 물결이 온다.
## - 물결마다 성격이 다르다(WAVES): 정찰, 돌격, 저격수, 저거넛, 척탄병, 칼잡이, 중화기, 양쪽 공격,
##   그리고 저거넛이 처음과 중간에 하나씩 오는 마지막 물결. 열 물결이 넘으면 셋째부터 되풀이하며 수가 더 는다.
## - 적의 수와 한 번에 서 있는 수는 지키는 사람 수에 맞춘다(적 봇 수를 넘지는 못한다). 앞 물결은 넷씩,
##   끝의 물결은 여섯씩 온다: 처음부터 여덟이 몰려오면 셋이서는 셋째 물결도 넘기지 못했다.
## - 물결이 갈수록 봇이 똑똑해진다(쉬움 -> 보통 -> 어려움 -> 베테랑). 고른 봇 난이도(level)는 이 차례를
##   통째로 밀어, 어려움이면 한 단계 먼저 오고 쉬움이면 열째 물결까지 쉬움이다(SHIFT).
##   쉬움의 적은 체력도 적다(FRAIL).
## - 쉬는 동안 쓰러진 우리 편이 돌아오고 체력과 수류탄이 채워진다.
## - 사람이 모두 목숨을 다 쓰면 지고, 정한 수의 물결을 막거나 시계가 다 될 때까지 버티면 이긴다.
## 점수판의 왼쪽은 막은 물결, 오른쪽은 남은 적이다. 노드와 무관한 계산이라 단위 테스트할 수 있다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Participant := preload("res://game/net/participant.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const DEFAULT_WAVES := 10
const FIRST_BREAK := 6.0
const BREAK_TIME := 10.0
## 적이 차례로 들어오는 간격(초).
const ENTRY_GAP := 1.0
## 물결: [화면 이름, 지키는 사람이 셋일 때의 적 수, 먼저 들어오는 저거넛 수, 번갈아 나오는 병과,
## 지키는 사람이 셋일 때 한 번에 서 있는 적의 수].
const WAVES := [
	["SCOUTS", 5, 0, ["scout"], 4],
	["ASSAULT SQUAD", 7, 0, ["soldier", "soldier", "runner"], 4],
	["RUSH", 8, 0, ["runner"], 4],
	["MARKSMEN", 8, 0, ["marksman", "soldier", "soldier"], 4],
	["JUGGERNAUT", 8, 1, ["soldier", "runner"], 4],
	["GRENADIERS", 10, 0, ["grenadier", "soldier"], 5],
	["BLADES", 14, 0, ["blade"], 7],
	["HEAVY GUNNERS", 11, 0, ["heavy", "marksman", "soldier"], 5],
	["PINCER ATTACK", 15, 0, ["runner", "grenadier", "marksman", "blade"], 6],
	["FINAL ASSAULT", 14, 2, ["heavy", "runner", "grenadier", "blade", "soldier"], 6],
]
## 열 물결이 넘으면 이 물결부터 되풀이하고, 한 바퀴마다 이만큼 더 나온다.
const LOOP_FROM := 3
const PER_LOOP := 8
## 병과: guns는 [무기, 부착물 빌드] 후보(-1이면 원래 로드아웃), speed와 health는 배율,
## throws는 수류탄을 던지는 버릇(없으면 난이도대로), frags는 들고 나오는 수, look은 남에게 보이는 모습.
const KINDS := {
	"scout": {"guns": [[4, 0], [1, 0]], "speed": 1.05, "health": 0.7},
	"soldier": {"guns": [[-1, 0]], "speed": 1.0, "health": 1.0},
	"runner": {"guns": [[1, 0], [2, 0]], "speed": 1.2, "health": 0.8},
	"marksman": {"guns": [[3, 0], [6, 0]], "speed": 1.0, "health": 0.9},
	"grenadier": {"guns": [[1, 0], [0, 0]], "speed": 1.0, "health": 1.0, "throws": 2.5, "frags": 4},
	"blade": {"guns": [[5, 0]], "speed": 1.3, "health": 0.6},
	"heavy": {"guns": [[7, 0], [0, 9]], "speed": 0.85, "health": 2.2,
		"look": Protocol.Look.HEAVY},
	"boss": {"guns": [[7, 0], [0, 15]], "speed": 0.72, "health": 5.5,
		"look": Protocol.Look.BOSS},
}
## 병과의 체력 배율이 곱해지는 값. 규칙의 체력(health)은 지키는 쪽에만 쓴다: 셋이서 여럿을 막는다.
const ENEMY_HEALTH := 100.0
## 쉬움을 고르면 적의 체력에 이만큼을 곱한다.
const FRAIL := 0.65
const PLAYERS := 0
const ENEMIES := 1
const LEVELS := ["easy", "normal", "hard", "veteran"]
const SHIFT := {"easy": -2, "normal": 0, "hard": 1, "veteran": 2}
## 섞기를 고르면 들어오는 차례대로 이렇게 민다.
const MIXED_SHIFT := [0, -1, 1, 0, 2]

## 고른 봇 난이도(custom_rules.gd의 difficulty).
var level := "normal"
## 지금(또는 다음) 물결 번호. 1부터 센다.
var wave := 1
## 막은 물결 수.
var cleared := 0
## 쉬는 시간이면 남은 초, 싸우는 중이면 0.
var break_left := FIRST_BREAK
## 이번 물결에서 아직 들어오지 않은 적.
var waiting := 0
## 이번 물결의 저거넛 수와 들어온 수. 적이 _boss_every만큼 들어올 때마다 하나씩 온다.
var _bosses := 0
var _bosses_in := 0
var _boss_every := 1
var _entered := 0
## 지금 서 있는 적과, 이번 물결에서 한 번에 서 있을 수 있는 수.
var _standing := 0
var _together := 0
var _entry_left := 0.0


## number번째 물결의 [화면 이름, 적 수, 저거넛 수, 병과들].
static func plan(number: int) -> Array:
	if number <= WAVES.size():
		return WAVES[maxi(number, 1) - 1]
	var turn := number - WAVES.size() - 1
	var span := WAVES.size() - LOOP_FROM + 1
	var again: Array = WAVES[LOOP_FROM - 1 + turn % span].duplicate()
	again[1] += PER_LOOP * (1 + floori(float(turn) / span))
	return again


## 물결의 적 수. 지키는 사람이 많으면 더, 혼자면 덜 나온다.
static func wave_size(number: int, defenders := 3) -> int:
	return maxi(roundi(int(plan(number)[1]) * _share(defenders)), 4)


## 한 번에 서 있는 적의 수.
static func together(number: int, defenders := 3) -> int:
	return maxi(roundi(int(plan(number)[4]) * _share(defenders)), 3)


static func _share(defenders: int) -> float:
	return clampf(0.55 + 0.15 * defenders, 0.7, 1.6)


static func is_boss_wave(number: int) -> bool:
	return int(plan(number)[2]) > 0


## number번째 물결의 적 봇 난이도. chosen은 고른 난이도, turn은 몇 번째로 들어온 적인지(섞기에서만 쓴다).
static func difficulty_for(number: int, chosen := "normal", turn := 0) -> String:
	var step := 3
	if number <= 10:
		step = 0 if number <= 5 else (1 if number <= 9 else 2)
	var shift: int = SHIFT[chosen] if SHIFT.has(chosen) \
		else MIXED_SHIFT[posmod(turn, MIXED_SHIFT.size())]
	return LEVELS[clampi(step + shift, 0, LEVELS.size() - 1)]


func _init(chosen := "normal") -> void:
	level = chosen


## 물결을 막을 때마다 돌려받는 목숨 수.
func lives_back() -> int:
	return 2 if level == "easy" else 1


func fighting() -> bool:
	return break_left <= 0.0


## 판을 시작할 때: 적은 모두 대기실로(죽은 상태로) 보낸다.
func begin(peers: Dictionary[int, Participant]) -> void:
	wave = 1
	cleared = 0
	break_left = FIRST_BREAK
	waiting = 0
	for id: int in peers:
		if peers[id].team == ENEMIES:
			peers[id].player.alive = false
			peers[id].respawn = 0.0


## 한 틱. 쉬는 시간이 끝나면 물결을 시작하고, 적이 모두 쓰러지면 물결을 끝낸다.
## 물결을 막아 낸 순간이면 true.
func tick(peers: Dictionary[int, Participant], delta: float) -> bool:
	if break_left > 0.0:
		break_left -= delta
		if break_left <= 0.0:
			_open(peers)
		return false
	_entry_left = maxf(_entry_left - delta, 0.0)
	_standing = remaining(peers) - waiting
	if _standing + waiting > 0:
		return false
	cleared = wave
	wave += 1
	break_left = BREAK_TIME
	return true


func _open(peers: Dictionary[int, Participant]) -> void:
	break_left = 0.0
	var defenders := 0
	for id: int in peers:
		defenders += 1 if peers[id].team == PLAYERS else 0
	waiting = wave_size(wave, defenders)
	_together = together(wave, defenders)
	_standing = 0
	_bosses = int(plan(wave)[2])
	_boss_every = ceili(float(waiting) / maxi(_bosses, 1))
	_entered = 0
	_bosses_in = 0
	_entry_left = 0.0


## 남은 적(들어올 적과 살아 있는 적).
func remaining(peers: Dictionary[int, Participant]) -> int:
	var standing := 0
	for id: int in peers:
		if peers[id].team == ENEMIES and peers[id].player.alive:
			standing += 1
	return standing + waiting


## 적 봇이 지금 들어와도 되는지. 되면 이번 물결의 몫을 하나 쓰고, 병과에 맞춰 무장시킨다.
func admit(entry: Participant) -> bool:
	if not fighting() or waiting <= 0 or _entry_left > 0.0 or _standing >= _together:
		return false
	waiting -= 1
	_standing += 1
	_entry_left = ENTRY_GAP
	var kinds: Array = plan(wave)[3]
	var kind: String = kinds[(_entered - _bosses_in) % kinds.size()]
	if _bosses_in < _bosses and _entered >= _bosses_in * _boss_every:
		kind = "boss"
		_bosses_in += 1
	_arm(entry, kind)
	_entered += 1
	return true


func _arm(entry: Participant, kind: String) -> void:
	var player = entry.player
	var values: Dictionary = KINDS[kind]
	if entry.base_speed == Participant.UNSET:
		entry.base_speed = player.speed_scale
		entry.base_frags = player.frags_per_life
	entry.boss = kind == "boss"
	entry.look = int(values.get("look", Protocol.Look.PLAIN))
	entry.primary = _gun(values["guns"], entry.chosen())
	entry.max_health = ENEMY_HEALTH * float(values["health"]) * (FRAIL if level == "easy" else 1.0)
	player.speed_scale = entry.base_speed * float(values["speed"])
	player.frags_per_life = int(values.get("frags", entry.base_frags))
	if entry.bot == null:
		return
	entry.bot.set_difficulty(difficulty_for(wave, level, _entered), true)
	if values.has("throws"):
		entry.bot.skill.throws = float(values["throws"])


## 병과의 총. 아직 없는 무기면 건너뛴다.
func _gun(guns: Array, wanted: int) -> int:
	var found: Array = guns.filter(
		func(gun: Array) -> bool: return int(gun[0]) < Armory.WEAPONS.size())
	var pick: Array = found[_entered % found.size()]
	return wanted if int(pick[0]) < 0 else Attachments.pack(pick[0], pick[1])


## 클라이언트에 보낼 상태: [물결, 쉬는 시간(초), 남은 적, 저거넛이 있는지, 물결 이름].
func status(peers: Dictionary[int, Participant]) -> Array:
	return [
		wave, snappedf(break_left, 0.1), remaining(peers), is_boss_wave(wave), str(plan(wave)[0]),
	]
