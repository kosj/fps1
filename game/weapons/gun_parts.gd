extends RefCounted
## 1인칭 총의 움직이는 부품과 그것을 만지는 두 손: 노리쇠와 장전 손잡이, 탄창, 덮개, 실린더, 두 팔, 손에 쥔 산탄.
## 무엇이 언제 움직이는지는 reload_track.gd와 recoil_rig.gd가, 탄창이 지나는 길은 reload_poses.gd가 정한다.
## 손은 부품에 붙어 다닌다: 탄창을 쥐면 탄창이 가는 대로, 노리쇠를 쥐면 노리쇠와 함께 움직인다.

const MotionCurve := preload("res://game/weapons/motion_curve.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const ReloadPoses := preload("res://game/weapons/reload_poses.gd")
const CylinderRig := preload("res://game/weapons/cylinder_rig.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const ActionSplit := preload("res://game/weapons/action_split.gd")
const AmmoBelt := preload("res://game/weapons/ammo_belt.gd")
## 리볼버의 장전기를 든 손이 화면 밖까지 내려가는 양.
const LOADER_DROP := Vector3(-0.06, -0.36, 0.12)
## 탄창을 쥔 왼손: 탄창 아랫부분에서 손목까지의 거리와 손 비틀기(도. 손바닥이 탄창 왼쪽을 감싼다).
const MAG_HAND := Vector3(-0.045, -0.03, 0.085)
const MAG_HAND_ROLL := 252.0
## 산탄을 넣는 왼손: 주머니 자리, 장전구 앞, 밀어 넣는 방향, 오가는 길의 휨.
const FEED_POCKET := Vector3(-0.16, -0.4, 0.14)
const FEED_PORT := Vector3(-0.035, -0.115, 0.075)
const FEED_PUSH := Vector3(0.006, 0.03, -0.045)
const FEED_ARC := Vector3(-0.05, 0.03, -0.02)
## 경기관총 덮개: 앞쪽 경첩, 연 각도(라디안), 닫힌 덮개의 왼쪽 옆을 잡는 왼손 손목(덮개를 따라 돈다).
const COVER_HINGE := Vector3(0.0, 0.044, -0.196)
const COVER_OPEN := -1.05
const COVER_HAND := Vector3(-0.085, 0.01, 0.06)
## 손으로 넘기는 총의 펌프·노리쇠가 뒤로 가는 거리(m)와, 노리쇠 손잡이를 들어 올리는 각도, 총열 축의 높이.
const HAND_TRAVEL := 0.075
const BOLT_LIFT := 1.05
const BORE := Vector3(0.0, 0.012, 0.0)
## 노리쇠와 따로 노는 장전 손잡이가 당겨지는 거리(m).
const HANDLE_TRAVEL := 0.06
## AR 계열의 장전 손잡이(리시버 뒤끝)를 당기는 왼손 손목.
const CHARGE_POINT := Vector3(-0.055, 0.0, 0.17)
## 손이 덮개에서 탄창이나 손잡이로 옮겨 갈 때 총 밖으로 도는 길의 휨.
const REACH_ARC := Vector3(-0.055, -0.035, 0.02)
## 아직 총을 잡지 않은 왼손의 자리(받치는 자리에서): 꺼낼 때 뒤늦게 올라와 잡는다.
const LOOSE_HAND := Vector3(-0.16, -0.24, 0.16)
const LOOSE_ARC := Vector3(-0.07, 0.02, -0.03)
## 총이 튈 때 팔꿈치가 몸에 남는 몫. 1이면 팔꿈치는 그대로 있고 손만 총을 따라간다.
const ELBOW_STAYS := 0.75

## 탄창이 제 무게로 떨어지기 시작한 프레임에만 true. view_model.gd가 떨어지는 탄창을 만든다.
var mag_let_go := false
var mag: Node3D
var arm_right: Node3D
## 지금 총에 쓰는 왼손.
var arm_left: Node3D
## 왼손에 쥔 산탄 한 발(한 발씩 넣는 총에서만 보인다).
var hand_shell: Node3D
## 리볼버의 실린더와 공이치기(다른 총은 null).
var cylinder: CylinderRig
## 경기관총의 탄띠(다른 총은 null).
var belt: AmmoBelt

var _data: WeaponData
var _action: Node3D
## 노리쇠와 따로 움직이는 장전 손잡이(없으면 null: 손잡이가 노리쇠에 붙어 함께 오간다).
var _handle: Node3D
var _cover: Node3D
var _mag_rest := Vector3.ZERO
var _action_rest := Vector3.ZERO
## 재장전할 때 왼손이 탄창을 쥐는 자리와, 탄창이 기울 때의 축(탄창 윗부분).
var _mag_hand := Vector3.ZERO
var _mag_top := Vector3.ZERO
## 이번 재장전에서 다 쓴 탄창이 제 무게로 떨어지는지와, 이미 떨어졌는지.
var _falls := false
var _dropped := false


## 새 총 모델에서 부품을 찾는다. 재질과 부착물을 입힌 뒤에 부른다.
func bind(model: Node3D, data: WeaponData) -> void:
	_data = data
	mag = model.find_child("mag", true, false) as Node3D
	_action = model.find_child("action", true, false) as Node3D
	_handle = null
	var bolt := model.find_child("bolt", true, false) as Node3D
	if bolt != null:
		# 모델이 노리쇠를 따로 담고 있으면 action은 장전 손잡이다.
		_handle = _action
		_action = bolt
	elif data.loose_handle and _action is MeshInstance3D:
		_handle = ActionSplit.take_handle(_action as MeshInstance3D)
	_cover = model.find_child("cover", true, false) as Node3D
	_mag_rest = mag.position if mag != null else Vector3.ZERO
	_action_rest = _action.position if _action != null else Vector3.ZERO
	cylinder = CylinderRig.of(model)
	_mag_hand = _mag_hold(mag as MeshInstance3D) if cylinder == null else cylinder.hand_hold()
	_mag_top = _top_of(mag as MeshInstance3D)
	belt = AmmoBelt.of(mag as MeshInstance3D) if data.link_point != Vector3.ZERO else null


## kick은 반동으로 총이 옮겨 간 만큼(총 좌표), bolt는 쏠 때 노리쇠가 밀린 정도, grab은 왼손이 총에 얹힌 정도,
## sprint는 달리기 자세로 넘어간 정도(권총은 달릴 때 한 손으로 든다).
func update(
	track: ReloadTrack, weight: float, bolt: float, kick: Transform3D, grab: float, sprint: float,
	delta: float
) -> void:
	var held := _place_mag(track, weight)
	var by_hand := _data != null and _data.hand_cycled()
	var cycles := _data.bolt_travel() if _data != null else 0.0
	# 손으로 당기는 거리. 쏠 때 보이는 노리쇠가 없는 경기관총도 손잡이는 당긴다.
	var travel := HAND_TRAVEL if by_hand else (cycles if cycles > 0.0 else HANDLE_TRAVEL)
	var slid := maxf(bolt * cycles, track.pull * travel)
	if _action != null:
		var turned := Basis(Vector3.BACK, BOLT_LIFT * track.lift)
		_action.transform = Transform3D(
			turned, _action_rest + BORE - turned * BORE + Vector3(0.0, 0.0, slid))
	if _handle != null:
		_handle.position = Vector3(0.0, 0.0, HANDLE_TRAVEL * track.handle)
	if _cover != null:
		var turned := Basis(Vector3.RIGHT, COVER_OPEN * track.cover * weight)
		_cover.transform = Transform3D(turned, COVER_HINGE - turned * COVER_HINGE)
	if belt != null:
		belt.update(delta)
	if cylinder != null:
		cylinder.update(track, weight, LOADER_DROP * track.drop * weight, delta)
	if arm_right == null or _data == null:
		return
	# 팔꿈치는 몸에 남고 손만 총을 따라 튄다.
	var stays := kick.affine_inverse()
	if _data.support_grips:
		grab *= 1.0 - smoothstep(0.15, 0.9, sprint)
	_place_left(track, weight, held, slid if by_hand and _data.loads_shells() else 0.0,
		stays, grab)
	var grip := _data.grip_point.lerp(_data.bolt_point
		+ Vector3(0.0, 0.03 * track.lift, travel * track.pull), track.hand_bolt)
	var elbow := _data.grip_elbow + (grip - _data.grip_point) * 0.6
	_aim(arm_right, elbow.lerp(stays * elbow, ELBOW_STAYS), grip, _data.grip_roll)


## 탄창을 제 길로 옮기고, 손이 따라갈 자리(탄창이 꽂힌 자리에서 옮겨 간 만큼)를 돌려준다.
func _place_mag(track: ReloadTrack, weight: float) -> Transform3D:
	mag_let_go = false
	var poses := ReloadPoses.of(_data.reload_style) if _data != null else {}
	if mag == null or cylinder != null or poses.is_empty() or (poses["mag"] as Array).is_empty():
		return Transform3D.IDENTITY
	if weight <= 0.0:
		mag.transform = Transform3D(Basis.IDENTITY, _mag_rest)
		mag.visible = true
		return Transform3D.IDENTITY
	var rows: Array = poses["mag"]
	var swap := float(poses["swap"])
	var at := track.now
	var gone := not track.mag_shown
	var hand_at := at
	if _falls:
		# 다 쓴 탄창은 제 무게로 떨어지고, 왼손은 그사이 새 탄창을 가지러 간다.
		var free := float(poses["free"])
		if at >= free and not _dropped:
			_dropped = true
			mag_let_go = true
		gone = at >= free and at < swap
		hand_at = maxf(at, swap)
		# 떨어지는 프레임에는 꽂혀 있던 자리에 둔다: 떨어지는 탄창이 거기서 시작한다.
		at = 0.0 if at < free or mag_let_go else hand_at
	mag.transform = _along(rows, at, weight) * Transform3D(Basis.IDENTITY, _mag_rest)
	mag.visible = not gone or weight < 1.0
	return _along(rows, hand_at, weight)


func _along(rows: Array, at: float, weight: float) -> Transform3D:
	var turned := Basis.from_euler(MotionCurve.turn(rows, at) * weight)
	return Transform3D(
		turned, _mag_top - turned * _mag_top + MotionCurve.move(rows, at) * weight)


## 왼손: 총열 덮개 → 탄창(탄창이 가는 대로) → 덮개·장전 손잡이·멈치 → 총열 덮개. 옮겨 갈 때는 곧장 가지 않고
## 총 밖으로 돌아간다. held는 탄창이 옮겨 간 자리, pumped는 펌프를 따라 뒤로 간 거리(m).
func _place_left(
	track: ReloadTrack, weight: float, held: Transform3D, pumped: float, stays: Transform3D,
	grab: float
) -> void:
	var rest: Vector3 = _data.support_point
	var hand := rest + Vector3(0.0, 0.0, pumped)
	var roll := _data.support_roll
	var tilt := Basis.IDENTITY
	if grab < 1.0:
		hand += LOOSE_HAND * (1.0 - grab) + LOOSE_ARC * sin(PI * grab)
	if weight > 0.0:
		var on_mag := track.hand * weight
		if _data.loads_shells():
			var feed := FEED_POCKET.lerp(FEED_PORT, track.feed) + FEED_PUSH * track.push
			hand = hand.lerp(feed + FEED_ARC * sin(PI * track.feed), on_mag)
		else:
			var at := held * _mag_hand if cylinder == null \
				else _mag_hand + LOADER_DROP * track.drop * weight
			hand = hand.lerp(at, on_mag) + REACH_ARC * sin(PI * on_mag)
			roll = lerpf(roll, MAG_HAND_ROLL, on_mag * float(not _data.support_grips))
			tilt = Basis.IDENTITY.slerp(held.basis.orthonormalized(), on_mag * 0.8)
			var lid := track.lid * weight
			var opened := Basis(Vector3.RIGHT, COVER_OPEN * track.cover * weight)
			hand = hand.lerp(COVER_HINGE + opened * (COVER_HAND - COVER_HINGE), lid)
			var racking := track.hand_action * weight
			var handle := _data.rack_point + Vector3(0.0, 0.0, HANDLE_TRAVEL * track.handle)
			if _data.reload_style == "slap":
				# 손바닥이 멈치 앞에서 멈칫했다가 친다. 처음 꺼냈을 때는 뒤끝의 장전 손잡이를 당긴다.
				handle.x -= 0.05 * (1.0 - smoothstep(0.40, 0.48, track.racking))
				if track.racking < 0.0:
					handle = CHARGE_POINT + Vector3(0.0, 0.0, HANDLE_TRAVEL * track.handle)
			hand = hand.lerp(handle, racking) + REACH_ARC * 0.6 * sin(PI * racking)
			roll = lerpf(roll, MAG_HAND_ROLL, maxf(lid, racking))
	if hand_shell != null:
		hand_shell.visible = track.shell_shown and weight >= 1.0
	var elbow := _data.support_elbow + (hand - rest) * 0.75
	_aim(arm_left, elbow.lerp(stays * elbow, ELBOW_STAYS), hand, roll, tilt)


## 쏘았다: 실린더가 한 칸 돌고, 탄띠가 한 칸 들어간다.
func fire() -> void:
	if cylinder != null:
		cylinder.fire()
	if belt != null:
		belt.feed()


## 재장전을 시작했다. empty면 다 쓴 탄창을 떨어뜨린다.
func begin_reload(empty: bool) -> void:
	var poses := ReloadPoses.of(_data.reload_style)
	_falls = float(poses["free"]) >= 0.0 and (empty or bool(poses["always"]))
	_dropped = false


## 팔 모델(원점이 손목, -Z가 손끝 방향)을 팔꿈치에서 손 위치로 뻗게 놓는다. tilt는 쥔 것과 함께 손을 더 돌린다.
static func _aim(
	arm: Node3D, elbow: Vector3, hand: Vector3, roll_deg: float, tilt := Basis.IDENTITY
) -> void:
	if arm == null:
		return
	var forward := (hand - elbow).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var up := side.cross(forward)
	var basis := Basis(side, up, -forward).rotated(forward, deg_to_rad(roll_deg))
	arm.transform = Transform3D(tilt * basis, hand)


## 탄창 아랫부분을 쥐는 손목 자리(총 모델 좌표).
static func _mag_hold(shape: MeshInstance3D) -> Vector3:
	if shape == null or shape.mesh == null:
		return Vector3.ZERO
	var box := shape.mesh.get_aabb()
	var low := box.position + Vector3(box.size.x * 0.5, minf(box.size.y * 0.35, 0.06),
		box.size.z * 0.5)
	return low + MAG_HAND


static func _top_of(shape: MeshInstance3D) -> Vector3:
	if shape == null or shape.mesh == null:
		return Vector3.ZERO
	var box := shape.mesh.get_aabb()
	return box.get_center() + Vector3(0.0, box.size.y * 0.4, 0.0)
