extends RefCounted
## 체력 회복과 리스폰 보호 규칙. 순수 계산이라 서버와 로컬 대전이 함께 쓴다.

## 마지막으로 맞은 뒤 이 시간(초)이 지나면 체력이 차오른다.
const REGEN_DELAY := 5.0
## 초당 회복량.
const REGEN_RATE := 25.0
## 리스폰 직후 피해를 받지 않는 시간(초). 먼저 쏘면 바로 풀린다.
const SPAWN_PROTECTION := 1.5


## pace는 [기다리는 시간, 초당 회복량](커스텀 규칙이 바꾼다). 보급으로 입은 방탄복(최대를 넘는 체력)은
## 저절로 차지도 줄지도 않는다.
static func regenerate(
	health: float, max_health: float, since_damage: float, delta: float,
	pace: Array = [REGEN_DELAY, REGEN_RATE]
) -> float:
	if health <= 0.0 or health >= max_health or since_damage < float(pace[0]):
		return health
	return heal(health, float(pace[1]) * delta, max_health)


## 최대 체력까지만 채운다. 이미 방탄복을 입어 그보다 높으면 그대로 둔다.
static func heal(health: float, amount: float, max_health: float) -> float:
	return maxf(health, minf(health + amount, max_health))
