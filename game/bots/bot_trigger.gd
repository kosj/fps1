extends RefCounted
## 봇의 방아쇠 손가락. 자동 화기는 거리에 맞는 길이로 끊어 쏘고, 반자동(산탄총, 저격총, 권총, 지정사수
## 소총)은 한 발마다 손가락을 뗀다. 떼지 않으면 무기가 다음 발을 쏘지 않는다(weapon_controller.gd).

const WeaponSense := preload("res://game/bots/weapon_sense.gd")

var _rng: RandomNumberGenerator
var _down := false
var _wait := 0.0
var _burst_left := 0.0
## 조준이 몸을 살짝 벗어나도 이만큼은 계속 당기고 있다(초).
var _grace := 0.0


func _init(rng: RandomNumberGenerator) -> void:
	_rng = rng


func release() -> void:
	_down = false
	_burst_left = 0.0


## 이번 틱에 방아쇠를 당길지. on_target은 조준이 충분히 맞았는지, ready는 총이 지금 쏠 수 있는지.
func pull(
	delta: float, sense: WeaponSense, distance: float, on_target: bool, ready: bool
) -> bool:
	_wait = maxf(_wait - delta, 0.0)
	_grace = 0.12 if on_target else maxf(_grace - delta, 0.0)
	if sense.is_semi() or sense.is_melee():
		return _tap(sense, distance, on_target, ready)
	if _wait > 0.0 or _grace <= 0.0:
		if _down:
			release()
		return false
	if not _down:
		_down = true
		_burst_left = sense.burst_rounds(distance) * sense.interval * _rng.randf_range(0.75, 1.25)
	_burst_left -= delta
	if _burst_left <= 0.0:
		release()
		_wait = _rng.randf_range(0.14, 0.3) * (1.0 + clampf(distance / 40.0, 0.0, 1.0))
		return false
	return true


func _tap(sense: WeaponSense, distance: float, on_target: bool, ready: bool) -> bool:
	if _down:
		_down = false
		return false
	if not on_target or not ready or _wait > 0.0:
		return false
	_down = true
	# 멀수록 다음 발을 더 신중하게 겨눈다.
	var care := 1.0 + 0.9 * clampf((distance - sense.near) / maxf(sense.far, 1.0), 0.0, 1.0)
	if sense.style == WeaponSense.Style.TAP:
		_wait = sense.interval * care * _rng.randf_range(0.95, 1.25)
	else:
		_wait = sense.interval + _rng.randf_range(0.02, 0.12)
	return true
