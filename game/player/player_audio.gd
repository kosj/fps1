extends Node
## 내 캐릭터(1인칭)의 소리: 발사, 맞힘·킬 피드백, 장전, 정조준, 움직임, 장비, 다침, 죽음, 낮은 체력,
## 발밑의 수류탄 경고. 어떤 파일을 쓰고 얼마나 크게 낼지는 아래 SOUNDS와 game/audio/sound_table.gd에 있다.
## 변형이 여러 개인 소리는 하나를 골라 높낮이를 조금 바꿔 내서 되풀이되는 느낌을 줄인다.
## 장전 소리는 화면의 손이 움직이는 순간에 맞춰 낸다(game/audio/reload_cues.gd).
## 산탄총 펌프와 저격총 노리쇠처럼 쏜 뒤 손으로 넘기는 소리는 cycle_sound다. 쏘고 나면 탄피가 발치의 바닥에
## 떨어진다(game/audio/casings.gd).

const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const ReloadCues := preload("res://game/audio/reload_cues.gd")
const Table := preload("res://game/audio/sound_table.gd")
const Casings := preload("res://game/audio/casings.gd")
const SoldierVoice := preload("res://game/audio/soldier_voice.gd")
const SFX := Table.SFX
## 소리 이름 → [파일 이름들, 음량(dB), 동시에 낼 수 있는 수, 높낮이 흔들림].
const SOUNDS := {
	"hit": [["hitmarker"], -8.0, 4, 0.04],
	"armor": [["hitmarker"], -8.0, 4, 0.03],
	"blocked": [["hitmarker"], -13.0, 2, 0.0],
	"headshot": [["headshot"], -8.0, 4, 0.03],
	"kill": [["kill"], -8.0, 2, 0.0],
	"dry": [["dry"], -12.0, 2, 0.03],
	"low_ammo": [["low_ammo"], -13.0, 2, 0.02],
	"cook": [["dry"], -14.0, 2, 0.0],
	"land": [["land"], -14.0, 2, 0.05],
	"slide": [["slide_1", "slide_2"], -14.0, 1, 0.04],
	"vault": [["vault"], -14.0, 1, 0.04],
	"swing": [["throw"], -10.0, 2, 0.08],
	"throw": [["throw"], -10.0, 2, 0.04],
	"pin": [["pin"], -13.0, 2, 0.03],
	"equip": [["equip"], -14.0, 2, 0.04],
	"aim_in": [["aim_in"], -13.0, 1, 0.05],
	"aim_out": [["aim_out"], -13.0, 1, 0.05],
	"shell": [["shell_in_1", "shell_in_2", "shell_in_3"], -11.0, 3, 0.03],
	"hurt": [["hurt", "hurt_2", "hurt_3"], -7.0, 3, 0.06],
	"death": [["death"], -7.0, 1, 0.0],
	"heart": [["heart"], -13.0, 1, 0.0],
	"reload": [[], -11.0, 4, 0.02],
}
## 같은 파일을 다른 높낮이로 내는 것: 방탄복에 맞은 것은 쇳소리처럼 높게, 막힌 것은 둔하게 낮게.
const PITCHES := {"armor": 1.45, "blocked": 0.55}
## 저음이 안 나는 작은 스피커에서 반쯤 사라지는 소리를 작은 스피커 모드(mixer.gd)에서 이만큼 키운다.
const SMALL_LIFT := {"heart": 5.0, "kill": 2.0}
## 표면마다 다른 내 발소리의 음량. 적의 발소리보다 작게 들려야 한다.
const STEP_DB := -21.8
## 쏜 뒤 손으로 넘기는 소리(펌프, 노리쇠)를 내기까지의 시간(초).
const CYCLE_DELAY := 0.24
## 이 속도(m/s)보다 빨리 떨어지다 땅에 닿으면 착지음을 낸다.
const LAND_SPEED := 4.5
## 연사가 끝났다고 보는 때: 발사 간격의 이 배만큼 다음 발이 없을 때. 그때 울림이 남는다.
const TAIL_WAIT := 1.35
## 울림은 새 발이 앞 발의 것을 끊지 않게 플레이어 여럿이 돌아가며 낸다. 한 플레이어로 겹쳐 틀면, 높낮이를 바꿀 때
## 나고 있던 울림까지 바뀐다.
const TAIL_PLAYERS := 4
const ROOM_PLAYERS := 6
## 체력이 이 비율보다 낮으면 심장 소리가 난다. 낮을수록 빠르다.
const HEART_BELOW := 0.35
const HEART_SLOW := 1.05
const HEART_FAST := 0.62
## 산탄처럼 한꺼번에 맞은 것은 다친 소리 한 번으로 친다(ms).
const HURT_GAP_MS := 80
## 내 신음과 비명의 [목소리, 높낮이](soldier_voice.gd). 자주 들으므로 가장 낮고 차분한 목소리다.
const OWN_VOICE := [2, 1.0]
## 탄창에 이만큼 남으면 쏠 때마다 쇳소리가 겹치고, 마지막 발로 갈수록 커진다. 탄창이 작은 총은 내지 않는다.
const LOW_AMMO := 5
const LOW_AMMO_MAGAZINE := 10
## 정조준한 정도(0~1)가 이만큼 오르기 시작하면 어깨에 붙이는 소리, 내려오기 시작하면 내리는 소리.
const AIM_START := 0.05
## 내가 지붕 아래인지 다시 재는 간격과, 발밑의 수류탄을 찾는 간격(초).
const LOOK_GAP := 0.15
## 이 거리(m) 안에 수류탄이 이만큼(번, LOOK_GAP마다) 머물러야 경고한다. 내가 막 던진 것은 곧 멀어진다.
const GRENADE_NEAR := 5.5
const GRENADE_LOOKS := 3
## 수류탄 경고를 다시 하기까지의 시간(초).
const GRENADE_GAP := 5.0

