extends RefCounted
## 다른 병사가 총을 쥐는 자세. 손에 총을 맞추지 않고 거꾸로 한다: 총을 먼저 어깨(권총은 눈앞)에 놓고, 두 팔을
## 그 총의 손잡이와 덮개까지 뻗는다(두 마디 역기구학). 그래서 어떤 동작 위에서도, 어떤 총이라도 손이 붙는다.
## 손목의 자리와 방향은 1인칭과 같은 무기 데이터(weapon_data.gd의 grip_point, support_point...)를 쓴다.
## 권총만 따로다(PISTOL_GRIP).
## 병사의 장갑도 1인칭 장갑과 같은 틀에서 나와 총에 그대로 맞는다(tools/asset_pipeline/dress_soldier.py).
##
## 자세는 넷을 섞는다: 들고 있기 → 정조준(어깨에 붙이고 눈높이로) → 달리기(몸 앞에 비스듬히) → 재장전.
## 재장전과 펌프·노리쇠의 순서는 1인칭과 같은 표(reload_track.gd)를 읽는다. 상태는 스냅샷에 이미 있는
## 것만 쓰고(장전 중, 정조준 중, 발사), 서버의 판정에는 아무 영향이 없다.
## 좌표: 따로 적지 않으면 아바타 기준 m(+X 오른쪽, +Y 위, -Z 앞).

const WeaponData := preload("res://game/weapons/weapon_data.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
## 팔마다 [빗장뼈, 위팔, 아래팔, 손]과, 팔을 벌린 기본 자세에서 장갑이 놓인 방향
## (장갑의 축: 손끝 -Z, 손등 +Y. 뼈대는 +Z를 보고 +X가 왼쪽이다).
const RIGHT_BONES := ["RightShoulder", "RightArm", "RightForeArm", "RightHand"]
const LEFT_BONES := ["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"]
const RIGHT_GLOVE := Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
const LEFT_GLOVE := Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0))
const CHEST_BONE := "Spine2"

## 오른 어깨에서 총열 축까지의 [오른쪽, 위] (m). 개머리판이 어깨에 닿게 앞뒤는 총 길이로 정한다.
const READY := Vector2(-0.075, -0.035)
const AIMED := Vector2(-0.105, 0.095)
## 들고만 있을 때 총구를 내리는 각도(라디안).
const READY_DIP := -0.06
## 개머리판 끝이 어깨 관절에서 앞으로 나온 거리(m). 음수면 어깨 위로 넘어간다.
const BUTT_AHEAD := 0.035
## 어깨에서 왼손이 닿는 앞쪽 거리(m). 이보다 긴 총은 뒤로 당기고(PULL까지) 왼손을 덮개 뒤쪽으로 옮긴다.
const ARM_REACH := 0.615
const PULL := 0.075
## 권총과 칼: 오른 어깨에서 총 원점까지 [들고 있을 때, 겨눌 때].
const PISTOL_READY := Vector3(-0.150, -0.075, -0.40)
const PISTOL_AIMED := Vector3(-0.165, 0.095, -0.47)
const KNIFE_READY := Vector3(-0.03, -0.17, -0.36)
## 달릴 때: 총을 몸 앞에 비스듬히 내려 든다. [어깨에서 총 원점까지, 도는 각도(라디안: 앞뒤, 좌우, 옆)].
const LONG_CARRY := [Vector3(-0.17, -0.25, -0.235), Vector3(-0.50, 0.92, 0.18)]
const PISTOL_CARRY := [Vector3(-0.17, -0.19, -0.30), Vector3(-0.75, 0.25, 0.0)]
## 재장전할 때 총을 [옮기는 양, 돌리는 각도]: 몸 쪽으로 당기고 총구를 들며 탄창 쪽을 안으로 눕힌다.
const RELOAD_LONG := [Vector3(-0.02, -0.055, 0.03), Vector3(0.22, 0.10, 0.38)]
## 덮개를 위로 젖히는 경기관총은 덮개가 얼굴에 닿지 않게 더 낮고 멀리 든다.
const RELOAD_BELT := [Vector3(-0.03, -0.15, -0.07), Vector3(0.10, 0.10, 0.30)]
const RELOAD_PISTOL := [Vector3(0.0, -0.02, 0.10), Vector3(0.34, 0.12, 0.30)]
## 무기를 바꿔 꺼낼 때 아래에서 올라오는 양.
const EQUIP := [Vector3(0.0, -0.22, 0.10), Vector3(-0.7, 0.2, 0.0)]
const EQUIP_TIME := 0.28
## 한 발의 반동: 뒤로 밀리는 거리(m), 총구가 들리는 각도, 잦아드는 빠르기(1/초).
const KICK_BACK := 0.03
const KICK_UP := 0.045
const KICK_RATE := 11.0
## 쏜 뒤 이만큼(초)은 달리면서도 총을 들고 있다.
const HOT_TIME := 0.9
const HOT_AIM := 0.6
## 자세가 바뀌는 빠르기(1/초): 정조준, 달리기로 내리기, 달리다 다시 들기.
const AIM_RATE := 7.0
const LOWER_RATE := 4.0
const RAISE_RATE := 9.0
const RELEASE_RATE := 7.0

