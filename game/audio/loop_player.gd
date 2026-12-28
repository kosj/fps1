extends Node
## 끊김 없이 되풀이하는 소리(배경음, 음악). 볼륨은 level_db로 바꾸고 fade_to()로 천천히 옮긴다.
## 데스크톱은 파일의 반복 기능을 쓴다. 웹은 브라우저가 반복할 때 이음매가 벌어지므로, 플레이어 두
## 개를 번갈아 틀며 겹치는 동안 하나는 줄이고 하나는 키운다.
##
## 시간은 delta를 더하지 않고 실제 시계로 잰다. 브라우저의 소리는 게임이 멈칫하거나 탭이 가려져도 계속
## 흐르는데, delta는 긴 프레임을 잘라 내므로 그만큼 늦어져 소리가 끝난 뒤에도 다음 것을 틀지 않는다.

const Mixer := preload("res://game/audio/mixer.gd")
const SILENT_DB := -60.0

var level_db := 0.0

## AudioStreamPlayer 또는 AudioStreamPlayer3D.
var _players: Array[Node] = []
var _overlap := 2.0
var _length := 0.0
var _turn := 0
## 지금 도는 것을 튼 때와 음량을 옮기기 시작한 때(Time.get_ticks_msec).
var _began := 0
var _fade_began := 0
## 처음 튼 것은 앞에 겹칠 소리가 없으므로 바로 제 크기로 난다.
var _first := true
var _on := false
var _fade_from := 0.0
var _fade_to := 0.0
var _fade_time := 0.0


## stream은 앞뒤가 이어지는 파일. overlap은 웹에서 두 개를 겹치는 시간(초). shape를 주면 자리에서 나는
## 소리가 된다: unit, max, cap(sound_table.gd의 범위와 같다)과 panning. 자리는 place()로 정한다.
## 아직 받지 못해 없는 소리면(웹) 조용한 채로 있는다.
func setup(stream: AudioStream, bus: StringName, overlap := 2.0, shape := {}) -> void:
	if stream == null:
		return
	_overlap = overlap
	_length = stream.get_length()
	var copy := stream.duplicate() as AudioStream
	copy.set("loop", not _alternates())
	for index in (2 if _alternates() else 1):
		var player := _make(shape)
		player.stream = copy
		player.bus = bus
		player.volume_db = SILENT_DB
		add_child(player)
		_players.append(player)
	set_process(false)


func place(point: Vector3) -> void:
	for player: AudioStreamPlayer3D in _players:
		player.global_position = point


func start(db: float, fade := 0.0) -> void:
	if _on or not Mixer.audible() or _players.is_empty():
		return
	_on = true
	_first = true
	_began = Time.get_ticks_msec()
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
	_fade_began = Time.get_ticks_msec()
	if seconds <= 0.0:
		level_db = db


func _process(_delta: float) -> void:
	if _fade_time > 0.0:
		var part := minf(_since(_fade_began) / _fade_time, 1.0)
		level_db = lerpf(_fade_from, _fade_to, part)
		if part >= 1.0:
			_fade_time = 0.0
			if not _on:
				_silence()
				return
	if _alternates() and _since(_began) >= _length - _overlap:
		_began = Time.get_ticks_msec()
		_first = false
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
		if _players.size() > 1 and not _first:
			share = overlap_gain(_since(_began), _overlap, index == _turn)
		_players[index].volume_db = level_db + linear_to_db(maxf(share, 0.0001))


static func _make(shape: Dictionary) -> Node:
	if shape.is_empty():
		return AudioStreamPlayer.new()
	var player := AudioStreamPlayer3D.new()
	player.unit_size = shape["unit"]
	player.max_distance = shape["max"]
	player.max_db = shape["cap"]
	player.panning_strength = shape["panning"]
	return player


static func _since(ticks: int) -> float:
	return (Time.get_ticks_msec() - ticks) * 0.001


## 겹치는 동안의 크기. 새로 시작한 쪽은 커지고 먼저 것은 작아지며, 합친 세기는 늘 같다.
static func overlap_gain(at: float, overlap: float, fresh: bool) -> float:
	var part := clampf(at / maxf(overlap, 0.001), 0.0, 1.0)
	return sin(part * PI * 0.5) if fresh else cos(part * PI * 0.5)


static func _alternates() -> bool:
	return OS.has_feature("web")