var _players := {}
var _variants := {}
## 발사음은 변형마다 플레이어가 하나씩이다. 한 플레이어의 소리를 바꾸면 나던 소리가 끊긴다.
var _shots: Array[AudioStreamPlayer] = []
var _shot_set := ""
## 들고 있는 총의 손 소리(Table.GEAR의 열쇠).
var _gun := ""
var _shot_db := 0.0
var _shot_pitch := 1.0
var _casings := Casings.new()
var _mouth := SoldierVoice.new()
## 쏜 뒤의 울림: 바깥의 것과 지붕 아래의 것. 연발총의 바깥 울림은 마지막 발 뒤에 한 번만 난다.
var _tails: Array[AudioStreamPlayer] = []
var _rooms: Array[AudioStreamPlayer] = []
var _echoes := 0
var _tail_left := 0.0
var _indoors := false
var _look_left := 0.0
var _grenade_left := 0.0
var _grenade_looks := 0
var _aiming := false
var _aim_blend := 0.0
var _cues := ReloadCues.new()
var _step: AudioStreamPlayer
## 장전이나 무기가 바뀌면 늘린다. 미뤄 둔 소리는 숫자가 같을 때만 낸다.
var _sequence := 0
var _alive := true
## 지난 프레임의 체력(줄면 맞은 것이다)과 마지막으로 다친 소리를 낸 시각(ms).
var _health := 0.0
var _hurt_at := -1000
var _heart_left := 0.0


func _ready() -> void:
	for index in TAIL_PLAYERS:
		_tails.append(_make(null, 0.0, 1, &"Own"))
	for index in ROOM_PLAYERS:
		_rooms.append(_make(null, 0.0, 1, &"Own"))
	_step = _make(null, STEP_DB, 2, &"World")
	for key: String in SOUNDS:
		var spec: Array = SOUNDS[key]
		var streams: Array[AudioStream] = []
		for file: String in spec[0]:
			streams.append(load(SFX + file + ".ogg") as AudioStream)
		_variants[key] = streams
		_players[key] = _make(streams[0] if not streams.is_empty() else null, spec[1], spec[2],
			&"Weapons" if key == "reload" else &"Feel")


