extends Node3D
## 1인칭 무기 모델과 프로시저럴 애니메이션.
## 흔들림, 보행 흔들림, 반동, 정조준 전환, 달리기 자세, 재장전 동작을 스프링과 보간으로 만든다.
## 모델은 tools/asset_pipeline/build_weapons.py로 만든 GLB이고, 없으면 임시 상자 모델을 쓴다.

const Spring := preload("res://game/core/spring.gd")
const AttachmentParts := preload("res://game/weapons/attachment_parts.gd")
const ThrowRig := preload("res://game/weapons/throw_rig.gd")
const HIP_POSITION := Vector3(0.17, -0.17, -0.3)
const ADS_POSITION := Vector3(0.0, -0.085, -0.2)
const SPRINT_ROTATION := Vector3(-0.2, 0.55, 0.1)
const RELOAD_DROP := Vector3(0.02, -0.16, 0.04)
const RELOAD_TILT := Vector3(0.5, 0.0, -0.35)
## 근접 공격: 총을 왼쪽 앞으로 휘둘러 개머리판 쪽으로 친다.
const MELEE_TIME := 0.38
const MELEE_REACH := Vector3(-0.09, 0.03, -0.17)
const MELEE_TWIST := Vector3(0.25, 0.85, 0.55)
## 수류탄을 던지는 동안 총을 오른쪽 아래로 내려 비켜 둔다.
const THROW_DIP := Vector3(0.06, -0.3, 0.06)
const THROW_DIP_TILT := Vector3(-0.7, 0.3, 0.4)
const MUZZLE_POSITION := Vector3(0.0, 0.0, -0.72)
const FLASH_TIME := 0.045
const MAG_DROP := Vector3(0.0, -0.22, 0.03)
const ACTION_TRAVEL := 0.035
const ARMS := preload("res://game/weapons/models/arms.glb")
const Effects := preload("res://game/fx/effects.gd")
const EJECT_TIME := 0.09
const EJECT_PORT := Vector3(0.03, 0.02, -0.08)
## 총 색 텍스처에 곱하는 값(sRGB). 구운 텍스처가 밝아 한낮 맵 조명에서 총이 은색처럼 떠서,
## 검은 폴리머와 짙은 쇠 색이 되게 누른다(선형으로 약 0.15배).
const GUN_ALBEDO := Color(0.42, 0.42, 0.42)

var aim_blend := 0.0
var sprint_target := 0.0
var move_speed := 0.0
var on_floor := true

var _position_spring := Spring.new(170.0, 17.0)
var _rotation_spring := Spring.new(150.0, 15.0)
var _sprint_blend := 0.0
var _bob_time := 0.0
var _reload_left := 0.0
var _melee_left := 0.0
var _reload_total := 1.0
var _flash_left := 0.0
var _muzzle_light: OmniLight3D
var _muzzle_mesh: Node3D
var _shells: CPUParticles3D
var _eject_left := 0.0
var _model: Node3D
var _placeholder: Node3D
var _arm_right: Node3D
var _arm_left: Node3D
var _arm_left_grip: Node3D
## 지금 총에 쓰는 왼손(_arm_left 또는 _arm_left_grip).
var _left_active: Node3D
var _left_rest_y := 0.0
var _mag: Node3D
var _action: Node3D
var _mag_rest := Vector3.ZERO
var _action_rest := Vector3.ZERO
var _action_kick := 0.0
var _ads_position := ADS_POSITION
var _hip_position := HIP_POSITION
var _hide_when_aimed := false
## 총구 불빛 세기. 소음기는 화염이 거의 없다.
var _flash_energy := 2.5
## 수류탄 던지는 팔(처음 던질 때 만든다). 총과 따로 움직이도록 총의 형제로 붙인다.
var _throw_rig: ThrowRig


func _ready() -> void:
	position = HIP_POSITION
	_build_muzzle_flash()
	if _model == null:
		_build_placeholder_rifle()


