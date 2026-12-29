extends RefCounted
## 쏠 때 총이 손안에서 튀는 움직임(순수 계산, 노드 없음). 총마다 다른 값은 recoil_profile.gd에 있다.
## 지향 사격은 두 스프링으로 만든다: 두 프레임 안에 뒤로 밀리고 총구가 들렸다가 조금 지나쳐 돌아오는 것(_kick)과,
## 연사하는 동안 어깨가 밀려 쌓였다가 천천히 되미는 것(_push).
## 정조준은 다르다. 가늠쇠가 튀는 것은 쏜 뒤의 시간으로 정한 곡선(jump_curve)이고 다음 발 전에 반드시 0이 된다:
## 쏘는 순간의 조준선은 탄이 가는 곳을 가리킨다. 뒤로 밀리는 것과 조준선을 축으로 기우는 것은 겨눈 점을
## 옮기지 않으므로 연사 동안 쌓여도 된다.

const Spring := preload("res://game/core/spring.gd")
const Profile := preload("res://game/weapons/recoil_profile.gd")
const MM := 0.001
## 튀어 오르는 곡선이 정점에 닿는 때(초)와, 돌아오며 반대로 지나치는 정도.
const JUMP_RISE := 0.018
const JUMP_BOUNCE := 2.4
## 연사 간격 가운데 조준선이 돌아와 있어야 하는 몫. 틱에 맞춰 쏘므로 간격보다 조금 일찍 나갈 수 있다.
const HONEST_SHARE := 0.8
## 노리쇠가 뒤로 가는 데 쓰는 몫과 앞으로 돌아오기 시작하는 때.
const BOLT_BACK := 0.38
const BOLT_TURN := 0.5
## 정조준한 가늠쇠까지의 거리(총 원점에서 앞으로 m).
const BEAD := 0.55

## 카메라 기준으로 이번 프레임에 더할 자리와 각도(총 좌표에서 앞뒤 축이 총열이다).
var kick := Transform3D.IDENTITY
## 노리쇠가 뒤로 밀린 정도(0~1).
var bolt := 0.0
## 어깨가 밀린 정도(0~1). 손과 팔이 이만큼 뒤로 접힌다.
var pushed := 0.0

var _profile := Profile.new()
var _kick_move := Spring.new()
var _kick_turn := Spring.new()
var _lean := Spring.new()
var _push := 0.0
var _since := 100.0
var _aim_span := 0.1
var _jump := Vector2.ZERO
var _slammed := true
var _chance := RandomNumberGenerator.new()
var _side := 1.0


func set_profile(profile: Profile) -> void:
	_profile = profile if profile != null else Profile.new()
	for spring: Spring in [_kick_move, _kick_turn, _lean]:
		spring.reset()
		spring.tune(_profile.frequency, _profile.damping)
	# 어깨는 총보다 무거워 천천히 흔들린다.
	_lean.tune(_profile.frequency * 0.75, 0.62)
	_push = 0.0
	_since = 100.0
	_slammed = true
	kick = Transform3D.IDENTITY
	bolt = 0.0


## 한 발. side는 이번 반동이 튄 쪽(recoil_pattern의 x, 오른쪽이 +), interval은 연사 간격(초).
func fire(side: float, interval: float) -> void:
	_since = 0.0
	_slammed = false
	_aim_span = minf(_profile.aim_time, interval * HONEST_SHARE)
	# 같은 총도 발마다 조금 다르게 튄다. 좌우는 실제 반동이 튄 쪽을 따르고, 기울기는 번갈아 가며 흔들린다.
	var strong := _chance.randf_range(0.88, 1.12)
	var lean := clampf(side * 1.6, -1.0, 1.0) * 0.6 + _chance.randf_range(-0.6, 0.6)
	_side = -_side
	var tilt := _side * _chance.randf_range(0.35, 1.0)
	_kick_move.shove(
		Vector3(-lean * 0.12 * _profile.back, _profile.rise, _profile.back * strong) * MM,
		_profile.attack)
	_kick_turn.shove(Vector3(deg_to_rad(_profile.pitch) * strong,
		deg_to_rad(_profile.yaw) * -lean, 0.0), _profile.attack)
	_lean.shove(Vector3(0.0, 0.0, tilt), _profile.attack)
	_push += (1.0 - _push) * _profile.push / maxf(_profile.push_limit, 0.01)
	_jump = Vector2(lean * _profile.aim_side, _profile.aim_jump * strong)


