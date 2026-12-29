extends RefCounted
## 봇이 던지는 것(수류탄이나 점착 폭탄, 섬광탄이나 연막탄). 심심해서 던지지 않고 이유가 있을 때만 던진다.
## - 엄폐물 뒤로 숨은 적을 몰아낼 때(놓친 자리로 수류탄, 곧 들어갈 생각이면 섬광탄)
## - 적이 둘 이상 뭉쳐 있을 때
## - 적이 잡고 있는 거점에 들어가기 전에(섬광탄 먼저)
## - 한자리에 버티고 있는 적에게
## 연막탄은 눈을 가리는 데 쓴다: 다쳐서 물러날 때 나와 적 사이에, 거점에 들어가기 전에, 내 총이 닿지 않는
## 먼 적에게 다가갈 때.
## 움직이는 적에게는 떨어질 때 있을 만한 곳으로 던진다(_landing).
## 던질 때는 포물선이 목표 조금 앞에 떨어지는 각도로 시선을 들고, 손을 놓을 때까지 그 각도를 붙든다.
## 잘하는 봇은 신관을 손에서 태워, 떨어지고 곧 터지게 한다(피할 틈을 주지 않는다). 점착 폭탄은 태울 수
## 없는 대신 구르지 않으므로 몸을 바로 노린다.