func _process(delta: float) -> void:
	for row: Array in _cues.advance(delta):
		# 산탄은 실제로 들어간 순간 player.gd가 play("shell")을 부른다.
		if row[0] != "shell":
			_reload_sound(row[1] if row[1] is AudioStream else WorldSound.stream(row[1]))
	if _tail_left > 0.0:
		_tail_left -= delta
		if _tail_left <= 0.0:
			_ring(_tails, "tail")
	if _casings.advance(delta):
		_drop_casing()
	_watch_body(delta)
	_watch_aim()
	_look_left -= delta
	_grenade_left -= delta
	if _look_left <= 0.0 and Mixer.audible():
		_look_left = LOOK_GAP
		_look_around()


func play(key: String, volume_offset_db := 0.0, pitch := 1.0) -> void:
	if key == "step":
		_play_step()
		return
	if not _players.has(key):
		return
	if key == "hurt":
		if Time.get_ticks_msec() - _hurt_at < HURT_GAP_MS:
			return
		_hurt_at = Time.get_ticks_msec()
	var player: AudioStreamPlayer = _players[key]
	var streams: Array = _variants[key]
	if key == "equip" and not _gun.is_empty():
		player.stream = WorldSound.stream(SFX + str(Table.GEAR[_gun]["equip"]) + ".ogg")
	elif streams.size() > 1:
		player.stream = streams[WorldSound.next_variant("own_" + key, streams.size())]
	if player.stream == null:
		return
	player.pitch_scale = WorldSound.wobble(SOUNDS[key][3]) * pitch * float(PITCHES.get(key, 1.0))
	player.volume_db = float(SOUNDS[key][1]) + volume_offset_db
	if SMALL_LIFT.has(key) and Mixer.small_speakers():
		player.volume_db += float(SMALL_LIFT[key])
	Mixer.play(player)


## 무기가 바뀌면 발사음을 바꾸고 미뤄 둔 장전·펌프 소리를 취소한다.
func set_weapon(data: Resource) -> void:
	_sequence += 1
	_cues.stop()
	_tail_left = 0.0
	_aiming = false
	_gun = Table.gun(data)
	var name := Table.shot_set(data)
	if name.is_empty():
		return
	var row: Dictionary = Table.SHOTS[name]
	# 소음기를 단 총은 묶음이 같아도 총마다 크기와 높낮이가 다르다.
	var quiet: Array = Table.quiet(data) if bool(data.get("suppressed")) else [name, 0.0, 0.0, 1.0]
	_shot_db = float(row["own"]) + float(quiet[1])
	_shot_pitch = quiet[3]
	if name == _shot_set:
		return
	_shot_set = name
	for player in _shots:
		player.queue_free()
	_shots.clear()
	for index in int(row["near"]):
		_shots.append(
			_make(WorldSound.stream(Table.shot_path(name, index)), _shot_db, 2, &"Own"))


## fall은 쏜 뒤 탄피가 바닥에 닿기까지(초). 화면의 탄피가 튀는 때에 소리가 난다. 음수면 어림한다.
func shot(data: Resource, fall := -1.0) -> void:
	if _shots.is_empty():
		return
	# 산탄을 넣다가 쏘면 재장전이 끊긴다.
	_cues.stop()
	var player := _shots[WorldSound.next_variant("own_" + _shot_set, _shots.size())]
	player.pitch_scale = _shot_pitch * WorldSound.wobble(0.03)
	player.volume_db = _shot_db + randf_range(-0.8, 0.8)
	if Mixer.play(player):
		WorldSound.din.hear(player.volume_db, Time.get_ticks_msec() * 0.001)
	if _indoors:
		_tail_left = 0.0
		_ring(_rooms, "room")
	elif bool(data.get("automatic")):
		_tail_left = float(data.get("fire_interval")) * TAIL_WAIT
	else:
		_ring(_tails, "tail")
	_warn_low_ammo(data)
	var cycle := data.get("cycle_sound") as AudioStream
	if cycle != null:
		_later(CYCLE_DELAY, cycle)
	_casings.fired(CYCLE_DELAY if cycle != null else 0.0, fall)


