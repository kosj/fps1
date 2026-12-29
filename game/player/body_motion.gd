extends SkeletonModifier3D
## 다른 플레이어의 몸에 동작 위로 덧입히는 움직임. 애니메이션이 끝난 뼈 자세에 매 프레임 더한다.
## - 골반을 가는 쪽으로 돌리고 등뼈를 되돌린다(gait.gd의 warp). 서서 돌 때는 골반이 늦게 따라 돈다.
## - 출발하고 멈출 때 몸이 그쪽으로 기울고, 착지하면 무릎이 굽는다. 발은 legs.gd가 땅에 붙인다.
## - 상체를 겨눈 높이로 숙이고 젖히고, 얼굴을 겨눈 쪽으로 돌리고, 정조준하면 개머리판에 뺨을 댄다.
## - 쏘면 어깨와 가슴이 밀렸다 돌아오고, 맞으면 맞은 쪽 어깨부터 밀리며 움찔한다.

const Legs := preload("res://game/player/legs.gd")

## 상체 세 마디와 목에 나눠 주는 몫.
const BEND := {"Spine": 0.25, "Spine1": 0.3, "Spine2": 0.3, "Neck": 0.15}
## 움찔: 밀렸다가 돌아오는 시간(초)과 가장 크게 밀린 각도(라디안). 머리를 맞으면 고개가 더 꺾인다.
const FLINCH_TIME := 0.42
const FLINCH_PEAK := 0.055
const FLINCH_ANGLE := 0.21
## 움찔할 때 골반이 내려앉는 양(모델 키 1 기준).
const FLINCH_SAG := 0.016
## 골반을 돌린 만큼 등뼈 세 마디가 되돌리는 몫.
const UNTWIST := {"Spine": 0.3, "Spine1": 0.35, "Spine2": 0.35}
const WARP_RATE := 9.0
## 서서 돌 때 골반이 버티는 가장 큰 각도(라디안)와, 버티다 따라 도는 빠르기(1/초).
const HOLD_TWIST := 0.70
const FOLLOW_RATE := 6.5
## 빨라지는 쪽으로 기우는 정도(m/s²마다 라디안)와 한계, 그 빠르기.
const LEAN := 0.0085
const MAX_LEAN := 0.15
const LEAN_RATE := 7.0
## 착지와 반동의 용수철: 되돌리는 힘과 잦아듦.
const SPRING := 190.0
const DAMP := 19.0
const LAND_SPEED := 0.075
## 한 발에 가슴이 젖혀지는 각도(라디안)와 어깨가 뒤로 도는 각도.
const KICK_BEND := 0.10
const KICK_TWIST := 0.08
const HEAD_SNAP := 0.75
## 얼굴을 겨눈 쪽으로 맞추는 정도. 나머지는 동작에 있던 고갯짓이다.
const FACE_WEIGHT := 0.8
## 정조준할 때 고개를 개머리판 쪽으로 [기울이고, 숙이는] 각도(라디안)와 그 빠르기(1/초).
const CHEEK := Vector2(0.20, 0.10)
const CHEEK_RATE := 7.0

## 위(+)·아래(-)로 겨눈 각도(라디안).
var pitch := 0.0
var aiming := false
## 살아 있어서 얼굴을 겨눈 쪽으로 돌리는지. 쓰러지는 몸은 동작 그대로 둔다.
var facing := true
## 골반을 돌릴 각도(라디안), 몸이 보는 쪽(월드 yaw), 걷는 쪽(뼈대 기준, 서 있으면 0)과 보폭의 배율.
var warp := 0.0
var yaw := 0.0
var way := Vector3.ZERO
var stride := 1.0
## 몸이 빨라지는 정도(뼈대 기준 m/s²).
var pull := Vector3.ZERO
## 발을 땅에 붙일지(가깝고, 땅을 딛고 있을 때).
var grounded := false
## 무릎을 더 굽혀 골반을 낮추는 양(모델 키 1 기준). 앉아 걷는 사람의 머리를 낮은 판정 높이로 내린다.
var squat := 0.0
## 뼈 자세를 모두 고친 뒤 부른다(손에 맞춰 총을 놓을 때 쓴다).
var after_pose: Callable

