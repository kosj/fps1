extends RefCounted
## 커스텀 게임의 경험치 배율. 규칙이 쉬울수록 적게 주어, 한 발에 쓰러지는 규칙이나 쉬운 봇으로
## 경험치를 캐지 못하게 한다. 공개 경기와 보통 규칙은 1배, 어려운 봇은 조금 더 준다.
## 배율이 COUNTS보다 낮으면 도전 과제와 전적에도 세지 않는다.

const LOWEST := 0.2
const HIGHEST := 1.25
const COUNTS := 0.5
## 커스텀 게임에서 1분에 얻을 수 있는 가장 많은 경험치(잘하는 사람의 보통 경기의 두 배쯤).
const CAP_PER_MINUTE := 1500
const SKILL := {"easy": 0.6, "normal": 1.0, "hard": 1.12, "veteran": 1.25, "mixed": 1.0}


static func factor(custom) -> float:
	if not custom.custom:
		return 1.0
	var amount: float = SKILL.get(str(custom.value("difficulty")), 1.0)
	var damage := float(custom.value("damage"))
	var one_hit: bool = damage >= 100.0 or custom.max_health() <= 50.0 and damage > 1.0
	# 총알 한 발만 쥐는 규칙은 빗나가면 끝이라 한 방 규칙이어도 쉽지 않다.
	if one_hit and str(custom.value("ammo")) != "one":
		amount *= 0.55
	elif damage >= 1.5 and not bool(custom.value("headshots")):
		amount *= 0.8
	if int(custom.value("frags")) >= 99:
		amount *= 0.75
	if str(custom.value("ammo")) == "bottomless":
		amount *= 0.9
	if custom.max_health() >= 200.0 or float(custom.value("heal")) >= 100.0:
		amount *= 0.8
	if float(custom.value("respawn")) <= 0.5:
		amount *= 0.85
	return clampf(amount, LOWEST, HIGHEST)


## 전적과 도전 과제에 세는 규칙인지.
static func counts(custom) -> bool:
	return factor(custom) >= COUNTS
