extends Node3D
## 1인칭 무기 모델과 프로시저럴 애니메이션.
## 흔들림, 보행 흔들림, 반동, 정조준 전환, 달리기 자세, 재장전 동작을 스프링과 보간으로 만든다.
## 정조준하면 조준선이 화면 한가운데(탄이 가는 곳)에서 벗어나지 않게 좌우·상하 흔들림을 거의 없애고,
## 반동은 총이 눈 쪽으로 밀리는 것으로만 보인다.
## 재장전과 펌프·노리쇠의 순서는 reload_track.gd가 정하고, 여기서 총·탄창·두 손의 위치로 바꾼다.
## 모델은 tools/asset_pipeline/build_weapons.py로 만든 GLB이고, 없으면 임시 상자 모델을 쓴다.

const AssetPack := preload("res://game/core/asset_pack.gd")
const Spring := preload("res://game/core/spring.gd")
const GunLook := preload("res://game/weapons/gun_look.gd")
const HeldDepth := preload("res://game/weapons/held_depth.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const CylinderRig := preload("res://game/weapons/cylinder_rig.gd")
const ThrowRig := preload("res://game/weapons/throw_rig.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const HIP_POSITION := Vector3(0.17, -0.17, -0.3)
const ADS_POSITION := Vector3(0.0, -0.085, -0.2)
const SPRINT_ROTATION := Vector3(-0.2, 0.55, 0.1)
## 달리기 자세로 들어가는 빠르기(1/초). 나오는 데는 무기의 sprint_out만큼 걸린다(쏠 수 있는 때와 같다).
const SPRINT_IN := 6.0
## 재장전 자세: 무기 방식마다 [옮기기(m), 돌리기(라디안)]. 탄창과 장전구가 보이게 기울인다.
const RELOAD_POSES := {
	"mag": [Vector3(-0.06, 0.05, 0.0), Vector3(0.26, 0.32, -0.55)],
	"pistol": [Vector3(-0.07, 0.1, 0.0), Vector3(0.42, 0.42, -0.6)],
	"revolver": [Vector3(-0.09, 0.1, 0.02), Vector3(0.5, 0.3, -0.22)],
	"bolt": [Vector3(-0.05, 0.04, 0.0), Vector3(0.18, 0.26, -0.42)],
	"belt": [Vector3(-0.07, -0.03, -0.02), Vector3(0.02, 0.34, 0.12)],
	"shells": [Vector3(-0.05, 0.05, 0.02), Vector3(0.34, 0.32, -0.75)],
}
## 정조준한 채 재장전하면 총을 이만큼만 기울인다.
const RELOAD_ADS_SHARE := 0.45
## 탄창이 꽂히거나 노리쇠가 닫힐 때 총이 울리는 양.
const BUMP_MOVE := Vector3(0.0, 0.012, 0.006)
const BUMP_TURN := Vector3(0.05, 0.0, 0.04)
## 빠진 탄창이 화면 밖까지 내려가는 양과, 재장전을 끊었을 때 자세를 푸는 빠르기(1/초).
const MAG_DROP := Vector3(-0.06, -0.36, 0.12)
const RELOAD_RELEASE := 7.0
## 탄창을 쥔 왼손: 탄창 아랫부분에서 손목까지의 거리와 손 비틀기(도. 손바닥이 탄창 왼쪽을 감싼다).
const MAG_HAND := Vector3(-0.045, -0.03, 0.085)
const MAG_HAND_ROLL := 252.0
## 산탄을 넣는 왼손: 주머니 자리, 장전구 앞, 밀어 넣는 방향.
const FEED_POCKET := Vector3(-0.16, -0.4, 0.14)
const FEED_PORT := Vector3(-0.035, -0.115, 0.075)
const FEED_PUSH := Vector3(0.006, 0.03, -0.045)
## 경기관총 덮개: 앞쪽 경첩, 연 각도(라디안), 닫힌 덮개의 왼쪽 옆을 잡는 왼손 손목(덮개를 따라 돈다).
const COVER_HINGE := Vector3(0.0, 0.044, -0.196)
const COVER_OPEN := -1.05
const COVER_HAND := Vector3(-0.085, 0.01, 0.06)
## 근접 공격: 총을 왼쪽 앞으로 휘둘러 개머리판 쪽으로 친다.
const MELEE_TIME := 0.38
const MELEE_REACH := Vector3(-0.09, 0.03, -0.17)
const MELEE_TWIST := Vector3(0.25, 0.85, 0.55)
## 수류탄을 던지는 동안 총을 오른쪽 아래로 내려 비켜 둔다.
const THROW_DIP := Vector3(0.06, -0.3, 0.06)
const THROW_DIP_TILT := Vector3(-0.7, 0.3, 0.4)
## 무기를 꺼내는 자세: 아래에서 올라온다.
const EQUIP_DIP := Vector3(0.03, -0.3, 0.08)
const EQUIP_TILT := Vector3(-0.75, 0.25, 0.35)
## 벽 앞에서 총을 물리는 자세. 정조준 중에는 뒤로만 당긴다(조준선이 어긋나지 않게).
const WALL_MOVE := Vector3(-0.02, -0.04, 0.15)
const WALL_TILT := Vector3(0.5, 0.42, 0.18)
const WALL_ADS_PULL := 0.05
const WALL_SPEED := 12.0
## 정조준 중에 남기는 흔들림: 시선·보행에 따른 상하좌우, 반동으로 밀리는 앞뒤, 반동 회전.
const ADS_SWAY := 0.05
const ADS_KICK := 0.75
const ADS_TURN := 0.02
const MUZZLE_POSITION := GunLook.MUZZLE_POSITION
const FLASH_TIME := 0.045
const SUPPRESSED_FLASH := 0.3
## 정조준 중에는 총구 화염이 목표를 가리지 않게 줄인다: 불길(배율 1에서 FLASH_REACH m)이 조준선 아래에 머문다.
## 조준선이 총열에 붙은 권총은 LEAST_FLASH보다 작아지지 않는다.
const ADS_FLASH := 0.6
const FLASH_REACH := 0.17
const LEAST_FLASH := 0.4
## 노리쇠·슬라이드와 펌프·볼트가 뒤로 가는 거리(m).
const ACTION_TRAVEL := 0.035
const HAND_TRAVEL := 0.075
## 손으로 넘기는 총(펌프, 볼트액션)은 쏜 뒤 이만큼 있다가 넘긴다(player_audio.gd의 소리와 같은 값).
const CYCLE_DELAY := 0.24
const ARMS := "res://game/weapons/models/arms.glb"
const Effects := preload("res://game/fx/effects.gd")
const SideGlow := preload("res://game/weapons/side_glow.gd")
const Options := preload("res://game/core/options.gd")
const EJECT_TIME := 0.09
const EJECT_PORT := Vector3(0.03, 0.02, -0.08)

var aim_blend := 0.0
var sprint_target := 0.0
var move_speed := 0.0
var on_floor := true
## 눈앞의 벽이 얼마나 가까운지(0~1). player_feedback.gd가 매 프레임 넣는다.
var wall_push := 0.0

var _position_spring := Spring.new(170.0, 17.0)
var _rotation_spring := Spring.new(150.0, 15.0)
var _sprint_blend := 0.0
var _sprint_out := 0.2
var _bob_time := 0.0
var _idle_time := 0.0
var _was_on_floor := true
var _wall := 0.0
var _melee_left := 0.0
var _equip_left := 0.0
var _equip_total := 1.0
var _flash_left := 0.0
var _muzzle_light: OmniLight3D
var _muzzle_mesh: Node3D
## 정조준하고 쏠 때 총구 양옆으로 번지는 빛.
var _glow: SideGlow
var _shells: CPUParticles3D
var _eject_left := 0.0
var _model: Node3D
var _placeholder: Node3D
var _data: WeaponData
var _arm_right: Node3D
var _arm_left: Node3D
var _arm_left_grip: Node3D
## 지금 총에 쓰는 왼손(_arm_left 또는 _arm_left_grip).
var _left_active: Node3D
var _mag: Node3D
var _action: Node3D
var _cover: Node3D
## 리볼버의 실린더와 공이치기(다른 총은 null).
var _cylinder: CylinderRig
## 왼손에 쥔 산탄 한 발(한 발씩 넣는 총에서만 보인다).
var _hand_shell: Node3D
var _mag_rest := Vector3.ZERO
var _action_rest := Vector3.ZERO
## 재장전할 때 왼손이 탄창을 쥐는 자리.
var _mag_hand := Vector3.ZERO
var _action_kick := 0.0
var _track := ReloadTrack.new()
var _reload_time := -1.0
var _reload_total := 1.0
var _reload_empty := false
## 재장전 자세를 얼마나 따르는지. 끊으면 0으로 풀린다.
var _reload_weight := 0.0
## 쏜 뒤 손으로 넘기는 동작의 시각(초). 큰 값은 하지 않는 중.
var _cycle_time := 100.0
var _ads_position := ADS_POSITION
var _ads_tilt := 0.0
var _hip_position := HIP_POSITION
var _hide_when_aimed := false
## 총구 불빛 세기. 소음기는 화염이 거의 없다.
var _flash_energy := 2.5
## 수류탄 던지는 팔(처음 던질 때 만든다). 총과 따로 움직이도록 총의 형제로 붙인다.
var _throw_rig: ThrowRig


func _ready() -> void:
	position = HIP_POSITION
	add_to_group(&"own_gun")
	add_to_group(&"late_assets")
	_build_muzzle_flash()
	if _model == null:
		_build_placeholder_rifle()


## 장비 화면에서 위장을 바꿨다: 들고 있던 총을 다시 입힌다.
func repaint() -> void:
	if _model != null:
		GunLook.dress(_model, _data, true)


## 늦게 받은 총 모델이 왔다(asset_pack.gd). 대신 든 소총을 바꿔 든다.
func late_asset(pack: String) -> void:
	if _data != null and pack == GunModels.pack_of(_data.model_path):
		set_weapon(_data)


## 무기 데이터에 맞는 모델로 바꾼다. 모델이 없는 데이터면 임시 상자 모델을 유지한다.
func set_weapon(data: Resource) -> void:
	_data = data as WeaponData
	_reload_time = -1.0
	_reload_weight = 0.0
	_cycle_time = 100.0
	_sprint_out = _data.sprint_out
	if _data.model == null:
		return
	if _model != null:
		_model.queue_free()
	if _placeholder != null:
		_placeholder.queue_free()
		_placeholder = null
	_model = _data.model.instantiate() as Node3D
	_model.position.y = GunModels.lift(_data.model_path, _data.sight_height)
	add_child(_model)
	_mag = _model.find_child("mag", true, false) as Node3D
	_action = _model.find_child("action", true, false) as Node3D
	_cover = _model.find_child("cover", true, false) as Node3D
	_mag_rest = _mag.position if _mag != null else Vector3.ZERO
	_action_rest = _action.position if _action != null else Vector3.ZERO
	# 부착물(조준경, 총구 장치, 확장 탄창)과 재질. 총구 장치를 달면 화염이 그 끝으로 옮겨 간다.
	var muzzle_at := GunLook.prepare(_model, _data, true)
	_cylinder = CylinderRig.of(_model)
	_mag_hand = _mag_hold(_mag as MeshInstance3D) if _cylinder == null else _cylinder.hand_hold()
	_flash_energy = 0.4 if _data.suppressed else 2.5
	if _muzzle_mesh != null:
		_muzzle_mesh.position = muzzle_at
		_muzzle_light.position = muzzle_at
	_place_arms()
	_hip_position = HIP_POSITION + _data.hip_offset
	_ads_tilt = deg_to_rad(_data.aim_tilt)
	_ads_position = aimed_position(_data)
	_hide_when_aimed = _data.hide_when_aimed


## 정조준한 총의 자리(카메라 기준). 조준선(또는 aim_tilt만큼 든 총의 구슬)이 화면 가운데에 온다.
static func aimed_position(data: WeaponData) -> Vector3:
	var bead := Vector3(0.0, data.sight_height, -data.bead_distance)
	var turned := Basis(Vector3.RIGHT, deg_to_rad(data.aim_tilt)) * bead
	return Vector3(0.0, 0.0, -data.aim_distance - data.bead_distance) - turned


## 마우스 이동량(픽셀)을 받아 총이 시선을 살짝 늦게 따라오게 한다.
func add_look_delta(relative: Vector2) -> void:
	var push := Vector3(-relative.x, relative.y, 0.0) * 0.0025
	_position_spring.add_impulse(push.limit_length(0.6))


func kick(kick_deg: Vector2) -> void:
	var weight := clampf(absf(kick_deg.y), 0.0, 4.0)
	_position_spring.add_impulse(Vector3(0.0, 0.1, 0.5 + weight * 0.2))
	var pitch := deg_to_rad(kick_deg.y) * 20.0
	var yaw := deg_to_rad(-kick_deg.x) * 20.0
	_rotation_spring.add_impulse(Vector3(pitch, yaw, 0.0))
	_flash_left = FLASH_TIME
	if _cylinder != null:
		_cylinder.fire()
	elif _data != null and _data.hand_cycled():
		_cycle_time = -CYCLE_DELAY
	else:
		_action_kick = 1.0
		_eject_left = EJECT_TIME
	Effects.show_flash(_muzzle_mesh)
	var flash := SUPPRESSED_FLASH if _data != null and _data.suppressed else 1.0
	_muzzle_mesh.scale *= flash
	if _data != null:
		var gap := _data.sight_height - _muzzle_mesh.position.y
		_muzzle_mesh.scale = Vector3.ONE * flash_scale(_muzzle_mesh.scale.x, gap, aim_blend)
		var glow := SideGlow.QUIET if _data.suppressed else 1.0
		glow *= SideGlow.CALM if Options.on("calm_flashes") else 1.0
		_glow.flash(_muzzle_mesh.position, gap, aim_blend, glow)


## 총구 화염의 배율. gap은 총구에서 조준선까지의 높이(m), aimed는 정조준한 정도(0~1).
static func flash_scale(full: float, gap: float, aimed: float) -> float:
	var small := minf(full * ADS_FLASH, maxf(gap / FLASH_REACH, LEAST_FLASH))
	return lerpf(full, small, aimed)


## 재장전 시작. duration은 이번 재장전의 길이(초), empty는 약실까지 비었는지.
func play_reload(duration: float, empty := false) -> void:
	_reload_total = maxf(duration, 0.01)
	_reload_time = 0.0
	_reload_empty = empty


## 재장전을 끊었다(한 발씩 넣다가 쏘거나 무기를 바꿈). 자세를 부드럽게 푼다.
func stop_reload() -> void:
	_reload_time = -1.0


## 무기를 바꿔 꺼낸다. duration초 뒤에 쏠 수 있다.
func play_equip(duration: float) -> void:
	_equip_total = maxf(duration, 0.01)
	_equip_left = _equip_total


func play_melee() -> void:
	_melee_left = MELEE_TIME


## 수류탄 던지기. release는 누른 뒤 손을 놓을 때까지(초): 실제로 수류탄이 나가는 순간과 맞춘다.
func play_throw(kind: String, release: float) -> void:
	if _throw_rig == null:
		_throw_rig = ThrowRig.new()
		var holder: Node = get_parent() if get_parent() != null else self
		holder.add_child(_throw_rig)
	_throw_rig.play(kind, release)


## 수류탄을 젖힌 채 들고 있는지(버튼을 누르고 있는 동안).
func hold_throw(held: bool) -> void:
	if _throw_rig != null:
		_throw_rig.held = held


func _process(delta: float) -> void:
	_advance(delta)
	_place_gun(delta)
	_place_parts(delta)

	_flash_left = maxf(_flash_left - delta, 0.0)
	var flashing := _flash_left > 0.0
	_muzzle_mesh.visible = flashing
	_glow.visible = _glow.visible and flashing
	_eject_left = maxf(_eject_left - delta, 0.0)
	_shells.emitting = _eject_left > 0.0
	_muzzle_light.light_energy = _flash_energy if flashing else 0.0


## 재장전과 펌프·노리쇠의 순서를 진행해 _track을 채운다.
func _advance(delta: float) -> void:
	if _reload_time >= 0.0:
		_reload_time += delta
		if _reload_time >= _reload_total:
			_reload_time = -1.0
	if _reload_time >= 0.0:
		_reload_weight = 1.0
		if _data.loads_shells():
			_track.sample_shells(
				_reload_time, _reload_total, _data.reload_time * 0.5, _data.shell_time)
		else:
			_track.sample(_data.reload_style, _reload_time, _data.reload_time, _reload_total,
				_reload_empty)
	else:
		_reload_weight = move_toward(_reload_weight, 0.0, delta * RELOAD_RELEASE)
		if _reload_weight <= 0.0:
			_track.clear()
	if _cycle_time < 10.0:
		var before := _cycle_time
		_cycle_time += delta
		_track.sample_cycle(_cycle_time, _data.reload_style == "bolt")
		if before < 0.1 and _cycle_time >= 0.1:
			_eject_left = EJECT_TIME


func _place_gun(delta: float) -> void:
	var leaving := 1.0 / maxf(_sprint_out, 0.05)
	_sprint_blend = move_toward(
		_sprint_blend, sprint_target, delta * (SPRINT_IN if sprint_target > 0.0 else leaving))
	var aim := smoothstep(0.0, 1.0, aim_blend)
	var hip := 1.0 - aim_blend

	if on_floor and move_speed > 0.5:
		_bob_time += delta * move_speed * 1.6
	_idle_time += delta
	if on_floor and not _was_on_floor:
		_position_spring.add_impulse(Vector3(0.0, -0.4, 0.0))
	_was_on_floor = on_floor
	var bob_scale := hip * clampf(move_speed / 5.0, 0.0, 1.5)
	var sway := Vector3(cos(_bob_time) * 0.006, -absf(sin(_bob_time)) * 0.008, 0.0) * bob_scale
	sway += Vector3(sin(_idle_time * 0.9) * 0.0012, sin(_idle_time * 1.7) * 0.0016, 0.0) * hip

	var spring := _position_spring.update(Vector3.ZERO, delta)
	var steady := lerpf(1.0, ADS_SWAY, aim)
	spring = Vector3(spring.x * steady, spring.y * steady, spring.z * lerpf(1.0, ADS_KICK, aim))
	var turn := _rotation_spring.update(Vector3.ZERO, delta) * lerpf(1.0, ADS_TURN, aim)
	turn += SPRINT_ROTATION * _sprint_blend * hip

	var pose: Array = RELOAD_POSES.get(_data.reload_style if _data != null else "mag",
		RELOAD_POSES["mag"])
	var reload := _track.gun * _reload_weight * lerpf(1.0, RELOAD_ADS_SHARE, aim)
	var bump := _track.bump * lerpf(1.0, 0.1, aim)
	var move: Vector3 = (pose[0] as Vector3) * reload + BUMP_MOVE * bump
	turn += (pose[1] as Vector3) * reload + BUMP_TURN * bump

	# 근접 공격: 빠르게 내지르고(앞 30%) 천천히 돌아온다.
	_melee_left = maxf(_melee_left - delta, 0.0)
	var swing := 1.0 - _melee_left / MELEE_TIME
	if _melee_left > 0.0:
		var strike := swing / 0.3 if swing < 0.3 else 1.0 - (swing - 0.3) / 0.7
		strike = smoothstep(0.0, 1.0, strike)
		move += MELEE_REACH * strike
		turn += MELEE_TWIST * strike

	_equip_left = maxf(_equip_left - delta, 0.0)
	var away := smoothstep(0.0, 1.0, _equip_left / _equip_total)
	var dip := _throw_rig.gun_dip() if _throw_rig != null else 0.0
	_wall = lerpf(_wall, wall_push, 1.0 - exp(-WALL_SPEED * delta))
	move += EQUIP_DIP * away + THROW_DIP * dip + WALL_MOVE * _wall * hip
	move.z += WALL_ADS_PULL * _wall * aim
	turn += EQUIP_TILT * away + THROW_DIP_TILT * dip + WALL_TILT * _wall * hip

	position = _hip_position.lerp(_ads_position, aim) + sway + spring + move
	rotation = turn + Vector3(_ads_tilt * aim, 0.0, 0.0)


## 부품과 손: 탄창이 빠졌다 들어오고, 노리쇠(펌프)가 밀리고, 손이 따라간다.
func _place_parts(delta: float) -> void:
	_action_kick = move_toward(_action_kick, 0.0, delta * 9.0)
	var weight := _reload_weight
	var drop := MAG_DROP * _track.drop * weight
	if _mag != null:
		_mag.position = _mag_rest + drop
		_mag.visible = _track.mag_shown or weight < 1.0
	var by_hand := _data != null and _data.hand_cycled()
	var travel := HAND_TRAVEL if by_hand else ACTION_TRAVEL
	var pulled := maxf(_action_kick * float(not by_hand), _track.pull)
	if _action != null:
		_action.position = _action_rest + Vector3(0.0, 0.0, travel * pulled)
	if _cover != null:
		var turned := Basis(Vector3.RIGHT, COVER_OPEN * _track.cover * weight)
		_cover.transform = Transform3D(turned, COVER_HINGE - turned * COVER_HINGE)
	if _cylinder != null:
		_cylinder.update(_track, weight, drop, delta)

	var shown := not (_hide_when_aimed and aim_blend > 0.85)
	if _model != null:
		_model.visible = shown
	if _arm_right == null:
		return
	_arm_right.visible = shown
	_left_active.visible = shown
	_place_left_hand(drop, travel * pulled if by_hand and _data.loads_shells() else 0.0)
	var bolt := _track.hand_bolt
	var grip := _data.grip_point.lerp(
		_data.bolt_point + Vector3(0.0, 0.0, travel * _track.pull), bolt)
	var elbow := _data.grip_elbow + (grip - _data.grip_point) * 0.6
	_aim_arm(_arm_right, elbow, grip, _data.grip_roll)


## 왼손: 총열 덮개 → 탄창(빠지는 대로 따라간다) → 덮개·장전 손잡이 → 총열 덮개.
## pumped는 펌프를 따라 뒤로 간 거리(m).
func _place_left_hand(drop: Vector3, pumped: float) -> void:
	var weight := _reload_weight
	var rest: Vector3 = _data.support_point
	var hand := rest + Vector3(0.0, 0.0, pumped)
	var roll := _data.support_roll
	if weight > 0.0:
		var on_mag := _track.hand * weight
		if _data.loads_shells():
			var feed := FEED_POCKET.lerp(FEED_PORT, _track.feed) + FEED_PUSH * _track.push
			hand = hand.lerp(feed, on_mag)
		else:
			hand = hand.lerp(_mag_hand + drop, on_mag)
			roll = lerpf(roll, MAG_HAND_ROLL, on_mag * float(not _data.support_grips))
			var lid := _track.lid * weight
			var opened := Basis(Vector3.RIGHT, COVER_OPEN * _track.cover * weight)
			hand = hand.lerp(COVER_HINGE + opened * (COVER_HAND - COVER_HINGE), lid)
			var racking := _track.hand_action * weight
			var handle := _data.rack_point + Vector3(0.0, 0.0, ACTION_TRAVEL * _track.pull)
			hand = hand.lerp(handle, racking)
			roll = lerpf(roll, MAG_HAND_ROLL, maxf(lid, racking))
	if _hand_shell != null:
		_hand_shell.visible = _track.shell_shown and weight >= 1.0
	_aim_arm(_left_active, _data.support_elbow + (hand - rest) * 0.75, hand, roll)


## 탄창 아랫부분을 쥐는 손목 자리(총 모델 좌표).
static func _mag_hold(mag: MeshInstance3D) -> Vector3:
	if mag == null or mag.mesh == null:
		return Vector3.ZERO
	var box := mag.mesh.get_aabb()
	var low := box.position + Vector3(box.size.x * 0.5, minf(box.size.y * 0.35, 0.06),
		box.size.z * 0.5)
	return low + MAG_HAND


func _build_placeholder_rifle() -> void:
	_placeholder = Node3D.new()
	add_child(_placeholder)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.13, 0.14, 0.16)
	metal.metallic = 0.6
	metal.roughness = 0.45
	var polymer := StandardMaterial3D.new()
	polymer.albedo_color = Color(0.22, 0.23, 0.2)
	polymer.roughness = 0.8
	HeldDepth.apply(metal)
	HeldDepth.apply(polymer)

	_add_part(Vector3(0.0, 0.0, -0.15), Vector3(0.06, 0.09, 0.5), metal, _placeholder)
	_add_part(Vector3(0.0, 0.01, -0.55), Vector3(0.025, 0.025, 0.3), metal, _placeholder)
	_add_part(Vector3(0.0, -0.12, -0.12), Vector3(0.04, 0.16, 0.07), polymer, _placeholder)
	_add_part(Vector3(0.0, -0.1, 0.06), Vector3(0.04, 0.12, 0.05), polymer, _placeholder)
	_add_part(Vector3(0.0, -0.01, 0.22), Vector3(0.05, 0.1, 0.26), polymer, _placeholder)
	_add_part(Vector3(0.0, 0.06, 0.04), Vector3(0.012, 0.03, 0.012), metal, _placeholder)
	_add_part(Vector3(0.0, 0.06, -0.38), Vector3(0.008, 0.03, 0.008), metal, _placeholder)


## 총구의 월드 위치. 예광탄의 출발점으로 쓴다.
func muzzle_global() -> Vector3:
	return _muzzle_mesh.global_position if _muzzle_mesh != null else global_position


func _place_arms() -> void:
	if _arm_right == null:
		var arms := AssetPack.scene(ARMS).instantiate() as Node3D
		add_child(arms)
		_arm_right = arms.find_child("arm_r", true, false) as Node3D
		_arm_left = arms.find_child("arm_l", true, false) as Node3D
		_arm_left_grip = arms.find_child("arm_l_grip", true, false) as Node3D
		# 던지는 손(hand_throw)은 throw_rig가 따로 쓴다.
		var spare := arms.find_child("hand_throw", true, false)
		if spare != null:
			spare.free()
		GunLook.dress_arms(arms)
	# 왼손은 총에 따라 덮개를 받치는 손과 손잡이를 감싸 쥐는 손 가운데 하나만 보인다.
	if _arm_left_grip != null:
		var unused := _arm_left if _data.support_grips else _arm_left_grip
		unused.visible = false
		_left_active = _arm_left_grip if _data.support_grips else _arm_left
	else:
		_left_active = _arm_left
	if _data.loads_shells() and _hand_shell == null:
		_hand_shell = _build_hand_shell()
		_left_active.add_child(_hand_shell)
	elif _hand_shell != null:
		_hand_shell.visible = false
	_aim_arm(_arm_right, _data.grip_elbow, _data.grip_point, _data.grip_roll)
	_aim_arm(_left_active, _data.support_elbow, _data.support_point, _data.support_roll)


## 손가락 끝에 쥔 12게이지 산탄: 붉은 몸통과 놋쇠 밑동.
func _build_hand_shell() -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0.0, -0.03, -0.135)
	root.rotation.x = PI * 0.5
	for part: Array in [[0.0103, 0.044, 0.008, Color(0.34, 0.05, 0.04), 0.0],
			[0.0108, 0.016, -0.022, Color(0.5, 0.38, 0.17), 0.8]]:
		var tube := CylinderMesh.new()
		tube.top_radius = part[0]
		tube.bottom_radius = part[0]
		tube.height = part[1]
		tube.radial_segments = 14
		tube.rings = 1
		var material := StandardMaterial3D.new()
		material.albedo_color = part[3]
		material.metallic = part[4]
		material.roughness = 0.45
		HeldDepth.apply(material)
		tube.material = material
		var placed := MeshInstance3D.new()
		placed.mesh = tube
		placed.position.y = part[2]
		placed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(placed)
	root.visible = false
	return root