## 팔꿈치가 향하는 쪽: 오른쪽은 바깥 아래(겨눌수록 들린다), 왼쪽은 총 밑.
const RIGHT_POLE := Vector3(0.62, -0.78, 0.12)
const RIGHT_POLE_AIMED := Vector3(0.86, -0.48, 0.10)
const LEFT_POLE := Vector3(-0.30, -0.95, 0.05)
const PISTOL_RIGHT_POLE := Vector3(0.45, -0.89, 0.05)
const PISTOL_LEFT_POLE := Vector3(-0.45, -0.89, 0.05)
## 팔이 모자랄 때 어깨가 따라 나가는 가장 큰 각도(라디안).
const SHOULDER_GIVE := 0.5

## 탄창과 탄을 꺼내는 가슴 앞 주머니(가슴 뼈의 기본 자세 기준, 모델 키 1 좌표: +X 왼쪽, +Z 앞)와
## 거기 넣은 손의 방향(손끝 -Z가 아래, 손등 +Y가 앞).
const POUCH := Vector3(0.075, 0.690, 0.005)
const POUCH_HAND := Basis(
	Vector3(-0.94, 0.0, -0.35), Vector3(-0.35, 0.0, 0.94), Vector3(0.0, 1.0, 0.0))
## 칼을 든 병사의 빈 왼손: 가슴 앞(오른 어깨 기준).
const FREE_HAND := Vector3(-0.33, -0.16, -0.27)
## 1인칭(view_model.gd)과 같은 값: 탄창을 쥔 손, 산탄을 넣는 자리, 경기관총 덮개, 노리쇠와 펌프의 거리.
const MAG_HAND := Vector3(-0.045, -0.03, 0.085)
const MAG_HAND_ROLL := 252.0
const FEED_PORT := Vector3(-0.035, -0.115, 0.075)
const FEED_PUSH := Vector3(0.006, 0.03, -0.045)
## 권총을 쥔 손목의 [팔꿈치, 자리]. 1인칭은 권총용 손 모양이 따로 있어 무기 데이터의 자리가 그 손에 맞춰져 있다.
## 병사의 손은 긴 총과 같은 모양이라 손잡이 아래쪽을 감싸 쥔다.
const PISTOL_GRIP := [Vector3(0.1, -0.2, 0.5), Vector3(0.03, -0.105, 0.125)]
const PISTOL_SUPPORT := [Vector3(-0.14, -0.22, 0.48), Vector3(-0.048, -0.11, 0.11)]
const COVER_HINGE := Vector3(0.0, 0.044, -0.196)
const COVER_OPEN := -1.05
const COVER_HAND := Vector3(-0.085, 0.01, 0.06)
const BOLT_TRAVEL := 0.035
const PUMP_TRAVEL := 0.075
const CYCLE_DELAY := 0.24

