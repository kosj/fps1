extends RefCounted
## 봇의 실력. 난이도마다 사람을 재서 나온 범위의 값(반응 시간, 시선 속도, 조준이 자리 잡는 시간)을 쓰고,
## 봇마다 조금씩 흔들어 한 판 안에서도 잘하는 봇과 못하는 봇이 섞이게 한다.
## 난이도는 조준만 바꾸지 않는다: 피하기, 엄폐, 소리 듣기, 수류탄을 쓰는 버릇도 함께 달라진다.
## 난이도의 간격은 보통 실력의 사람 흉내가 내는 킬/데스로 맞춘다(docs/bot_levels.md).
## (Quake III 봇의 성격 값과 Counter-Strike 봇의 프로필에서 배운 방식이다.)

const NORMAL := "normal"
## - reaction: 알아본 뒤 첫 발까지(초). lag: 움직이는 적을 이만큼 늦게 따라간다(초).
## - lead: 적이 움직이는 속도를 미리 셈하는 정도(1이면 정확히). 방향을 바꾸면 그만큼 빗나간다.
## - turn: 시선의 최고 속도(rad/s). spring, damping: 시선이 목표로 붙는 힘과 지나치는 정도.
## - error_start, error_min: 처음과 자리 잡은 뒤의 조준 오차(rad). settle: 자리 잡는 데 걸리는 시간(초).
## - recoil: 반동을 눌러 잡는 비율. slop: 조준이 덜 맞아도 쏘는 성급함(1이면 몸에 겹쳤을 때만).
## - head: 가까이서 머리를 노릴 확률. dodge, cover, hearing, throws: 좌우로 피하기, 다치면 숨기,
##   소리 듣기, 수류탄을 쓰는 정도(0~1).
const LEVELS := {
	"easy": {
		"reaction": 0.62, "lag": 0.25, "lead": 0.35, "turn": 3.6, "spring": 7.5, "damping": 0.8,
		"error_start": 0.15, "error_min": 0.05, "settle": 2.4, "recoil": 0.35, "slop": 2.0,
		"head": 0.0, "dodge": 0.25, "cover": 0.15, "hearing": 0.45, "throws": 0.35,
	},
	"normal": {
		"reaction": 0.37, "lag": 0.18, "lead": 0.6, "turn": 6.2, "spring": 10.9, "damping": 0.68,
		"error_start": 0.096, "error_min": 0.03, "settle": 1.55, "recoil": 0.6, "slop": 1.52,
		"head": 0.1, "dodge": 0.62, "cover": 0.6, "hearing": 0.8, "throws": 0.8,
	},
	"hard": {
		"reaction": 0.275, "lag": 0.143, "lead": 0.75, "turn": 8.6, "spring": 13.6, "damping": 0.63,
		"error_start": 0.071, "error_min": 0.0205, "settle": 1.13, "recoil": 0.75, "slop": 1.32,
		"head": 0.21, "dodge": 0.83, "cover": 0.83, "hearing": 0.96, "throws": 1.0,
	},
	"veteran": {
		"reaction": 0.23, "lag": 0.124, "lead": 0.82, "turn": 10.3, "spring": 15.3, "damping": 0.61,
		"error_start": 0.06, "error_min": 0.0168, "settle": 0.94, "recoil": 0.82, "slop": 1.24,
		"head": 0.285, "dodge": 0.91, "cover": 0.91, "hearing": 1.0, "throws": 1.0,
	},
}
## 섞기(mixed): 번호마다 이 차례로 난이도를 준다.
const MIXED := ["normal", "easy", "hard", "normal", "easy", "veteran"]
## 봇마다 값을 흔드는 폭(비율).
const SPREAD := 0.13

## 난이도를 정하기 전의 값(normal과 같다).
var reaction := 0.37
var lag := 0.18
var lead := 0.6
var turn := 6.2
var spring := 10.9
var damping := 0.68
var error_start := 0.096
var error_min := 0.03
var settle := 1.55
var recoil := 0.6
var slop := 1.52
var head := 0.1
var dodge := 0.62
var cover := 0.6
var hearing := 0.8
var throws := 0.8
## 성격(난이도와 무관, 0~1): 밀어붙이는 정도와, 놓친 적을 기다리는 끈기.
var courage := 0.5
var patience := 0.5


## 난이도 값에 rng로 봇마다의 차이를 더한다. rng가 없으면 정한 값 그대로. 모르는 난이도는 normal.
func setup(level: String, rng: RandomNumberGenerator = null) -> void:
	var values: Dictionary = LEVELS.get(level, LEVELS[NORMAL])
	for key: String in values:
		var amount := float(values[key])
		if rng != null:
			amount *= 1.0 + rng.randf_range(-SPREAD, SPREAD)
		set(key, amount)
	if rng != null:
		courage = rng.randf()
		patience = rng.randf()


## 섞기에서 index번째 봇의 난이도.
static func mixed(index: int) -> String:
	return MIXED[posmod(index, MIXED.size())]