## 팔 모델(원점이 손목, -Z가 손끝 방향)을 팔꿈치에서 손 위치로 뻗게 놓는다.
func _aim_arm(arm: Node3D, elbow: Vector3, hand: Vector3, roll_deg: float) -> void:
	if arm == null:
		return
	var forward := (hand - elbow).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var up := side.cross(forward)
	var basis := Basis(side, up, -forward).rotated(forward, deg_to_rad(roll_deg))
	arm.transform = Transform3D(basis, hand)


func _build_muzzle_flash() -> void:
	_muzzle_mesh = Effects.muzzle_flash()
	_muzzle_mesh.position = MUZZLE_POSITION
	# 남의 총구 화염과 함께 쓰는 재질이라, 깊이를 누를 내 것은 따로 만든다.
	var glare := (_muzzle_mesh as MeshInstance3D).material_override.duplicate() as Material
	HeldDepth.apply(glare)
	(_muzzle_mesh as MeshInstance3D).material_override = glare
	add_child(_muzzle_mesh)
	_glow = SideGlow.new((_muzzle_mesh as MeshInstance3D).material_override)
	add_child(_glow)
	_shells = Effects.shell_ejector()
	HeldDepth.apply((_shells.mesh as PrimitiveMesh).material)
	_shells.position = EJECT_PORT
	add_child(_shells)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = MUZZLE_POSITION
	_muzzle_light.light_color = Color(1.0, 0.8, 0.5)
	_muzzle_light.omni_range = 6.0
	_muzzle_light.light_energy = 0.0
	add_child(_muzzle_light)


func _add_part(
	center: Vector3, size: Vector3, material: Material, parent: Node = self
) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = center
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part