## 아바타가 매 프레임 알려 주는 것.
var aiming := false
var running := false
## 위(+)·아래(-)로 겨눈 각도(라디안).
var pitch := 0.0
## 총의 자리(아바타 기준). apply()가 채운다.
var gun := Transform3D.IDENTITY

var _data: WeaponData
## 뼈대 좌표 → 아바타 좌표(m)와 그 반대.
var _frame := Transform3D.IDENTITY
var _unframe := Transform3D.IDENTITY
var _right: Arm
var _left: Arm
var _chest := -1
var _chest_rest := Transform3D.IDENTITY
## 이번 프레임의 가슴 뼈(뼈대 좌표). 두 어깨가 여기에 달려 있다.
var _chest_now := Transform3D.IDENTITY
## 마지막으로 푼 총의 자리(가슴 기준). 풀지 않는 프레임에는 총과 두 팔이 가슴을 그대로 따라간다.
var _gun_kept := Transform3D.IDENTITY
var _solved := false
## 총의 부품.
var _mag: Node3D
var _action: Node3D
var _cover: Node3D
var _butt := 0.38
var _front := -0.45
## 개머리판이 어깨에 닿을 때 어깨에서 총 원점까지의 앞뒤(m).
var _back := 0.0
## 부품이 제자리에 있어 옮길 것이 없다.
var _parts_home := false
## 총 좌표에서 손목의 자리: 손잡이, 덮개, 탄창.
var _grip := Transform3D.IDENTITY
var _support := Transform3D.IDENTITY
var _mag_grip := Transform3D.IDENTITY

var _aim := 0.0
var _carry := 0.0
var _kick := 0.0
var _hot := 0.0
var _equip := 0.0
var _track := ReloadTrack.new()
var _cycle := ReloadTrack.new()
var _cycle_time := 100.0
## 재장전을 시작한 뒤 지난 시간(초, 음수면 안 하는 중)과 그 자세를 따르는 정도.
var _reload_time := -1.0
var _reload := 0.0


## 한쪽 팔의 뼈 번호와 길이. 기본 자세에서 한 번 잰다.
class Arm:
	var collar := -1
	var upper := -1
	var fore := -1
	var hand := -1
	var collar_at := Vector3.ZERO
	var upper_at := Vector3.ZERO
	var fore_at := Vector3.ZERO
	var hand_at := Vector3.ZERO
	## 장갑의 방향 → 손 뼈의 방향.
	var glove := Basis.IDENTITY
	## 마지막으로 푼 자세: 부모 기준 [빗장뼈, 위팔, 아래팔, 손]의 회전.
	var turns: Array[Quaternion] = [
		Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY, Quaternion.IDENTITY]

	func _init(skeleton: Skeleton3D, bones: Array, glove_rest: Basis) -> void:
		collar = skeleton.find_bone(bones[0])
		upper = skeleton.find_bone(bones[1])
		fore = skeleton.find_bone(bones[2])
		hand = skeleton.find_bone(bones[3])
		if not is_whole():
			return
		collar_at = skeleton.get_bone_rest(collar).origin
		upper_at = skeleton.get_bone_rest(upper).origin
		fore_at = skeleton.get_bone_rest(fore).origin
		hand_at = skeleton.get_bone_rest(hand).origin
		var rest := skeleton.get_bone_global_rest(hand).basis.orthonormalized()
		glove = glove_rest.inverse() * rest

	func is_whole() -> bool:
		return mini(mini(collar, upper), mini(fore, hand)) >= 0

	func length() -> float:
		return fore_at.length() + hand_at.length()

	func write(skeleton: Skeleton3D) -> void:
		skeleton.set_bone_pose_rotation(collar, turns[0])
		skeleton.set_bone_pose_rotation(upper, turns[1])
		skeleton.set_bone_pose_rotation(fore, turns[2])
		skeleton.set_bone_pose_rotation(hand, turns[3])