## 무기 데이터에 맞는 모델로 바꾼다. 모델이 없는 데이터면 임시 상자 모델을 유지한다.
func set_weapon(data: Resource) -> void:
	var scene := data.get("model") as PackedScene
	if scene == null:
		return
	if _model != null:
		_model.queue_free()
	if _placeholder != null:
		_placeholder.queue_free()
		_placeholder = null
	_model = scene.instantiate() as Node3D
	add_child(_model)
	for mesh in _model.find_children("*", "MeshInstance3D", true, false):
		_darken(mesh as MeshInstance3D)
	_mag = _model.find_child("mag", true, false) as Node3D
	_action = _model.find_child("action", true, false) as Node3D
	_mag_rest = _mag.position if _mag != null else Vector3.ZERO
	_action_rest = _action.position if _action != null else Vector3.ZERO
	var muzzle := _model.find_child("muzzle", true, false) as Node3D
	var muzzle_at := muzzle.position if muzzle != null else MUZZLE_POSITION
	# 부착물(조준경, 총구 장치, 확장 탄창). 총구 장치를 달면 화염이 그 끝으로 옮겨 간다.
	muzzle_at = AttachmentParts.attach(_model, data, muzzle_at)
	_flash_energy = 0.4 if bool(data.get("suppressed")) else 2.5
	if _muzzle_mesh != null:
		_muzzle_mesh.position = muzzle_at
		_muzzle_mesh.scale = Vector3.ONE * (0.3 if bool(data.get("suppressed")) else 1.0)
		_muzzle_light.position = muzzle_at
	_place_arms(data)
	_hip_position = HIP_POSITION + (data.get("hip_offset") as Vector3)
	_ads_position = Vector3(0.0, -float(data.get("sight_height")), -float(data.get("aim_distance")))
	_hide_when_aimed = bool(data.get("hide_when_aimed"))


## 마우스 이동량(픽셀)을 받아 총이 시선을 살짝 늦게 따라오게 한다.
func add_look_delta(relative: Vector2) -> void:
	var push := Vector3(-relative.x, relative.y, 0.0) * 0.0025
	_position_spring.add_impulse(push.limit_length(0.6))


func kick(kick_deg: Vector2) -> void:
	var factor := lerpf(1.0, 0.45, aim_blend)
	_position_spring.add_impulse(Vector3(0.0, 0.1, 0.6) * factor)
	var pitch := deg_to_rad(kick_deg.y) * 20.0
	var yaw := deg_to_rad(-kick_deg.x) * 20.0
	_rotation_spring.add_impulse(Vector3(pitch, yaw, 0.0) * factor)
	_flash_left = FLASH_TIME
	_action_kick = 1.0
	_eject_left = EJECT_TIME
	Effects.show_flash(_muzzle_mesh)


func play_reload(duration: float) -> void:
	_reload_total = maxf(duration, 0.01)
	_reload_left = _reload_total


func play_melee() -> void:
	_melee_left = MELEE_TIME


## 수류탄 던지기. release는 누른 뒤 손을 놓을 때까지(초): 실제로 수류탄이 나가는 순간과 맞춘다.
func play_throw(kind: String, release: float) -> void:
	if _throw_rig == null:
		_throw_rig = ThrowRig.new()
		var holder: Node = get_parent() if get_parent() != null else self
		holder.add_child(_throw_rig)
	_throw_rig.play(kind, release)


