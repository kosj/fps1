extends RefCounted
## 전투 봇의 판단. 아는 것(bot_view.gd)을 받아 사람과 같은 형식의 입력(InputCmd)을 만든다.
## 입력만 만들기 때문에 봇도 사람과 똑같은 이동, 무기, 판정 규칙을 따른다.
##
## 하는 일은 다섯 가지이고 THINK_GAP마다 다시 고른다.
## - ORDER: 봇 감독이 준 일(돌아다니기, 거점 가기, 지키기, 따라가기).
## - FIGHT: 보이는 적과 싸운다. 무기에 맞는 거리를 지키고 좌우로 피한다.
## - HUNT: 놓친 적을 쫓거나, 소리·총알이 온 쪽을 살핀다. 멀리 보는 총은 쫓지 않고 그 자리를 겨눈다.
## - COVER: 다쳤거나 탄이 떨어지면 엄폐물 뒤로 물러나 장전하고 회복한다.
## - EVADE: 발밑의 수류탄과 공습에서 달아난다.
## 보고 듣고 기억하는 것은 bot_memory.gd, 조준은 bot_aim.gd, 방아쇠는 bot_trigger.gd, 걷기는 bot_legs.gd,
## 무기별 거리와 방법은 weapon_sense.gd, 난이도 값은 bot_skill.gd에 있다.
##
## 판단(make_cmd)은 초당 열 번이면 사람보다 빠르다. 그 사이에는 손만 움직인다(follow): 보던 적을 계속
## 따라가고, 방아쇠를 당기고 놓고, 걷던 방향을 지킨다. 그래서 봇이 많아도 한 틱의 계산이 가볍다.

enum Mode { ORDER, FIGHT, HUNT, COVER, EVADE }