## frame은 뼈대 좌표를 아바타 좌표로 옮기는 변환(모델의 배율, 방향, 자리).
func _init(skeleton: Skeleton3D, frame: Transform3D) -> void:
	_frame = frame
	_unframe = frame.affine_inverse()
	_right = Arm.new(skeleton, RIGHT_BONES, RIGHT_GLOVE)
	_left = Arm.new(skeleton, LEFT_BONES, LEFT_GLOVE)
	_chest = skeleton.find_bone(CHEST_BONE)
	if _chest >= 0:
		_chest_rest = skeleton.get_bone_global_rest(_chest)
	if not _right.is_whole() or skeleton.get_bone_parent(_right.collar) != _chest:
		_chest = -1


## 뼈의 자세(뼈대 좌표). 장면에 넣지 않은 뼈대(테스트)는 엔진이 계산해 두지 않으므로 부모부터 곱한다.
static func pose_of(skeleton: Skeleton3D, bone: int) -> Transform3D:
	if skeleton.is_inside_tree():
		return skeleton.get_bone_global_pose(bone)
	var made := Transform3D.IDENTITY
	while bone >= 0:
		made = skeleton.get_bone_pose(bone) * made
		bone = skeleton.get_bone_parent(bone)
	return made


## 총 원점에서 총구와 개머리판 끝까지의 앞뒤(m). 떨어진 총이 바닥에 닿는 두 끝이다.
func muzzle_z() -> float:
	return _front


func butt_z() -> float:
	return _butt


## 오른손 뼈에서 본 총의 자리. 쥐고 있는 동안에는 늘 같다.
func in_hand() -> Transform3D:
	return (_grip * Transform3D(_right.glove, Vector3.ZERO)).affine_inverse()


## 필요한 뼈가 다 있는 모델인지. 아니면 원래 동작의 팔을 그대로 쓴다.
func is_ready() -> bool:
	return _chest >= 0 and _right.is_whole() and _left.is_whole()


## 손목 뼈에서 장갑으로, 장갑에서 총으로: 팔꿈치 쪽에서 손목으로 뻗은 손의 자리(총 좌표). roll은 비틀기(도).
## 1인칭의 view_model.gd _aim_arm과 같은 약속이라 같은 무기 데이터가 그대로 맞는다.
static func wrist(elbow: Vector3, at: Vector3, roll: float) -> Transform3D:
	var forward := (at - elbow).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var turned := Basis(side, side.cross(forward), -forward).rotated(forward, deg_to_rad(roll))
	return Transform3D(turned, at)


## 총이 길수록 뒤로 당기고(x) 왼손을 뒤로 옮기는(y) 거리(m). butt은 총 원점에서 개머리판 끝까지,
## support는 왼손 손목의 앞뒤 자리(앞이 음수).
static func fit(butt: float, support: float) -> Vector2:
	var over := maxf(butt + BUTT_AHEAD - support - ARM_REACH, 0.0)
	var pull := minf(over * 0.55, PULL)
	return Vector2(pull, over - pull)


