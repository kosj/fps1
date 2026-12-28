extends Node
## 내 캐릭터(1인칭)의 소리: 발사, 맞힘·킬 피드백, 장전, 움직임, 장비, 다침, 죽음, 낮은 체력.
## 어떤 파일을 쓰고 얼마나 크게 낼지는 아래 SOUNDS와 game/audio/sound_table.gd에 있다.
## 변형이 여러 개인 소리는 하나를 골라 높낮이를 조금 바꿔 내서 되풀이되는 느낌을 줄인다.
## 장전 소리는 무기 데이터의 reload_*_sound를 장전 시간에 맞춰 나눠 낸다(시작, 중간 n번, 끝).
## 산탄총 펌프와 저격총 노리쇠처럼 쏜 뒤 손으로 넘기는 소리는 cycle_sound다.

const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const Table := preload("res://game/audio/sound_table.gd")
const SFX := Table.SFX
## 소리 이름 → [파일 이름들, 음량(dB), 동시에 낼 수 있는 수, 높낮이 흔들림].
const SOUNDS := {
	"hit": [["hitmarker"], -8.0, 4, 0.04],
	"headshot": [["headshot"], -8.0, 4, 0.03],
	"kill": [["kill"], -8.0, 2, 0.0],
	"dry": [["dry"], -12.0, 2, 0.03],
	"cook": [["dry"], -14.0, 2, 0.0],
	"land": [["land"], -14.0, 2, 0.05],
	"slide": [["slide"], -14.0, 1, 0.04],
	"vault": [["vault"], -14.0, 1, 0.04],
	"swing": [["throw"], -10.0, 2, 0.08],
	"throw": [["throw"], -10.0, 2, 0.04],
	"pin": [["pin"], -13.0, 2, 0.03],
	"equip": [["equip"], -14.0, 2, 0.04],
	"shell": [["shell_in"], -11.0, 3, 0.04],
	"hurt": [["hurt"], -7.0, 3, 0.08],
	"death": [["death"], -7.0, 1, 0.0],
	"heart": [["heart"], -10.0, 1, 0.0],
	"reload": [[], -11.0, 3, 0.02],
}
## 표면마다 다른 내 발소리의 음량. 적의 발소리보다 작게 들려야 한다.
const STEP_DB := -21.0
## 쏜 뒤 손으로 넘기는 소리(펌프, 노리쇠)를 내기까지의 시간(초).
const CYCLE_DELAY := 0.24
## 이 속도(m/s)보다 빨리 떨어지다 땅에 닿으면 착지음을 낸다.
const LAND_SPEED := 4.5
## 연사가 끝났다고 보는 때: 발사 간격의 이 배만큼 다음 발이 없을 때. 그때 울림이 남는다.
const TAIL_WAIT := 1.35
## 체력이 이 비율보다 낮으면 심장 소리가 난다. 낮을수록 빠르다.
const HEART_BELOW := 0.35
const HEART_SLOW := 1.05
const HEART_FAST := 0.62
## 산탄처럼 한꺼번에 맞은 것은 다친 소리 한 번으로 친다(ms).
const HURT_GAP_MS := 80

var _players := {}
var _variants := {}
## 발사음은 변형마다 플레이어가 하나씩이다. 한 플레이어의 소리를 바꾸면 나던 소리가 끊긴다.
var _shots: Array[AudioStreamPlayer] = []
var _shot_set := ""
var _shot_db := 0.0
var _tail: AudioStreamPlayer
var _tail_left := 0.0
var _step: AudioStreamPlayer
## 장전이나 무기가 바뀌면 늘린다. 미뤄 둔 소리는 숫자가 같을 때만 낸다.
var _sequence := 0
var _alive := true
## 지난 프레임의 체력(줄면 맞은 것이다)과 마지막으로 다친 소리를 낸 시각(ms).
var _health := 0.0
var _hurt_at := -1000
var _heart_left := 0.0


func _ready() -> void:
	_tail = _make(null, 0.0, 2, &"Weapons")
	_step = _make(null, STEP_DB, 2, &"World")
	for key: String in SOUNDS:
		var spec: Array = SOUNDS[key]
		var streams: Array[AudioStream] = []
		for file: String in spec[0]:
			streams.append(load(SFX + file + ".ogg") as AudioStream)
		_variants[key] = streams
		_players[key] = _make(streams[0] if not streams.is_empty() else null, spec[1], spec[2],
			&"Weapons" if key == "reload" else &"Effects")


func _process(delta: float) -> void:
	if _tail_left > 0.0:
		_tail_left -= delta
		if _tail_left <= 0.0:
			Mixer.play(_tail)
	_watch_body(delta)


func play(key: String, volume_offset_db := 0.0) -> void:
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
	if streams.size() > 1:
		player.stream = streams.pick_random()
	if player.stream == null:
		return
	player.pitch_scale = WorldSound.wobble(SOUNDS[key][3])
	player.volume_db = float(SOUNDS[key][1]) + volume_offset_db
	Mixer.play(player)


## 무기가 바뀌면 발사음을 바꾸고 미뤄 둔 장전·펌프 소리를 취소한다.
func set_weapon(data: Resource) -> void:
	_sequence += 1
	_tail_left = 0.0
	var name := Table.shot_set(data)
	if name.is_empty() or name == _shot_set:
		return
	_shot_set = name
	var row: Dictionary = Table.SHOTS[name]
	_shot_db = row["own"]
	for player in _shots:
		player.queue_free()
	_shots.clear()
	for index in int(row["near"]):
		_shots.append(
			_make(WorldSound.stream(Table.shot_path(name, index)), _shot_db, 2, &"Weapons"))
	var tail: String = row["tail"]
	_tail.stream = null if tail.is_empty() else WorldSound.stream(SFX + tail + ".ogg")
	_tail.volume_db = float(row.get("tail_db", 0.0))


func shot(data: Resource) -> void:
	if _shots.is_empty():
		return
	var player := _shots[WorldSound.next_variant("own_" + _shot_set, _shots.size())]
	player.pitch_scale = WorldSound.wobble(0.03)
	player.volume_db = _shot_db + randf_range(-0.8, 0.8)
	Mixer.play(player)
	if _tail.stream != null:
		_tail_left = float(data.get("fire_interval")) * TAIL_WAIT
	var cycle := data.get("cycle_sound") as AudioStream
	if cycle != null:
		_later(CYCLE_DELAY, cycle)


func reload_started(data: Resource, duration: float) -> void:
	_sequence += 1
	_reload_sound(data.get("reload_start_sound") as AudioStream)
	var middle := data.get("reload_mid_sound") as AudioStream
	var count := int(data.get("reload_mid_count"))
	for i in count:
		_later(duration * float(i + 1) / float(count + 1), middle)


func reload_finished(data: Resource) -> void:
	_sequence += 1
	_reload_sound(data.get("reload_end_sound") as AudioStream)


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
		Mixer.duck("Field", 5.0, 0.8)
	var health := float(body.get("health"))
	var most := float(body.get("max_health"))
	if _alive and alive and health < _health - 0.5:
		play("hurt", hurt_db((_health - health) / maxf(most, 1.0)))
	_alive = alive
	_health = health
	var gap := heart_gap(health, most) if alive else 0.0
	_heart_left = maxf(_heart_left - delta, 0.0)
	if gap > 0.0 and _heart_left <= 0.0:
		_heart_left = gap
		play("heart")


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
