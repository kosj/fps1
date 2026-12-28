extends Node
## 끊김 없이 되풀이하는 소리(배경음, 음악). 볼륨은 level_db로 바꾸고 fade_to()로 천천히 옮긴다.
## 데스크톱은 파일의 반복 기능을 쓴다. 웹은 브라우저가 반복할 때 이음매가 벌어지므로, 플레이어 두
## 개를 번갈아 틀며 겹치는 동안 하나는 줄이고 하나는 키운다.

const Mixer := preload("res://game/audio/mixer.gd")
const SILENT_DB := -60.0

var level_db := 0.0

var _players: Array[AudioStreamPlayer] = []
var _overlap := 2.0
var _length := 0.0
var _turn := 0
var _at := 0.0
var _on := false
var _fade_from := 0.0
var _fade_to := 0.0
var _fade_time := 0.0
var _fade_left := 0.0


## stream은 앞뒤가 이어지는 파일. overlap은 웹에서 두 개를 겹치는 시간(초).
func setup(stream: AudioStream, bus: StringName, overlap := 2.0) -> void:
	_overlap = overlap
	_length = stream.get_length()
	var copy := stream.duplicate() as AudioStream
	copy.set("loop", not _alternates())
	for index in (2 if _alternates() else 1):
		var player := AudioStreamPlayer.new()
		player.stream = copy
		player.bus = bus
		player.volume_db = SILENT_DB
		add_child(player)
		_players.append(player)
	set_process(false)


func start(db: float, fade := 0.0) -> void:
	if _on or not Mixer.audible() or _players.is_empty():
		return
	_on = true
	_at = 0.0
	level_db = SILENT_DB if fade > 0.0 else db
	fade_to(db, fade)
	set_process(true)
	_apply()
	Mixer.play(_players[_turn])


func stop(fade := 0.0) -> void:
	if not _on:
		return
	_on = false
	if fade <= 0.0:
		_silence()
	else:
		fade_to(SILENT_DB, fade)


func is_on() -> bool:
	return _on


## seconds 동안 db까지 옮긴다.
func fade_to(db: float, seconds: float) -> void:
	_fade_from = level_db
	_fade_to = db
	_fade_time = seconds
	_fade_left = seconds
	if seconds <= 0.0:
		level_db = db


func _process(delta: float) -> void:
	if _fade_left > 0.0:
		_fade_left = maxf(_fade_left - delta, 0.0)
		level_db = lerpf(_fade_to, _fade_from, _fade_left / _fade_time)
		if _fade_left <= 0.0 and not _on:
			_silence()
			return
	if _alternates():
		_at += delta
		if _at >= _length - _overlap:
			_at = 0.0
			_turn = 1 - _turn
			Mixer.play(_players[_turn])
	_apply()


func _silence() -> void:
	set_process(false)
	for player in _players:
		player.stop()


func _apply() -> void:
	for index in _players.size():
		var share := 1.0
		if _players.size() > 1:
			share = overlap_gain(_at, _overlap, index == _turn)
		_players[index].volume_db = level_db + linear_to_db(maxf(share, 0.0001))


## 겹치는 동안의 크기. 새로 시작한 쪽은 커지고 먼저 것은 작아지며, 합친 세기는 늘 같다.
static func overlap_gain(at: float, overlap: float, fresh: bool) -> float:
	var part := clampf(at / maxf(overlap, 0.001), 0.0, 1.0)
	return sin(part * PI * 0.5) if fresh else cos(part * PI * 0.5)


static func _alternates() -> bool:
	return OS.has_feature("web")