var _flinch_left := 0.0
var _flinch_axis := Vector3.RIGHT
var _flinch_side := 0.0
var _head_hit := false
var _cheek := 0.0
var _head_rest := Basis.IDENTITY
var _bones := {}
var _legs: Legs
## 지금까지 센 뼈의 방향(뼈대 기준). 골반의 부모에서 시작해 목까지 올라간다.
var _above := Basis.IDENTITY
var _hip_turn := 0.0
var _twist := 0.0
var _following := false
var _last_yaw := 0.0
var _lean := Vector3.ZERO
var _sag := 0.0
var _sag_speed := 0.0
var _squatted := 0.0
var _kick := 0.0
var _kick_speed := 0.0


## push는 밀리는 쪽(뼈대 기준). 연달아 맞으면 다시 처음부터 움찔한다.
func flinch(push: Vector3, headshot: bool) -> void:
	push.y = 0.0
	if push.length_squared() < 0.0001:
		push = Vector3.FORWARD
	_flinch_axis = Vector3.UP.cross(push.normalized())
	# 옆에서 맞으면 그쪽 어깨가 뒤로 밀린다. 바로 앞뒤에서 맞으면 번갈아 튼다.
	var across := push.normalized().x
	_flinch_side = signf(across) if absf(across) > 0.3 else (-1.0 if _flinch_side > 0.0 else 1.0)
	_head_hit = headshot
	_flinch_left = FLINCH_TIME


func is_flinching() -> bool:
	return _flinch_left > 0.0


## 한 발 쐈다. amount는 총마다 다른 세기(소총이 1).
func kick(amount: float) -> void:
	_kick_speed += amount * 16.0


## 땅에 내려섰다. speed는 떨어지던 빠르기(m/s).
func land(speed: float) -> void:
	_sag_speed += clampf(speed, 0.0, 9.0) * LAND_SPEED


## 움찔한 정도: 빠르게 밀렸다가 돌아오며 한 번 살짝 지나친다. since는 맞은 뒤 지난 시간(초).
static func flinch_curve(since: float) -> float:
	if since < 0.0 or since >= FLINCH_TIME:
		return 0.0
	if since < FLINCH_PEAK:
		return since / FLINCH_PEAK
	var rest := (since - FLINCH_PEAK) / (FLINCH_TIME - FLINCH_PEAK)
	return (1.0 - rest) * (1.0 - rest) * cos(rest * 4.4)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		for bone_name: String in BEND.keys() + ["Head", "Hips"]:
			_bones[bone_name] = skeleton.find_bone(bone_name)
		_legs = Legs.new(skeleton)
		_last_yaw = yaw
	var pushed := flinch_curve(FLINCH_TIME - _flinch_left) if _flinch_left > 0.0 else 0.0
	_flinch_left = maxf(_flinch_left - delta, 0.0)
	_swing(minf(delta, 0.05))
	_above = Basis.IDENTITY
	var root := skeleton.get_bone_parent(int(_bones["Hips"]))
	if root >= 0:
		_above = Basis(skeleton.get_bone_pose_rotation(root))
	if facing:
		_turn_hips(skeleton, delta)
	else:
		_above *= Basis(skeleton.get_bone_pose_rotation(int(_bones["Hips"])))
	_bend_spine(skeleton, pushed)
	if facing and grounded and _legs.is_ready():
		_legs.apply(skeleton, skeleton.global_transform, way, stride,
			maxf(_sag, 0.0) + _squatted + absf(pushed) * FLINCH_SAG, delta)
	else:
		_legs.rest()
	_cheek = move_toward(_cheek, 1.0 if aiming else 0.0, delta * CHEEK_RATE)
	if facing:
		_face_forward(skeleton, int(_bones["Head"]), absf(pushed))
	if after_pose.is_valid():
		after_pose.call()


## 착지와 반동의 용수철 둘.
func _swing(delta: float) -> void:
	_squatted = lerpf(_squatted, squat, 1.0 - exp(-10.0 * delta))
	_sag_speed += (-SPRING * _sag - DAMP * _sag_speed) * delta
	_sag += _sag_speed * delta
	_kick_speed += (-SPRING * 2.2 * _kick - DAMP * 1.5 * _kick_speed) * delta
	_kick += _kick_speed * delta


