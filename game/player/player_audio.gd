extends Node
## 내 캐릭터(1인칭)의 소리: 발사, 맞힘·킬 피드백, 장전, 움직임, 장비.
## 효과음은 VARCO Sound로 만들었다(game/audio/sfx/README.md). 변형이 여러 개인 소리는
## 하나를 골라 높낮이를 조금 바꿔 내서 같은 소리가 되풀이되는 느낌을 줄인다.
## 장전 소리는 무기 데이터의 reload_*_sound를 장전 시간에 맞춰 나눠 낸다(시작, 중간 n번, 끝).
## 산탄총 펌프와 저격총 노리쇠처럼 쏜 뒤 손으로 넘기는 소리는 cycle_sound다.

const SfxSynth := preload("res://game/audio/sfx_synth.gd")
const SFX := "res://game/audio/sfx/"
## 소리 이름 → [파일 이름들, 음량(dB), 동시에 낼 수 있는 수, 높낮이 흔들림].
const SOUNDS := {
	"hit": [["hitmarker"], -7.0, 4, 0.04],
	"headshot": [["headshot"], -5.0, 4, 0.03],
	"kill": [["kill"], -4.0, 2, 0.0],
	"dry": [["dry"], -8.0, 2, 0.03],
	"step": [["step_1", "step_2", "step_3", "step_4", "step_5", "step_6"], -13.0, 3, 0.06],
	"land": [["land"], -9.0, 2, 0.05],
	"slide": [["slide"], -9.0, 1, 0.04],
	"vault": [["vault"], -9.0, 1, 0.04],
	"swing": [["throw"], -6.0, 2, 0.08],
	"throw": [["throw"], -5.0, 2, 0.04],
	"pin": [["pin"], -9.0, 2, 0.03],
	"equip": [["equip"], -9.0, 2, 0.04],
	"hurt": [["hurt"], -6.0, 3, 0.08],
	"reload": [[], -6.0, 3, 0.02],
	"shell": [["shell_in"], -6.0, 3, 0.04],
	"cook": [["dry"], -12.0, 2, 0.0],
}
## 쏜 뒤 손으로 넘기는 소리(펌프, 노리쇠)를 내기까지의 시간(초).
const CYCLE_DELAY := 0.24
## 이 속도(m/s)보다 빨리 떨어지다 땅에 닿으면 착지음을 낸다.
const LAND_SPEED := 4.5

var _players := {}
var _variants := {}
var _shot: AudioStreamPlayer
## 장전이나 무기가 바뀌면 늘린다. 미뤄 둔 소리는 숫자가 같을 때만 낸다.
var _sequence := 0


func _ready() -> void:
	_shot = _make(SfxSynth.gunshot(), -4.0, 6)
	for key: String in SOUNDS:
		var spec: Array = SOUNDS[key]
		var streams: Array[AudioStream] = []
		for file: String in spec[0]:
			streams.append(load(SFX + file + ".ogg") as AudioStream)
		_variants[key] = streams
		_players[key] = _make(streams[0] if not streams.is_empty() else null, spec[1], spec[2])


func play(key: String, volume_offset_db := 0.0) -> void:
	var player: AudioStreamPlayer = _players[key]
	var streams: Array = _variants[key]
	if streams.size() > 1:
		player.stream = streams.pick_random()
	if player.stream == null:
		return
	var wobble: float = SOUNDS[key][3]
	player.pitch_scale = 1.0 + randf_range(-wobble, wobble)
	player.volume_db = float(SOUNDS[key][1]) + volume_offset_db
	player.play()


## 무기가 바뀌면 발사음을 바꾸고 미뤄 둔 장전·펌프 소리를 취소한다.
func set_weapon(data: Resource) -> void:
	_sequence += 1
	var shot := data.get("shot_sound") as AudioStream
	if bool(data.get("suppressed")):
		shot = load(SFX + "suppressed.ogg") as AudioStream
	if shot != null:
		_shot.stream = shot
	_shot.pitch_scale = float(data.get("shot_pitch"))


func shot(data: Resource) -> void:
	_shot.play()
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
	player.pitch_scale = 1.0 + randf_range(-0.02, 0.02)
	player.play()


func _make(stream: AudioStream, volume_db: float, polyphony: int) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = polyphony
	add_child(player)
	return player
