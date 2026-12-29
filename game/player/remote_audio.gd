extends Node3D
## 다른 플레이어가 내는 소리: 총소리와 펌프·노리쇠, 스치는 총알, 발소리, 장전, 무기 바꾸기, 핀 뽑기, 휘두르기,
## 뛰기, 넘기, 미끄러지기, 착지, 맞기, 쓰러짐, 목소리. 던지는 소리는 수류탄이 낸다(game/combat/grenades.gd).
## 모습(remote_avatar.gd)이 만들어 붙이고, 일이 생길 때 set_weapon / shot / moved / struck / fell / say를 부른다.
## 장전은 내 총과 같은 동작의 순간에 소리가 난다(game/audio/reload_cues.gd). 다 비운 장전인지는 쏜 수로 안다.
## 뛰기, 넘기, 미끄러지기, 착지는 움직임과 모습의 상태를 보고 스스로 알아낸다.
## 소리를 고르고 트는 일은 game/audio/world_sound.gd가 한다.

const WorldSound := preload("res://game/audio/world_sound.gd")
const ReloadCues := preload("res://game/audio/reload_cues.gd")
const Table := preload("res://game/audio/sound_table.gd")
const SoldierVoice := preload("res://game/audio/soldier_voice.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
## 이만큼(m) 걸을 때마다 발소리. 앉아 걷거나 천천히 걸으면 내지 않는다.
const STEP_DISTANCE := 2.4
const STEP_MIN_SPEED := 2.0
## 이보다 빠르면(m/s) 달리는 발소리, 느리면 걷는 발소리(작다).
const RUN_SPEED := 5.0
## 몸을 낮춘 채 이보다 빠르면 미끄러지는 중이다.
const SLIDE_SPEED := 5.5
## 이보다 빨리(m/s) 떨어지다 멈추면 착지음.
const FALL_SPEED := 4.5
## 발이 땅에서 떨어지며 이보다 빨리(m/s) 오르면 뛰거나 넘는 중이다. 뛴 몸은 곧 느려지고, 턱을 넘는 몸은 고르게
## 오르므로 RISE_WAIT초 뒤의 빠르기로 가른다.
const RISE_SPEED := 1.2
const RISE_WAIT := 0.1
const RISE_KEPT := 0.8
## 맞는 소리의 가장 짧은 간격(초). 산탄은 한 번으로 친다.
const FLESH_GAP := 0.08
const CHEST := Vector3(0.0, 1.3, 0.0)
const MOUTH := Vector3(0.0, 1.55, 0.0)
## 스치는 소리를 내는 가장 짧은 간격(초). 여럿이 한꺼번에 쏴도 소리가 뭉치지 않게 한다.
const MISS_GAP := 0.09
const CYCLE_DELAY := preload("res://game/player/player_audio.gd").CYCLE_DELAY

static var _miss_time := -1.0
## 누가 언제 입을 여는지. 모두가 함께 쓴다.
static var _mouths := SoldierVoice.new()

## 내 편인지. 내 편의 총소리와 발소리는 적의 소리를 가리지 않게 작다.
var ally := false
## 이름. 목소리를 정한다.
var person := ""

var _data: Resource
var _step_left := STEP_DISTANCE
var _fall := 0.0
var _sliding := false
var _reloading := false
var _cues := ReloadCues.new()
## 펌프나 노리쇠를 넘기는 소리까지 남은 시간(초).
var _cycle_left := 0.0
var _airborne := false
var _rise_left := 0.0
var _rise := 0.0
var _flesh_left := 0.0
## 무기(Table.GEAR의 열쇠)마다 마지막 장전 뒤에 쏜 수.
var _fired := {}


## 같은 프로그램 안의 봇이면 그 무기와 몸의 신호에서 장전과 휘두르기를 바로 안다.
## 서버에서 받은 사람이면 match_view.gd가 reloading()을 부른다.
func _ready() -> void:
	var body := get_parent().get_parent()
	if body == null or body.get("weapon") == null:
		return
	body.weapon.reload_started.connect(func(_time: float) -> void: reloading(true))
	body.weapon.reload_finished.connect(func() -> void: reloading(false))
	if body.has_signal("melee_swung"):
		body.melee_swung.connect(func(_from: Vector3, _to: Vector3) -> void: swing())
	if body.has_signal("pin_pulled"):
		body.pin_pulled.connect(pin)


## 들고 있는 총이 바뀌었다(무기 데이터).
func set_weapon(data: Resource) -> void:
	var swapped := is_inside_tree() and _data != null and _is_alive() \
		and Table.gun(data) != Table.gun(_data)
	_data = data
	_reloading = false
	_cycle_left = 0.0
	_cues.stop()
	if swapped:
		_hands("equip", WorldSound.stream(Table.SFX + str(Table.GEAR[Table.gun(data)]["equip"]) + ".ogg"))


## 수류탄의 핀을 뽑는다. 모퉁이 뒤에서 던지려는 것을 알 수 있다.
func pin() -> void:
	WorldSound.at(self, "pin", global_position + CHEST, _side_db())
	say("grenade")


## 총에 맞았다. 누구의 탄이든 가까이서 들린다.
func struck() -> void:
	if _flesh_left <= 0.0:
		_flesh_left = FLESH_GAP
		WorldSound.at(self, "flesh", global_position + CHEST, _side_db())
		say("hurt")


## 쓰러졌다. 머리에 맞으면 소리를 지를 새가 없다.
func fell(headshot: bool) -> void:
	_cues.stop()
	_reloading = false
	_cycle_left = 0.0
	WorldSound.at(self, "death", global_position + Vector3.UP * 0.5)
	if not headshot:
		say("death")


## 입을 연다. 신음과 비명은 누구나 내고, 말은 우리 편만 한다(적의 장전을 알려 주지 않는다). 아나운서가 말하는 동안과
## 너무 멀 때, 방금 누가 말했을 때는 하지 않는다.
func say(line: String) -> void:
	var cry := line in SoldierVoice.CRIES
	if not WorldSound.can_hear(self, global_position, "cry" if cry else "call"):
		return
	if not cry and (not ally or not _is_alive() or _announcer_talks()):
		return
	if not _mouths.allows(get_instance_id(), line, Time.get_ticks_msec() * 0.001, randf()):
		return
	WorldSound.speak(self, SoldierVoice.of(person), line, "cry" if cry else "call",
		global_position + MOUTH, _side_db() if cry else 0.0)


func _announcer_talks() -> bool:
	var announcer := get_tree().get_first_node_in_group(&"announcer")
	return announcer != null and announcer.has_method(&"talking") and announcer.call(&"talking")


func _is_alive() -> bool:
	return get_parent().get("alive") != false


## 총마다 다른 손 소리. row는 Table.WORLD의 줄.
func _hands(key: String, sound: AudioStream) -> void:
	var row: Dictionary = Table.WORLD[key]
	WorldSound.play(self, sound, global_position + CHEST, row, row["db"] + _side_db(),
		WorldSound.wobble(row["wobble"]), {"rank": int(row.get("rank", _rank())), "kind": key})


## 총소리. quiet는 소음기: 총마다 다른 작은 소리가 가까이서만 들린다.
func shot(quiet: bool) -> void:
	var name := Table.shot_set(_data)
	if name.is_empty():
		swing()
		return
	var row := Table.quiet(_data) if quiet else []
	if quiet:
		name = row[0]
	var gun := Table.gun(_data)
	_fired[gun] = int(_fired.get(gun, 0)) + 1
	WorldSound.shot(self, name, global_position + CHEST, ally, row)
	if _data.get("cycle_sound") != null:
		_cycle_left = CYCLE_DELAY


func swing() -> void:
	WorldSound.at(self, "swing", global_position + CHEST, _side_db())


## 장전을 시작하고(true) 끝내거나 그만둘 때(false).
func reloading(on: bool) -> void:
	if _data == null or on == _reloading:
		return
	_reloading = on
	_cues.stop()
	if on:
		# 쏘는 것을 못 봤어도 장전한다면 적어도 한 발은 쏜 것이다.
		var shots := maxi(int(_fired.get(Table.gun(_data), 0)), 1)
		var left := maxi(int(_data.get("magazine_size")) - shots, 0)
		_cues.begin(_data, WeaponState.reload_duration(_data, left), left <= 0)
		say("reload")
	else:
		_fired[Table.gun(_data)] = 0


## 장전하는 손의 순간마다 소리를 낸다. 조끼를 뒤지는 소리는 가까이서도 들리지 않으므로 뺀다.
func _follow_reload(delta: float) -> void:
	var row: Dictionary = Table.WORLD["reload"]
	for cue: Array in _cues.advance(delta):
		if cue[0] in ["pouch", "grip"]:
			continue
		var sound: AudioStream = cue[1] if cue[1] is AudioStream else WorldSound.stream(cue[1])
		WorldSound.play(self, sound, global_position + CHEST, row, row["db"] + _side_db(),
			WorldSound.wobble(0.03), {"rank": _rank(), "kind": "reload"})


## 살아 있는 동안 매 프레임 실제로 움직인 속도(월드 기준 m/s)를 받는다.
func moved(velocity: Vector3, low: bool, delta: float) -> void:
	_follow_reload(delta)
	_flesh_left -= delta
	if _cycle_left > 0.0:
		_cycle_left -= delta
		if _cycle_left <= 0.0:
			_hands("cycle", _data.get("cycle_sound") as AudioStream)
	_check_rise(velocity.y, delta)
	var speed := Vector2(velocity.x, velocity.z).length()
	_check_landing(velocity.y)
	var sliding := low and speed > SLIDE_SPEED
	if sliding and not _sliding:
		WorldSound.at(self, "slide", global_position, _side_db())
	_sliding = sliding
	if low or speed < STEP_MIN_SPEED or absf(velocity.y) > 2.0:
		return
	_step_left -= speed * delta
	if _step_left > 0.0:
		return
	_step_left = STEP_DISTANCE
	WorldSound.step(self, global_position,
		_side_db() + (0.0 if speed > RUN_SPEED else Table.WALK_STEP_DB), ally)


func _side_db() -> float:
	return Table.ALLY_STEP_DB if ally else 0.0


func _rank() -> int:
	return Table.RANK_ALLY if ally else Table.RANK_BODY


func _check_rise(vertical: float, delta: float) -> void:
	var up: bool = get_parent().get("_airborne") == true
	if up and not _airborne and vertical > RISE_SPEED:
		_rise = vertical
		_rise_left = RISE_WAIT
	_airborne = up
	if _rise_left <= 0.0:
		return
	_rise_left -= delta
	if _rise_left <= 0.0:
		WorldSound.at(self, rise_key(_rise, vertical), global_position, _side_db())


## 오르기 시작한 빠르기와 RISE_WAIT초 뒤의 빠르기로 뛰었는지("jump") 턱을 넘는지("vault") 가른다.
static func rise_key(first: float, later: float) -> String:
	return "vault" if later > first - RISE_KEPT else "jump"


func _check_landing(vertical: float) -> void:
	if vertical < -1.0:
		_fall = maxf(_fall, -vertical)
	elif _fall > 0.0:
		if _fall > FALL_SPEED:
			WorldSound.at(self, "land", global_position, _side_db() + clampf(_fall - 8.0, -5.0, 2.0))
		_fall = 0.0


## 이 사람이 쏜 총알이 내 귀 옆 point를 지났다. gap은 귀에서의 거리(m). 가까울수록 크다.
func near_miss(point: Vector3, gap: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if ally or now - _miss_time < MISS_GAP:
		return
	_miss_time = now
	WorldSound.at(self, "near_miss", point, -2.0 * clampf(gap, 0.0, 3.0))