## 든 총이 바뀌었다. model은 총 모델(부품을 움직인다).
func set_weapon(model: Node3D, data: WeaponData) -> void:
	var changed := _data != null
	_data = data
	_mag = model.find_child("mag", true, false) as Node3D
	_action = model.find_child("action", true, false) as Node3D
	_cover = model.find_child("cover", true, false) as Node3D
	var body := model.find_child("body", true, false) as MeshInstance3D
	_butt = body.mesh.get_aabb().end.z if body != null else 0.38
	_front = body.mesh.get_aabb().position.z if body != null else -0.45
	var support := data.support_point
	if _is_long():
		# 긴 총은 뒤로 당기고, 왼손도 덮개의 뒤쪽을 잡는다.
		var moved := fit(_butt, support.z)
		_back = moved.x - _butt - BUTT_AHEAD
		support.z += moved.y
	_grip = wrist(data.grip_elbow, data.grip_point, data.grip_roll)
	_support = wrist(data.support_elbow, support, data.support_roll)
	if data.support_grips:
		_grip = wrist(PISTOL_GRIP[0], PISTOL_GRIP[1], data.grip_roll)
		_support = wrist(PISTOL_SUPPORT[0], PISTOL_SUPPORT[1], data.support_roll)
	_mag_grip = _mag_hold(_mag as MeshInstance3D)
	_reload_time = -1.0
	_reload = 0.0
	_cycle_time = 100.0
	_equip = 1.0 if changed else 0.0
	_solved = false
	_parts_home = false


## 한 발 쐈다.
func shot() -> void:
	_kick = 1.0
	_hot = HOT_TIME
	if _data != null and _data.hand_cycled():
		_cycle_time = -CYCLE_DELAY


## 재장전을 시작하고(true) 끝낸다(false). 이미 하고 있으면 그대로 이어 간다.
func reloading(on: bool) -> void:
	if on and _reload_time < 0.0:
		_reload_time = 0.0
	elif not on:
		_reload_time = -1.0


## 총을 놓친다(쓰러질 때): 하던 재장전을 그만두고 탄창과 부품을 제자리에 끼운 채로 떨어뜨린다.
func let_go() -> void:
	_reload_time = -1.0
	_reload = 0.0
	_cycle_time = 100.0
	_move_parts()
	_show_mag(true, Transform3D.IDENTITY)


## 재장전 자세를 따르는 정도(0~1).
func reload_weight() -> float:
	return _reload * _track.gun


## 시간을 흘린다. 총을 놓기 전에 매 프레임 한 번 부른다.
func advance(delta: float) -> void:
	_hot = maxf(_hot - delta, 0.0)
	_kick = move_toward(_kick, 0.0, delta * KICK_RATE * maxf(_kick, 0.15))
	_equip = move_toward(_equip, 0.0, delta / EQUIP_TIME)
	var want := 1.0 if aiming else (HOT_AIM if _hot > 0.0 else 0.0)
	_aim = move_toward(_aim, want, delta * AIM_RATE)
	var lower := running and not aiming and _hot <= 0.0 and _reload_time < 0.0
	_carry = move_toward(_carry, 1.0 if lower else 0.0, delta * (LOWER_RATE if lower else RAISE_RATE))
	_advance_reload(delta)
	if _cycle_time < 10.0:
		_cycle_time += delta
		_cycle.clear()
		_cycle.sample_cycle(_cycle_time, _data.reload_style == "bolt")


func _advance_reload(delta: float) -> void:
	if _reload_time < 0.0:
		_reload = move_toward(_reload, 0.0, delta * RELEASE_RATE)
		return
	_reload_time += delta
	_reload = move_toward(_reload, 1.0, delta * RELEASE_RATE * 2.0)
	if _data.loads_shells():
		# 몇 발을 넣는지는 모른다. 끝났다는 소식이 올 때까지 한 발씩 넣는다.
		_track.sample_shells(_reload_time, 1000.0, _data.reload_time * 0.5, _data.shell_time)
		return
	# 탄창이 비었는지도 모르므로 비었을 때의 길이로 흘리고, 먼저 끝나면 그 자리에서 푼다.
	var total := _data.reload_time * _data.empty_reload_scale
	_track.sample(_data.reload_style, minf(_reload_time, total), _data.reload_time, total, true)


