extends Node3D
## 1인칭 무기 모델. 총과 팔과 총구 화염을 들고, 움직임을 맡은 것들을 차례로 불러 자리에 놓는다:
## - gun_pose.gd     총 전체의 자세(걸음, 달리기, 꺼내기, 근접, 재장전의 기울임, 시선보다 늦는 무게)
## - recoil_rig.gd   쏠 때 튀는 것. 총마다 다르다(recoil_profile.gd)
## - reload_track.gd 재장전과 펌프·노리쇠의 순서
## - gun_parts.gd    노리쇠, 탄창, 덮개, 실린더와 두 손
## 정조준하면 조준선이 화면 한가운데(탄이 가는 곳)에서 벗어나지 않게 흔들림을 거의 없앤다. 쏠 때 튀는 가늠쇠도 다음
## 발 전에 돌아온다.
## 모델은 tools/asset_pipeline/build_weapons.py로 만든 GLB이고, 없으면 임시 상자 모델을 쓴다.

## 처음 꺼낸 총의 노리쇠를 당겼다(back) 놓았다. player_audio.gd가 그 총의 소리를 낸다.
signal action_moved(back: bool)

const AssetPack := preload("res://game/core/asset_pack.gd")
const GunLook := preload("res://game/weapons/gun_look.gd")
const HeldDepth := preload("res://game/weapons/held_depth.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const RecoilRig := preload("res://game/weapons/recoil_rig.gd")
const GunPose := preload("res://game/weapons/gun_pose.gd")
const GunParts := preload("res://game/weapons/gun_parts.gd")
const ThrowRig := preload("res://game/weapons/throw_rig.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const CasingPool := preload("res://game/fx/casing_pool.gd")
const HIP_POSITION := Vector3(0.17, -0.17, -0.3)
const ADS_POSITION := Vector3(0.0, -0.085, -0.2)
## 재장전을 끊었을 때 자세를 푸는 빠르기(1/초).
const RELOAD_RELEASE := 7.0
const MUZZLE_POSITION := GunLook.MUZZLE_POSITION
const FLASH_TIME := 0.045
const SUPPRESSED_FLASH := 0.3
## 정조준 중에는 총구 화염이 목표를 가리지 않게 줄인다: 불길(배율 1에서 FLASH_REACH m)이 조준선 아래에 머문다.
## 조준선이 총열에 붙은 권총은 LEAST_FLASH보다 작아지지 않는다.
const ADS_FLASH := 0.6
const FLASH_REACH := 0.17
const LEAST_FLASH := 0.4
## 손으로 넘기는 총(펌프, 볼트액션)은 쏜 뒤 이만큼 있다가 넘긴다(player_audio.gd의 소리와 같은 값).
const CYCLE_DELAY := 0.24
## 손으로 넘길 때 노리쇠가 이만큼 열리면 탄피가 나온다.
const CYCLE_OPEN := 0.85
## 정조준 중에는 탄피가 빠르게, 조금 아래로 튀어 두어 프레임 만에 화면 밖으로 나간다:
## 옆으로 곱하고, 위로 더한다(m/s).
const AIMED_SIDE := 2.3
const AIMED_SINK := -2.2
## 탄피가 도는 빠르기(라디안/초): 앞뒤로 재주넘기, 옆돌기, 제 축으로 굴기.
const CASE_SPIN := Vector3(16.0, 24.0, 9.0)
const LINK_WAY := Vector3(1.7, 1.5, -0.3)
## 리볼버에서 쏟아지는 탄피의 빠르기(총 좌표 m/s)와 약실이 놓인 반지름(m).
const DUMP_WAY := Vector3(-0.05, -0.35, 0.55)
const CHAMBERS := 0.0125
## 탄피와 탄창이 떨어지는 높이(m): 서 있는 사람이 든 총에서 바닥까지.
const HOLD_HEIGHT := 1.45
## 헛친 총은 휘두른 뒤 이때(초)부터 내려간다. 되돌아오던 동작에 이어져 두 번 출렁이지 않는다.
const WHIFF_LOWER := 0.25
const ARMS := "res://game/weapons/models/arms.glb"
const Effects := preload("res://game/fx/effects.gd")
const SideGlow := preload("res://game/weapons/side_glow.gd")
const Options := preload("res://game/core/options.gd")

var aim_blend := 0.0
var sprint_target := 0.0
var move_speed := 0.0
var on_floor := true
## 눈앞의 벽이 얼마나 가까운지(0~1). player_feedback.gd가 매 프레임 넣는다.
var wall_push := 0.0

var _pose := GunPose.new()
var _recoil := RecoilRig.new()
var _parts := GunParts.new()
var _flash_left := 0.0
var _muzzle_light: OmniLight3D
var _muzzle_mesh: Node3D
## 정조준하고 쏠 때 총구 양옆으로 번지는 빛.
var _glow: SideGlow
var _model: Node3D
var _placeholder: Node3D
var _data: WeaponData
var _arm_right: Node3D
var _arm_left: Node3D
var _arm_left_grip: Node3D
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
## 탄창에 남은 탄. 비면 노리쇠가 뒤로 걸린다.
var _ammo := 1
## 뱉어야 할 탄피가 노리쇠를 따라 나올 때까지 남은 시간(초, 음수면 없다)과, 손으로 넘기는 탄피가 이미 나왔는지.
var _case_wait := -1.0
var _case_out := true
## 태어난 뒤 한 번이라도 꺼낸 총. 처음 꺼낼 때는 노리쇠를 당긴다.
var _drawn := {}
var _pulled_back := false
var _shown_before := false
## 지난 프레임의 눈의 자리(월드): 몸이 움직이는 빠르기를 탄피와 착지에 쓴다.
var _eye := Vector3.INF
var _body_speed := Vector3.ZERO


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
	_case_wait = -1.0
	_case_out = true
	_pose.set_style(_data.carry, _data.sprint_out)
	_recoil.set_profile(_data.kick_profile)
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
	# 부착물(조준경, 총구 장치, 확장 탄창)과 재질. 총구 장치를 달면 화염이 그 끝으로 옮겨 간다.
	var muzzle_at := GunLook.prepare(_model, _data, true)
	_parts.bind(_model, _data)
	_flash_energy = 0.4 if _data.suppressed else 2.5
	if _muzzle_mesh != null:
		_muzzle_mesh.position = muzzle_at
		_muzzle_light.position = muzzle_at
		_muzzle_mesh.call("dress", _data)
		_glow.dress(_data)
	_place_arms()
	_hip_position = HIP_POSITION + _data.hip_offset
	_ads_tilt = deg_to_rad(_data.aim_tilt)
	_ads_position = aimed_position(_data)
	_hide_when_aimed = _data.hide_when_aimed
	var pool := CasingPool.of(self)
	if pool != null:
		pool.warm_up(_data.casing)


## 정조준한 총의 자리(카메라 기준). 조준선(또는 aim_tilt만큼 든 총의 구슬)이 화면 가운데에 온다.
static func aimed_position(data: WeaponData) -> Vector3:
	var bead := Vector3(0.0, data.sight_height, -data.bead_distance)
	var turned := Basis(Vector3.RIGHT, deg_to_rad(data.aim_tilt)) * bead
	return Vector3(0.0, 0.0, -data.aim_distance - data.bead_distance) - turned


## 시선이 화면 픽셀로 relative만큼 돌았다: 총이 무게만큼 늦게 따라온다.
func add_look_delta(relative: Vector2) -> void:
	_pose.look(relative)


## 발소리가 났다(player.gd). 총의 흔들림이 발 디딤과 맞는다.
func step() -> void:
	_pose.step()


## 탄창에 남은 탄이 바뀌었다. 마지막 발이면 노리쇠가 뒤로 걸린다.
func set_ammo(left: int, _size := 0) -> void:
	_ammo = left


func kick(kick_deg: Vector2) -> void:
	_pose.interrupt()
	if _data != null:
		_recoil.fire(kick_deg.x, _data.fire_interval)
		if _data.hand_cycled():
			_cycle_time = -CYCLE_DELAY
			_case_out = false
		elif not _data.casing.is_empty():
			_case_wait = RecoilRig.open_at(_data.kick_profile)
	_flash_left = FLASH_TIME
	_parts.fire()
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
	_case_out = _parts.cylinder == null
	_pose.interrupt()
	if _data != null:
		_parts.begin_reload(empty)


## 재장전을 끊었다(한 발씩 넣다가 쏘거나 무기를 바꿈). 자세를 부드럽게 푼다.
func stop_reload() -> void:
	_reload_time = -1.0


## 무기를 바꿔 꺼낸다. duration초 뒤에 쏠 수 있다. 태어나 처음 꺼내는 총이면 이어서 노리쇠를 당긴다.
func play_equip(duration: float) -> void:
	var gun := _data.model_path if _data != null else ""
	_pose.play_draw(duration, not _drawn.has(gun))
	_drawn[gun] = true


func play_melee() -> void:
	_pose.play_melee()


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
	_watch_body(delta)
	_advance(delta)
	_place_gun(delta)
	_place_parts(delta)
	_throw_casings(delta)

	_flash_left = maxf(_flash_left - delta, 0.0)
	var flashing := _flash_left > 0.0
	_muzzle_mesh.visible = flashing
	_glow.visible = _glow.visible and flashing
	_muzzle_light.light_energy = _flash_energy if flashing else 0.0


## 몸이 움직이는 빠르기를 재고, 죽었다 살아나면 다음에 꺼내는 총을 처음 꺼내는 것으로 친다.
func _watch_body(delta: float) -> void:
	if not visible and _shown_before:
		_drawn.clear()
	_shown_before = visible
	var holder := get_parent() as Node3D
	if holder == null or not is_inside_tree() or delta <= 0.0:
		return
	var moved := (holder.global_position - _eye) / delta if _eye.is_finite() else Vector3.ZERO
	# 되살아나 자리를 옮긴 것은 움직임이 아니다.
	_body_speed = moved if moved.length() < 40.0 else Vector3.ZERO
	_eye = holder.global_position


## 재장전과 펌프·노리쇠의 순서를 진행해 _track을 채운다.
func _advance(delta: float) -> void:
	if _reload_time >= 0.0:
		_reload_time += delta
		if _reload_time >= _reload_total:
			_reload_time = -1.0
	if _reload_time >= 0.0:
		_reload_weight = 1.0
		if _data.loads_shells():
			_track.sample_shells(_reload_time, _reload_total, _data.reload_time * 0.5,
				_data.shell_time, _reload_empty)
		else:
			_track.sample(_data.reload_style, _reload_time, _data.reload_time, _reload_total,
				_reload_empty)
	else:
		_reload_weight = move_toward(_reload_weight, 0.0, delta * RELOAD_RELEASE)
		if _reload_weight <= 0.0:
			_track.clear()
			_check_action()
	if _cycle_time < 10.0:
		_cycle_time += delta
		_track.sample_cycle(_cycle_time, _data.reload_style == "bolt")


## 처음 꺼낸 총의 노리쇠를 당겨 장전을 확인하는 동작.
func _check_action() -> void:
	var checking := _pose.check_time()
	if checking < 0.0 or _data == null:
		_pulled_back = false
		return
	_track.sample_check(_data.reload_style, checking)
	_track.pull *= _pose.check_weight()
	if (_track.pull > 0.5) != _pulled_back:
		_pulled_back = not _pulled_back
		action_moved.emit(_pulled_back)


func _place_gun(delta: float) -> void:
	_pose.aim = aim_blend
	_pose.sprint_target = sprint_target
	_pose.move_speed = move_speed
	_pose.on_floor = on_floor
	_pose.wall_push = wall_push
	var aim := smoothstep(0.0, 1.0, aim_blend)
	var style := _data.reload_style if _data != null else "mag"
	var sight := _data.sight_height if _data != null else 0.0
	var dip := _throw_rig.gun_dip() if _throw_rig != null else 0.0
	var pose := _pose.update(delta, _track, style, _reload_weight, dip, -_body_speed.y)
	_recoil.update(delta, aim, sight)
	# 조준선을 축으로 도는 기울기: 정조준 중에도 남는 유일한 흔들림이다(겨눈 점은 그대로).
	var axis := Vector3(0.0, sight * aim, 0.0)
	var lean := Basis(Vector3.BACK, _pose.lean())
	var held := Basis(Vector3.RIGHT, _ads_tilt * aim)
	transform = Transform3D(
		pose.basis * held, _hip_position.lerp(_ads_position, aim) + pose.origin
	) * Transform3D(lean, axis - lean * axis) * _recoil.kick


## 부품과 손을 순서와 반동에 맞춰 놓는다.
func _place_parts(delta: float) -> void:
	var checking := _pose.check_time() >= 0.0 and _reload_weight <= 0.0
	var weight := _pose.check_weight() if checking else _reload_weight
	var bolt := _recoil.bolt
	if _ammo <= 0 and _reload_weight <= 0.0 and _recoil.stays_open():
		bolt = 1.0
	_parts.update(_track, weight, bolt, _recoil.kick, _pose.grab, _pose.sprint, delta)
	var shown := not (_hide_when_aimed and aim_blend > 0.85)
	if _model != null:
		_model.visible = shown
	if _arm_right != null:
		_arm_right.visible = shown
		_parts.arm_left.visible = shown
	if _parts.mag_let_go:
		_drop_magazine()


## 노리쇠가 뒤에 닿은 때 탄피를 뱉는다. 손으로 넘기는 총은 노리쇠가 열린 때, 리볼버는 실린더를 털 때다.
func _throw_casings(delta: float) -> void:
	if _case_wait >= 0.0:
		_case_wait -= delta
		if _case_wait < 0.0:
			_eject(_data.casing, _data.eject_point, _data.eject_way)
			if _data.link_point != Vector3.ZERO:
				_eject("link", _data.link_point, LINK_WAY)
	if _case_out or _data == null:
		return
	if _parts.cylinder == null:
		_case_out = _track.pull > CYCLE_OPEN
		if _case_out:
			_eject(_data.casing, _data.eject_point, _data.eject_way)
	elif _track.eject >= _parts.cylinder.EJECT_FREE:
		_case_out = true
		for shell in _data.magazine_size:
			var side := Vector3.RIGHT.rotated(Vector3.BACK, TAU * shell / _data.magazine_size)
			_eject("357", _parts.cylinder.dump_point() + side * CHAMBERS, side * 0.2 + DUMP_WAY)


## 탄피 하나. at과 way는 총 좌표이고 몸이 움직이는 빠르기를 더한다. 발마다 조금씩 다르게 난다.
func _eject(kind: String, at: Vector3, way: Vector3) -> void:
	var pool := CasingPool.of(self)
	if pool == null or not visible:
		return
	var speed := case_speed(way, smoothstep(0.0, 1.0, aim_blend),
		Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)))
	var spin := CASE_SPIN * Vector3(
		randf_range(0.5, 1.0), randf_range(0.5, 1.0), randf_range(-1.0, 1.0))
	if randf() < 0.25:
		spin = -spin
	var way_out := global_basis.orthonormalized()
	pool.eject(kind, Transform3D(way_out, global_transform * at),
		way_out * speed + _body_speed, way_out * spin)


