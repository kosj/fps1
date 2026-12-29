extends RefCounted
## 맞혔다는 신호가 얼마나 맞혔는지를 말하게 하는 계산. 맞힘 표시(game/ui/hit_marker.gd)의 크기와 맞힘 소리
## (game/player/player.gd)의 크기가 같은 값(weight)을 따른다: 산탄 한 알과 다섯 알은 다르게 보이고 들린다.
## 방탄복(보급으로 최대 체력을 넘은 체력, 생존의 저거넛)을 맞힌 것은 is_armored가 가린다.

## 이만큼의 피해까지는 가장 작은 신호, 이만큼부터는 가장 큰 신호다(산탄 한 알은 17, 저격총의 배는 85).
const LIGHT := 20.0
const HEAVY := 90.0
## 피해를 모를 때(연습용 과녁, 캡처) 쓰는 값: 소총 한 발.
const USUAL := 28.0
## 가장 작은 신호와 가장 큰 신호의 음량(dB)과 높낮이. 세게 맞을수록 크고 낮다.
const QUIET_DB := -2.5
const LOUD_DB := 4.5
const THIN_PITCH := 1.07
const THICK_PITCH := 0.88
## 이어서 맞힌 피해를 한 숫자로 더해 보이는 시간(초).
const SUM_TIME := 0.8


## 신호의 세기(0~1).
static func weight(dealt: float) -> float:
	return clampf(inverse_lerp(LIGHT, HEAVY, dealt), 0.0, 1.0)


static func tick_db(dealt: float) -> float:
	return lerpf(QUIET_DB, LOUD_DB, weight(dealt))


static func tick_pitch(dealt: float) -> float:
	return lerpf(THIN_PITCH, THICK_PITCH, weight(dealt))


## 맞기 전의 체력이 그 판의 보통 최대 체력(base)을 넘었는지. 넘은 동안은 몇 발 더 버틴다.
static func is_armored(health: float, base: float) -> bool:
	return health > base + 0.5
