extends CharacterBody3D
## 플레이어 한 명. 입력(InputCmd)을 받아 이동과 무기를 시뮬레이션한다.
## 같은 스크립트가 세 곳에서 쓰인다.
## - 로컬 플레이어: 화면, HUD, 소리를 갖고 키보드와 마우스에서 입력을 만든다.
## - 서버 측 플레이어: 화면 없이 클라이언트가 보낸 입력으로 움직인다.
## - 클라이언트 예측: 서버 상태로 되돌린 뒤(restore_state) 밀린 입력을 다시 돌린다.
## 이동 수치와 계산은 MoveMath에 둔다.

signal health_changed(health: float)
## 수류탄을 던졌을 때. 판정 권한이 있는 쪽(서버, 로컬 대전)만 받아서 실제로 만든다.
## kind는 game/match/field_kit.gd의 LETHALS나 TACTICALS, cooked는 손에서 탄 신관(초).
signal grenade_thrown(origin: Vector3, direction: Vector3, kind: String, cooked: float)
## 근접 공격을 휘둘렀을 때. 맞았는지는 판정 권한이 있는 쪽이 정한다.
signal melee_swung(origin: Vector3, direction: Vector3)
## 수류탄의 핀을 뽑았다. 가까운 사람들에게 그 소리가 들린다.
signal pin_pulled

enum MoveState { NORMAL, SLIDING, MANTLING }