## 총을 놓고 두 팔을 뻗는다. 동작과 상체 움직임이 끝난 뼈 자세 위에서 부른다.
## solve가 거짓이면 다시 풀지 않고 앞서 푼 팔과 총을 가슴에 매단다: 손은 총에 붙은 채이고 값이 훨씬 싸다.
func apply(skeleton: Skeleton3D, solve := true) -> void:
	_chest_now = pose_of(skeleton, _chest)
	if not solve and _solved:
		_right.write(skeleton)
		_left.write(skeleton)
		gun = _frame * _chest_now * _gun_kept
		return
	var collar := Transform3D(skeleton.get_bone_pose_rotation(_right.collar), _right.collar_at)
	var shoulder := _frame * (_chest_now * (collar * _right.upper_at))
	gun = _place(shoulder)
	_move_parts()
	var pole := RIGHT_POLE.lerp(RIGHT_POLE_AIMED, _aim * (1.0 - _carry))
	var left_pole := LEFT_POLE
	if not _is_long():
		pole = PISTOL_RIGHT_POLE
		left_pole = PISTOL_LEFT_POLE
	_reach(skeleton, _right, gun * _right_wrist(), pole)
	_reach(skeleton, _left, _left_wrist(shoulder), left_pole)
	_gun_kept = (_frame * _chest_now).affine_inverse() * gun
	_solved = true


## 쓰러지는 동안: 마지막으로 푼 두 팔을 weight(0~1)만큼만 남기고 동작의 팔로 넘긴다. 팔이 튀지 않는다.
func fade(skeleton: Skeleton3D, weight: float) -> void:
	if not _solved or weight <= 0.0:
		return
	for arm: Arm in [_right, _left]:
		var bones := [arm.collar, arm.upper, arm.fore, arm.hand]
		for index in bones.size():
			skeleton.set_bone_pose_rotation(bones[index],
				skeleton.get_bone_pose_rotation(bones[index]).slerp(arm.turns[index], weight))


## 총의 자리와 방향. 겨눈 쪽을 기준으로 어깨에 붙이고 자세들을 차례로 섞는다.
func _place(shoulder: Vector3) -> Transform3D:
	var look := Basis(Vector3.RIGHT, pitch)
	var ready := PISTOL_READY
	var aimed := PISTOL_AIMED
	if _data.blade:
		ready = KNIFE_READY
		aimed = KNIFE_READY
	elif _is_long():
		ready = Vector3(READY.x, READY.y, _back)
		aimed = Vector3(AIMED.x, AIMED.y, _back)
	var aim := smoothstep(0.0, 1.0, _aim)
	var offset := ready.lerp(aimed, aim)
	var turn := Vector3(READY_DIP * (1.0 - aim), 0.0, 0.0)
	var reload: Array = RELOAD_LONG if _is_long() else RELOAD_PISTOL
	if _cover != null:
		reload = RELOAD_BELT
	var weight := reload_weight()
	var away := smoothstep(0.0, 1.0, _equip)
	offset += (reload[0] as Vector3) * weight + (EQUIP[0] as Vector3) * away
	turn += (reload[1] as Vector3) * weight + (EQUIP[1] as Vector3) * away
	turn.x += KICK_UP * _kick - 0.05 * _track.bump * _reload
	offset.z += KICK_BACK * _kick
	var made := Transform3D(look * Basis.from_euler(turn), shoulder + look * offset)
	var carry := smoothstep(0.0, 1.0, _carry)
	if carry <= 0.0:
		return made
	# 달릴 때는 위아래로 겨눈 각도를 조금만 따른다.
	var low: Array = LONG_CARRY if _is_long() else PISTOL_CARRY
	var level := Basis(Vector3.RIGHT, pitch * 0.3)
	var down := Transform3D(level * Basis.from_euler(low[1]), shoulder + level * (low[0] as Vector3))
	return made.interpolate_with(down, carry)