## 골반: 가는 쪽으로 돌고, 서서 돌 때는 늦게 따라 돌고, 빨라지는 쪽으로 기운다.
func _turn_hips(skeleton: Skeleton3D, delta: float) -> void:
	_hip_turn = lerp_angle(_hip_turn, warp, 1.0 - exp(-WARP_RATE * delta))
	var turned := wrapf(yaw - _last_yaw, -PI, PI)
	_last_yaw = yaw
	if way == Vector3.ZERO and grounded and absf(turned) < 1.2:
		_twist = clampf(_twist - turned, -1.1, 1.1)
		_following = absf(_twist) > (0.04 if _following else HOLD_TWIST)
		if _following:
			_twist *= exp(-FOLLOW_RATE * delta)
	else:
		_twist *= exp(-10.0 * delta)
	_lean = _lean.lerp((pull * LEAN).limit_length(MAX_LEAN), 1.0 - exp(-LEAN_RATE * delta))
	var turn := Basis(Vector3.UP, _hip_turn + _twist)
	var tilt := _lean.length()
	if tilt > 0.002:
		turn = Basis(Vector3.UP.cross(_lean / tilt), tilt) * turn
	if absf(_hip_turn + _twist) > 0.002 or tilt > 0.002:
		_above = _turn(skeleton, int(_bones["Hips"]), turn, _above)
	else:
		_above *= Basis(skeleton.get_bone_pose_rotation(int(_bones["Hips"])))


## 등뼈: 골반의 돌기를 되돌리고, 겨눈 높이로 굽고, 맞거나 쏠 때 밀린다.
func _bend_spine(skeleton: Skeleton3D, pushed: float) -> void:
	var back := -(_hip_turn + _twist) if facing else 0.0
	var still := absf(pitch) < 0.01 and pushed == 0.0 and absf(back) < 0.002 and absf(_kick) < 0.002
	for bone_name: String in BEND:
		var bone := int(_bones[bone_name])
		if still:
			_above *= Basis(skeleton.get_bone_pose_rotation(bone))
			continue
		var share := float(BEND[bone_name])
		# 모델은 +Z를 보므로 위로 젖히는 것은 X축의 음의 회전이다.
		var turn := Basis(Vector3.RIGHT, -pitch * share - _kick * KICK_BEND * share * 2.0)
		turn = Basis(Vector3.UP, back * float(UNTWIST.get(bone_name, 0.0))
			+ _kick * KICK_TWIST * share) * turn
		if pushed != 0.0:
			turn = Basis(_flinch_axis, FLINCH_ANGLE * share * 2.0 * pushed) * turn
			turn = Basis(Vector3.UP, _flinch_side * 0.6 * share * pushed) * turn
		_above = _turn(skeleton, bone, turn, _above)
	if _head_hit and pushed != 0.0:
		_turn(skeleton, int(_bones["Head"]), Basis(_flinch_axis, HEAD_SNAP * pushed), _above)


## 얼굴이 겨눈 쪽을 보게 머리를 돌린다(원본 동작은 땅을 보거나 옆을 본다). 움찔하는 동안은 놓아준다.
## _above는 목의 방향이다(_bend_spine이 남긴다).
func _face_forward(skeleton: Skeleton3D, head: int, pushed: float) -> void:
	if head < 0:
		return
	if _head_rest == Basis.IDENTITY:
		_head_rest = skeleton.get_bone_global_rest(head).basis.orthonormalized()
	var now := _above * Basis(skeleton.get_bone_pose_rotation(head)) * _head_rest.transposed()
	# 모델은 +Z를 보고 오른쪽이 -X다: 오른쪽으로 기울이기는 Z축의 양의 회전이다.
	var want := Quaternion(Vector3.RIGHT, CHEEK.y * _cheek - pitch)
	if _cheek > 0.0:
		want *= Quaternion(Vector3.BACK, CHEEK.x * _cheek)
	var turned := Quaternion(now.orthonormalized()).slerp(want, FACE_WEIGHT * (1.0 - pushed))
	skeleton.set_bone_pose_rotation(
		head, Quaternion((_above.transposed() * Basis(turned) * _head_rest).orthonormalized()))


## 뼈를 뼈대 기준 축으로 turn만큼 돌리고 그 뼈의 새 방향(뼈대 기준)을 돌려준다. above는 부모 뼈의 방향이다:
## 엔진에 물으면 물을 때마다 뼈대 전체를 다시 셈하므로, 골반부터 목까지 차례로 이어서 센다.
func _turn(skeleton: Skeleton3D, bone: int, turn: Basis, above: Basis) -> Basis:
	if bone < 0:
		return above
	var made := (turn * above * Basis(skeleton.get_bone_pose_rotation(bone))).orthonormalized()
	skeleton.set_bone_pose_rotation(
		bone, (above.transposed() * made).orthonormalized().get_rotation_quaternion())
	return made
