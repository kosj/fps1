extends Node
## 아나운서 음성, 판 결과 음악, 마지막 1분의 긴장감 있는 음악.
## 경기 화면(game/net/match_view.gd)이 판의 흐름을 announce()와 follow()로 넘기면, 한 번에 한
## 마디씩 급한 것부터 말한다. 말하는 동안 총소리와 음악을 조금 낮춘다.

const Settings := preload("res://game/core/settings.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const Callouts := preload("res://game/audio/callouts.gd")
const VOICE := "res://game/audio/voice/"
const TENSION := "res://game/audio/music/tension.ogg"
const HORN := "res://game/audio/sfx/wave_horn.ogg"
const STINGERS := {
	"victory": preload("res://game/audio/music/victory.ogg"),
	"defeat": preload("res://game/audio/music/defeat.ogg"),
}
## 음성 파일은 모두 -17 LUFS(모노)다. 두 귀에 나면 3 dB 커지므로 듣는 자리에서 -21 LUFS가 된다.
const VOICE_DB := -7.0
const STINGER_DB := -4.0
const HORN_DB := -9.0
## 말하는 동안 게임 소리와 음악을 줄이는 양(dB).
const DUCK_DB := 5.0
const MUSIC_DUCK_DB := 6.0
## 밀려 있는 말이 이만큼이면 급하지 않은 말은 버린다.
const MAX_QUEUE := 2
## 급하지 않은 말은 이만큼(초) 기다리다 버린다. 이미 지난 일을 뒤늦게 말하지 않게.
const PATIENCE := 4.0
## 같은 말은 이만큼(초) 안에 다시 하지 않는다.
const REPEAT_GAP := 6.0
## 급한 정도. 2는 버리지 않고 말하고 있던 순서도 앞지른다. 적히지 않은 것은 1, 0은 자주 생기는 일.
const URGENT := [
	"start", "victory", "defeat", "draw", "one_minute", "thirty_seconds", "ten_seconds", "overtime",
	"match_point", "enemy_match_point", "last_life", "wave_final", "wave_boss",
	"round_won", "round_lost", "infected", "last_survivor",
]
const MINOR := ["zone_taken", "zone_lost", "tag_confirmed", "tag_denied", "lead_taken", "lead_lost"]
## 긴장 음악: 이 시간(초)이 남으면 시작해서 끝날 때까지 커진다.
const TENSION_TIME := 60.0
const TENSION_FROM_DB := -20.0
const TENSION_TO_DB := -9.0

## 점령전이면 시작할 때 "거점을 확보하라"고 말한다. 경기 화면이 거점을 보면 켠다.
var domination := false

var _voice: AudioStreamPlayer
var _stinger: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _tension: LoopPlayer
var _callouts := Callouts.new()
var _mode := ""
## 할 말: [일, 파일 이름, 넣은 시각].
var _queue: Array = []
var _said := {}
var _clock := 0.0


func _ready() -> void:
	_voice = _player(VOICE_DB, &"Voice")
	_stinger = _player(STINGER_DB, &"Music")
	_horn = _player(HORN_DB, &"UI")


## event: "start", "victory", "defeat", "draw", "zone_taken", "zone_lost", "one_minute"이나 Callouts가
## 돌려준 이름. zone은 거점의 차례(0, 1, 2 = A, B, C). "start"는 실제로 말할 때 방식을 보고 고른다.
func announce(event: String, zone := -1) -> void:
	if _queue.size() >= MAX_QUEUE and not event in URGENT:
		return
	if STINGERS.has(event):
		_stop_tension()
		if _stinger != null and music_enabled():
			_stinger.stream = STINGERS[event]
			Mixer.play(_stinger)
	var file := event
	if zone >= 0 and zone < 3:
		file = event.replace("zone_", "zone_%s_" % "abc"[zone])
	_queue.append([event, file, _clock])


## 화면이 받은 상태(match_status.gd)를 그대로 넘겨받는다.
func present(status: Array, extra: Dictionary, mode: String) -> void:
	follow(Callouts.gather(status, extra, mode))


## 판의 상태를 받는다(Callouts.follow의 now). 새로 생긴 일을 말하고 긴장 음악을 다룬다.
func follow(now: Dictionary) -> void:
	_mode = now["mode"]
	for event: String in _callouts.follow(now):
		if event.begins_with("wave_") and event != "wave_cleared" and _horn != null:
			_horn.stream = WorldSound.stream(HORN)
			Mixer.play(_horn)
		if _clock - float(_said.get(event, -REPEAT_GAP)) >= REPEAT_GAP:
			announce(event)
	_follow_tension(now)


## 아직 말하지 않은 차례(테스트에서 무엇을 말하려 했는지 본다).
func pending() -> Array:
	return _queue.map(func(row: Array) -> String: return row[0])


static func music_enabled() -> bool:
	return bool(Settings.read(Settings.MUSIC, true))


func _process(delta: float) -> void:
	_clock += delta
	if _voice.playing or _queue.is_empty():
		return
	var row: Array = _queue.pop_at(next_index(_queue))
	if _clock - float(row[2]) > PATIENCE and not row[0] in URGENT:
		return
	var line := WorldSound.stream(VOICE + _file(row) + ".ogg")
	_said[row[0]] = _clock
	if line == null or not Mixer.audible():
		return
	_voice.stream = line
	Mixer.play(_voice)
	Mixer.duck("Field", DUCK_DB, line.get_length())
	Mixer.duck("Music", MUSIC_DUCK_DB, line.get_length())


## 다음에 할 말의 차례: 급한 것 먼저, 자주 생기는 일은 맨 나중. 같으면 먼저 온 것.
static func next_index(queue: Array) -> int:
	var best := 0
	for index in queue.size():
		if _rank(queue[index][0]) > _rank(queue[best][0]):
			best = index
	return best


static func _rank(event: String) -> int:
	if event in URGENT:
		return 2
	return 0 if event in MINOR else 1


func _file(row: Array) -> String:
	if row[0] != "start":
		return row[1]
	var mode := _mode if not _mode.is_empty() else ("dom" if domination else "tdm")
	return "start_" + mode


func _player(db: float, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.volume_db = db
	player.bus = bus
	add_child(player)
	return player


## 남은 시간이 60초 아래면 긴장 음악을 틀고, 끝이 가까울수록 키운다. 생존은 시간으로 끝나지 않는다.
func _follow_tension(now: Dictionary) -> void:
	var left := float(now["time"])
	var wanted: bool = left <= TENSION_TIME and not now["over"] and now["mode"] != "surv"
	if not wanted or not music_enabled():
		_stop_tension()
		return
	if _tension == null:
		_tension = LoopPlayer.new()
		add_child(_tension)
		_tension.setup(WorldSound.stream(TENSION), &"Music", 0.05)
	_tension.start(TENSION_FROM_DB, 2.0)
	_tension.fade_to(tension_db(left), 0.5)


static func tension_db(left: float) -> float:
	return lerpf(TENSION_TO_DB, TENSION_FROM_DB, clampf(left / TENSION_TIME, 0.0, 1.0))


func _stop_tension() -> void:
	if _tension != null:
		_tension.stop(0.4)