## 처음 꺼낸 총의 노리쇠를 당기고(back) 놓는 소리. 그 총에 없는 소리면 내지 않는다.
func action_moved(back: bool) -> void:
	var gear: Dictionary = Table.GEAR.get(_gun, {})
	for cue: String in ["rack", "pump", "open"] if back else ["slam", "close"]:
		if gear.has(cue):
			_reload_sound(WorldSound.stream(Table.path(gear[cue][0], 1, 0)))
			return


## duration초짜리 재장전을 시작한다. empty는 탄창을 다 비운 채 시작했는지(노리쇠도 당긴다).
func reload_started(data: Resource, duration: float, empty := false) -> void:
	_sequence += 1
	_cues.begin(data, duration, empty)


## 장전이 끝났다. 소리는 동작의 순간마다 이미 났으므로 남은 것이 있으면 버린다.
func reload_finished(_data: Resource) -> void:
	_sequence += 1
	_cues.stop()


## 공중에서 내려온 속도(아래로 m/s)에 따라 착지음을 낸다. 세게 떨어질수록 크다.
func landed(fall_speed: float) -> void:
	if fall_speed >= LAND_SPEED:
		play("land", clampf((fall_speed - 9.0) * 0.8, -6.0, 3.0))


## 다친 소리의 세기: 한 번에 잃은 체력의 비율이 클수록 크다.
static func hurt_db(share: float) -> float:
	return lerpf(-5.0, 2.0, clampf(share / 0.5, 0.0, 1.0))


## 심장이 한 번 뛰고 다음까지의 시간(초). 0이면 뛰지 않는다.
static func heart_gap(health: float, max_health: float) -> float:
	var share := health / maxf(max_health, 1.0)
	if share <= 0.0 or share >= HEART_BELOW:
		return 0.0
	return lerpf(HEART_FAST, HEART_SLOW, share / HEART_BELOW)


## 몸의 상태를 보고 다침, 죽음, 낮은 체력의 소리를 낸다. 혼자 하는 경기와 접속한 경기에서
## 체력이 바뀌는 길이 달라서, 부르는 쪽 대신 여기서 체력을 본다.
func _watch_body(delta: float) -> void:
	var body := get_parent()
	if body == null or body.get("health") == null:
		return
	var alive := bool(body.get("alive"))
	if _alive and not alive:
		play("death")
		_cry("death")
		Mixer.duck("Field", 5.0, 0.8)
	var health := float(body.get("health"))
	var most := float(body.get("max_health"))
	if _alive and alive and health < _health - 0.5:
		play("hurt", hurt_db((_health - health) / maxf(most, 1.0)))
		_cry("hurt")
	_alive = alive
	_health = health
	var gap := heart_gap(health, most) if alive else 0.0
	_heart_left = maxf(_heart_left - delta, 0.0)
	if gap > 0.0 and _heart_left <= 0.0:
		_heart_left = gap
		play("heart")


## 내가 내는 신음과 비명. 남의 것보다 작다.
func _cry(line: String) -> void:
	var body := get_parent() as Node3D
	if not Mixer.audible() or body == null:
		return
	if _mouth.allows(0, line, Time.get_ticks_msec() * 0.001, randf()):
		WorldSound.speak(self, OWN_VOICE, line, "own_cry", body.global_position + Vector3.UP * 1.55)


## 탄창이 거의 비면 쏠 때마다 빈 쇳소리를 겹친다. 총소리가 약한 높은 대역이라 함께 들린다.
func _warn_low_ammo(data: Resource) -> void:
	var weapon: Variant = get_parent().get("weapon")
	if weapon == null or int(data.get("magazine_size")) < LOW_AMMO_MAGAZINE:
		return
	var left := int(weapon.state.ammo)
	if left < LOW_AMMO:
		play("low_ammo", low_ammo_db(left))


## 남은 탄이 적을수록 크게.
static func low_ammo_db(left: int) -> float:
	return lerpf(3.0, -5.0, clampf(float(left) / (LOW_AMMO - 1), 0.0, 1.0))


