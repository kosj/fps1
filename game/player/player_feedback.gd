extends Node
## 내 화면(1인칭)의 총격 연출: 예광탄과 탄착, 화면 흔들림과 쏠 때의 충격, 발밑 수류탄 경고, 공습 미리보기,
## 벽 앞에서 총 물리기, 저격총의 숨 흔들림, 패드 진동. player.gd에서 떼어 냈고 로컬 플레이어에게만 있다.
## 판정에는 관여하지 않는다(숨 흔들림도 반동처럼 시점을 움직일 뿐이다).

const Effects := preload("res://game/fx/effects.gd")
const CameraShake := preload("res://game/player/camera_shake.gd")
const ShotPunch := preload("res://game/player/shot_punch.gd")
const StrikePreview := preload("res://game/combat/strike_preview.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const Options := preload("res://game/core/options.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const Sway := preload("res://game/weapons/sway.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const InputReader := preload("res://game/player/input_reader.gd")
## 산탄 한 번에 줄을 그리는 알 수. 여덟 알 모두 내면 뭉개진다.
const PELLET_TRACERS := 3
## 눈앞 이 거리(m) 안에 벽이 있으면 총을 몸 쪽으로 물린다.
const WALL_NEAR := 0.95
const WALL_TOUCH := 0.45
## 터치와 패드에서는 숨 참는 단추가 멀어 덜 흔든다.
const THUMB_SWAY := 0.5

var shake := CameraShake.new()
var punch := ShotPunch.new()
var strike: StrikePreview
var sway := Sway.new()

var _player: CharacterBody3D
var _camera: Camera3D
var _shots := 0
## 이번 발에서 이미 그린 산탄 알 수.
var _pellets := 0


func setup(player: CharacterBody3D, camera: Camera3D) -> void:
	_player = player
	_camera = camera
	add_to_group(&"blast_feel")
	strike = StrikePreview.new()
	add_child(strike)
	player.weapon.impact.connect(_on_impact)
	player.weapon.traced.connect(_on_traced)
	player.weapon.shot_resolved.connect(_on_shot_resolved)
	player.weapon.fired.connect(_on_fired)


## 폭발이 at에서 났다. 가까울수록 화면이 크게 흔들린다(Grenades와 공습 연출이 그룹으로 부른다).
func feel_blast(at: Vector3) -> void:
	shake.add(CameraShake.blast_trauma(at.distance_to(_camera.global_position)))


## 적의 탄이 귓가를 스쳤다. closeness는 가까운 정도(0~1).
func feel_pass(closeness: float) -> void:
	shake.add(CameraShake.PASS_TRAUMA * closeness)


## 맞았다. from은 쏜 사람(터진 곳)의 위치: 화면이 그 반대쪽으로 툭 밀린다.
func hurt(from: Vector3, lost: float) -> void:
	var away := _player.global_position - from
	away = away.rotated(Vector3.UP, -_player.rotation.y)
	shake.punch(Vector2(away.x, -away.z).normalized(), lost)


## 쏠 때 화면이 살짝 기울고 패드가 떤다. 반동이 큰 총일수록 세고 길게.
func _on_fired(kick: Vector2) -> void:
	var data: WeaponData = _player.weapon.data
	punch.fire(kick, data.shot_roll_deg, data.shot_fov_deg, data.shot_return)
	var heavy := clampf(data.recoil_pattern[0].length() / 4.0, 0.12, 1.0)
	InputReader.rumble(0.25 + 0.5 * heavy, heavy, 0.05 + 0.09 * heavy)


## 매 프레임: 카메라 흔들림, 수류탄 경고, 벽 앞의 총, 공습 미리보기.
func update(delta: float) -> void:
	var turn := shake.update(delta)
	# 정조준 중에는 절반만 흔든다(조준선이 화면 가운데와 어긋나지 않게).
	turn *= 1.0 - 0.5 * _player.weapon.aim_blend
	# player.gd가 이 프레임의 시야각을 정한 뒤에 부르므로 더하기만 하면 된다.
	var shot := punch.update(delta) * Options.shake_scale()
	_camera.rotation = turn * Options.shake_scale() + Vector3(0.0, 0.0, shot.x)
	_camera.fov *= 1.0 + shot.y
	_player.hud.crosshair.grenade_marks = _grenade_marks()
	_player.view_model.wall_push = _wall_push() if _player.alive else 0.0
	_breathe(delta)
	if strike_ready():
		strike.aim_at(_player.eye_position(), -_camera.global_transform.basis.z,
			_player.aiming_strike == "carpet")
	else:
		strike.clear()


## 누르고 있는 공습을 부를 수 있는지(HUD에 준비됐다고 나와 있는지).
func strike_ready() -> bool:
	var slot: int = _player.hud.streaks.kinds.find(_player.aiming_strike)
	return slot >= 0 and bool(_player.hud.streaks.state_of(slot)[2])


## 숨: 겨누는 동안 시점을 천천히 흔들고, 숨을 참으면 가라앉힌다. 남은 숨은 조준경 아래에 보인다.
func _breathe(delta: float) -> void:
	var width: float = _player.weapon.data.sway_deg * _player.weapon.aim_blend
	width *= float(_player.alive)
	width *= Sway.LOW if _player.is_low() else 1.0
	width *= lerpf(1.0, Sway.WALKING, clampf(_player.horizontal_speed() / 3.0, 0.0, 1.0))
	var thumbs: bool = _player.touch != null or _player.input.assisted()
	if thumbs:
		width *= THUMB_SWAY
	var change := sway.update(delta, width, _player.holds_breath)
	if change != Vector2.ZERO:
		_player.add_view_rotation(-deg_to_rad(change.x), deg_to_rad(change.y))
	var shown := width > 0.0
	_player.hud.crosshair.breath = sway.breath if shown else -1.0
	_player.hud.crosshair.breath_key = KeyCap.key_of("sprint") if shown and not thumbs else ""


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
	_on_traced(point)
	Effects.impact(_player.get_parent(), point, normal)


## 이번 탄의 줄을 그릴지: 연사 총은 몇 발에 한 번, 산탄은 앞의 몇 알만.
func _draws_tracer() -> bool:
	var data: WeaponData = _player.weapon.data
	if data.pellets > 1:
		return _pellets < PELLET_TRACERS
	return _shots % maxi(data.tracer_every, 1) == 0
