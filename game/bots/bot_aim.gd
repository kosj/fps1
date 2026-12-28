extends RefCounted
## 봇의 손과 눈. 시선을 사람처럼 옮긴다.
## - 목표로 튀듯이 가서 조금 지나쳤다가 돌아온다(감쇠가 모자란 용수철).
## - 움직이는 적은 lag만큼 늦게 보고, 그동안의 움직임은 적의 속도로 짐작한다(lead). 그래서 적이
##   갑자기 방향을 바꾸면 잠깐 엇나간다. 좌우로 피하는 사람이 이득을 보는 까닭이다.
## - 조준 오차는 느리게 떠돈다. 계속 겨누고 있으면 줄고, 시선을 크게 돌리거나 맞으면 다시 커진다.
## - 조준경으로 크게 보면(zoom) 같은 손떨림도 표적 위에서는 작다. 대신 확실히 겨눠졌을 때만 쏜다.
## - 자기 총의 반동을 다 누르지 못해 길게 쏘면 조준이 올라간다.

const BotSkill := preload("res://game/bots/bot_skill.gd")
const PITCH_LIMIT := 1.5
## 지난 위치를 기억하는 칸 수(틱). lag의 최댓값보다 길어야 한다.
const TRAIL := 24
## 오차가 새 목표로 옮겨 가는 빠르기(1/초).
const DRIFT := 6.0
## 배율이 손떨림을 줄여 주는 몫(1이면 배율 그대로). 크게 볼수록 표적을 다시 찾기 어려운 만큼 덜어 낸다.
const ZOOM_HELP := 0.3

var yaw := 0.0
var pitch := 0.0
## 지금 들여다보는 조준경의 배율(weapon_sense.gd의 zoom. 맨눈이면 1).
var zoom := 1.0
## 지금 겨누는 곳에서 실제 표적까지의 각도(rad).
var off_target := PI

var _rng: RandomNumberGenerator
var _skill: BotSkill
var _yaw_speed := 0.0
var _pitch_speed := 0.0
var _error := Vector2.ZERO
var _error_goal := Vector2.ZERO
var _error_left := 0.0
var _settled := 0.0
var _trail: Array[Vector3] = []
var _trail_at := 0
var _last_wanted := Vector2.INF
## 마지막으로 보려던 곳(look). 판단 사이의 틱에는 이곳으로 시선을 마저 옮긴다.
var _look := Vector2.ZERO
var _hurry := false
var _rate := Vector2.ZERO


func _init(rng: RandomNumberGenerator, skill: BotSkill, start_yaw := 0.0) -> void:
	_rng = rng
	_skill = skill
	yaw = start_yaw


## 새 목숨이나 새 표적: 버릇처럼 남은 움직임을 지운다. switched면 오차만 다시 키운다.
func reset(start_yaw := INF, switched := false) -> void:
	_trail.clear()
	_trail_at = 0
	_last_wanted = Vector2.INF
	_rate = Vector2.ZERO
	_settled = _settled * 0.4 if switched else 0.0
	_error_left = 0.0
	off_target = PI
	if start_yaw != INF:
		_look = Vector2(start_yaw, 0.0)
		yaw = start_yaw
		pitch = 0.0
		_yaw_speed = 0.0
		_pitch_speed = 0.0
		_error = Vector2.ZERO


## 총이 튀었다. kick은 도(x 좌우, y 위).
func kick(amount: Vector2) -> void:
	yaw -= deg_to_rad(amount.x) * (1.0 - _skill.recoil)
	pitch = minf(pitch + deg_to_rad(amount.y) * (1.0 - _skill.recoil), PITCH_LIMIT)


## 맞아서 움찔했다.
func flinch() -> void:
	_settled = minf(_settled, _skill.settle * 0.35)
	_error += Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.0, 1.0)) \
		* _skill.error_start * 0.35


## 표적(point)을 따라간다. velocity는 표적의 속도, calm은 몸이 멈춰 있으면 1, 뛰면 0에 가깝다.
func track(eye: Vector3, point: Vector3, velocity: Vector3, calm: float, delta: float) -> void:
	_remember(point)
	var delay := mini(roundi(_skill.lag / delta), TRAIL - 1)
	var seen := _trail[posmod(_trail_at - 1 - mini(delay, _trail.size() - 1), _trail.size())]
	var guess := seen + velocity * (_skill.lag * _skill.lead)
	var wanted := angles(eye, guess)
	_wander(calm, delta)
	_steer(wanted + _error, delta, _skill.spring, _skill.turn)
	var real := angles(eye, point)
	off_target = absf(angle_difference(yaw, real.x)) * cos(pitch) + absf(pitch - real.y) * 0.7