func _process(delta: float) -> void:
	_sprint_blend = move_toward(_sprint_blend, sprint_target, delta * 6.0)
	var hip_weight := 1.0 - aim_blend

	if on_floor and move_speed > 0.5:
		_bob_time += delta * move_speed * 1.6
	var bob_scale := lerpf(0.15, 1.0, hip_weight) * clampf(move_speed / 5.0, 0.0, 1.5)
	var bob := Vector3(cos(_bob_time) * 0.006, -absf(sin(_bob_time)) * 0.008, 0.0) * bob_scale

	_reload_left = maxf(_reload_left - delta, 0.0)
	var reload_curve := sin(PI * (1.0 - _reload_left / _reload_total))
	if _reload_left <= 0.0:
		reload_curve = 0.0

	# 근접 공격: 빠르게 내지르고(앞 30%) 천천히 돌아온다.
	_melee_left = maxf(_melee_left - delta, 0.0)
	var swing := 1.0 - _melee_left / MELEE_TIME
	var melee_curve := 0.0
	if _melee_left > 0.0:
		melee_curve = swing / 0.3 if swing < 0.3 else 1.0 - (swing - 0.3) / 0.7
		melee_curve = smoothstep(0.0, 1.0, melee_curve)

	var base := _hip_position.lerp(_ads_position, smoothstep(0.0, 1.0, aim_blend))
	var spring_offset := _position_spring.update(Vector3.ZERO, delta)
	var dip := _throw_rig.gun_dip() if _throw_rig != null else 0.0
	position = base + bob + RELOAD_DROP * reload_curve + MELEE_REACH * melee_curve + spring_offset
	position += THROW_DIP * dip

	var sprint_pose := SPRINT_ROTATION * _sprint_blend * hip_weight
	var spring_rotation := _rotation_spring.update(Vector3.ZERO, delta)
	rotation = sprint_pose + RELOAD_TILT * reload_curve + MELEE_TWIST * melee_curve + spring_rotation
	rotation += THROW_DIP_TILT * dip

	# 부품 움직임: 재장전 중간에 탄창이 빠졌다 들어오고, 쏠 때 노리쇠(펌프)가 뒤로 밀린다.
	_action_kick = move_toward(_action_kick, 0.0, delta * 9.0)
	if _mag != null:
		_mag.position = _mag_rest + MAG_DROP * reload_curve
	if _action != null:
		_action.position = _action_rest + Vector3(0.0, 0.0, ACTION_TRAVEL * _action_kick)
	var shown := not (_hide_when_aimed and aim_blend > 0.85)
	if _model != null:
		_model.visible = shown
	if _arm_right != null:
		_arm_right.visible = shown
		# 왼손은 재장전 때 탄창을 따라 내려갔다 올라온다.
		_left_active.visible = shown
		_left_active.position.y = _left_rest_y + MAG_DROP.y * 0.8 * reload_curve

	_flash_left = maxf(_flash_left - delta, 0.0)
	var flashing := _flash_left > 0.0
	_muzzle_mesh.visible = flashing
	_eject_left = maxf(_eject_left - delta, 0.0)
	_shells.emitting = _eject_left > 0.0
	_muzzle_light.light_energy = _flash_energy if flashing else 0.0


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


func _place_arms(data: Resource) -> void:
	if _arm_right == null:
		var arms := ARMS.instantiate() as Node3D
		add_child(arms)
		_arm_right = arms.find_child("arm_r", true, false) as Node3D
		_arm_left = arms.find_child("arm_l", true, false) as Node3D
		_arm_left_grip = arms.find_child("arm_l_grip", true, false) as Node3D
		# 던지는 손(hand_throw)은 throw_rig가 따로 쓴다.
		var spare := arms.find_child("hand_throw", true, false)
		if spare != null:
			spare.free()
		for found in arms.find_children("*", "MeshInstance3D", true, false):
			(found as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_arm(_arm_right, data.get("grip_elbow"), data.get("grip_point"), data.get("grip_roll"))
	# 왼손은 총에 따라 덮개를 받치는 손과 손잡이를 감싸 쥐는 손 가운데 하나만 보인다.
	if _arm_left_grip != null:
		var grips := bool(data.get("support_grips"))
		var unused := _arm_left if grips else _arm_left_grip
		unused.visible = false
		_left_active = _arm_left_grip if grips else _arm_left
	else:
		_left_active = _arm_left
	_aim_arm(_left_active, data.get("support_elbow"), data.get("support_point"),
		data.get("support_roll"))
	_left_rest_y = _left_active.position.y if _left_active != null else 0.0


## 총 부품의 그림자를 끄고 색을 GUN_ALBEDO만큼 누른다(재질은 복사해서 바꾼다).
static func _darken(mesh: MeshInstance3D) -> void:
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if material != null:
			var darker := material.duplicate() as StandardMaterial3D
			darker.albedo_color = material.albedo_color * GUN_ALBEDO
			mesh.set_surface_override_material(surface, darker)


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
	add_child(_muzzle_mesh)
	_shells = Effects.shell_ejector()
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