const InputCmd := preload("res://game/player/input_cmd.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const BotAim := preload("res://game/bots/bot_aim.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const BotMemory := preload("res://game/bots/bot_memory.gd")
const WeaponSense := preload("res://game/bots/weapon_sense.gd")
const BotSkill := preload("res://game/bots/bot_skill.gd")
## 던지는 거리(m, 발끼리 수평). 가까우면 나도 다치고, 멀면 빗나가기 쉽다.
const THROW_MIN := 9.0
const THROW_MAX := 28.0
## 튀고 구르는 거리를 생각해 목표보다 이만큼(비율) 앞에 떨어뜨린다.
const THROW_SHORT := 0.85
## 던지는 버튼을 누른 뒤 손을 놓을 때까지 각도를 붙드는 시간(초).
const HOLD_TIME := 0.45
## 겨누다가 이만큼 지나면 그만둔다.
const LINE_UP_TIME := 0.9
const CLUSTER := 5.0
## 떨어진 뒤 터질 때까지 남기는 시간(초)과, 손에서 태우는 가장 긴 시간(안 보이는 적, 보이는 적).
const LANDED := 0.45
const COOK_HIDDEN := 1.7
const COOK_SEEN := 0.7
## 이보다 느리게(m/s) 움직이는 먼 적은 한자리에 버틴다고 본다.
const PLANTED := 0.8
const PLANTED_FROM := 13.0
## 물러날 때 연막을 까는 거리(m)와, 총이 닿지 않는 적에게 다가갈 때 연막을 까는 자리(적까지 거리의 비율).
const SCREEN_NEAR := 5.0
const SCREEN_SHARE := 0.55
## 움직이는 적을 앞질러 던질 때: 겨누고 팔을 젖히는 시간(초), 수평으로 날아가는 빠르기(m/s), 내다보는 끝(초).
const WIND_UP := 0.35
const FLIGHT_SPEED := 17.0
const LOOK_AHEAD := 1.6

## 지금까지 던진 수(검사용).
var thrown := 0

var _rng: RandomNumberGenerator
var _skill: BotSkill
var _wait := 4.0
var _goal := Vector3.INF
var _button := 0
var _pressed := false
## 버튼을 누르고 있을 남은 시간(초). 팔을 젖히는 시간과 신관을 태우는 시간이다.
var _hold := 0.0
var _left := 0.0
var _yaw := 0.0
var _pitch := 0.0
## 같은 일을 두고 두 번 고민하지 않게, 마지막으로 고민한 시각.
var _asked_at := -100.0


func _init(rng: RandomNumberGenerator, skill: BotSkill) -> void:
	_rng = rng
	_skill = skill


func respawned() -> void:
	_goal = Vector3.INF
	_pressed = false
	_wait = maxf(_wait, 1.5)


## 싸우거나 쫓는 중에 던질지 생각한다. hidden은 놓친 적이 있을 곳(없으면 INF).
func consider(view: BotView, memory: BotMemory, target: int, hidden: Vector3) -> void:
	if not _free(view):
		return
	if hidden != Vector3.INF:
		var chance := 0.75 if memory.hint_level < 2 else 0.4
		_decide(view, hidden, chance, _rng.randf() < 0.25, COOK_HIDDEN)
	elif target != 0:
		var record: Dictionary = memory.known[target]
		if view.smokes and view.flashes > 0 and _outranged(view, record["feet"]):
			_screen(view, view.feet.lerp(record["feet"], SCREEN_SHARE), 0.6)
		elif _crowded(memory, target):
			_decide(view, _landing(view, memory, target), 0.7, false, COOK_SEEN)
		elif (record["velocity"] as Vector3).length() < PLANTED \
				and view.feet.distance_to(record["feet"]) > PLANTED_FROM:
			_decide(view, record["feet"], 0.35, false, COOK_SEEN)


## 다쳐서 물러나기 시작했다: 연막탄이 있으면 threat과 나 사이에 깐다.
func consider_retreat(view: BotView, threat: Vector3) -> void:
	if view.smokes and view.flashes > 0 and threat != Vector3.INF and _free(view) \
			and view.feet.distance_to(threat) > SCREEN_NEAR * 1.6:
		_screen(view, view.feet + (threat - view.feet).normalized() * SCREEN_NEAR, 0.6)


## 적이 잡고 있는 곳에 들어가기 전.
func consider_entry(view: BotView) -> void:
	if view.hot and _free(view):
		_decide(view, view.spot, 0.7, true, COOK_HIDDEN)


## 던지는 중이면 시선과 버튼을 맡고 true.
func throwing(view: BotView, aim: BotAim, cmd: InputCmd) -> bool:
	_wait = maxf(_wait - view.hand, 0.0)
	if _goal == Vector3.INF:
		return false
	_left -= view.hand
	var lined := aim.line_up(_yaw, _pitch, view.hand)
	if not _pressed and lined:
		_pressed = true
		_left = HOLD_TIME + _hold
		thrown += 1
	if _pressed and _hold > 0.0:
		_hold -= view.hand
		cmd.buttons |= _button
	if _left <= 0.0:
		_goal = Vector3.INF
		_pressed = false
	return true


func _free(view: BotView) -> bool:
	return (
		_goal == Vector3.INF and _wait <= 0.0 and view.may_throw
		and view.frags + view.flashes > 0 and view.now - _asked_at > 2.5
	)


## 던진 것이 떨어질 때 이 적이 있을 만한 곳.
static func _landing(view: BotView, memory: BotMemory, target: int) -> Vector3:
	var distance := view.feet.distance_to(memory.known[target]["feet"])
	return memory.ahead(view, target, minf(WIND_UP + distance / FLIGHT_SPEED, LOOK_AHEAD))


## 내 총이 닿지 않는 곳에서 나를 보고 있는 적인지.
static func _outranged(view: BotView, feet: Vector3) -> bool:
	var main: WeaponSense = WeaponSense.of(view.primary)
	var distance := view.feet.distance_to(feet)
	return distance > PLANTED_FROM and distance > maxf(main.far, main.swap) * 1.3


## at에 연막을 깐다. 적에게 닿을 필요가 없으므로 던지는 거리의 아래 한도를 따지지 않는다.
func _screen(view: BotView, at: Vector3, chance: float) -> void:
	_asked_at = view.now
	var distance := Vector2(at.x - view.feet.x, at.z - view.feet.z).length()
	if distance > THROW_MAX or _rng.randf() > chance * _skill.throws:
		return
	_ready_throw(view, at, distance, InputCmd.TACTICAL)
	if distance < THROW_MIN:
		# 가까이 깔 때는 포물선 대신 발 앞의 바닥으로 던진다.
		_pitch = -0.25


## at으로 던지기로 할지. cook은 신관을 손에서 태워도 되는 가장 긴 시간.
func _decide(
	view: BotView, at: Vector3, chance: float, flash_first: bool, cook: float
) -> void:
	var distance := Vector2(at.x - view.feet.x, at.z - view.feet.z).length()
	if distance < THROW_MIN or distance > THROW_MAX:
		return
	_asked_at = view.now
	if _rng.randf() > chance * _skill.throws:
		return
	# 연막은 들어갈 자리(flash_first)에만 섬광탄처럼 쓴다. 싸우는 적에게 던지면 내 눈만 가린다.
	var flash := view.flashes > 0 and (flash_first or view.frags <= 0 and not view.smokes)
	if not flash and view.frags <= 0:
		return
	if not _ready_throw(view, at, distance, InputCmd.TACTICAL if flash else InputCmd.GRENADE):
		return
	if not flash and not view.sticky and _rng.randf() < _skill.throws:
		var spare := GrenadeThrow.FUSE - Grenades.flight_time(_pitch, at.y - view.eye.y) - LANDED
		_hold = GrenadeThrow.WIND + clampf(spare, 0.0, cook)


## 던질 각도를 정하고 겨누기 시작한다. 바로 앞이 막혀 있으면 튕겨 돌아오므로 그만둔다.
func _ready_throw(view: BotView, at: Vector3, distance: float, button: int) -> bool:
	var sticks := view.sticky and button == InputCmd.GRENADE
	var drop := at.y - view.eye.y + (1.0 if sticks else 0.0)
	var pitch := Grenades.launch_pitch(distance * (1.0 if sticks else THROW_SHORT), drop)
	var yaw := BotAim.angles(view.eye, at).x
	var ahead := Vector3(-sin(yaw) * cos(pitch), sin(pitch) + 0.15, -cos(yaw) * cos(pitch))
	if not view.clear(view.eye, view.eye + ahead * 6.0):
		return false
	_goal = at
	_yaw = yaw
	_pitch = pitch
	_button = button
	_left = LINE_UP_TIME
	_pressed = false
	_hold = GrenadeThrow.WIND * 0.5
	_wait = _rng.randf_range(6.0, 13.0)
	return true


## 표적 둘레에 다른 적이 또 있는지.
func _crowded(memory: BotMemory, target: int) -> bool:
	var at: Vector3 = memory.known[target]["feet"]
	for id: int in memory.known:
		if id != target and memory.known[id]["visible"] \
				and at.distance_to(memory.known[id]["feet"]) < CLUSTER:
			return true
	return false