const MoveMath := preload("res://game/movement/move_math.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const InputReader := preload("res://game/player/input_reader.gd")
const WeaponController := preload("res://game/weapons/weapon_controller.gd")
const ViewModel := preload("res://game/weapons/view_model.gd")
const Hud := preload("res://game/ui/hud.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const AimAssist := preload("res://game/player/aim_assist.gd")
const PlayerAudio := preload("res://game/player/player_audio.gd")
const TickPath := preload("res://game/player/tick_path.gd")
const PlayerFeedback := preload("res://game/player/player_feedback.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Settings := preload("res://game/core/settings.gd")
const FovMath := preload("res://game/player/fov_math.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const HitCue := preload("res://game/combat/hit_cue.gd")
const FieldKit := preload("res://game/match/field_kit.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
## 예측 보정으로 생긴 위치 차이를 화면에서 풀어 주는 속도와, 보간하지 않고 바로 옮기는 거리.
const CORRECTION_SMOOTHING := 12.0
## 근접 공격 사이의 간격과, 그중 총을 쏠 수 없는 앞부분(초).
const MELEE_COOLDOWN := 0.9
const MELEE_BUSY := 0.45
## 빗나간 근접 공격은 이만큼(초) 총을 못 쏜다. 맞으면 MELEE_BUSY로 줄어든다.
const MELEE_WHIFF := 0.8
## 근접 공격을 누른 뒤 실제로 닿기까지의 시간(초)과, 그동안 앞으로 내딛는 속도(m/s)와 시간(초).
const MELEE_WINDUP := 0.1
const LUNGE_SPEED := 4.0
const LUNGE_TIME := 0.15
const CORRECTION_SNAP_DISTANCE := 2.0
const DAMAGE_MARK_TIME := 1.5
## 터치로 화면을 끌 때의 시선 감도(화면 단위당 라디안).
const TOUCH_LOOK_SENSITIVITY := 0.0045
const BASE_SENSITIVITY := 0.002
const ADS_SENSITIVITY_SCALE := 0.6
const PITCH_LIMIT := 1.55
const BASE_FOV := 80.0
const SPRINT_FOV_BONUS := 4.0
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.1
const STAND_EYE := 1.6
const CROUCH_EYE := 0.95
const SLIDE_EYE := 0.8
const MANTLE_REACH := 0.7
const FOOTSTEP_DISTANCE := 2.2
const WORLD_MASK := 1
const BODY_LAYER := 2
## 사람만 막는 층(경기장 둘레의 보이지 않는 벽, 난간. maps/arena_kit.gd). 총알은 지나간다.
const CLIP_MASK := 8
const MAX_HEALTH := 100.0
## 이만큼이면 던져도 줄지 않는다(커스텀 규칙의 무제한).
const ENDLESS := 99

var move_state := MoveState.NORMAL
var crouching := false
var health := MAX_HEALTH
var alive := true
## 화면, HUD, 소리를 갖는 로컬 플레이어인지. 트리에 넣기 전에 정한다.
var is_local := true
## 스스로 입력을 읽어 틱을 돌린다. 세션이 틱을 직접 돌릴 때는 끈다.
var auto_simulate := true
## 입력에 담긴 시선 각도를 몸에 그대로 적용한다(서버 측 플레이어와 봇).
var view_from_cmd := false
## 헤드리스 테스트에는 포인터 잠금이 없으므로 끌 수 있게 한다.
var require_mouse_capture := true
## 고개를 든 각도(라디안). 다른 사람에게 보이는 총구 방향에 쓴다.
var view_pitch: float:
	get:
		return _head.rotation.x
## 마우스 감도 배율. - 와 = 키로 조절하고 설정 파일에 저장한다.
var sensitivity_scale := 1.0:
	set(value):
		sensitivity_scale = clampf(value, Settings.MIN_SENSITIVITY, Settings.MAX_SENSITIVITY)
## 정조준 중 시선 감도 배율(설정의 ADS 감도). 1이면 총마다 정한 기본 비율 그대로.
var ads_sensitivity := 1.0
## 맨눈 세로 시야각(도). 설정의 시야각(16:9 가로)을 바꿔 넣는다. 총 모델은 원래 시야처럼 보이게 맞춘다.
var hip_fov := BASE_FOV:
	set(value):
		hip_fov = clampf(value, 20.0, 120.0)
		if _view_rig != null:
			var stretch := FovMath.view_model_scale(hip_fov, BASE_FOV)
			_view_rig.scale = Vector3(stretch, stretch, 1.0)
var weapon: WeaponController
## 주무기 번호(game/weapons/armory.gd). 무기 칸 0은 이 총, 1은 권총이다.
var primary := Armory.DEFAULT_PRIMARY
## 주무기의 부착물(빌드 코드)과, 주무기와 장비까지 합친 로드아웃 코드(game/weapons/attachments.gd).
var build := 0
var loadout_code := Armory.DEFAULT_PRIMARY
## 고른 장비(game/match/field_kit.gd): 던지는 것 둘과, 킬스트릭 버튼 1, 2, 3이 부르는 것.
var lethal: String = FieldKit.LETHALS[0]
var tactical: String = FieldKit.TACTICALS[0]
var streak_kinds: Array = Killstreaks.DEFAULT
## 남은 살상 장비(수류탄이나 점착 폭탄). 클라이언트에서는 서버가 알려 주는 값으로 맞춘다.
var grenades := 2:
	set(value):
		grenades = value
		if hud != null:
			hud.set_grenades(grenades, flashes)
## 남은 전술 장비(섬광탄이나 연막탄).
var flashes := 1:
	set(value):
		flashes = value
		if hud != null:
			hud.set_grenades(grenades, flashes)
## 커스텀 규칙(apply_rules)과 생존의 적 봇이 바꾸는 값: 최대 체력, 이동 속도와 중력 배율, 목숨당 수류탄.
var max_health := MAX_HEALTH
var speed_scale := 1.0
var gravity_scale := 1.0
var frags_per_life := 2
var flashes_per_life := 1
## 다음 근접 공격까지 남은 시간(초).
var melee_cooldown := 0.0
## 휘두른 뒤 총을 다시 쥐기까지(초). 휘두를 때 MELEE_WHIFF가 되고, 맞으면 판정한 쪽(session_combat.gd)과
## 맞았다는 소식을 받은 화면이 MELEE_BUSY로 줄인다.
var melee_busy := MELEE_BUSY
var view_model: ViewModel
var hud: Hud
## 터치 조작. 터치 기기에서만 만들어진다.
var touch: TouchControls
## 조준 보조 대상(보이는 적의 가슴 위치). 터치 조작일 때 세션이 매 틱 채운다.
var assist_targets: Array = []
## 키보드·마우스·게임패드 읽기(켜고 끄기 방식, 위아래 뒤집기, 스틱 시선).
var input := InputReader.new()
## 누른 킬스트릭 칸(1, 2, 3). 판정 쪽(game/match/killstreaks.gd)이 읽고 0으로 되돌린다.
var streak_request := 0
## 겨눈 채 달리기 단추를 눌러 숨을 참고 있는지(저격총, game/weapons/sway.gd).
var holds_breath := false
## 누르고 있는 공습 버튼의 종류("airstrike", "carpet"). 누르는 동안 떨어질 자리를 보여 주고, 놓으면 부른다.
var aiming_strike := ""
## 총격과 폭발의 화면 연출(로컬 플레이어만).
var feedback: PlayerFeedback
## 지난 입력에서 누르고 있던 버튼(InputCmd의 비트). 폭탄을 놓고 해체하는 규칙(bomb_rules.gd)도 읽는다.
var held_buttons := 0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _sprinting := false
var _slide_time := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_progress := 0.0
## 이동 속도에 쓰는 정조준 정도(0~1)와, 근접 공격 간격에서 남은 시간. 예측을 다시 돌려도 같은 값이
## 나오도록 입력만으로 계산하고 capture_state에 함께 담는다.
var _aim_slow := 0.0
var _lunge_left := 0.0
var _suppress_fire := false
var _selected_slot := 0
var _touch_paused := false
var _assist_slow := 1.0
var _visual_offset := Vector3.ZERO
var _path := TickPath.new()
## 최근에 나를 맞힌 위치들. 각 항목은 [위치, 남은 표시 시간].
var _damage_sources: Array = []
var _step_distance := 0.0
## 휘두른 근접 공격이 닿기까지 남은 시간(초). 0이면 휘두르지 않은 것.
var _melee_hit_left := 0.0
## 수류탄을 던지는 동작(팔을 젖혔다가 놓기까지의 시간).
var _throw := GrenadeThrow.new()
var _shape: CapsuleShape3D
## 내 캐릭터의 소리(다른 사람의 캐릭터는 null).
var _audio: PlayerAudio
## 소리를 낸 마지막 이동 상태와, 공중에서 가장 빨리 떨어진 속도(착지음).
var _heard_state := 0
var _fall_speed := 0.0
## 화면에 보이는 정조준 정도(0~1)와, 달리고 미끄러질 때 넓어진 시야(도).
var _shown_aim := 0.0
var _rush_fov := 0.0
## 1인칭 총 모델을 담는 틀. 시야각에 맞춰 화면 방향으로만 늘인다(hip_fov).
var _view_rig: Node3D

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera
@onready var _collision: CollisionShape3D = $Collision


func _ready() -> void:
	collision_layer = BODY_LAYER
	collision_mask = WORLD_MASK | CLIP_MASK
	# 캡슐 높이를 바꾸므로 씬 간에 공유되지 않게 복제한다.
	_shape = _collision.shape.duplicate() as CapsuleShape3D
	_collision.shape = _shape
	weapon = WeaponController.new()
	add_child(weapon)
	if is_local:
		_build_view()
	else:
		_camera.current = false
	weapon.setup(self, Armory.loadout(primary, build))
	if is_local:
		hud.set_health(health, max_health)
		sensitivity_scale = Settings.sensitivity()
		ads_sensitivity = Settings.ads_sensitivity()
		hip_fov = FovMath.vertical_from_horizontal(Settings.fov())
		if Settings.touch_enabled() and not view_from_cmd:
			set_touch(true)


## 경기 규칙(game/match/custom_rules.gd)을 몸에 적용한다. 서버와 클라이언트가 같은 값을 써야 예측이 맞는다.
func apply_rules(custom) -> void:
	max_health = custom.max_health()
	speed_scale = float(custom.value("speed"))
	gravity_scale = float(custom.value("gravity"))
	frags_per_life = int(custom.value("frags"))
	flashes_per_life = int(custom.value("flashes"))
	grenades = frags_per_life
	flashes = flashes_per_life
	health = max_health
	weapon.ammo_rule = str(custom.value("ammo"))
	weapon.recoil_scale = float(custom.value("recoil"))
	weapon.reset()
	if is_local:
		hud.set_health(health, max_health)
		hud.set_rule("hardcore", str(custom.value("hud")) == "hardcore")


## 입력을 받아도 되는 상태인지. 브라우저에서는 클릭으로 포인터를 잠근 뒤부터 조작한다.
func input_active() -> bool:
	if touch != null or (is_local and InputReader.on_pad() and not view_from_cmd):
		return not _touch_paused
	return not require_mouse_capture or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


## 터치 조작을 켜거나 끈다. 휴대폰에서는 시작할 때, 그 밖의 터치 기기에서는 화면을 만졌을 때 켜진다.
func set_touch(enabled: bool) -> void:
	if not enabled:
		if touch != null:
			touch.queue_free()
			touch = null
			hud.use_touch_layout(null)
		return
	if touch != null or not is_local:
		return
	touch = TouchControls.new()
	touch.calls = input.calls
	hud.add_child(touch)
	hud.use_touch_layout(touch)
	touch.look.connect(_on_touch_look)
	touch.pause_pressed.connect(set_paused.bind(true))


## 터치와 게임패드 조작에서의 일시 정지. 마우스 조작은 포인터 잠금 여부로 판단하므로 영향받지 않는다.
func set_paused(paused: bool) -> void:
	_touch_paused = paused
	input.release()
	input.calls.cancel()
	if touch != null:
		touch.visible = not paused
		touch.release_all()


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func is_sprinting() -> bool:
	return _sprinting


func is_low() -> bool:
	return crouching or move_state == MoveState.SLIDING


## 달리기와 난간 넘기 중에는 조준과 발사를 막는다.
## 수류탄을 던지는 동안에도 막는다.
func blocks_weapon() -> bool:
	return _sprinting or move_state == MoveState.MANTLING or not alive or _swings() or _throw.busy()


## 근접 공격에서 손이 아직 돌아오지 않았는지.
func _swings() -> bool:
	return melee_cooldown > MELEE_COOLDOWN - melee_busy


## 살상 장비(G), 전술 장비(F), 근접 공격(V), 킬스트릭(3, 4, 5). 예측을 다시 돌릴 때는 부르지 않는다(한 번만 일어나야 한다).
## 수류탄은 누르면 팔을 젖히고, 놓으면 그때의 시선 방향으로 나간다(game/combat/grenade_throw.gd).
func _use_equipment(cmd: InputCmd, pressed: int, let_go: int, delta: float) -> void:
	melee_cooldown = maxf(melee_cooldown - delta, 0.0)
	var aim := -_head.global_transform.basis.z
	if _melee_hit_left > 0.0:
		_melee_hit_left -= delta
		if _melee_hit_left <= 0.0:
			melee_swung.emit(eye_position(), aim)
	_tick_throw(cmd, aim, delta)
	_tick_streak_keys(cmd, pressed, let_go)
	if move_state == MoveState.MANTLING or not alive:
		return
	var hand_free := not _throw.busy() and not _swings()
	if hand_free and (pressed & InputCmd.GRENADE) != 0 and grenades > 0:
		grenades -= 1 if grenades < ENDLESS else 0
		_start_throw(lethal)
	elif hand_free and (pressed & InputCmd.TACTICAL) != 0 and flashes > 0:
		flashes -= 1 if flashes < ENDLESS else 0
		_start_throw(tactical)
	# 칼을 들고 있으면 발사 버튼도 근접 공격이다.
	var swing := InputCmd.MELEE | (InputCmd.FIRE if weapon.data.blade else 0)
	if (pressed & swing) != 0 and melee_cooldown <= 0.0 and not _throw.busy():
		melee_cooldown = MELEE_COOLDOWN
		melee_busy = MELEE_WHIFF
		_melee_hit_left = MELEE_WINDUP
		if view_model != null:
			view_model.play_melee()
			_play("swing")


## 킬스트릭 버튼. 누르면 바로 쓰고, 공습은 누르고 있는 동안 자리를 보여 주다가 놓을 때 부른다.
func _tick_streak_keys(cmd: InputCmd, pressed: int, let_go: int) -> void:
	aiming_strike = ""
	for index in mini(streak_kinds.size(), InputCmd.STREAKS.size()):
		var button: int = InputCmd.STREAKS[index]
		var strike: bool = streak_kinds[index] in Killstreaks.STRIKES
		if strike and cmd.has(button):
			aiming_strike = streak_kinds[index]
		if ((let_go if strike else pressed) & button) != 0 and move_state != MoveState.MANTLING:
			streak_request = index + 1


func _tick_throw(cmd: InputCmd, aim: Vector3, delta: float) -> void:
	var seconds := floori(_throw.cooked)
	var deadly: bool = _throw.kind in FieldKit.LETHALS
	var held := cmd.has(InputCmd.GRENADE if deadly else InputCmd.TACTICAL)
	var released := _throw.tick(delta, held)
	if not released.is_empty():
		grenade_thrown.emit(eye_position(), aim, released, _throw.cooked)
		_play("throw")
	elif floori(_throw.cooked) > seconds:
		_play("cook")
	if view_model != null:
		view_model.hold_throw(_throw.holding())
		hud.crosshair.cook = _throw.cooked / GrenadeThrow.FUSE if _throw.holding() else 0.0


func _start_throw(kind: String) -> void:
	_throw.start(kind)
	pin_pulled.emit()
	if view_model != null:
		view_model.play_throw(kind, GrenadeThrow.RELEASE)
	_play("pin")


## 반동을 시점에 적용할지. 시선을 입력에서 받는 플레이어는 적용하지 않는다.
func applies_recoil() -> bool:
	return is_local and not view_from_cmd


func eye_position() -> Vector3:
	return global_position + Vector3.UP * _head.position.y


## 마우스나 터치로 시선을 돌린다(라디안). 반동을 거슬러 누른 만큼은 다시 돌아오지 않는다.
func _look(yaw: float, pitch: float) -> void:
	add_view_rotation(yaw, pitch)
	weapon.counter_recoil(Vector2(-rad_to_deg(yaw), rad_to_deg(pitch)))


## 시점을 돌린다(라디안). 마우스 입력과 반동이 함께 쓴다.
func add_view_rotation(yaw: float, pitch: float) -> void:
	rotate_y(yaw)
	_head.rotation.x = clampf(_head.rotation.x + pitch, -PITCH_LIMIT, PITCH_LIMIT)


## 키보드와 마우스 상태로 이번 틱의 입력을 만든다.
func gather_cmd() -> InputCmd:
	var cmd := InputCmd.new()
	cmd.yaw = rotation.y
	cmd.pitch = _head.rotation.x
	# 일시 정지 중에도 들고 있는 무기는 그대로 둔다(0으로 두면 서버가 첫 무기로 바꿔 버린다).
	cmd.weapon = _selected_slot
	if not input_active():
		return cmd
	if touch != null:
		cmd.move = touch.move
		cmd.buttons = touch.buttons()
		var steps := touch.take_weapon_steps()
		_selected_slot = (_selected_slot + steps) % weapon.loadout.size()
		cmd.weapon = _selected_slot
		if alive and touch.auto_shot(eye_position(), cmd.yaw, cmd.pitch, assist_targets, weapon):
			cmd.buttons |= InputCmd.FIRE
		return cmd
	if not alive:
		input.release()
	cmd.move = input.move()
	cmd.buttons = input.buttons(cmd.move)
	for index in weapon.loadout.size():
		if Input.is_action_pressed("weapon_%d" % (index + 1)):
			_selected_slot = index
	cmd.weapon = _selected_slot
	# 포인터를 잠그려고 누른 클릭이 그대로 발사되지 않게 한다.
	if _suppress_fire:
		if cmd.has(InputCmd.FIRE):
			cmd.buttons &= ~InputCmd.FIRE
		else:
			_suppress_fire = false
	return cmd


## 입력 하나로 한 틱 진행한다. replay는 예측 보정으로 과거 입력을 다시 돌릴 때 켠다.
## 다시 돌릴 때는 이동만 재현하고, 이미 일어난 발사와 소리는 반복하지 않는다.
func simulate(cmd: InputCmd, delta: float, replay: bool = false) -> void:
	if view_from_cmd and not replay:
		rotation.y = cmd.yaw
		_head.rotation.x = cmd.pitch
	var pressed := cmd.buttons & ~held_buttons
	var let_go := held_buttons & ~cmd.buttons
	held_buttons = cmd.buttons
	if not alive:
		velocity = Vector3.ZERO
		_sprinting = false
		_throw.cancel()
		_melee_hit_left = 0.0
		aiming_strike = ""
		return
	_tick_pace(cmd, pressed, delta)
	match move_state:
		MoveState.MANTLING:
			_tick_mantle(cmd, delta)
		MoveState.SLIDING:
			_tick_slide(cmd, pressed, delta)
		_:
			_tick_normal(cmd, pressed, delta)
	_update_stance(delta)
	if replay:
		return
	_use_equipment(cmd, pressed, let_go, delta)
	weapon.tick(cmd, pressed, delta)
	_update_footsteps(delta)
	_update_motion_sounds()


## 예측 보정과 스냅샷에 쓰는 이동 상태 전체.
func capture_state() -> Array:
	return [
		global_position, velocity, move_state, crouching, _slide_time,
		_mantle_from, _mantle_to, _mantle_progress, held_buttons,
		_shape.height, _head.position.y, _sprinting, _aim_slow, _lunge_left,
	]


func restore_state(state: Array) -> void:
	global_position = state[0]
	velocity = state[1]
	move_state = state[2]
	crouching = state[3]
	_slide_time = state[4]
	_mantle_from = state[5]
	_mantle_to = state[6]
	_mantle_progress = state[7]
	held_buttons = state[8]
	_shape.height = state[9]
	_collision.position.y = _shape.height / 2.0
	_head.position.y = state[10]
	_sprinting = state[11]
	_aim_slow = state[12]
	_lunge_left = state[13]
	# is_on_floor()는 move_and_slide 뒤에만 갱신되므로 제자리 이동으로 새로 고친다.
	var kept := velocity
	velocity = Vector3.ZERO
	move_and_slide()
	velocity = kept
	global_position = state[0]


## 주무기와 부착물, 장비를 바꾼다(권총은 늘 함께 든다). code는 로드아웃 코드(주무기 번호만 줘도 된다).
## 같은 총, 같은 부착물이면 총은 건드리지 않는다.
func set_primary(code: int) -> void:
	_take_kit(Armory.Attachments.kit_of(code))
	var id := Armory.valid_main(Armory.Attachments.primary_of(code))
	var parts := Armory.Attachments.allowed(Armory.WEAPONS[id], Armory.Attachments.build_of(code))
	var changed := id != primary or parts != build
	primary = id
	build = parts
	loadout_code = Armory.Attachments.pack(primary, build, Armory.Attachments.kit_of(code))
	if not changed:
		return
	_selected_slot = 0
	if weapon != null and weapon.loadout.size() > 0:
		weapon.set_loadout(Armory.loadout(primary, build))


func _take_kit(kit: int) -> void:
	lethal = FieldKit.lethal_of(kit)
	tactical = FieldKit.tactical_of(kit)
	streak_kinds = FieldKit.streaks_of(kit)
	if hud != null:
		hud.set_kit(lethal, tactical, streak_kinds)


## 서버가 알려 준 체력, 생존 여부, 주무기를 반영한다(탄은 net_client.gd가 입력 번호에 맞춰 맞춘다).
## life_seed는 목숨마다 바뀌는 탄퍼짐 씨앗이라, 바뀌었으면 새로 태어난 것이다.
func apply_net_status(
	new_health: float, new_alive: bool, server_primary: int, life_seed: int
) -> void:
	set_primary(server_primary)
	if new_alive and (not alive or life_seed != weapon.spread_seed):
		weapon.spread_seed = life_seed
		weapon.reset()
		move_state = MoveState.NORMAL
		crouching = false
	alive = new_alive
	if absf(new_health - health) > 0.01:
		health = new_health
		health_changed.emit(health)
		if is_local:
			hud.set_health(health, max_health)


## 예측 보정으로 몸이 순간 이동했을 때 부른다. 카메라만 원래 자리에서 새 자리로 부드럽게 따라간다.
## 판정에 쓰는 실제 위치는 바로 바뀌고 화면만 늦게 따라오므로 결과에는 영향이 없다.
func add_visual_offset(world_offset: Vector3) -> void:
	if not is_local or world_offset.length() > CORRECTION_SNAP_DISTANCE:
		_visual_offset = Vector3.ZERO
		return
	_visual_offset += world_offset
	_path.shift(-world_offset)


## 맞았다: 방향 표시, 붉은 화면, 흔들림, 소리. from은 쏜 사람의 위치, lost는 잃은 체력(클수록 세다).
func show_damage_from(from: Vector3, lost := 30.0) -> void:
	if not is_local:
		return
	feedback.hurt(from, lost)
	hud.flash_damage(lost)
	_play("hurt")
	_damage_sources.append([from, DAMAGE_MARK_TIME, clampf(lost / 60.0, 0.35, 1.0)])
	if _damage_sources.size() > 6:
		_damage_sources.pop_front()


## 맞혔다: 표시와 소리. dealt는 준 피해(클수록 크게 보이고 들린다), armored는 방탄복에 맞았는지.
## dealt가 0이면 닿았지만 막혔다는 뜻이다(방금 리스폰한 적).
func show_hit(
	headshot: bool, killed: bool, dealt := HitCue.USUAL, armored := false
) -> void:
	if not is_local:
		return
	if dealt <= 0.0:
		if hud.crosshair.flash_blocked():
			_play("blocked")
		return
	hud.show_hit(headshot, killed, dealt, armored)
	var volume := 0.0 if killed else HitCue.tick_db(dealt)
	if headshot:
		_play("headshot", volume)
	elif not killed:
		_play("armor" if armored else "hit", volume, HitCue.tick_pitch(dealt))
	if killed:
		_play("kill")


func _input(event: InputEvent) -> void:
	# 마지막으로 쓴 장치에 맞춰 터치 조작을 켜고 끈다(태블릿, 터치 노트북, 패드를 꽂은 휴대폰).
	if not is_local or view_from_cmd:
		return
	var change := InputReader.touch_change(event, touch != null,
		str(Settings.read(Settings.TOUCH_MODE, "auto")), Settings.is_mobile())
	if change != 0:
		set_touch(change > 0)


func _on_touch_look(relative: Vector2) -> void:
	var zoom := lerpf(1.0, weapon.data.ads_fov / BASE_FOV * _aim_speed(), weapon.aim_blend)
	var sensitivity := TOUCH_LOOK_SENSITIVITY * input.touch_speed() * zoom * _assist_slow
	_look(-relative.x * sensitivity, -relative.y * sensitivity * input.pitch_sign)
	view_model.add_look_delta(relative)


func _unhandled_input(event: InputEvent) -> void:
	# 터치 기기에서는 터치가 마우스 입력으로도 들어오므로 마우스 처리를 건너뛴다.
	if not is_local or view_from_cmd or touch != null:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and event.is_pressed() and not captured:
		# 브라우저는 사용자 클릭이 있어야 포인터 잠금을 허용한다.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_suppress_fire = true
		_touch_paused = false
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		set_paused(true)
	elif input_active() and input.take_call(event):
		pass
	elif event.is_action_pressed("weapon_next"):
		_selected_slot = (_selected_slot + 1) % weapon.loadout.size()
	elif event.is_action_pressed("sens_down"):
		_nudge_sensitivity(1.0 / 1.1)
	elif event.is_action_pressed("sens_up"):
		_nudge_sensitivity(1.1)
	elif event is InputEventMouseButton and event.is_pressed() and captured:
		# 마우스 휠로 다음/이전 무기.
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_DOWN:
			_selected_slot = (_selected_slot + 1) % weapon.loadout.size()
		elif button == MOUSE_BUTTON_WHEEL_UP:
			_selected_slot = posmod(_selected_slot - 1, weapon.loadout.size())
	elif event is InputEventMouseMotion and captured:
		var motion := event as InputEventMouseMotion
		if input.calls.steer(motion.relative):
			return
		var zoom := weapon.data.ads_fov / BASE_FOV
		var ads_scale := lerpf(
			1.0, ADS_SENSITIVITY_SCALE * zoom / 0.6875 * _aim_speed(), weapon.aim_blend
		)
		var sensitivity := BASE_SENSITIVITY * sensitivity_scale * ads_scale
		var pitch := motion.relative.y * sensitivity * input.pitch_sign
		_look(-motion.relative.x * sensitivity, -pitch)
		view_model.add_look_delta(motion.relative)


func _physics_process(delta: float) -> void:
	if auto_simulate:
		simulate(gather_cmd(), delta)
	if is_local:
		_path.step(global_position, Engine.physics_ticks_per_second)


func _process(delta: float) -> void:
	if not is_local:
		return
	# 조준은 물리 틱마다 바뀐다. 화면은 같은 빠르기로 따라가며 틱 사이를 메운다(늦어도 한 틱).
	_shown_aim = move_toward(_shown_aim, weapon.aim_blend, delta / maxf(weapon.data.ads_time, 0.01))
	var aim := _shown_aim
	view_model.aim_blend = aim
	# 헛친 뒤에는 손이 돌아올 때까지 총이 반쯤 내려가 있다.
	var recovers := _swings() and melee_busy > MELEE_BUSY \
		and melee_cooldown < MELEE_COOLDOWN - ViewModel.WHIFF_LOWER
	view_model.sprint_target = 1.0 if _sprinting else (0.45 if recovers else 0.0)
	view_model.move_speed = horizontal_speed()
	view_model.on_floor = is_on_floor() and move_state == MoveState.NORMAL
	view_model.visible = alive

	var ads_fov := FovMath.ads_fov(hip_fov, weapon.data.ads_fov, BASE_FOV)
	var rushing := _sprinting or move_state == MoveState.SLIDING
	_rush_fov = FovMath.ease_rush(_rush_fov, SPRINT_FOV_BONUS if rushing else 0.0, delta)
	_camera.fov = FovMath.shown(hip_fov, ads_fov, aim, _rush_fov)

	_visual_offset = _visual_offset.lerp(Vector3.ZERO, clampf(delta * CORRECTION_SMOOTHING, 0.0, 1.0))
	# 몸은 틱마다만 움직인다. 빠른 화면에서는 카메라가 그 사이를 이어 간다.
	var behind := _path.shown(TickPath.fraction(delta)) - global_position
	_camera.position = _head.global_transform.basis.inverse() * (_visual_offset + behind)

	if touch == null and alive and input_active():
		var zoom := lerpf(1.0, weapon.data.ads_fov / BASE_FOV * _aim_speed(), aim)
		var turn := input.look(delta, zoom, _assist_slow)
		_look(-turn.x, -turn.y * input.pitch_sign)
	_assist_slow = 1.0
	if (touch != null or input.assisted()) and alive and not _touch_paused:
		var assist := AimAssist.evaluate(eye_position(), rotation.y, _head.rotation.x,
			assist_targets, input.assist_strength(touch != null))
		_assist_slow = assist[0]
		add_view_rotation(float(assist[1]) * delta, float(assist[2]) * delta)

	var marks: Array = []
	for source: Array in _damage_sources:
		source[1] = float(source[1]) - delta
		var offset: Vector3 = source[0] - global_position
		# 정면이 0, 오른쪽이 +인 화면 기준 각도.
		var left := float(source[1]) / DAMAGE_MARK_TIME
		marks.append([atan2(offset.x, -offset.z) + rotation.y, left, source[2]])
	_damage_sources = _damage_sources.filter(func(item: Array) -> bool: return float(item[1]) > 0.0)
	hud.crosshair.damage_marks = marks

	var scope := smoothstep(0.8, 1.0, aim) if weapon.data.hide_when_aimed else 0.0
	hud.set_crosshair(weapon.current_spread_deg(), aim, _camera.fov, scope)
	hud.crosshair.pellet_deg = weapon.pellet_spread_deg()
	feedback.update(delta)


func _tick_normal(cmd: InputCmd, pressed: int, delta: float) -> void:
	var on_floor := is_on_floor()
	var using_weapon := cmd.has(InputCmd.FIRE) or cmd.has(InputCmd.AIM)
	var moving_forward := cmd.move.y < -0.1
	var wants_sprint := cmd.has(InputCmd.SPRINT) and moving_forward
	_sprinting = on_floor and wants_sprint and not using_weapon

	var crouch_pressed := (pressed & InputCmd.CROUCH) != 0
	if _sprinting and crouch_pressed and MoveMath.can_start_slide(horizontal_speed() / speed_scale):
		_start_slide()
		return
	crouching = cmd.has(InputCmd.CROUCH) or (crouching and not _can_stand())
	if crouching:
		_sprinting = false

	if not on_floor:
		velocity.y -= _gravity * gravity_scale * delta
		# 공중에서 점프를 누른 채 전진하면 닿는 난간을 자동으로 잡는다.
		if cmd.has(InputCmd.JUMP) and moving_forward and _try_mantle(cmd.yaw):
			return
	elif (pressed & InputCmd.JUMP) != 0:
		if _try_mantle(cmd.yaw):
			return
		if _can_stand():
			crouching = false
			velocity.y = MoveMath.JUMP_VELOCITY

	var held := _held_weapon(cmd)
	var pace := MoveMath.weapon_pace(held.move_scale, held.ads_move_scale, _aim_slow)
	var target: Vector3 = (
		MoveMath.wish_velocity(cmd.move, cmd.yaw, _sprinting, crouching) * speed_scale * pace
	)
	if on_floor and _lunge_left > MELEE_COOLDOWN - LUNGE_TIME:
		target += Vector3(-sin(cmd.yaw), 0.0, -cos(cmd.yaw)) * LUNGE_SPEED
	velocity = MoveMath.accelerate(velocity, target, on_floor, delta)
	move_and_slide()


## 이 입력이 들고 있으려는 무기. 이동 속도는 무기 상태가 아니라 입력에서 바로 정해야 예측이 맞는다.
func _held_weapon(cmd: InputCmd) -> Resource:
	return weapon.loadout[clampi(cmd.weapon, 0, weapon.loadout.size() - 1)]


## 이동 속도에 쓰는 값: 정조준 정도와 근접 공격의 내딛기. 입력만으로 정해진다.
func _tick_pace(cmd: InputCmd, pressed: int, delta: float) -> void:
	var held := _held_weapon(cmd)
	var aiming: bool = cmd.has(InputCmd.AIM) and not held.blade
	holds_breath = aiming and cmd.has(InputCmd.SPRINT)
	_aim_slow = move_toward(_aim_slow, float(aiming), delta / maxf(held.ads_time, 0.01))
	_lunge_left = maxf(_lunge_left - delta, 0.0)
	var swing := InputCmd.MELEE | (InputCmd.FIRE if held.blade else 0)
	if (pressed & swing) != 0 and _lunge_left <= 0.0 and move_state != MoveState.MANTLING:
		_lunge_left = MELEE_COOLDOWN


func _start_slide() -> void:
	move_state = MoveState.SLIDING
	_sprinting = false
	_slide_time = 0.0
	velocity = MoveMath.slide_start_velocity(velocity, speed_scale)


func _tick_slide(cmd: InputCmd, pressed: int, delta: float) -> void:
	_slide_time += delta
	if not is_on_floor():
		velocity.y -= _gravity * gravity_scale * delta
	velocity = MoveMath.slide_step(velocity, delta)
	var jumped := (pressed & InputCmd.JUMP) != 0 and is_on_floor() and _can_stand()
	if jumped:
		velocity.y = MoveMath.JUMP_VELOCITY
	move_and_slide()
	if jumped or MoveMath.slide_finished(horizontal_speed(), _slide_time):
		move_state = MoveState.NORMAL
		crouching = not jumped and (cmd.has(InputCmd.CROUCH) or not _can_stand())


func _try_mantle(yaw: float) -> bool:
	var feet := global_position
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	# 1) 무릎 높이 앞에 벽이 있는지 본다.
	var knee := feet + Vector3.UP * 0.3
	var wall := _ray(knee, knee + forward * MANTLE_REACH, WORLD_MASK | CLIP_MASK)
	if wall.is_empty() or (wall["collider"] as CollisionObject3D).collision_layer == CLIP_MASK:
		return false
	# 2) 벽 안쪽 지점 위에서 아래로 쏴서 윗면을 찾는다.
	var wall_point: Vector3 = wall["position"]
	var probe := Vector3(wall_point.x, feet.y, wall_point.z) + forward * 0.35
	var above := probe + Vector3.UP * (MoveMath.MANTLE_MAX_HEIGHT + 0.1)
	var below := probe + Vector3.UP * (MoveMath.MANTLE_MIN_HEIGHT - 0.05)
	var ledge := _ray(above, below)
	if ledge.is_empty():
		return false
	var top: Vector3 = ledge["position"]
	var under := _ray(feet + Vector3.UP * 0.1, feet + Vector3.DOWN * MoveMath.CLIMB_LIMIT)
	var support: float = under["position"].y if not under.is_empty() else -INF
	if not MoveMath.can_mantle(top.y - feet.y) or not MoveMath.can_climb(top.y, support):
		return false
	# 3) 올라선 자리에 설 공간이 있는지 본다.
	var headroom := _ray(
		top + Vector3.UP * 0.05, top + Vector3.UP * CROUCH_HEIGHT, WORLD_MASK | CLIP_MASK, true
	)
	if not headroom.is_empty():
		return false
	move_state = MoveState.MANTLING
	_sprinting = false
	crouching = false
	_mantle_from = feet
	_mantle_to = top + Vector3.UP * 0.02
	_mantle_progress = 0.0
	velocity = Vector3.ZERO
	return true


func _tick_mantle(cmd: InputCmd, delta: float) -> void:
	_mantle_progress += delta / MoveMath.MANTLE_TIME
	global_position = MoveMath.mantle_position(_mantle_from, _mantle_to, _mantle_progress)
	if _mantle_progress >= 1.0:
		move_state = MoveState.NORMAL
		velocity = Vector3(-sin(cmd.yaw), 0.0, -cos(cmd.yaw)) * MoveMath.WALK_SPEED * 0.5


func _can_stand() -> bool:
	var from := global_position + Vector3.UP * (CROUCH_HEIGHT - 0.1)
	var to := global_position + Vector3.UP * (STAND_HEIGHT + 0.05)
	return _ray(from, to).is_empty()


func _ray(from: Vector3, to: Vector3, mask := WORLD_MASK, from_inside := false) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	query.hit_from_inside = from_inside
	return get_world_3d().direct_space_state.intersect_ray(query)


func _update_stance(delta: float) -> void:
	var target_height := STAND_HEIGHT
	var target_eye := STAND_EYE
	if move_state == MoveState.SLIDING:
		target_height = CROUCH_HEIGHT
		target_eye = SLIDE_EYE
	elif crouching:
		target_height = CROUCH_HEIGHT
		target_eye = CROUCH_EYE
	# 바뀔 때만 넣는다. 같은 값을 넣어도 물리 엔진이 충돌 모양을 새로 만든다(사람마다 틱마다).
	if _shape.height != target_height:
		_shape.height = move_toward(_shape.height, target_height, delta * 6.0)
		_collision.position.y = _shape.height / 2.0
	if _head.position.y != target_eye:
		_head.position.y = move_toward(_head.position.y, target_eye, delta * 5.0)


func _update_footsteps(delta: float) -> void:
	if not is_local or move_state != MoveState.NORMAL or not is_on_floor() or crouching:
		return
	_step_distance += horizontal_speed() * delta
	if _step_distance >= FOOTSTEP_DISTANCE:
		_step_distance = 0.0
		_play("step")
		view_model.step()


## 미끄러지기·난간 넘기를 시작할 때와 땅에 내려설 때 소리를 낸다(예측을 다시 돌릴 때는 안 부른다).
func _update_motion_sounds() -> void:
	if _audio == null:
		return
	if move_state != _heard_state:
		_heard_state = move_state
		if move_state == MoveState.SLIDING:
			_audio.play("slide")
		elif move_state == MoveState.MANTLING:
			_audio.play("vault")
	if is_on_floor():
		if _fall_speed > 0.0:
			_audio.landed(_fall_speed)
		_fall_speed = 0.0
	else:
		_fall_speed = maxf(_fall_speed, -velocity.y)


func _build_view() -> void:
	_audio = PlayerAudio.new()
	add_child(_audio)
	hud = Hud.new()
	add_child(hud)
	view_model = ViewModel.new()
	_view_rig = Node3D.new()
	_camera.add_child(_view_rig)
	_view_rig.add_child(view_model)
	feedback = PlayerFeedback.new()
	add_child(feedback)
	feedback.setup(self, _camera)
	weapon.fired.connect(_on_fired)
	weapon.hit_confirmed.connect(show_hit)
	weapon.ammo_changed.connect(hud.set_ammo)
	weapon.ammo_changed.connect(view_model.set_ammo)
	view_model.action_moved.connect(_audio.action_moved)
	weapon.reload_started.connect(_on_reload_started)
	weapon.reload_finished.connect(_on_reload_finished)
	weapon.reload_stopped.connect(_on_reload_stopped)
	weapon.shell_loaded.connect(_play.bind("shell"))
	weapon.dry_fired.connect(_play.bind("dry"))
	weapon.weapon_changed.connect(_on_weapon_changed)


func _play(key: String, volume_offset_db := 0.0, pitch := 1.0) -> void:
	if _audio != null:
		_audio.play(key, volume_offset_db, pitch)


func _on_fired(kick_deg: Vector2) -> void:
	view_model.kick(kick_deg)
	_audio.shot(weapon.data, view_model.casing_fall())


func _on_weapon_changed(data: Resource) -> void:
	hud.set_weapon(Armory.id_of(data), weapon.slot)
	hud.set_reloading(false)
	view_model.set_weapon(data)
	view_model.play_equip(data.swap_time)
	_audio.set_weapon(data)
	_audio.play("equip")


func _aim_speed() -> float:
	return input.aim_speed(ads_sensitivity, weapon.data.hide_when_aimed)


func _nudge_sensitivity(factor: float) -> void:
	sensitivity_scale *= factor
	Settings.write(Settings.SENSITIVITY, sensitivity_scale)
	hud.show_notice("SENSITIVITY %.2f" % sensitivity_scale)


func _on_reload_started(duration: float) -> void:
	view_model.play_reload(duration, weapon.state.reload_empty)
	hud.set_reloading(true)
	_audio.reload_started(weapon.data, duration, weapon.state.reload_empty)


func _on_reload_finished() -> void:
	hud.set_reloading(false)
	_audio.reload_finished(weapon.data)


## 산탄을 넣다가 쏴서 재장전이 끊겼다.
func _on_reload_stopped() -> void:
	hud.set_reloading(false)
	view_model.stop_reload()