## 탄피가 튀어 나가는 빠르기(총 좌표 m/s). chance는 발마다 다른 몫(-1~1).
static func case_speed(way: Vector3, aim: float, chance: Vector3) -> Vector3:
	var up := way.y + 0.3 * chance.y
	return Vector3(
		way.x * lerpf(1.0, AIMED_SIDE, aim) * (1.0 + 0.15 * chance.x),
		lerpf(up, minf(up + AIMED_SINK, 0.0), aim),
		way.z + 0.45 * chance.z * lerpf(1.0, 0.3, aim))


## 다 쓴 탄창이 삽입구에서 미끄러져 돌며 떨어진다.
func _drop_magazine() -> void:
	var pool := CasingPool.of(self)
	var mag := _parts.mag as MeshInstance3D
	if pool == null or mag == null:
		return
	var way := global_basis.orthonormalized()
	pool.drop_magazine(mag, _data, way * Vector3(-0.15, -1.3, 0.2) + _body_speed,
		way * Vector3(randf_range(-4.0, -2.0), randf_range(-1.0, 1.0), randf_range(-3.0, 1.5)))


## 쏜 뒤 탄피가 바닥에 닿기까지(초). 소리가 눈에 보이는 튐과 맞는다. 쏠 때 뱉지 않는 총이면 음수.
func casing_fall() -> float:
	if _data == null or _data.casing.is_empty():
		return -1.0
	var up := _data.eject_way.y + AIMED_SINK * smoothstep(0.0, 1.0, aim_blend)
	var wait := CYCLE_DELAY + ReloadTrack.open_after(_data.reload_style == "bolt") \
		if _data.hand_cycled() else RecoilRig.open_at(_data.kick_profile)
	return wait + CasingPool.fall_time(up, HOLD_HEIGHT)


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
	_parts.arm_right = _arm_right
	_parts.arm_left = _arm_left
	if _arm_left_grip != null:
		var unused := _arm_left if _data.support_grips else _arm_left_grip
		unused.visible = false
		_parts.arm_left = _arm_left_grip if _data.support_grips else _arm_left
	if _data.loads_shells() and _parts.hand_shell == null:
		_parts.hand_shell = _build_hand_shell()
		_arm_left.add_child(_parts.hand_shell)
	elif _parts.hand_shell != null:
		_parts.hand_shell.visible = false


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