## 탄창, 노리쇠(펌프), 덮개를 재장전과 쏜 뒤의 동작에 맞춰 옮긴다. 탄창은 왼손이 옮긴다(_left_wrist).
func _move_parts() -> void:
	var still := _reload <= 0.0 and _cycle_time >= 10.0
	if still and _parts_home:
		return
	_parts_home = still
	var pulled := maxf(_track.pull * _reload, _cycle.pull if _cycle_time < 10.0 else 0.0)
	if _action != null:
		_action.position.z = (PUMP_TRAVEL if _data.hand_cycled() else BOLT_TRAVEL) * pulled
	if _cover != null:
		var opened := Basis(Vector3.RIGHT, COVER_OPEN * _track.cover * _reload)
		_cover.transform = Transform3D(opened, COVER_HINGE - opened * COVER_HINGE)


## 오른손: 손잡이. 볼트액션은 쏜 뒤와 재장전할 때 노리쇠로 간다.
func _right_wrist() -> Transform3D:
	var bolt := maxf(_track.hand_bolt * _reload, _cycle.hand_bolt if _cycle_time < 10.0 else 0.0)
	if bolt <= 0.0:
		return _grip
	var back := maxf(_track.pull * _reload, _cycle.pull if _cycle_time < 10.0 else 0.0)
	var at := _data.bolt_point + Vector3(0.0, 0.0, BOLT_TRAVEL * back)
	var moved := wrist(_data.grip_elbow + (at - _data.grip_point) * 0.6, at, _data.grip_roll)
	return _grip.interpolate_with(moved, bolt)


## 왼손(아바타 기준): 덮개 → 탄창 → 가슴의 주머니 → 새 탄창 → 장전 손잡이 → 덮개.
func _left_wrist(shoulder: Vector3) -> Transform3D:
	if _data.blade:
		var guard := wrist(Vector3(-0.10, -0.25, 0.20), Vector3.ZERO, 250.0)
		return Transform3D(guard.basis, shoulder + FREE_HAND)
	var pumped := 0.0
	if _cycle_time < 10.0 and _data.loads_shells():
		pumped = PUMP_TRAVEL * _cycle.pull
	var hold := _support.translated(Vector3(0.0, 0.0, pumped))
	if _reload <= 0.0:
		_show_mag(true, Transform3D.IDENTITY)
		return gun * hold
	var pouch := _pouch()
	var hand := _track.hand * _reload
	if _data.loads_shells():
		var port := wrist(_data.support_elbow, FEED_PORT + FEED_PUSH * _track.push, MAG_HAND_ROLL)
		return (gun * hold).interpolate_with(
			pouch.interpolate_with(gun * port, _track.feed), hand)
	var on_mag := pouch.interpolate_with(gun * _mag_grip, 1.0 - _track.drop * _reload)
	_show_mag(_track.mag_shown, gun.affine_inverse() * on_mag * _mag_grip.affine_inverse())
	var made := (gun * hold).interpolate_with(on_mag, hand)
	if _track.lid > 0.0:
		var opened := Basis(Vector3.RIGHT, COVER_OPEN * _track.cover * _reload)
		var lid := COVER_HINGE + opened * (COVER_HAND - COVER_HINGE)
		made = made.interpolate_with(
			gun * wrist(_data.support_elbow, lid, MAG_HAND_ROLL), _track.lid * _reload)
	if _track.hand_action > 0.0:
		var handle := _data.rack_point + Vector3(0.0, 0.0, BOLT_TRAVEL * _track.pull)
		made = made.interpolate_with(
			gun * wrist(_data.support_elbow, handle, MAG_HAND_ROLL), _track.hand_action * _reload)
	return made


## 빠진 탄창은 왼손에 쥔 채 함께 움직인다. moved는 총 좌표에서 탄창이 옮겨 간 변환.
func _show_mag(shown: bool, moved: Transform3D) -> void:
	if _mag == null:
		return
	_mag.visible = shown
	_mag.transform = moved if _track.drop > 0.0 and _reload > 0.0 else Transform3D.IDENTITY