func _watch_aim() -> void:
	var weapon: Variant = get_parent().get("weapon")
	if weapon == null or _gun == "knife":
		return
	var blend := float(weapon.aim_blend)
	var change := blend - _aim_blend
	_aim_blend = blend
	if not _aiming and change > 0.0 and blend > AIM_START:
		_aiming = true
		play("aim_in")
	elif _aiming and change < 0.0 and blend < 1.0 - AIM_START:
		_aiming = false
		play("aim_out")


## 내가 지붕 아래인지 보고, 발밑에 위험한 수류탄이 떨어졌으면 아나운서가 알리게 한다.
func _look_around() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	_indoors = WorldSound.roofed(self, camera.global_position, false)
	if not _alive or _grenade_left > 0.0:
		return
	_grenade_looks = _grenade_looks + 1 if _grenade_near(camera.global_position) else 0
	if _grenade_looks >= GRENADE_LOOKS:
		_grenade_looks = 0
		_grenade_left = GRENADE_GAP
		get_tree().call_group(&"announcer", &"announce", "grenade")


func _grenade_near(ear: Vector3) -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"grenades"):
		for threat: Array in node.threats(ear) if node.has_method(&"threats") else []:
			if ear.distance_to(threat[0]) < GRENADE_NEAR:
				return true
	return false


## 쏜 뒤의 울림 한 번: 바깥은 "tail", 지붕 아래는 "room". 다음 플레이어로, 변형과 높낮이와 크기를 조금 바꿔서.
func _ring(players: Array[AudioStreamPlayer], kind: String) -> void:
	var row: Dictionary = Table.SHOTS[_shot_set]
	var file: String = row[kind]
	if file.is_empty():
		return
	var player := players[_echoes % players.size()]
	_echoes += 1
	var count := int(Table.ECHOES.get(file, 1))
	player.stream = WorldSound.stream(Table.path(file, count, WorldSound.next_variant(file, count)))
	player.pitch_scale = WorldSound.wobble(0.04)
	player.volume_db = float(row[kind + "_db"]) + randf_range(-1.0, 1.0) \
		+ (_shot_db if kind == "room" else 0.0)
	Mixer.play(player)


## 탄피가 오른쪽 발치에 떨어졌다.
func _drop_casing() -> void:
	var body := get_parent() as Node3D
	if not Mixer.audible() or body == null:
		return
	var point := body.global_position + body.global_basis * Vector3(
		randf_range(0.5, 1.0), 0.0, randf_range(-0.2, 0.5))
	var sound := Casings.sound(_gun, WorldSound.surface(body, body.global_position, true))
	if sound.is_empty():
		return
	var file: Array = Table.CASINGS[sound[0]]
	var row: Dictionary = Table.WORLD["casing"]
	WorldSound.play(self, WorldSound.stream(Table.path(file[0], file[1],
		WorldSound.next_variant(file[0], file[1]))), point, row, row["db"],
		float(sound[1]) * WorldSound.wobble(row["wobble"]),
		{"rank": row["rank"], "kind": "casing", "hidden": 0.0})


func _play_step() -> void:
	var body := get_parent() as Node3D
	if not Mixer.audible() or body == null:
		return
	_step.stream = WorldSound.step_stream(WorldSound.surface(body, body.global_position, true))
	_step.pitch_scale = WorldSound.wobble(0.05)
	Mixer.play(_step)


func _later(delay: float, stream: AudioStream) -> void:
	if stream == null:
		return
	var expected := _sequence
	get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if expected == _sequence:
			_reload_sound(stream)
	)


func _reload_sound(stream: AudioStream) -> void:
	if stream == null:
		return
	var player: AudioStreamPlayer = _players["reload"]
	player.stream = stream
	player.pitch_scale = WorldSound.wobble(0.02)
	Mixer.play(player)


func _make(
	stream: AudioStream, volume_db: float, polyphony: int, bus: StringName
) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = polyphony
	player.bus = bus
	add_child(player)
	return player