## 싸우지 않을 때 시선을 옮긴다(길, 살필 곳, 소리 난 곳). hurry면 재빨리.
func look(wanted_yaw: float, wanted_pitch: float, delta: float, hurry := false) -> void:
	_look = Vector2(wanted_yaw, wanted_pitch)
	_hurry = hurry
	_trail.clear()
	_trail_at = 0
	_settled = maxf(_settled - delta, 0.0)
	_error = _error.move_toward(Vector2.ZERO, delta * 0.2)
	off_target = PI
	var limit := _skill.turn if hurry else minf(_skill.turn, 4.5)
	_steer(Vector2(wanted_yaw, wanted_pitch), delta, _skill.spring * (0.8 if hurry else 0.55), limit)


## 보려던 곳으로 시선을 마저 옮긴다.
func look_on(delta: float) -> void:
	look(_look.x, _look.y, delta, _hurry)


## 던질 각도처럼 정확히 맞춰야 하는 방향으로 돌린다. 다 돌았으면 true.
func line_up(wanted_yaw: float, wanted_pitch: float, delta: float) -> bool:
	var step := maxf(_skill.turn, 5.0) * delta
	yaw = wrapf(yaw + clampf(angle_difference(yaw, wanted_yaw), -step, step), -PI, PI)
	pitch += clampf(wanted_pitch - pitch, -step, step)
	_yaw_speed = 0.0
	_pitch_speed = 0.0
	_look = Vector2(yaw, pitch)
	return absf(angle_difference(yaw, wanted_yaw)) + absf(pitch - wanted_pitch) < 0.04


## 이 거리에서 몸(반폭 half)에 조준이 얹혔는지. 성급한 봇은 조금 벗어나도 쏜다.
## strict면 봐주지 않는다(산탄은 한가운데에 겨눠야 다 맞는다).
func is_on(distance: float, half: float, strict := false) -> bool:
	if strict:
		return off_target <= atan(half / maxf(distance, 0.5))
	var slop := lerpf(1.0, _skill.slop, zoom)
	return off_target <= atan(half / maxf(distance, 0.5)) * slop + 0.012 * zoom * zoom


## 눈에서 점을 보는 각도(yaw, pitch).
static func angles(eye: Vector3, point: Vector3) -> Vector2:
	var to := point - eye
	return Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))


func _remember(point: Vector3) -> void:
	if _trail.size() < TRAIL:
		_trail.append(point)
		_trail_at = _trail.size()
		return
	_trail_at = _trail_at % TRAIL
	_trail[_trail_at] = point
	_trail_at += 1


## 떠도는 오차. 시선이 빨리 돌거나 뛰는 중이면 자리를 못 잡는다.
func _wander(calm: float, delta: float) -> void:
	var busy := absf(_yaw_speed) > 1.6
	_settled = clampf(_settled + delta * (-1.0 if busy else 1.0), 0.0, _skill.settle)
	_error_left -= delta
	if _error_left <= 0.0:
		_error_left = _rng.randf_range(0.2, 0.55)
		var size := lerpf(_skill.error_start, _skill.error_min, _settled / _skill.settle)
		size *= lerpf(1.45, 1.0, calm) * lerpf(1.0, zoom, ZOOM_HELP)
		_error_goal = Vector2(
			_rng.randf_range(-size, size), _rng.randf_range(-size, size) * 0.6)
	_error = _error.lerp(_error_goal, clampf(DRIFT * delta, 0.0, 1.0))


func _steer(wanted: Vector2, delta: float, strength: float, limit: float) -> void:
	if _last_wanted != Vector2.INF:
		var step := Vector2(angle_difference(_last_wanted.x, wanted.x), wanted.y - _last_wanted.y)
		# 표적이 바뀌며 튄 값은 속도로 치지 않는다.
		var rate := step / delta if step.length() < 0.12 else Vector2.ZERO
		_rate = _rate.lerp(rate, 0.25)
	_last_wanted = wanted
	var off := Vector2(angle_difference(yaw, wanted.x), wanted.y - pitch)
	var drag := 2.0 * _skill.damping * strength
	_yaw_speed += (strength * strength * off.x + drag * (_rate.x - _yaw_speed)) * delta
	_pitch_speed += (strength * strength * off.y + drag * (_rate.y - _pitch_speed)) * delta
	_yaw_speed = clampf(_yaw_speed, -limit, limit)
	_pitch_speed = clampf(_pitch_speed, -limit, limit)
	yaw = wrapf(yaw + _yaw_speed * delta, -PI, PI)
	pitch = clampf(pitch + _pitch_speed * delta, -PITCH_LIMIT, PITCH_LIMIT)
