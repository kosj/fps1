extends Node
## 내 화면(1인칭)의 총격 연출: 예광탄과 탄착, 화면 흔들림, 발밑 수류탄 경고, 공습 미리보기,
## 벽 앞에서 총 물리기. player.gd에서 떼어 냈고 로컬 플레이어에게만 있다.
## 판정에는 관여하지 않는다.

const Effects := preload("res://game/fx/effects.gd")
const CameraShake := preload("res://game/player/camera_shake.gd")
const StrikePreview := preload("res://game/combat/strike_preview.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const Settings := preload("res://game/core/settings.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
## 탄착음(콘크리트) 변형. 맞은 자리에서 하나를 골라 낸다.
const IMPACT_SOUNDS := [
	preload("res://game/audio/sfx/impact_1.ogg"),
	preload("res://game/audio/sfx/impact_2.ogg"),
	preload("res://game/audio/sfx/impact_3.ogg"),
]
## 산탄 한 번에 줄과 소리를 내는 알 수. 여덟 알 모두 내면 뭉개진다.
const PELLET_TRACERS := 3
## 킬스트릭 공습의 칸 번호(killstreaks.gd의 KINDS 순서).
const STRIKE_SLOT := 2
## 눈앞 이 거리(m) 안에 벽이 있으면 총을 몸 쪽으로 물린다.
const WALL_NEAR := 0.95
const WALL_TOUCH := 0.45

var shake := CameraShake.new()
var strike: StrikePreview
## 화면 흔들림을 쓸지(설정 video/camera_shake). 설정 화면에서 바꾸면 바로 고쳐 넣는다.
var shake_on := true

var _player: CharacterBody3D
var _camera: Camera3D
var _shots := 0
## 이번 발에서 이미 그린 산탄 알 수.
var _pellets := 0


func setup(player: CharacterBody3D, camera: Camera3D) -> void:
	_player = player
	_camera = camera
	shake_on = Settings.camera_shake()
	add_to_group(&"blast_feel")
	strike = StrikePreview.new()
	add_child(strike)
	player.weapon.impact.connect(_on_impact)
	player.weapon.traced.connect(_on_traced)
	player.weapon.shot_resolved.connect(_on_shot_resolved)


## 폭발이 at에서 났다. 가까울수록 화면이 크게 흔들린다(Grenades와 공습 연출이 그룹으로 부른다).
func feel_blast(at: Vector3) -> void:
	shake.add(CameraShake.blast_trauma(at.distance_to(_camera.global_position)))


## 적의 탄이 귓가를 스쳤다. closeness는 가까운 정도(0~1).
func feel_pass(closeness: float) -> void:
	shake.add(CameraShake.PASS_TRAUMA * closeness)


func hurt(lost: float) -> void:
	shake.add(CameraShake.hurt_trauma(lost))


## 매 프레임: 카메라 흔들림, 수류탄 경고, 벽 앞의 총, 공습 미리보기.
func update(delta: float) -> void:
	var turn := shake.update(delta)
	# 정조준 중에는 절반만 흔든다(조준선이 화면 가운데와 어긋나지 않게).
	turn *= 1.0 - 0.5 * _player.weapon.aim_blend
	_camera.rotation = turn if shake_on else Vector3.ZERO
	_player.hud.crosshair.grenade_marks = _grenade_marks()
	_player.view_model.wall_push = _wall_push() if _player.alive else 0.0
	if _player.aiming_strike and strike_ready():
		strike.aim_at(_player.eye_position(), -_camera.global_transform.basis.z)
	else:
		strike.clear()


## 공습을 부를 수 있는지(HUD에 준비됐다고 나와 있는지).
func strike_ready() -> bool:
	var state: Array = _player.hud.streaks.state_of(STRIKE_SLOT)
	return bool(state[2])


## 맞을 수 있는 수류탄이 가까이 있으면 그 방향: [화면 기준 각도, 가까운 정도(0~1), 남은 시간].
func _grenade_marks() -> Array:
	var marks: Array = []
	if not _player.alive:
		return marks
	for node in _player.get_tree().get_nodes_in_group(&"grenades"):
		for threat: Array in node.threats(_player.global_position):
			var offset: Vector3 = threat[0] - _player.global_position
			var closeness := 1.0 - offset.length() / Grenades.WARN_RANGE
			marks.append([atan2(offset.x, -offset.z) + _player.rotation.y, closeness, threat[1]])
	return marks


## 눈앞의 벽이 얼마나 가까운지(0: 멀다, 1: 코앞). 총이 벽을 뚫고 나가 보이지 않게 물리는 양이다.
func _wall_push() -> float:
	var from: Vector3 = _player.eye_position()
	var to := from - _camera.global_transform.basis.z * WALL_NEAR
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [_player.get_rid()]
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	var distance := from.distance_to(hit["position"])
	return clampf(inverse_lerp(WALL_NEAR, WALL_TOUCH, distance), 0.0, 1.0)


func _on_shot_resolved() -> void:
	_shots += 1
	_pellets = 0


func _on_traced(to: Vector3) -> void:
	if _draws_tracer():
		Effects.tracer(_player.get_parent(), _player.view_model.muzzle_global(), to)
	_pellets += 1


func _on_impact(point: Vector3, normal: Vector3) -> void:
	var data: WeaponData = _player.weapon.data
	var loud := data.pellets == 1 or _draws_tracer()
	_on_traced(point)
	var mark := Effects.impact(_player.get_parent(), point, normal)
	if mark == null or not loud:
		return
	# 탄착음은 맞은 자리에서 난다. 탄흔이 사라질 때 함께 정리된다.
	var sound := AudioStreamPlayer3D.new()
	sound.stream = IMPACT_SOUNDS.pick_random()
	sound.unit_size = 6.0
	sound.max_distance = 60.0
	sound.pitch_scale = randf_range(0.9, 1.15)
	mark.add_child(sound)
	sound.play()


## 이번 탄의 줄을 그릴지: 연사 총은 몇 발에 한 번, 산탄은 앞의 몇 알만.
func _draws_tracer() -> bool:
	var data: WeaponData = _player.weapon.data
	if data.pellets > 1:
		return _pellets < PELLET_TRACERS
	return _shots % maxi(data.tracer_every, 1) == 0
