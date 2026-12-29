extends SkeletonModifier3D
## 다른 플레이어의 몸에 동작 위로 덧입히는 움직임: 상체를 겨눈 높이로 숙이고 젖히기, 얼굴을 겨눈 쪽으로
## 돌리고 정조준하면 개머리판에 뺨을 대기, 맞았을 때 쏜 쪽에서 밀리며 움찔하기.
## 애니메이션이 끝난 뼈 자세에 매 프레임 더한다.

## 상체 세 마디와 목에 나눠 주는 몫.
const BEND := {"Spine": 0.25, "Spine1": 0.3, "Spine2": 0.3, "Neck": 0.15}
## 움찔: 밀렸다가 돌아오는 시간(초)과 가장 크게 밀린 각도(라디안). 머리를 맞으면 고개가 더 꺾인다.
const FLINCH_TIME := 0.24
const FLINCH_PEAK := 0.05
const FLINCH_ANGLE := 0.3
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
## 뼈 자세를 모두 고친 뒤 부른다(손에 맞춰 총을 놓을 때 쓴다).
var after_pose: Callable

var _flinch_left := 0.0
var _flinch_axis := Vector3.RIGHT
var _flinch_side := 0.0
var _head_hit := false
var _cheek := 0.0
var _head_rest := Basis.IDENTITY
var _bones := {}


## push는 밀리는 쪽(뼈대 기준). 연달아 맞으면 다시 처음부터 움찔한다.
func flinch(push: Vector3, headshot: bool) -> void:
	push.y = 0.0
	if push.length_squared() < 0.0001:
		push = Vector3.FORWARD
	_flinch_axis = Vector3.UP.cross(push.normalized())
	_flinch_side = -1.0 if _flinch_side > 0.0 else 1.0
	_head_hit = headshot
	_flinch_left = FLINCH_TIME


func is_flinching() -> bool:
	return _flinch_left > 0.0


## 쓰러지는 동작의 이름. push는 밀리는 쪽(아바타 기준, 정면은 -Z).
static func fall_clip(push_to: Vector3, headshot: bool) -> String:
	if headshot:
		return "head"
	return "front" if push_to.z < -0.2 else "back"


## 움찔한 정도(0~1): 빠르게 밀렸다가 천천히 돌아온다. since는 맞은 뒤 지난 시간(초).
static func flinch_curve(since: float) -> float:
	if since < 0.0 or since >= FLINCH_TIME:
		return 0.0
	if since < FLINCH_PEAK:
		return since / FLINCH_PEAK
	return 1.0 - smoothstep(FLINCH_PEAK, FLINCH_TIME, since)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	if _bones.is_empty():
		for bone_name: String in BEND.keys() + ["Head"]:
			_bones[bone_name] = skeleton.find_bone(bone_name)
	var bent := absf(pitch) > 0.01
	var pushed := flinch_curve(FLINCH_TIME - _flinch_left) if _flinch_left > 0.0 else 0.0
	_flinch_left = maxf(_flinch_left - delta, 0.0)
	if bent or pushed > 0.0:
		for bone_name: String in BEND:
			var share := float(BEND[bone_name])
			# 모델은 +Z를 보므로 위로 젖히는 것은 X축의 음의 회전이다.
			var turn := Basis(Vector3.RIGHT, -pitch * share)
			if pushed > 0.0:
				turn = Basis(_flinch_axis, FLINCH_ANGLE * share * 2.0 * pushed) * turn
				turn = Basis(Vector3.UP, _flinch_side * 0.35 * share * pushed) * turn
			_turn(skeleton, int(_bones[bone_name]), turn)
		if _head_hit and pushed > 0.0:
			_turn(skeleton, int(_bones["Head"]), Basis(_flinch_axis, HEAD_SNAP * pushed))
	_cheek = move_toward(_cheek, 1.0 if aiming else 0.0, delta * CHEEK_RATE)
	if facing:
		_face_forward(skeleton, int(_bones["Head"]), pushed)
	if after_pose.is_valid():
		after_pose.call()


## 얼굴이 겨눈 쪽을 보게 머리를 돌린다(원본 동작은 땅을 보거나 옆을 본다). 움찔하는 동안은 놓아준다.
func _face_forward(skeleton: Skeleton3D, head: int, pushed: float) -> void:
	if head < 0:
		return
	if _head_rest == Basis.IDENTITY:
		_head_rest = skeleton.get_bone_global_rest(head).basis.orthonormalized()
	var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(head)).basis.orthonormalized()
	var now := above * Basis(skeleton.get_bone_pose_rotation(head)) * _head_rest.transposed()
	# 모델은 +Z를 보고 오른쪽이 -X다: 오른쪽으로 기울이기는 Z축의 양의 회전이다.
	var want := Quaternion(Vector3.RIGHT, CHEEK.y * _cheek - pitch)
	if _cheek > 0.0:
		want *= Quaternion(Vector3.BACK, CHEEK.x * _cheek)
	var turned := Quaternion(now).slerp(want, FACE_WEIGHT * (1.0 - pushed))
	skeleton.set_bone_pose_rotation(
		head, Quaternion(above.transposed() * Basis(turned) * _head_rest))


## 뼈를 뼈대 기준 축으로 turn만큼 돌린다. 자식 뼈는 따라간다.
func _turn(skeleton: Skeleton3D, bone: int, turn: Basis) -> void:
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var above := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
	above = above.orthonormalized()
	var now := Basis(skeleton.get_bone_pose_rotation(bone))
	var made := above.inverse() * turn * above * now
	skeleton.set_bone_pose_rotation(bone, made.orthonormalized().get_rotation_quaternion())