## 한 프레임 진행한다. aim은 정조준한 정도(0~1), sight는 총열 축에서 조준선까지의 높이(m).
func update(delta: float, aim: float, sight: float) -> void:
	_since += delta
	_push *= exp(-delta / maxf(_profile.settle, 0.01))
	pushed = lerpf(pushed, _push, 1.0 - exp(-45.0 * delta))
	bolt = bolt_curve(_since / _profile.bolt_time) if _profile.bolt_time > 0.0 else 0.0
	if not _slammed and _since >= _profile.bolt_time:
		_slammed = true
		_kick_move.add_impulse(Vector3(0.0, 0.0,
			-_profile.back * _profile.bolt_slam * MM * TAU * _profile.frequency))
	var move := _kick_move.update(Vector3.ZERO, delta)
	var turn := _kick_turn.update(Vector3.ZERO, delta)
	var lean := _lean.update(Vector3.ZERO, delta).z
	var hip := 1.0 - aim
	move.z = (move.z + pushed * _profile.push_limit * MM) * lerpf(1.0, _profile.aim_back, aim)
	move.x *= hip
	move.y *= hip
	var up := (turn.x + deg_to_rad(_profile.push_pitch) * pushed) * hip
	var jump := jump_curve(_since, _aim_span) * aim
	var axis := Vector3(0.0, sight * aim, 0.0)
	var roll := deg_to_rad(lerpf(_profile.roll, _profile.aim_roll, aim)) * lean
	kick = Transform3D(Basis.IDENTITY, move) * _about(axis, Basis(Vector3.BACK, roll)) \
		* _about(_profile.pivot, Basis.from_euler(
			Vector3(up + deg_to_rad(_jump.y) * jump, turn.y * hip - deg_to_rad(_jump.x) * jump, 0.0)))


## 쏜 뒤 조준선이 튀어 오른 정도: 한 프레임에 1까지 올랐다가 0을 조금 지나치고, span초에 정확히 0이 된다.
static func jump_curve(since: float, span: float) -> float:
	if since >= span:
		return 0.0
	var rise := minf(JUMP_RISE, span * 0.4)
	if since < rise:
		return sin(since / rise * PI * 0.5)
	var back := (since - rise) / (span - rise)
	return (1.0 - back) * (1.0 - back) * (1.0 - JUMP_BOUNCE * back)


## 노리쇠가 오가는 모양. now는 한 번 오가는 시간을 1로 본 때: 뒤로 튕겨 나가고, 잠깐 섰다가, 스프링에 밀려 닫힌다.
static func bolt_curve(now: float) -> float:
	if now <= 0.0 or now >= 1.0:
		return 0.0
	if now < BOLT_BACK:
		return sin(now / BOLT_BACK * PI * 0.5)
	if now < BOLT_TURN:
		return 1.0
	var home := (now - BOLT_TURN) / (1.0 - BOLT_TURN)
	return 1.0 - home * home


## 탄이 다했을 때 노리쇠가 뒤에 걸려 있는지: 그런 총이고, 마지막으로 쏜 뒤 노리쇠가 뒤에 닿았을 때.
func stays_open() -> bool:
	return _profile.holds_open and _since >= open_at(_profile)


## 노리쇠가 가장 뒤에 있는 때(쏜 뒤 초). 탄피가 이때 튀어나온다.
static func open_at(profile: Profile) -> float:
	return profile.bolt_time * BOLT_BACK


## point를 축으로 돈다.
static func _about(point: Vector3, turned: Basis) -> Transform3D:
	return Transform3D(turned, point - turned * point)


func seed_chance(number: int) -> void:
	_chance.seed = number
