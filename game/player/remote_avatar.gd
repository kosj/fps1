extends Node3D
## 다른 플레이어의 모습. 서버 스냅샷을 버퍼에 쌓고 조금 과거 시점으로 보간해 부드럽게 그린다.
## 모델과 동작은 Varco 3D로 만든 병사(리깅 + 소총 동작 8종)를
## tools/asset_pipeline/merge_character.py로 합치고 dress_soldier.py로 다시 입힌 것이다. 그 위에 겨눈 높이로
## 상체를 숙이고 젖히기와 움찔하기(body_motion.gd), 두 손으로 총을 쥐고 장전하기(gun_hold.gd), 뛰고 떨어지고
## 미끄러지기(move_clips.gd), 맞은 쪽에 따라 다르게 쓰러지기(death_clips.gd)를 더한다.
## 저격 조준경의 반짝임은 scope_glint.gd, 소리는 remote_audio.gd가 내고, 군복의 팀 색과 장비, 저사양 그림자는 avatar_look.gd가 맡는다.

const AssetPack := preload("res://game/core/asset_pack.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const Effects := preload("res://game/fx/effects.gd")
const AvatarLook := preload("res://game/player/avatar_look.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const WorldLabel := preload("res://game/ui/hud/world_label.gd")
const RemoteAudio := preload("res://game/player/remote_audio.gd")
const TickPath := preload("res://game/player/tick_path.gd")
const BodyMotion := preload("res://game/player/body_motion.gd")
const DeathClips := preload("res://game/player/death_clips.gd")
const MoveClips := preload("res://game/player/move_clips.gd")
const GunHold := preload("res://game/player/gun_hold.gd")
const GunLook := preload("res://game/weapons/gun_look.gd")
const ScopeGlint := preload("res://game/fx/scope_glint.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const FLASH_TIME := 0.05
## 다른 병사의 총구 화염 배율(멀리서도 쏘는 것이 보이게).
const FLASH_SIZE := 1.7
const SOLDIER := "res://game/player/models/soldier.glb"
## 무기 칸 순서. game/player/player.gd의 기본 무장과 같다.
const Armory := preload("res://game/weapons/armory.gd")
const MAX_SAMPLES := 40
const MAX_GAP := 30
## 모델 원본 키(약 1m)를 히트 판정 키에 맞추는 배율.
const MODEL_HEIGHT := 1.0
const BLEND_TIME := 0.18
const MOVE_THRESHOLD := 0.6
## 달리기 동작이 만들어진 기준 속도(m/s). 실제 속도에 맞춰 재생 속도를 바꾼다.
const RUN_CLIP_SPEED := 4.5
const CROUCH_CLIP_SPEED := 1.6
const HIPS_BONE := "Hips"
## 이보다 빨리 달리면(m/s) 총을 몸 앞에 내려 든다. 걷기는 5, 달리기는 7.5 m/s다.
const SPRINT_SPEED := 6.1
## 발밑의 땅을 찾는 광선: 발에서 위로, 아래로(m).
const GROUND_ABOVE := 0.4
const GROUND_BELOW := 0.45
## 총을 쥔 두 팔을 다시 푸는 간격: 카메라에서 이 거리(m)까지는 프레임마다, 그 너머는 두 프레임, 화면 밖과
## 아주 먼 병사는 네 프레임에 한 번. 그 사이에는 팔과 총이 가슴을 따라가므로 손은 떨어지지 않는다.
const HOLD_NEAR := 14.0
const HOLD_FAR := 32.0
## 뼈대의 골반보다 몸의 가운데(머리와 골반 사이)가 이만큼 앞에 있다(모델 키 1 기준).
const LEAN_AHEAD := 0.03
## 쏘는 눈높이(발에서 m): 서 있을 때와 앉았을 때. 접속한 쪽에서 탄이 간 곳을 짐작할 때 쓴다.
const EYE_HEIGHT := 1.6
const LOW_EYE_HEIGHT := 0.95
## 짐작한 탄의 퍼짐(라디안)과 줄 길이(m), 산탄 한 번에 그리는 줄 수.
const GUESS_SPREAD := 0.009
const SHOT_LENGTH := 60.0
const PELLET_LINES := 3
## 다른 사람의 탄흔은 이 거리(m) 안에서만 남긴다.
const IMPACT_RANGE := 45.0
## 탄이 카메라에서 이만큼(m) 안을 지나가면 스친 탄으로 친다. 쏜 사람 코앞은 뺀다.
const NEAR_MISS := 2.0
const NEAR_MISS_FROM := 4.0
## 쓰러진 몸: 보이는 시간, 끝에 땅으로 가라앉는 시간(초)과 깊이(m), 맞은 쪽으로 도는 시간과 밀리는 거리.
const DEATH_SHOW_TIME := 4.2
const SINK_TIME := 0.7
const SINK_DEPTH := 0.5
const FALL_TURN_TIME := 0.22
const FALL_TURN_LIMIT := 1.2
const FALL_SLIDE := 0.35
## 총이 손에서 떨어져 바닥에 눕는 데 걸리는 시간(초)과 누운 높이(m).
const GUN_DROP_TIME := 0.4
const GUN_REST_HEIGHT := 0.045

var alive := true
var low := false
## 정조준 중인지. 총을 바라보는 쪽으로 더 곧게 든다.
var aiming := false
## 위(+)·아래(-)로 겨눈 각도(라디안).
var pitch := 0.0

## 각 항목은 [서버 틱, 위치, yaw, low, alive, pitch].
var _samples: Array = []
var _model: Node3D
var _model_rest := Vector3.ZERO
var _animation: AnimationPlayer
var _motion: BodyMotion
var _look: AvatarLook
var _tint := Color(0.75, 0.25, 0.2)
## 총소리와 발소리(remote_audio.gd).
var _audio: RemoteAudio
var _last_position := Vector3.ZERO
var _has_last := false
## 봇 경기에서 붙어 있는 몸과, 그 몸이 틱마다 지난 길. 서버에서 받은 사람이면 몸이 없다.
var _body: CharacterBody3D
var _path := TickPath.new()
var _skeleton: Skeleton3D
var _rifle: Node3D
var _data: WeaponData
var _weapon_code := -1
var _camo := GunLook.WeaponMastery.PLAIN
var _flash: Node3D
var _flash_left := 0.0
## 조준경이 다음에 반짝일 때까지(초).
var _glint_wait := 0.0
## 이번에 쏜 탄이 닿은 곳: [자리, 벽의 방향(벽이 아니면 0)]. 판정한 쪽이 넣어 준다(add_shot_end).
var _shot_ends: Array = []
var _shots := 0
## 총을 쥔 자세. 뼈 이름이 다른 모델이면 null이고 총을 들지 않는다.
var _hold: GunHold
## 프레임 수. 병사마다 다른 값에서 시작해 팔을 푸는 프레임이 겹치지 않는다.
var _hold_frame := randi() % 4
var _sliding := false
var _airborne := false
var _shown_alive := true
var _tag: WorldLabel
## 마지막으로 맞은 것: [밀린 방향(월드), 헤드샷인지]. 쓰러지는 쪽을 정한다.
var _last_hit := [Vector3.ZERO, false]
## 쓰러진 뒤 지난 시간(초), 몸이 도는 각도와 밀리는 방향(아바타 기준), 떨어지기 전 총의 자리.
var _dead_time := 0.0
var _fall_turn := 0.0
var _fall_push := Vector3.ZERO
var _gun_from := Transform3D.IDENTITY


func _ready() -> void:
	add_to_group(&"late_assets")
	build()
	_body = get_parent() as CharacterBody3D
	set_physics_process(_body != null)


func _physics_process(_delta: float) -> void:
	_path.step(_body.global_position, Engine.physics_ticks_per_second)


func _process(delta: float) -> void:
	if _animation == null:
		return
	if _flash != null and _flash.visible:
		_flash_left -= delta
		_flash.visible = _flash_left > 0.0
	if _shown_alive != alive:
		_shown_alive = alive
		_has_last = false
		_look.show_shadow(alive)
		if alive:
			_stand_up()
		else:
			_fall()
	if not alive:
		_lie(delta)
		return
	var velocity := _follow_body(delta) if _body != null else _measure(delta)
	var now := global_position
	var local := global_transform.basis.inverse() * velocity
	_airborne = _off_ground(velocity.y)
	_play_movement(Vector2(local.x, local.z), velocity.y)
	if _hold != null:
		_motion.pitch = pitch
		_motion.aiming = aiming
		_hold.pitch = pitch
		_hold.aiming = aiming
		_hold.running = local.z < -SPRINT_SPEED and not low and not _airborne
		_hold.advance(delta)
	if aiming and _data != null and _data.hide_when_aimed:
		var look := _look_direction()
		var at := now + Vector3.UP * (LOW_EYE_HEIGHT if low else EYE_HEIGHT) + look * 0.5
		_glint_wait = ScopeGlint.shine(self, at, look, _glint_wait - delta)
	_audio.moved(velocity, low, delta)


## 서버에서 받은 사람: 보간된 위치가 프레임마다 움직인 만큼에서 속도를 구한다.
func _measure(delta: float) -> Vector3:
	var velocity := Vector3.ZERO
	if _has_last and delta > 0.0:
		velocity = (global_position - _last_position) / delta
	_last_position = global_position
	_has_last = true
	return velocity


## 붙어 있는 몸: 틱 사이의 자리에 서고, 속도는 틱 단위로 잰 것을 쓴다.
func _follow_body(delta: float) -> Vector3:
	global_position = _path.shown(TickPath.fraction(delta))
	return _path.velocity


## 모델을 만든다. 트리에 넣지 않고 쓰는 테스트에서도 호출할 수 있다.
func build() -> void:
	if _model != null:
		return
	_model = AssetPack.scene(SOLDIER).instantiate() as Node3D
	# 모델은 +z를 보고 만들어졌고 게임의 정면은 -z다.
	_model.rotation.y = PI
	_model.scale = Vector3.ONE * (HitMath.STAND_HEIGHT / MODEL_HEIGHT)
	add_child(_model)
	_animation = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_look = AvatarLook.new(_model)
	set_color(_tint)
	_skeleton = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skeleton != null:
		_center_model()
		_add_motion()
	_play("idle", 1.0)
	_audio = RemoteAudio.new()
	add_child(_audio)
	set_weapon(0)


## 머리 위 이름표. 아군에게만 보인다(적은 이름을 숨겨 위치를 들키지 않게 한다).
func set_tag(text: String, shown: bool) -> void:
	if _audio != null:
		_audio.ally = shown
		_audio.person = text
		_look.set_person(text)
	shown = shown and text != ""
	if _tag == null:
		if not shown:
			return
		_tag = WorldLabel.new()
		_tag.position = Vector3(0.0, HitMath.STAND_HEIGHT + 0.35, 0.0)
		add_child(_tag)
	_tag.text = text
	_tag.color = UiStyle.ally().lerp(Color.WHITE, 0.25)
	_tag.visible = shown and alive


## 남다른 모습(net_protocol.gd의 Look): 중화기병, 저거넛, 감염자.
func set_look(look: int) -> void:
	if _look != null:
		_look.set_look(look)


## 든 총의 위장(weapon_mastery.gd의 CAMOS). 총을 바꾸면 그 총의 것을 다시 알려 준다.
func set_camo(camo: String) -> void:
	if camo == _camo:
		return
	_camo = camo
	if _rifle != null:
		GunLook.dress(_rifle, _data, false, camo)


## 들고 있는 무기를 바꾼다. 모델과 발사음이 그 무기 것으로 바뀐다.
## id는 game/weapons/armory.gd의 무기 번호, attachments는 부착물 빌드 코드(attachments.gd).
func set_weapon(id: int, attachments := 0) -> void:
	id = clampi(id, 0, Armory.WEAPONS.size() - 1)
	var code := Attachments.pack(id, attachments)
	if code == _weapon_code or _audio == null:
		return
	_weapon_code = code
	_data = Attachments.apply(Armory.WEAPONS[id], attachments) as WeaponData
	_audio.set_weapon(_data)
	if _hold == null:
		return
	if _rifle != null:
		_rifle.queue_free()
	_rifle = _data.model.instantiate() as Node3D
	add_child(_rifle)
	_flash = Effects.muzzle_flash(FLASH_SIZE)
	_flash.position = GunLook.prepare(_rifle, _data, false, _camo)
	_rifle.add_child(_flash)
	_hold.set_weapon(_rifle, _data)
	# 바꾼 바로 그 프레임에 쓰러져도 총이 발밑이 아니라 쥐고 있던 자리에서 떨어지게 한다.
	_rifle.transform = _hold.gun
	_look.show_wrap(_data.support_grips or _data.blade)


## 늦게 받은 총 모델이 왔다(asset_pack.gd). 대신 든 소총을 바꿔 든다.
func late_asset(pack: String) -> void:
	if _data != null and pack == GunModels.pack_of(_data.model_path):
		var code := _weapon_code
		_weapon_code = -1
		set_weapon(Attachments.primary_of(code), Attachments.build_of(code))


## 같은 프로세스에 있는 플레이어(봇)의 자세와 총을 그대로 따른다.
func follow(player) -> void:
	set_pose(player.is_low(), player.alive)
	pitch = player.view_pitch
	aiming = player.weapon.aim_blend > 0.5
	set_weapon(player.weapon.weapon_id(), player.weapon.data.build)
	if _hold != null:
		_hold.reloading(player.weapon.state.reload_left > 0.0)


## 이번에 쏜 탄 하나가 닿은 곳. normal은 벽의 방향이고, 사람이나 하늘로 갔으면 0이다.
## 판정한 쪽(session_combat.gd)이 play_shot 전에 부른다. 부르지 않으면 겨눈 쪽으로 짐작한다.
func add_shot_end(point: Vector3, normal := Vector3.ZERO) -> void:
	_shot_ends.append([point, normal])


## 서버가 알려 준 장전 상태. 탄창을 가는 동작을 하고, 가까이서 장전 소리가 들린다.
func set_reloading(on: bool) -> void:
	if _audio != null:
		_audio.reloading(on)
	if _hold != null:
		_hold.reloading(on)


## 수류탄의 핀을 뽑았다(서버가 알려 줬다). 소리만 난다.
func pull_pin() -> void:
	if _audio != null and _audio.is_inside_tree():
		_audio.pin()


## 적을 쓰러뜨렸다. 우리 편이면 외친다(soldier_voice.gd).
func got_kill() -> void:
	if _audio != null and _audio.is_inside_tree():
		_audio.say("down")


## quiet는 소음기: 작은 소리가 가까이서만 들리고 총구 화염이 없다(예광탄은 보인다).
func play_shot(quiet := false) -> void:
	var ends := _shot_ends
	_shot_ends = []
	if _audio == null or not _audio.is_inside_tree():
		return
	_audio.shot(quiet)
	if _hold != null:
		_hold.shot()
	if _flash == null or not visible:
		return
	# 총구 화염과, 겨눈 쪽으로 뻗는 예광탄. 어디서 쏘는지 눈으로 알 수 있게 한다.
	if not quiet:
		_flash_left = FLASH_TIME
		Effects.show_flash(_flash)
	if ends.is_empty():
		ends = _guess_ends()
	_shots += 1
	var every := maxi(_data.tracer_every, 1)
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else global_position
	for index in mini(ends.size(), PELLET_LINES):
		var end: Array = ends[index]
		var passed := _passes_by(end[0], eye)
		if _shots % every == 0 or passed:
			Effects.tracer(get_tree().current_scene, _flash.global_position, end[0])
		if end[1] != Vector3.ZERO and eye.distance_to(end[0]) < IMPACT_RANGE:
			Effects.impact(get_tree().current_scene, end[0], end[1])


## 맞았다. push는 쏜 사람에서 맞은 사람 쪽(월드). killed면 쓰러지는 쪽을 정하는 데 쓴다.
func hit_from(push: Vector3, headshot: bool, killed: bool) -> void:
	_last_hit = [push, headshot]
	if not killed:
		_flinch(push, headshot)


## 맞았다는 것만 안다(스냅샷의 FLAG_HURT). 이미 움찔하고 있으면 그대로 둔다.
func hurt() -> void:
	if _motion != null and not _motion.is_flinching() and is_inside_tree():
		_flinch(global_transform.basis.z, false)


func set_color(color: Color) -> void:
	_tint = color
	if _look != null:
		_look.set_color(color)


## 보간 없이 자세만 바로 반영한다. 같은 프로세스에 있는 플레이어(봇)에 붙여 쓸 때 사용한다.
func set_pose(is_low: bool, is_alive: bool) -> void:
	alive = is_alive
	low = is_low


func push(
	tick: int, at: Vector3, yaw: float, is_low: bool, is_alive: bool, view_pitch := 0.0
) -> void:
	if not _samples.is_empty():
		if tick <= int(_samples.back()[0]):
			return
		# 한동안 오지 않다가(벽 뒤에 있었다) 다시 왔으면 그 사이를 잇지 않는다.
		if tick - int(_samples.back()[0]) > MAX_GAP:
			_samples.clear()
	_samples.append([tick, at, yaw, is_low, is_alive, view_pitch])
	if _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


## 서버가 이 사람을 보내지 않는 동안(보이지도 들리지도 않는다. game/net/sight.gd) 숨어 쉰다. 다시 보낼 때는 옛
## 자리에서 미끄러져 오지 않고 새 자리(at)에 선다.
func rest(on: bool, at := Vector3.ZERO) -> void:
	visible = not on
	set_process(not on)
	if _model != null:
		_model.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	_samples.clear()
	_has_last = false
	if not on:
		position = at


## 쓰러진 몸을 아직 보여 주는 중인지.
func is_lying() -> bool:
	return not alive and _dead_time < DEATH_SHOW_TIME


## render_tick 시점의 모습으로 갱신한다. 최신 스냅샷보다 앞서면 예측하지 않고 최신 위치에 둔다.
func sample(render_tick: float) -> void:
	if _samples.is_empty():
		return
	var newer: Array = _samples.back()
	var older: Array = _samples.front()
	for index in range(_samples.size() - 1, -1, -1):
		var entry: Array = _samples[index]
		if float(entry[0]) <= render_tick:
			older = entry
			newer = _samples[mini(index + 1, _samples.size() - 1)]
			break
		newer = entry
	var span := float(newer[0]) - float(older[0])
	var weight := 0.0
	if span > 0.0:
		weight = clampf((render_tick - float(older[0])) / span, 0.0, 1.0)
	var from: Vector3 = older[1]
	var to: Vector3 = newer[1]
	position = from.lerp(to, weight)
	rotation.y = lerp_angle(float(older[2]), float(newer[2]), weight)
	pitch = lerpf(float(older[5]), float(newer[5]), weight)
	alive = older[4]
	low = older[3]


## local은 아바타 기준 수평 속도(x: 오른쪽, y: 뒤쪽이 +), rising은 위로 오르는 속도(m/s).
func _play_movement(local: Vector2, rising: float) -> void:
	var speed := local.length()
	_sliding = MoveClips.is_sliding(low, speed, _sliding) and not _airborne
	if _airborne or _sliding:
		_play(MoveClips.air_clip(rising) if _airborne else "move/slide", 1.0)
		return
	if low:
		if speed > MOVE_THRESHOLD:
			_play("crouch_walk", clampf(speed / CROUCH_CLIP_SPEED, 0.6, 2.0))
		else:
			_play("crouch_idle", 1.0)
		return
	if speed <= MOVE_THRESHOLD:
		_play("idle", 1.0)
		return
	var clip := "run_f"
	if absf(local.x) > absf(local.y):
		clip = "run_r" if local.x > 0.0 else "run_l"
	elif local.y > 0.0:
		clip = "run_b"
	_play(clip, clampf(speed / RUN_CLIP_SPEED, 0.5, 1.8))


func _play(clip: String, speed: float) -> void:
	if not _animation.has_animation(clip):
		return
	if _animation.current_animation != clip:
		_animation.play(clip, BLEND_TIME)
	_animation.speed_scale = speed


## 발밑에 땅이 없는지. 스냅샷에는 공중이라는 표시가 없으므로 오르내리는 동안에만 발밑을 살핀다
## (비탈과 계단을 달릴 때도 오르내리지만 그때는 발밑에 땅이 있다).
func _off_ground(rising: float) -> bool:
	if not _airborne and absf(rising) < MoveClips.LIFT_SPEED:
		return false
	var from := global_position + Vector3.UP * GROUND_ABOVE
	var to := global_position + Vector3.DOWN * GROUND_BELOW
	return get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


## 뼈 자세가 다 정해진 뒤(body_motion.gd): 총을 어깨에 놓고 두 손을 붙인다.
func _hold_rifle() -> void:
	if _rifle == null or not alive:
		return
	_hold_frame += 1
	_hold.apply(_skeleton, _hold_frame % _hold_every() == 0)
	_rifle.transform = _hold.gun


func _hold_every() -> int:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not camera.is_position_in_frustum(global_position + Vector3.UP):
		return 4
	var away := camera.global_position.distance_to(global_position) * camera.fov / 75.0
	if away < HOLD_NEAR:
		return 1
	return 2 if away < HOLD_FAR else 4


func _look_direction() -> Vector3:
	var basis_now := global_transform.basis.orthonormalized()
	return (-basis_now.z).rotated(basis_now.x, pitch).normalized()


## 몸의 가운데를 판정 상자의 가운데에 맞춘다. 원본 모델은 뒤로 30 cm쯤 비켜나 있어, 그대로 두면
## 보이는 등을 맞혀도 빗나간다.
func _center_model() -> void:
	var hips := _skeleton.find_bone(HIPS_BONE)
	if hips < 0:
		return
	var at := _skeleton.get_bone_global_rest(hips).origin
	var middle := Vector3(at.x, 0.0, at.z + LEAN_AHEAD)
	_look.put_shadow(middle)
	_model_rest = -(Basis(Vector3.UP, PI) * middle * _model.scale.x)
	_model.position = _model_rest


## 상체 움직임, 총을 쥔 두 팔, 자세표로 만든 동작을 붙인다. 뼈 이름이 다른 모델이면 원래 동작만 쓴다.
func _add_motion() -> void:
	var frame := _skeleton.transform
	var above := _skeleton.get_parent()
	while above is Node3D and above != self:
		frame = (above as Node3D).transform * frame
		above = above.get_parent()
	var hold := GunHold.new(_skeleton, frame)
	if not hold.is_ready():
		return
	_hold = hold
	_motion = BodyMotion.new()
	_motion.after_pose = _hold_rifle
	_skeleton.add_child(_motion)
	var root := _animation.get_node_or_null(_animation.root_node)
	if root == null:
		root = _animation.get_parent()
	var path := str(root.get_path_to(_skeleton))
	_animation.add_animation_library("fall", DeathClips.build(_skeleton, path))
	_animation.add_animation_library(MoveClips.LIBRARY, MoveClips.build(_skeleton, path))


## 탄이 갔을 곳을 짐작한다(접속한 쪽은 다른 사람의 탄이 어디 맞았는지 모른다).
func _guess_ends() -> Array:
	var from := global_position + Vector3.UP * (LOW_EYE_HEIGHT if low else EYE_HEIGHT)
	var space := get_world_3d().direct_space_state
	var look := _look_direction()
	var spread := GUESS_SPREAD + deg_to_rad(_data.pellet_spread_deg) * float(_data.pellets > 1)
	var ends: Array = []
	for index in PELLET_LINES if _data.pellets > 1 else 1:
		var side := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		var to := from + (look + side * spread).normalized() * SHOT_LENGTH
		var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
		if wall.is_empty():
			ends.append([to, Vector3.ZERO])
		else:
			ends.append([wall["position"], wall["normal"]])
	return ends


## 탄이 내 귓가를 스쳤는지. 스쳤으면 소리(remote_audio.gd의 near_miss)와 화면에 알린다.
func _passes_by(to: Vector3, eye: Vector3) -> bool:
	var from := _flash.global_position
	var near: Array = HitMath.closest_pass(from, to, eye)
	if float(near[0]) > NEAR_MISS or from.distance_to(near[1]) < NEAR_MISS_FROM:
		return false
	if _audio.has_method("near_miss"):
		_audio.call("near_miss", near[1], near[0])
	get_tree().call_group(&"blast_feel", "feel_pass", 1.0 - float(near[0]) / NEAR_MISS)
	return true


func _flinch(push_to: Vector3, headshot: bool) -> void:
	if _audio != null and is_inside_tree():
		_audio.struck()
	if _motion != null and alive and is_inside_tree():
		_motion.flinch(_skeleton.global_transform.basis.inverse() * push_to, headshot)


## 쓰러지기 시작한다. 맞은 쪽 반대로 넘어지게 동작을 고르고 몸을 조금 돌린다.
func _fall() -> void:
	_dead_time = 0.0
	var push_to: Vector3 = _last_hit[0]
	var headshot: bool = _last_hit[1]
	_last_hit = [Vector3.ZERO, false]
	if _audio != null and is_inside_tree():
		_audio.fell(headshot)
	push_to.y = 0.0
	var stood := global_transform.basis if is_inside_tree() else basis
	if push_to.length_squared() < 0.0001:
		push_to = stood.z
	_fall_push = (stood.inverse() * push_to).normalized()
	var clip := fall_clip(_fall_push, headshot)
	# 뒤로 넘어지는 동작은 +Z(등 쪽)로, 앞으로 엎어지는 동작은 -Z로 쓰러진다.
	var falls := Vector3.FORWARD if clip == "front" else Vector3.BACK
	var off := falls.signed_angle_to(_fall_push, Vector3.UP)
	_fall_turn = clampf(off, -FALL_TURN_LIMIT, FALL_TURN_LIMIT)
	if _animation.has_animation("fall/" + clip):
		_animation.play("fall/" + clip, 0.07)
		_animation.speed_scale = 1.0
	else:
		_play("death", 1.0)
	if _rifle != null:
		_gun_from = _rifle.transform
	if _motion != null:
		_motion.pitch = 0.0
		_motion.facing = false
		_hold.let_go()


## 쓰러지는 동작의 이름. push는 밀리는 쪽(아바타 기준, 정면은 -Z).
static func fall_clip(push_to: Vector3, headshot: bool) -> String:
	if headshot:
		return "head"
	return "front" if push_to.z < -0.2 else "back"


## 쓰러진 몸과 총. 다 보여 준 뒤 땅으로 가라앉아 사라진다.
func _lie(delta: float) -> void:
	_dead_time += delta
	var turned := smoothstep(0.0, FALL_TURN_TIME, _dead_time)
	var slid := 1.0 - pow(1.0 - clampf(_dead_time / 0.6, 0.0, 1.0), 2.0)
	var sink := smoothstep(DEATH_SHOW_TIME - SINK_TIME, DEATH_SHOW_TIME, _dead_time) * SINK_DEPTH
	_model.rotation.y = PI + _fall_turn * turned
	_model.position = _model_rest.rotated(Vector3.UP, _fall_turn * turned)
	_model.position += _fall_push * FALL_SLIDE * slid + Vector3.DOWN * sink
	if _rifle != null:
		_rifle.transform = _dropped_gun(_dead_time)
		_rifle.position.y -= sink
	visible = _dead_time < DEATH_SHOW_TIME


## 손에서 놓친 총: 밀린 쪽으로 조금 날아가 옆으로 눕는다.
func _dropped_gun(since: float) -> Transform3D:
	var along := -_gun_from.basis.z
	along.y = 0.0
	along = along.normalized() if along.length_squared() > 0.001 else Vector3.FORWARD
	var flat := Basis(Vector3.UP, -along.cross(Vector3.UP), -along)
	var to := _gun_from.origin + _fall_push * 0.3 + along * 0.12
	to.y = GUN_REST_HEIGHT
	var time := clampf(since / GUN_DROP_TIME, 0.0, 1.0)
	var at := _gun_from.origin.lerp(to, time)
	at.y = lerpf(_gun_from.origin.y, to.y, pow(time, 1.5))
	var turned := _gun_from.basis.orthonormalized().slerp(flat.orthonormalized(), time)
	return Transform3D(turned, at)


func _stand_up() -> void:
	visible = true
	_model.rotation.y = PI
	_model.position = _model_rest
	_last_hit = [Vector3.ZERO, false]
	if _motion != null:
		_motion.facing = true
	_play("idle", 1.0)
