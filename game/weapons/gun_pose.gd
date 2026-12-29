extends RefCounted
## 1인칭 총 전체가 움직이는 자세(순수 계산, 노드 없음): 걸음과 달리기, 꺼내기, 근접 공격, 재장전의 기울임, 시선보다
## 늦게 따라오는 무게, 뛰어내린 충격, 벽 앞에서 물리기. 반동은 recoil_rig.gd, 부품과 손은 gun_parts.gd가 맡는다.
## 몸짓의 모양은 carry_styles.gd에 총의 갈래마다 다르게 적혀 있다. 겹치는 동작은 더하기로 쌓고, 자세가 바뀔 때마다
## 스프링(_body)에 충격을 주어 총이 멈춘 뒤에도 무게만큼 한 번 더 흔들린다.
## 정조준하면 겨눈 점을 옮기는 것(자리와 각도)은 거의 모두 사라지고, 조준선을 축으로 도는 것만 남는다.

const Spring := preload("res://game/core/spring.gd")
const MotionCurve := preload("res://game/weapons/motion_curve.gd")
const CarryStyles := preload("res://game/weapons/carry_styles.gd")
const ReloadPoses := preload("res://game/weapons/reload_poses.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
## 달리기 자세로 들어가는 빠르기(1/초). 나오는 데는 무기의 sprint_out만큼 걸린다(쏠 수 있는 때와 같다).
const SPRINT_IN := 4.5
## 발소리와 같은 걸음 길이(m, player.gd의 FOOTSTEP_DISTANCE). 걸음 하나가 위상 PI다.
const STEP_LENGTH := 2.2
const WALK_SPEED := 4.6
const SPRINT_SPEED := 6.4
## 발소리가 난 순간에 걸음의 위상을 맞추는 몫.
const STEP_LOCK := 0.5
## 정조준한 채 재장전하면 총을 이만큼만 기울인다.
const RELOAD_ADS_SHARE := 0.45
## 탄창이 꽂히거나 노리쇠가 닫힐 때 총이 울리는 양.
const BUMP_MOVE := Vector3(0.0, 0.004, 0.003)
const BUMP_TURN := Vector3(0.02, 0.0, 0.02)
const SHELL_NUDGE := 3.0
## 노리쇠를 당기다 끊겼을 때 손을 거두는 빠르기(1/초).
const CHECK_RELEASE := 12.0
## 수류탄을 던지는 동안 총을 오른쪽 아래로 내려 비켜 둔다.
const THROW_DIP := Vector3(0.06, -0.3, 0.06)
const THROW_DIP_TILT := Vector3(-0.7, 0.3, 0.4)
## 벽 앞에서 총을 물리는 자세. 정조준 중에는 뒤로만 당긴다(조준선이 어긋나지 않게).
const WALL_MOVE := Vector3(-0.02, -0.04, 0.15)
const WALL_TILT := Vector3(0.5, 0.42, 0.18)
const WALL_ADS_PULL := 0.05
const WALL_SPEED := 12.0
## 시선이 1픽셀 움직일 때마다 늘어지는 충격, 한 번에 받는 끝, 늘어지는 폭(m, 라디안).
const LAG_PUSH := 0.05
const LAG_MOST := 5.0
const LAG_MOVE := Vector2(0.026, 0.02)
const LAG_TURN := Vector3(0.05, 0.075, 0.10)
## 정조준 중에 남는 늘어짐과 걸음의 기울기(조준선을 축으로 도는 것은 다 남긴다).
const ADS_LAG := 0.10
const ADS_ROLL := 0.55
## 떨어진 빠르기(m/s) 1마다 총이 내려앉는 충격과 가장 센 때.
const LAND_PUSH := 0.165
const LAND_MOST := 9.0
## 공중에서 팔이 떠오르는 자리(m)와 각도(라디안).
const FLOAT := Vector3(-0.004, 0.016, 0.004)

var aim := 0.0
var sprint_target := 0.0
var move_speed := 0.0
var on_floor := true
var wall_push := 0.0
## 달리기 자세로 넘어간 정도(0~1)와 왼손이 총에 얹힌 정도(0~1). gun_parts.gd가 읽는다.
var sprint := 0.0
var grab := 1.0

var _style: Dictionary = CarryStyles.of("rifle")
var _heft := 1.0
var _sprint_out := 0.2
var _body := Spring.new()
var _body_turn := Spring.new()
var _lag := Spring.new()
var _phase := 0.0
var _idle := 0.0
var _airborne := false
var _fall := 0.0
var _wall := 0.0
var _melee := 100.0
var _draw := 100.0
var _draw_time := 1.0
## 처음 꺼내며 노리쇠를 당기는 동작이 지난 시간(초)과 그것을 따르는 정도. 다른 동작이 끼어들면 푼다.
var _check := 100.0
var _check_weight := 0.0
var _check_cut := false
var _running := false


func set_style(name: String, sprint_out: float) -> void:
	_style = CarryStyles.of(name)
	_heft = _style["heft"]
	_sprint_out = sprint_out
	_body.tune(3.3 / sqrt(_heft), 0.42)
	_body_turn.tune(3.0 / sqrt(_heft), 0.45)
	_lag.tune(2.5 / sqrt(_heft), 0.62)
	_check = 100.0


## 시선이 화면 픽셀로 relative만큼 돌았다. 총은 무거울수록 크게, 늦게 따라온다.
func look(relative: Vector2) -> void:
	var push := Vector3(-relative.x, relative.y, 0.0) * LAG_PUSH * _heft
	_lag.add_impulse(push.limit_length(LAG_MOST))


## 발소리가 났다: 걸음의 위상을 가까운 발 디딤(PI의 배수)으로 끌어당기고 총에 작은 충격을 준다.
func step() -> void:
	_phase = lerpf(_phase, roundf(_phase / PI) * PI, STEP_LOCK)
	var hard := lerpf(0.05, 0.16, sprint) * _heft * (1.0 - aim)
	_body.add_impulse(Vector3(0.0, -hard, 0.0))
	_body_turn.add_impulse(Vector3(-hard * 1.6, 0.0, 0.0))


## duration초 뒤에 쏠 수 있다. first면 이어서 노리쇠를 당긴다.
func play_draw(duration: float, first: bool) -> void:
	_draw_time = maxf(duration, 0.01)
	_draw = 0.0
	_check = -_draw_time * 0.94 if first else 100.0
	_check_weight = 1.0
	_check_cut = false


func play_melee() -> void:
	_melee = 0.0
	_check_cut = true


## 다른 동작이 끼어들었다(쏘기, 재장전): 노리쇠를 당기던 손을 재빨리 거둔다.
func interrupt() -> void:
	_check_cut = true


## 처음 꺼낸 총의 노리쇠를 당기는 동작의 진행(0~1). 하지 않으면 -1.
func check_time() -> float:
	return _check / CarryStyles.RACK_TIME \
		if _check >= 0.0 and _check < CarryStyles.RACK_TIME else -1.0


func check_weight() -> float:
	return _check_weight


## 한 프레임 진행하고 지향·정조준 자리에 더할 자리와 각도를 돌려준다. reload는 재장전 자세를 따르는 정도,
## dip은 수류탄을 던지느라 총을 내린 정도, sink는 이번 프레임에 몸이 떨어진 빠르기(m/s, 아래가 +).
func update(
	delta: float, track: ReloadTrack, style: String, reload: float, dip: float, sink: float
) -> Transform3D:
	var hip := 1.0 - aim
	_advance(delta, sink)
	var move := Vector3.ZERO
	var turn := Vector3.ZERO

	# 숨쉬기: 서 있어도 총은 가만히 있지 않는다. 각도가 자리보다 조금 늦게 따라온다.
	move += Vector3(sin(_idle * 0.9) * 0.0014, sin(_idle * 1.7) * 0.0017, 0.0)
	turn += Vector3(sin(_idle * 1.7 - 0.7) * 0.0022, sin(_idle * 0.9 - 0.5) * 0.0016, 0.0)
	var pace := _stride()
	move += pace.origin
	turn += pace.basis.x
	# 자세를 옮길 때 각도가 앞서고 자리가 뒤따른다(손목이 먼저 꺾이고 팔이 온다).
	var away := smoothstep(0.0, 1.0, minf(sprint * 1.3, 1.0))
	var late := smoothstep(0.0, 1.0, clampf(sprint * 1.3 - 0.3, 0.0, 1.0))
	var run: Array = _style["sprint"]
	move += (run[0] as Vector3) * MotionCurve.CM * late
	move += (run[2] as Vector3) * MotionCurve.CM * sin(PI * sprint)
	turn += _radians(run[1]) * away

	if _draw / _draw_time < 1.5:
		move += MotionCurve.move(_style["draw"], _draw / _draw_time)
		turn += MotionCurve.turn(_style["draw"], _draw / _draw_time)
	var checking := check_time()
	if checking >= 0.0:
		move += MotionCurve.move(_style["rack"], checking) * _check_weight
		turn += MotionCurve.turn(_style["rack"], checking) * _check_weight
	if _melee < CarryStyles.MELEE_TIME:
		var swing := _melee / CarryStyles.MELEE_TIME
		move += MotionCurve.move(_style["melee"], swing)
		turn += MotionCurve.turn(_style["melee"], swing)
	move += _body.value + WALL_MOVE * _wall
	turn += _body_turn.value + WALL_TILT * _wall
	move *= hip
	turn *= hip

	var lag := _trailing()
	var loose := lerpf(1.0, ADS_LAG, aim)
	move += Vector3(lag.x * LAG_MOVE.x, lag.y * LAG_MOVE.y, 0.0) * loose
	turn += Vector3(lag.y * LAG_TURN.x, -lag.x * LAG_TURN.y, 0.0) * loose * hip
	move.z += WALL_ADS_PULL * _wall * aim

	if reload > 0.0:
		var held := reload * lerpf(1.0, RELOAD_ADS_SHARE, aim)
		var poses := ReloadPoses.of(style)
		# 산탄은 몇 발을 넣느냐에 길이가 달라 한 자세에 머문다.
		var amount := track.gun if style == "shells" else 1.0
		move += MotionCurve.move(poses["gun"], track.now) * held * amount
		turn += MotionCurve.turn(poses["gun"], track.now) * held * amount
		if track.racking >= 0.0:
			var rack := ReloadPoses.rack_of(style)
			move += MotionCurve.move(rack, track.racking) * held
			turn += MotionCurve.turn(rack, track.racking) * held
	var bump := track.bump * lerpf(1.0, 0.1, aim)
	if style == "shells":
		# 한 발 밀어 넣을 때마다 총이 손에 밀려 들썩인다.
		bump *= SHELL_NUDGE
	move += BUMP_MOVE * bump + THROW_DIP * dip
	turn += BUMP_TURN * bump + THROW_DIP_TILT * dip
	return Transform3D(Basis.from_euler(turn), move)


## 조준선을 축으로 도는 각도(라디안): 시선을 돌릴 때 기울고, 걸을 때 흔들린다. 정조준해도 겨눈 점은 그대로다.
func lean() -> float:
	var walk: Vector3 = (_style["walk"] as Array)[1]
	var stride := clampf(move_speed / WALK_SPEED, 0.0, 1.0) * (1.0 - sprint)
	var sway := deg_to_rad(walk.z) * cos(_phase - 0.5) * stride
	return (sway + _trailing().x * LAG_TURN.z) * lerpf(1.0, ADS_ROLL, aim)


## 시선에 뒤처진 정도(-1~1). 아무리 빨리 돌아도 팔 길이를 넘지 않는다.
func _trailing() -> Vector3:
	return _lag.value / sqrt(1.0 + _lag.value.length_squared())


func _advance(delta: float, sink: float) -> void:
	_idle += delta
	var was := sprint
	sprint = move_toward(sprint, sprint_target,
		delta * (SPRINT_IN if sprint_target > sprint else 1.0 / maxf(_sprint_out, 0.05)))
	# 달리기 자세에 닿거나 겨눈 자리로 돌아오면 그 기세로 조금 더 간다.
	if _running and sprint <= 0.0 and was > 0.0:
		_running = false
		_body.add_impulse(Vector3(-0.12, 0.26, -0.18) * _heft)
		_body_turn.add_impulse(Vector3(0.7, -1.4, -0.7) * sqrt(_heft))
	elif not _running and sprint >= 1.0:
		_running = true
		_body.add_impulse(Vector3(-0.06, -0.3, 0.1) * _heft)
	if move_speed > 0.5 and on_floor:
		_phase += delta * move_speed * PI / STEP_LENGTH
	_wall = lerpf(_wall, wall_push, 1.0 - exp(-WALL_SPEED * delta))
	_draw += delta
	_melee += delta
	_check += delta
	if _check_cut or aim > 0.05 or sprint_target > 0.0:
		# 한 번 끊기면 다시 이어 하지 않는다.
		_check_cut = true
		_check_weight = move_toward(_check_weight, 0.0, delta * CHECK_RELEASE)
		if _check_weight <= 0.0:
			_check = 100.0
	var keys: Array = _style["grab"]
	grab = MotionCurve.number(keys, _draw / _draw_time)
	_land(sink)
	_body.update(FLOAT * float(_airborne), delta)
	_body_turn.update(Vector3(0.02, 0.0, -0.02) * float(_airborne), delta)
	_lag.update(Vector3.ZERO, delta)


## 땅에 내려선 충격. 발이 떨어질 때는 팔이 늦게 따라 올라간다.
func _land(sink: float) -> void:
	if on_floor:
		if _airborne and _fall > 1.0:
			var hard := minf(_fall, LAND_MOST) * LAND_PUSH * sqrt(_heft)
			_body.add_impulse(Vector3(0.02, -1.0, 0.12) * hard)
			_body_turn.add_impulse(Vector3(-1.7, 0.2, 0.9) * hard)
		_airborne = false
		_fall = 0.0
		return
	if not _airborne and sink < -1.0:
		_body.add_impulse(Vector3(0.0, -0.13, 0.0) * _heft)
	_airborne = _airborne or absf(sink) > 1.0
	_fall = maxf(sink, 0.0)


## 걸음: 발을 디딜 때(위상이 PI의 배수) 가장 낮고, 몸이 실리는 쪽으로 옮겨 가며, 각도는 자리보다 늦게 따라온다.
## 돌려주는 값의 origin은 자리(m), basis.x는 각도(라디안).
func _stride() -> Transform3D:
	var walk: Array = _style["walk"]
	var run: Array = _style["stride"]
	var walking := clampf(move_speed / WALK_SPEED, 0.0, 1.0) * (1.0 - sprint)
	var running := clampf(move_speed / SPRINT_SPEED, 0.0, 1.2) * smoothstep(0.3, 1.0, sprint)
	var size: Vector2 = (walk[0] as Vector2) * walking + (run[0] as Vector2) * running
	var twist: Vector3 = _radians(walk[1]) * walking + _radians(run[1]) * running
	var dip := cos(_phase * 2.0)
	var move := Vector3(cos(_phase) * size.y,
		-dip * size.x * 0.5 - absf(cos(_phase)) * size.x * 0.25, 0.0) * MotionCurve.CM
	move.z = sin(_phase * 2.0 - 0.4) * size.x * 0.35 * MotionCurve.CM
	var turn := Vector3(-cos(_phase * 2.0 - 0.8) * twist.x, -cos(_phase - 0.55) * twist.y,
		-cos(_phase - 0.35) * twist.z * running)
	return Transform3D(Basis(turn, Vector3.ZERO, Vector3.ZERO), move)


static func _radians(degrees: Vector3) -> Vector3:
	return Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z))