## 가슴 앞 탄창 주머니에 넣은 손(아바타 기준). 가슴이 돌고 굽는 대로 따라간다.
func _pouch() -> Transform3D:
	var moved := _chest_now * _chest_rest.affine_inverse()
	var turned := (_frame.basis * moved.basis).orthonormalized() * POUCH_HAND
	return Transform3D(turned.orthonormalized(), _frame * (moved * POUCH))


## 팔 하나를 target(아바타 기준 손목)까지 뻗는다. pole은 팔꿈치가 향하는 쪽.
func _reach(skeleton: Skeleton3D, arm: Arm, target: Transform3D, pole: Vector3) -> void:
	var to := _unframe * target.origin
	var out := (_unframe.basis * pole).normalized()
	var turned := (_unframe.basis * target.basis).orthonormalized() * arm.glove
	var above := Transform3D(_chest_now.basis.orthonormalized(), _chest_now.origin)
	var root := above * arm.collar_at
	arm.turns[0] = skeleton.get_bone_pose_rotation(arm.collar)
	var collar := above.basis * Basis(arm.turns[0])
	var joint := root + collar * arm.upper_at
	var reach := arm.length() * 0.985
	var short := joint.distance_to(to) - reach
	if short > 0.0:
		# 팔이 모자라면 어깨가 먼저 따라 나간다.
		var bone := joint - root
		var wanted := bone.normalized().slerp((to - joint).normalized(),
			minf(short / bone.length() * 1.3, SHOULDER_GIVE))
		collar = Basis(Quaternion(bone.normalized(), wanted.normalized())) * collar
		arm.turns[0] = (above.basis.inverse() * collar).get_rotation_quaternion()
		joint = root + collar * arm.upper_at
	var first := arm.fore_at.length()
	var second := arm.hand_at.length()
	var line := to - joint
	var span := clampf(line.length(), absf(first - second) + 0.001, first + second - 0.0005)
	line = line.normalized()
	var lean := (first * first + span * span - second * second) / (2.0 * first * span)
	var bend := (out - line * out.dot(line)).normalized()
	var elbow := joint + (line * lean + bend * sqrt(maxf(1.0 - lean * lean, 0.0))) * first
	# 지금 동작의 팔에서 가장 조금만 돌린다: 비틀림이 없어 소매가 꼬이지 않는다.
	var upper := collar * Basis(skeleton.get_bone_pose_rotation(arm.upper))
	upper = Basis(Quaternion((upper * arm.fore_at).normalized(), (elbow - joint).normalized())) * upper
	var fore := upper * Basis(skeleton.get_bone_pose_rotation(arm.fore))
	fore = Basis(Quaternion((fore * arm.hand_at).normalized(),
		(joint + line * span - elbow).normalized())) * fore
	arm.turns[1] = (collar.inverse() * upper).get_rotation_quaternion()
	arm.turns[2] = (upper.inverse() * fore).get_rotation_quaternion()
	arm.turns[3] = (fore.inverse() * turned).get_rotation_quaternion()
	arm.write(skeleton)


## 어깨에 개머리판을 붙이는 총인지(권총과 칼은 아니다).
func _is_long() -> bool:
	return not _data.blade and not _data.support_grips


## 탄창 아랫부분을 쥐는 손목(총 좌표).
func _mag_hold(mag: MeshInstance3D) -> Transform3D:
	if mag == null or mag.mesh == null:
		return _support
	var box := mag.mesh.get_aabb()
	var low := box.position + Vector3(box.size.x * 0.5, minf(box.size.y * 0.35, 0.06),
		box.size.z * 0.5)
	var at := low + MAG_HAND
	var roll := _data.support_roll if _data.support_grips else MAG_HAND_ROLL
	return wrist(_data.support_elbow + (at - _data.support_point) * 0.75, at, roll)