const InputCmd := preload("res://game/player/input_cmd.gd")
const BotAim := preload("res://game/bots/bot_aim.gd")
const BotArm := preload("res://game/bots/bot_arm.gd")
const BotLegs := preload("res://game/bots/bot_legs.gd")
const BotMemory := preload("res://game/bots/bot_memory.gd")
const BotSkill := preload("res://game/bots/bot_skill.gd")
const BotTrigger := preload("res://game/bots/bot_trigger.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const WeaponSense := preload("res://game/bots/weapon_sense.gd")
const THINK_GAP := 0.1
## 이 거리(m) 안의 적은 근접 공격으로 친다. 이만큼 붙어 있으면 쏘기보다 달려들기도 한다.
const MELEE_DISTANCE := 2.1
const RUSH_DISTANCE := 4.5
const BLADE_DISTANCE := 2.5
## 칼을 휘두를 때 비워 두는 거리(m). 사람끼리는 부딪히지 않아서, 더 다가가면 겹쳐 서서 서로 못 맞힌다.
const ARM_LENGTH := 1.2
## 칼을 든 적이 이 거리(m) 안으로 오면 쏘면서 물러난다.
const BLADE_ROOM := 8.0
const HEAD_HEIGHT := 1.64
const LOW_HEAD_HEIGHT := 0.95
## 엄폐물까지 가는 가장 먼 거리(m)와 숨어 있는 가장 긴 시간(초).
const COVER_REACH := 13.0
const COVER_TIME := 7.0
## 터질 곳에서 이만큼(m) 벗어난다.
const BLAST_ROOM := 8.0
const LOOK_UP := Vector3(0.0, 1.4, 0.0)
## 폭탄을 놓거나 해체할 자리에 이만큼(m) 다가서면 멈춘다.
const USE_REACH := 1.1
## 누른 순간에 한 번만 일어나야 하는 버튼.
const TAPS := InputCmd.RELOAD | InputCmd.MELEE | InputCmd.GRENADE | InputCmd.TACTICAL
## 숨을 곳을 못 찾았으면 이만큼 뒤에 다시 찾는다(초).
const HIDE_RETRY := 0.6

var skill := BotSkill.new()
var difficulty := BotSkill.NORMAL
var mode := Mode.ORDER
## 지금 싸우는 상대의 id(없으면 0).
var target := 0
## 받은 일을 마쳤다(도착했거나 막혀서 포기했다). 봇 감독이 새 일을 주면 끈다.
var done := false
var aim: BotAim
var memory: BotMemory
var legs := BotLegs.new()

var _rng := RandomNumberGenerator.new()
var _trigger: BotTrigger
var _arm: BotArm
var _sense: WeaponSense
var _think_left := 0.0
var _slot := 0
var _last_press := 0
## 마지막 판단의 입력. 다음 판단까지 고쳐 가며 쓴다.
var _cmd := InputCmd.new()
## 싸우는 적에게 눈을 두고 있는지, 겨누는 높이와 몸의 반폭, 몸이 멈춰 있는 정도(1이면 멈춤).
var _eyes_on := false
var _aim_height := 1.15
var _aim_half := WeaponSense.BODY_HALF
var _calm := 1.0
## 지난 판단 뒤에 맞아서 이미 움찔했는지.
var _flinched := false
var _hide_wait := -1.0
## 싸움: 좌우로 피하는 방향과 남은 시간, 앉아 쏠지, 머리를 노릴지, 이번 싸움에서 숨을 마음이 있는지.
var _dodge := 0.0
var _dodge_left := 0.0
var _crouches := false
var _head_shot := false
var _would_hide := false
var _slide_wait := 3.0
var _last_shot_at := -100.0
var _flank := Vector3.INF
var _flank_until := 0.0
var _no_flank := false
## 산탄총을 든 봇이 다시 모퉁이로 물러날 수 있는 시각. 숨기만 하지 않고 다음에는 밀고 나간다.
var _ambush_next := -1.0
## 쫓기: 살필 곳, 끝나는 시각, 움직일지.
var _hunt_spot := Vector3.ZERO
var _hunt_until := -1.0
var _hunt_moves := true
var _hunted := 0
var _hint_seen := -100.0
var _cover_spot := Vector3.ZERO
var _cover_low := false
var _cover_until := -1.0
## 이때까지는 다치지 않았어도 숨어서 기다린다(산탄총이 모퉁이에서 적을 기다릴 때).
var _ambush_until := -1.0
var _cover_from := Vector3.ZERO
var _evade_until := -1.0
var _evade_way := Vector3.ZERO
var _spared := Vector3.INF
## 살펴보기: 지금 보는 곳과 다음에 옮길 때까지.
var _gaze := Vector3.INF
var _gaze_left := 0.0
var _via_done := false
## 지금 폭탄을 놓거나 해체하느라 장전 키를 누르고 있는지.
var _working := false


func _init(p_seed: int = 1, start_yaw: float = 0.0) -> void:
	_rng.seed = p_seed
	skill.setup(difficulty)
	aim = BotAim.new(_rng, skill, start_yaw)
	memory = BotMemory.new(_rng, skill)
	_trigger = BotTrigger.new(_rng)
	_arm = BotArm.new(_rng, skill)


## 난이도를 정한다: "easy", "normal", "hard", "veteran". 모르는 값은 normal로 본다.
## varied면 봇마다 실력과 성격을 조금씩 다르게 한다.
func set_difficulty(level: String, varied := false) -> void:
	difficulty = level if BotSkill.LEVELS.has(level) else BotSkill.NORMAL
	skill.setup(difficulty, _rng if varied else null)


## 새 목숨: 죽기 전에 알던 적, 가던 길, 보던 쪽을 모두 잊는다.
func respawned(yaw: float) -> void:
	memory.clear()
	legs.reset()
	aim.reset(yaw)
	_trigger.release()
	_arm.respawned()
	mode = Mode.ORDER
	target = 0
	done = true
	_slot = 0
	_think_left = 0.0
	_hunt_until = -1.0
	_cover_until = -1.0
	_ambush_until = -1.0
	_hide_wait = -1.0
	_ambush_next = -1.0
	_evade_until = -1.0
	_hunted = 0
	_eyes_on = false
	_flinched = false
	_gaze = Vector3.INF
	_flank = Vector3.INF
	_via_done = false


## 새 일을 받았다.
func take_order() -> void:
	done = false
	_via_done = false
	_gaze_left = 0.0


## 내 총이 나갔다(무기의 fired 신호). kick은 도.
func on_fired(kick: Vector2) -> void:
	aim.kick(kick)


## 판단한다: 본 것과 들은 것을 기억하고, 할 일을 고르고, 입력을 새로 만든다.
func make_cmd(view: BotView) -> InputCmd:
	var cmd := InputCmd.new()
	_cmd = cmd
	_eyes_on = false
	_working = false
	_sense = WeaponSense.of(view.weapon)
	memory.update(view)
	if view.hurt_from != Vector3.INF:
		flinch()
	_flinched = false
	var before := target
	target = memory.pick(view, target)
	if target != 0 and target != before:
		_meet(view)
	_think_left -= view.delta
	if _think_left <= 0.001 or (target != 0) != (before != 0):
		_think_left = THINK_GAP
		_think(view)
	if _arm.throwing(view, aim, cmd):
		_strafe(cmd, view, 0.6)
	else:
		_act(cmd, view)
	_choose_weapon(cmd, view)
	cmd.yaw = aim.yaw
	cmd.pitch = aim.pitch
	_tap_buttons(cmd)
	return cmd


## 다음 판단까지 손과 눈만 움직인다. feet와 velocity는 싸우는 적의 지금 자리와 속도(죽었으면 INF).
func follow(view: BotView, feet: Vector3, velocity: Vector3) -> InputCmd:
	var cmd := _cmd
	cmd.buttons &= ~(TAPS & ~InputCmd.RELOAD) if _working else ~TAPS
	if _arm.throwing(view, aim, cmd):
		cmd.buttons &= ~InputCmd.FIRE
	elif _eyes_on:
		cmd.buttons &= ~InputCmd.FIRE
		if feet != Vector3.INF:
			var record: Dictionary = memory.known[target]
			record["feet"] = feet
			record["velocity"] = velocity
			_track(view, record)
			_strike(cmd, view, record, view.feet.distance_to(feet))
	else:
		aim.look_on(view.hand)
	# 시선이 돌아가도 걷는 방향은 그대로다.
	cmd.move = cmd.move.rotated(aim.yaw - cmd.yaw)
	cmd.yaw = aim.yaw
	cmd.pitch = aim.pitch
	_last_press = cmd.buttons
	return cmd


## 맞아서 움찔한다. 판단과 판단 사이에 여러 번 맞아도 한 번만.
func flinch() -> void:
	if not _flinched:
		_flinched = true
		aim.flinch()


## 무엇을 할지 고른다.
func _think(view: BotView) -> void:
	var before := mode
	if _should_evade(view):
		mode = Mode.EVADE
	elif _should_hide(view):
		mode = Mode.COVER
	elif target != 0:
		mode = Mode.FIGHT
	elif _should_hunt(view):
		mode = Mode.HUNT
	else:
		mode = Mode.ORDER
	if mode != before:
		_trigger.release()
		legs.gave_up = false
		if mode == Mode.ORDER:
			_gaze_left = 0.0
	if mode == Mode.COVER and before != Mode.COVER:
		_arm.consider_retreat(view, _cover_from)
	elif mode in [Mode.FIGHT, Mode.HUNT] and not _sense.is_melee():
		_arm.consider(view, memory, target, _hunt_spot if mode == Mode.HUNT else Vector3.INF)
	elif mode == Mode.ORDER:
		_arm.consider_entry(view)


func _act(cmd: InputCmd, view: BotView) -> void:
	match mode:
		Mode.FIGHT:
			_fight(cmd, view)
		Mode.HUNT:
			_hunt(cmd, view)
		Mode.COVER:
			_hide(cmd, view)
		Mode.EVADE:
			_evade(cmd, view)
		_:
			_follow_order(cmd, view)


# ---------------------------------------------------------------- 싸움


## 새 상대를 만났을 때 이번 싸움의 버릇을 정한다.
func _meet(view: BotView) -> void:
	aim.reset(INF, true)
	var distance := view.feet.distance_to(memory.known[target]["feet"])
	var steady := 0.6 if _sense.holds_angles() else 0.22
	_crouches = distance > 15.0 and _rng.randf() < steady and _sees_crouched(view)
	_head_shot = view.headshots or _rng.randf() < skill.head
	_would_hide = _rng.randf() < skill.cover
	_dodge_left = 0.0
	_flank = Vector3.INF
	_no_flank = false


func _sees_crouched(view: BotView) -> bool:
	var there: Vector3 = memory.known[target]["feet"] + Vector3.UP
	return view.clear(view.feet + Vector3.UP * 0.95, there)


func _fight(cmd: InputCmd, view: BotView) -> void:
	var record: Dictionary = memory.known.get(target, {})
	if record.is_empty():
		return
	var distance := view.feet.distance_to(record["feet"])
	_face(view, record)
	if _uses_blade(view) or _rushes(view, record, distance):
		_close_in(cmd, view, record, distance)
	else:
		_footwork(cmd, view, record, distance)
		if distance > _sense.hip and not cmd.has(InputCmd.SPRINT):
			cmd.buttons |= InputCmd.AIM
	if _eyes_on:
		_strike(cmd, view, record, distance)


## 적에게 눈을 둔다: 머리를 노릴지 몸을 노릴지에 따라 겨눌 높이를 정하고 따라간다.
func _face(view: BotView, record: Dictionary) -> void:
	_aim_height = float(record["height"])
	var head := _head_shot and not _uses_blade(view)
	_aim_half = 0.16 if head else WeaponSense.BODY_HALF
	if head and _aim_height > 0.6:
		_aim_height = HEAD_HEIGHT if _aim_height > 0.9 else LOW_HEAD_HEIGHT
	var steady := view.aimed > 0.9 or _sense.style == WeaponSense.Style.SCATTER
	aim.zoom = _sense.zoom if steady else 1.0
	aim.hold = _sense.hold if steady else 1.0
	_calm = 1.0 - clampf(Vector2(view.velocity.x, view.velocity.z).length() / 7.5, 0.0, 1.0)
	_eyes_on = true
	_track(view, record)


func _track(view: BotView, record: Dictionary) -> void:
	aim.track(view.eye, (record["feet"] as Vector3) + Vector3(0.0, _aim_height, 0.0),
		record["velocity"], _calm, view.hand)


## 때리거나 쏠 수 있으면 그렇게 한다. 판단 사이에도 부른다.
func _strike(cmd: InputCmd, view: BotView, record: Dictionary, distance: float) -> void:
	if _uses_blade(view):
		if distance < BLADE_DISTANCE and aim.off_target < 0.5:
			cmd.buttons |= InputCmd.MELEE
		return
	var acts: bool = view.now >= float(record["act_at"])
	if distance < MELEE_DISTANCE and acts:
		cmd.buttons |= InputCmd.MELEE
	var steady := _sense.style != WeaponSense.Style.SCOPE or view.aimed > 0.92
	if cmd.has(InputCmd.SPRINT) or not acts or not steady or distance > _sense.reach:
		_trigger.release()
		return
	var scatter := _sense.style == WeaponSense.Style.SCATTER
	var on_target := aim.is_on(distance, WeaponSense.SCATTER_HALF if scatter else _aim_half, scatter)
	if _trigger.pull(view.hand, _sense, distance, on_target, view.ready):
		cmd.buttons |= InputCmd.FIRE
		_last_shot_at = view.now


## 칼이나, 탄이 없는 한 발 규칙에서는 붙어서 친다.
func _uses_blade(view: BotView) -> bool:
	return _sense.is_melee() or (view.one_round and view.ammo <= 0)


## 코앞의 적에게 총 대신 개머리판으로 달려들지: 탄이 떨어졌거나, 저격총을 들었거나, 등을 보였을 때.
## 칼을 든 적에게는 달려들지 않는다.
func _rushes(view: BotView, record: Dictionary, distance: float) -> bool:
	if distance > RUSH_DISTANCE or bool(record["blade"]):
		return false
	if view.holds() and distance > view.leash + 1.0:
		return false
	return view.ammo <= 0 or view.reloading or _sense.style == WeaponSense.Style.SCOPE \
		or not bool(record["facing"]) and skill.courage > 0.4


## 붙어야 이기는 무기로 다가간다. 나를 보고 있는 먼 적에게는 안 보이는 길로 돌아가고,
## 돌아갈 길이 없으면 좌우로 흔들며 달린다(곧장 달려오면 맞히기 쉽다).
func _close_in(cmd: InputCmd, view: BotView, record: Dictionary, distance: float) -> void:
	var feet: Vector3 = record["feet"]
	if distance < ARM_LENGTH:
		cmd.move.y = 1.0
		return
	var goal := feet
	if distance > maxf(9.0, _sense.charge) and bool(record["facing"]):
		goal = _flank_toward(view, feet)
	legs.go(cmd, view, goal, aim.yaw, true)
	if goal != feet and legs.heading != Vector3.ZERO:
		_eyes_on = false
		aim.look(atan2(-legs.heading.x, -legs.heading.z), 0.0, view.hand, true)
	_sprint_in(cmd, view, distance)
	if goal == feet and distance > 5.0:
		_step_dodge(view, 1.0)
		cmd.move.x = clampf(cmd.move.x + _dodge * 0.55, -1.0, 1.0)


## 거리에 맞춰 움직인다: 멀면 다가가고, 가까우면 물러나고, 알맞으면 좌우로 피한다.
func _footwork(cmd: InputCmd, view: BotView, record: Dictionary, distance: float) -> void:
	var feet: Vector3 = record["feet"]
	var held := view.holds() and view.leash > 0.0
	if held and BotLegs.flat(view.feet, view.spot) > view.leash:
		# 시선은 적에게 둔 채 몸만 지킬 자리로 옮긴다.
		legs.go(cmd, view, view.spot, aim.yaw, false)
		return
	var planted := _crouches or _sense.holds_angles()
	if not held and _sense.wants_close() and distance > _sense.pounce:
		_close_in(cmd, view, record, distance)
		return
	if not held and distance > _closing_range(view) and not planted:
		legs.go(cmd, view, feet, aim.yaw, false)
		_step_dodge(view, skill.dodge)
		cmd.move.x = clampf(cmd.move.x + _dodge * 0.6, -1.0, 1.0)
		return
	var facing := bool(record["facing"])
	_strafe(cmd, view, skill.dodge if facing else skill.dodge * 0.35)
	if bool(record["blade"]) and distance < BLADE_ROOM:
		cmd.move.y = 1.0
	elif distance < _sense.near and not _sense.wants_close():
		cmd.move.y = 0.7
	elif _sense.wants_close() and distance > 3.0:
		legs.go(cmd, view, feet, aim.yaw, false)
		cmd.move.x = clampf(cmd.move.x + _dodge * 0.6, -1.0, 1.0)
	if _crouches and distance > 9.0:
		cmd.buttons |= InputCmd.CROUCH
		cmd.move *= 0.6
	elif planted and view.aimed > 0.5 and not view.reloading:
		cmd.move *= 0.35


## 이보다 멀면 다가간다. 산탄총을 멘 봇은 권총을 쏘면서도 산탄총이 통하는 거리까지 좁힌다.
func _closing_range(view: BotView) -> float:
	var main: WeaponSense = WeaponSense.of(view.primary)
	return main.swap * 0.6 if view.slot == 1 and main.swap > 0.0 else _sense.far * 1.12


## 앞으로 달려든다. 속도가 붙으면 가끔 미끄러진다.
func _sprint_in(cmd: InputCmd, view: BotView, distance: float) -> void:
	if cmd.move.y > -0.4:
		return
	cmd.buttons = (cmd.buttons & ~InputCmd.AIM) | InputCmd.SPRINT
	_slide_wait -= view.delta
	var fast := Vector2(view.velocity.x, view.velocity.z).length() > 6.6
	if fast and _slide_wait <= 0.0 and distance > 5.0 and distance < 15.0:
		_slide_wait = _rng.randf_range(4.0, 9.0)
		cmd.buttons |= InputCmd.CROUCH


## 좌우로 피한다. amount는 가만히 서 있지 않고 움직일 확률.
func _strafe(cmd: InputCmd, view: BotView, amount: float) -> void:
	_step_dodge(view, amount)
	cmd.move.x = _dodge
	var push := BotLegs.shove(view)
	if push != Vector3.ZERO and _dodge == 0.0:
		BotLegs.push(cmd, push, aim.yaw)


func _step_dodge(view: BotView, amount: float) -> void:
	_dodge_left -= view.delta
	var speed := Vector2(view.velocity.x, view.velocity.z).length()
	if _dodge != 0.0 and speed < 0.5 and _dodge_left < 0.35:
		# 벽에 막혔으면 반대로.
		_dodge = -_dodge
		_dodge_left = 0.6
	if _dodge_left > 0.0:
		return
	_dodge_left = _rng.randf_range(0.35, 1.0)
	if _rng.randf() > amount:
		_dodge = 0.0
	elif _dodge != 0.0 and _rng.randf() < 0.75:
		_dodge = -_dodge
	else:
		_dodge = 1.0 if _rng.randf() < 0.5 else -1.0


## 적의 눈에 안 띄게 다가갈 중간 지점. 마땅한 곳이 없으면 적에게 곧장 간다.
func _flank_toward(view: BotView, feet: Vector3) -> Vector3:
	if view.cover == null:
		_no_flank = true
		return feet
	if view.now < _flank_until and _flank != Vector3.INF:
		if BotLegs.flat(view.feet, _flank) < 2.0:
			_flank = feet
		return _flank
	_flank_until = view.now + 3.0
	_flank = feet
	var best := INF
	for point: Vector3 in view.cover.points:
		var gap := BotLegs.flat(point, feet)
		if gap < 3.5 or gap > 13.0:
			continue
		var cost := view.feet.distance_to(point) + gap
		if cost < best and cost < view.feet.distance_to(feet) * 1.7 \
				and not view.clear(feet + LOOK_UP, point + LOOK_UP):
			best = cost
			_flank = point
	_no_flank = _flank == feet
	return _flank


# ---------------------------------------------------------------- 쫓기와 살피기


## 놓친 적이나 들은 소리를 살필지. 살필 곳과 시간을 정한다.
func _should_hunt(view: BotView) -> bool:
	if mode == Mode.HUNT and view.now < _hunt_until:
		return true
	var gone := memory.lost(view, 2.5)
	if gone != 0 and gone != _hunted:
		_hunted = gone
		var there := memory.guess(gone, view.now)
		var distance := view.feet.distance_to(there)
		_hunt_moves = _may_leave(view, there) and not (_sense.holds_angles() and distance > 9.0)
		if _hunt_moves and not _sense.wants_close() and _rng.randf() < 0.3 * skill.patience:
			# 가끔은 쫓지 않고 나오기를 기다린다.
			_hunt_moves = false
		_start_hunt(view, there, 2.2 + 2.6 * (skill.courage if _hunt_moves else skill.patience))
		return true
	return _follow_hint(view)


func _follow_hint(view: BotView) -> bool:
	var hint := memory.hint
	var age := view.now - memory.hint_at
	if hint == Vector3.INF or age > 2.5 or memory.hint_at == _hint_seen:
		return false
	var hurt := memory.hint_level == 2
	if age < skill.reaction * (0.55 if hurt else 0.8):
		return false
	_hint_seen = memory.hint_at
	var distance := view.feet.distance_to(hint)
	# 가까운 소리일수록 가 본다. 급한 일(거점, 군번줄)이 있으면 쳐다보기만 한다.
	var chance := 1.0 - distance / 45.0
	_hunt_moves = _may_leave(view, hint) and not view.urgent and not _sense.holds_angles() \
		and (hurt and distance < 30.0 or _rng.randf() < chance)
	if not hurt and not _hunt_moves:
		_gaze = hint
		_gaze_left = _rng.randf_range(0.6, 1.2)
		return false
	_start_hunt(view, hint, 3.0 if _hunt_moves else 1.3)
	return true


func _start_hunt(view: BotView, there: Vector3, time: float) -> void:
	_hunt_spot = there
	_hunt_until = view.now + time
	_flank = Vector3.INF


## 지키는 자리에서 벗어나는 곳인지.
func _may_leave(view: BotView, there: Vector3) -> bool:
	if (view.holds() or view.order == BotView.Order.ESCORT) and view.leash > 0.0:
		return BotLegs.flat(there, view.spot) < view.leash
	return true


func _hunt(cmd: InputCmd, view: BotView) -> void:
	var there := _hunt_spot + LOOK_UP
	var want := BotAim.angles(view.eye, there)
	var distance := view.feet.distance_to(_hunt_spot)
	aim.look(want.x, want.y, view.hand, true)
	# 방금 엄폐물 뒤로 숨은 적에게는 잠깐 더 쏜다. 기관총은 더 오래 눌러 둔다.
	var press := 0.9 if _sense.style == WeaponSense.Style.SUPPORT else 0.25
	if view.now - _last_shot_at < press and not _sense.is_semi() and view.ready:
		cmd.buttons |= InputCmd.AIM | InputCmd.FIRE
		return
	if view.in_smoke and not _hunt_moves:
		# 연기 속에서는 기다려도 보이지 않는다. 살피던 쪽으로 빠져나간다.
		_hunt_moves = _may_leave(view, _hunt_spot)
	if not _hunt_moves:
		if distance > _sense.hip and not _uses_blade(view):
			cmd.buttons |= InputCmd.AIM
		if _crouches:
			cmd.buttons |= InputCmd.CROUCH
		_strafe(cmd, view, 1.0 if view.in_smoke else 0.25)
		return
	var goal := _hunt_spot
	if _uses_blade(view) and distance > 8.0:
		goal = _flank_toward(view, _hunt_spot)
	var near_corner := distance < 9.0
	if legs.go(cmd, view, goal, aim.yaw, not near_corner) or legs.gave_up:
		legs.gave_up = false
		if goal == _hunt_spot:
			_search_on(view)
	elif cmd.has(InputCmd.SPRINT) or not near_corner:
		_look_ahead(view)
	elif not _uses_blade(view) and distance > 3.0:
		cmd.buttons |= InputCmd.AIM


## 도착했는데 아무도 없다: 적이 간 쪽을 한 번 더 보고 끝낸다.
func _search_on(view: BotView) -> void:
	memory.drop_hint()
	if view.cover == null or _hunt_until - view.now < 1.0:
		_hunt_until = view.now
		return
	var choices := view.cover.outlook(view.feet)
	if choices.is_empty():
		_hunt_until = view.now
		return
	_hunt_spot = choices[_rng.randi_range(0, choices.size() - 1)]
	_hunt_moves = false
	_hunt_until = view.now + 1.0


# ---------------------------------------------------------------- 숨기와 달아나기


func _should_hide(view: BotView) -> bool:
	if _uses_blade(view) or view.fearless or view.cover == null:
		return false
	if view.now < _cover_until:
		return _stay_hidden(view)
	var threat := _threat(view)
	if threat == Vector3.INF or view.now < _hide_wait:
		return false
	var distance := view.feet.distance_to(threat)
	var brave := lerpf(0.52, 0.24, skill.courage)
	var main: WeaponSense = WeaponSense.of(view.primary)
	# 산탄이 통하는 거리에서는 등을 돌리는 것보다 쏘는 것이 낫다.
	var hurt := _would_hide and view.health < brave and distance > maxf(5.0, main.swap)
	var empty := view.reloading and target != 0 and distance > 9.0 and _would_hide \
		and view.primary_ammo == 0
	# 산탄총으로 먼 적과 마주 보면 맞서지 않고 모퉁이로 물러나 다가오기를 기다린다.
	var outranged: bool = main.wants_close() and target != 0 and distance > main.charge \
		and view.now > _ambush_next and bool(memory.known[target]["facing"])
	if not hurt and not empty and not outranged:
		return false
	if outranged and not hurt:
		_ambush_until = view.now + 2.0 + 3.0 * skill.patience
		_ambush_next = _ambush_until + 2.0
	_would_hide = _would_hide and not hurt and not empty
	var spot := view.cover.find(view.feet, threat, COVER_REACH, view.sees)
	if spot.is_empty():
		_hide_wait = view.now + HIDE_RETRY
		return false
	_cover_spot = spot[0]
	_cover_low = spot[1]
	_cover_from = threat
	_cover_until = view.now + COVER_TIME
	return true


## 숨어 있는 동안: 회복하고 장전했거나, 적이 코앞에(산탄총이면 산탄이 통하는 거리에) 왔으면 나온다.
func _stay_hidden(view: BotView) -> bool:
	var main: WeaponSense = WeaponSense.of(view.primary)
	var arm := maxf(6.0, main.swap if view.primary_ammo > 0 and not view.reloading else 0.0)
	var healed := view.health > 0.85 and not view.reloading and view.primary_ammo > 0 \
		and view.now > _ambush_until
	var found := target != 0 and (BotLegs.flat(view.feet, _cover_spot) < 1.6 \
		or view.feet.distance_to(memory.known[target]["feet"]) < arm)
	if healed or found:
		_cover_until = -1.0
		return false
	return true


## 지금 나를 위협하는 곳: 싸우는 적, 방금 놓친 적, 나를 맞힌 쪽.
func _threat(view: BotView) -> Vector3:
	if target != 0:
		return memory.known[target]["feet"]
	var gone := memory.lost(view, 1.5)
	if gone != 0:
		return memory.guess(gone, view.now)
	if memory.hint_level == 2 and view.now - memory.hint_at < 1.5:
		return memory.hint
	return Vector3.INF


func _hide(cmd: InputCmd, view: BotView) -> void:
	var there := _threat(view)
	if there != Vector3.INF:
		_cover_from = there
	var far := BotLegs.flat(view.feet, _cover_spot) > 3.5
	if far:
		_look_ahead(view)
		legs.go(cmd, view, _cover_spot, aim.yaw, true)
		if cmd.move.y < -0.5:
			cmd.buttons |= InputCmd.SPRINT
		if legs.gave_up:
			_cover_until = -1.0
			legs.gave_up = false
		return
	if target != 0:
		# 들켰으면 물러나면서 쏜다.
		_face(view, memory.known[target])
	else:
		var want := BotAim.angles(view.eye, _cover_from + LOOK_UP)
		aim.look(want.x, want.y, view.hand, true)
	if legs.go(cmd, view, _cover_spot, aim.yaw, false) and _cover_low:
		cmd.buttons |= InputCmd.CROUCH
	if _eyes_on:
		_strike(cmd, view, memory.known[target],
			view.feet.distance_to(memory.known[target]["feet"]))


func _should_evade(view: BotView) -> bool:
	if view.now < _evade_until:
		return true
	for danger: Vector3 in view.dangers:
		if view.feet.distance_to(danger) > BLAST_ROOM - 1.0 or danger.distance_to(_spared) < 3.0:
			continue
		if _rng.randf() > 0.25 + 0.7 * skill.dodge:
			# 못 본 수류탄은 끝까지 못 본다.
			_spared = danger
			continue
		_evade_until = view.now + 1.1
		_evade_way = _way_out(view, danger)
		_spared = danger
		return true
	return false


## 터질 곳에서 멀어지는, 앞이 트인 방향.
func _way_out(view: BotView, danger: Vector3) -> Vector3:
	var away := view.feet - danger
	away.y = 0.0
	away = away.normalized() if away.length() > 0.2 else Vector3.FORWARD
	for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var way := away.rotated(Vector3.UP, turn)
		if view.clear(view.feet + Vector3.UP * 0.6, view.feet + Vector3.UP * 0.6 + way * 5.0):
			return way
	return away


func _evade(cmd: InputCmd, view: BotView) -> void:
	aim.look(atan2(-_evade_way.x, -_evade_way.z), 0.0, view.hand, true)
	BotLegs.push(cmd, _evade_way, aim.yaw)
	if cmd.move.y < -0.5:
		cmd.buttons |= InputCmd.SPRINT


# ---------------------------------------------------------------- 받은 일


func _follow_order(cmd: InputCmd, view: BotView) -> void:
	var holds := view.holds() or view.order == BotView.Order.ESCORT
	var goal := view.spot
	if view.order == BotView.Order.USE and BotLegs.flat(view.feet, goal) < USE_REACH:
		_work(cmd, view)
		return
	if view.via != Vector3.INF and not _via_done:
		_via_done = BotLegs.flat(view.feet, view.via) < 4.0
		goal = view.via if not _via_done else goal
	var room := 3.5 if view.order == BotView.Order.ESCORT else 0.0
	if room > 0.0 and BotLegs.flat(view.feet, goal) < room:
		legs.heading = Vector3.ZERO
		_guard(cmd, view)
		return
	if legs.go(cmd, view, goal, aim.yaw, true):
		if goal == view.spot:
			done = true
		if holds:
			_guard(cmd, view)
			return
	if legs.gave_up:
		legs.gave_up = false
		_via_done = true
		done = true
	if cmd.has(InputCmd.SPRINT):
		_look_ahead(view)
	else:
		_scan(view, legs.heading)


## 폭탄을 놓거나 해체한다: 웅크리고 멈춰 서서 장전 키를 누르고 있는다. 눈은 길목을 본다.
func _work(cmd: InputCmd, view: BotView) -> void:
	legs.heading = Vector3.ZERO
	done = true
	_working = true
	_scan(view, Vector3.ZERO)
	cmd.buttons |= InputCmd.RELOAD | InputCmd.CROUCH


## 자리를 지키며 들어올 길목을 번갈아 본다. 멀리 보는 총은 겨눈 채로 기다린다.
func _guard(cmd: InputCmd, view: BotView) -> void:
	_scan(view, Vector3.ZERO)
	if view.in_smoke:
		# 자리는 지키되, 보이지 않는 채로 한곳에 서 있지 않는다.
		_strafe(cmd, view, 1.0)
		return
	var push := BotLegs.shove(view)
	if push != Vector3.ZERO:
		BotLegs.push(cmd, push, aim.yaw)
	if _sense.holds_angles() and _gaze != Vector3.INF:
		cmd.buttons |= InputCmd.AIM
	if skill.patience > 0.55:
		cmd.buttons |= InputCmd.CROUCH


## 걸으면서 앞을, 멈춰서는 살필 곳들을 본다. 한 곳을 1~2.5초씩 본다.
func _scan(view: BotView, ahead: Vector3) -> void:
	_gaze_left -= view.delta
	if _gaze_left <= 0.0:
		_gaze_left = _rng.randf_range(0.9, 2.4)
		_gaze = Vector3.INF
		var choices := view.watch
		if choices.is_empty() and view.cover != null:
			choices = view.cover.outlook(view.feet)
		if not choices.is_empty() and (ahead == Vector3.ZERO or _rng.randf() < 0.45):
			_gaze = choices[_rng.randi_range(0, choices.size() - 1)]
	if _gaze != Vector3.INF:
		var want := BotAim.angles(view.eye, _gaze + LOOK_UP)
		aim.look(want.x, clampf(want.y, -0.5, 0.5), view.hand)
	elif ahead != Vector3.ZERO:
		aim.look(atan2(-ahead.x, -ahead.z), 0.0, view.hand)
	else:
		aim.look(aim.yaw + 0.6, 0.0, view.hand)


func _look_ahead(view: BotView) -> void:
	if legs.heading != Vector3.ZERO:
		aim.look(atan2(-legs.heading.x, -legs.heading.z), 0.0, view.hand, true)


# ---------------------------------------------------------------- 손


## 무기를 바꾸거나 장전한다. 탄창이 빈 채로 가까운 적을 만나면 권총이 장전보다 빠르다.
func _choose_weapon(cmd: InputCmd, view: BotView) -> void:
	cmd.weapon = _slot
	if view.one_round:
		return
	var distance := INF
	if target != 0 and memory.known.has(target):
		distance = view.feet.distance_to(memory.known[target]["feet"])
	if view.sidearm != null:
		_slot = _best_slot(view, distance)
		cmd.weapon = _slot
	var size := int(view.weapon.get("magazine_size"))
	var quiet := target == 0 and view.now - _last_shot_at > 1.1
	var low := view.ammo < size * (0.55 if mode == Mode.COVER else 0.4)
	var topped := view.now - _last_shot_at > 4.0 and view.ammo < size * 0.75
	if view.ammo <= 0 or quiet and (low or topped):
		if not view.reloading and cmd.weapon == view.slot and not cmd.has(InputCmd.FIRE):
			cmd.buttons |= InputCmd.RELOAD


func _best_slot(view: BotView, distance: float) -> int:
	var main: WeaponSense = WeaponSense.of(view.primary)
	if distance == INF:
		return 1 if view.slot == 1 and view.now - _last_shot_at < 0.8 else 0
	if view.sidearm_ammo <= 0:
		return 0
	if main.style == WeaponSense.Style.SCOPE:
		return 1 if distance < (10.0 if view.slot == 1 else 7.5) else 0
	if view.primary_ammo <= 0 and distance < 16.0:
		return 1
	if main.swap > 0.0:
		# 달려들기에도 먼 거리에서, 돌아가거나 숨을 길이 없으면 권총으로 쏘며 다가간다. 꺼내는 거리와
		# 넣는 거리를 다르게 두어 자꾸 바꾸지 않는다.
		var stuck := view.order == BotView.Order.HOLD or _no_flank or view.now < _hide_wait
		return 1 if distance > main.charge * (0.8 if view.slot == 1 else 1.0) and stuck else 0
	return 0


## 눌러야 하는 순간이 중요한 버튼(장전, 근접, 던지기)은 한 틱 누르고 한 틱 뗀다.
func _tap_buttons(cmd: InputCmd) -> void:
	for button: int in [InputCmd.RELOAD, InputCmd.MELEE]:
		if _working and button == InputCmd.RELOAD:
			continue
		if cmd.has(button) and (_last_press & button) != 0:
			cmd.buttons &= ~button
	_last_press = cmd.buttons
