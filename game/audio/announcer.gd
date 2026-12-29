extends Node
## 아나운서 음성, 판 결과 음악, 마지막 1분의 긴장감 있는 음악.
## 경기 화면(game/net/match_view.gd)이 판의 흐름을 announce()와 follow()로 넘기면, 한 번에 한
## 마디씩 급한 것부터 말한다. 말하는 동안 지금의 싸움에 맞춰 총소리와 음악을 조금 낮춘다(din.gd).

const Settings := preload("res://game/core/settings.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const Callouts := preload("res://game/audio/callouts.gd")
const Din := preload("res://game/audio/din.gd")
const MedalSound := preload("res://game/audio/medal_sound.gd")
const VOICE := "res://game/audio/voice/"
const TENSION := "res://game/audio/music/tension.ogg"
const HORN := "res://game/audio/sfx/wave_horn.ogg"
const DRAW := preload("res://game/audio/music/draw.ogg")
const STINGERS := {
	"victory": preload("res://game/audio/music/victory.ogg"),
	"defeat": preload("res://game/audio/music/defeat.ogg"),
	"draw": DRAW,
	"round_won": preload("res://game/audio/music/round_won.ogg"),
	"round_lost": preload("res://game/audio/music/round_lost.ogg"),
	"round_draw": DRAW,
}
## 판이 끝나는 음악. 이때 긴장 음악을 멈춘다.
const RESULTS := ["victory", "defeat", "draw"]
const STINGER_DB := -4.0
const HORN_DB := -9.0
## 음성 파일은 모두 -17 LUFS(모노)다. 두 귀에 나면 3 dB 커지고, 여기에 Din.voice_db(-3~-1)가 더해진다.
## 말하는 동안 버스마다 줄이는 양은 지금의 싸움에 맞춘 양(Din.duck)에 이 비율을 곱한 것이다. 말을 가리는 내 총과
## 폭발을 가장 많이 줄이고, 적의 발소리는 가장 덜 줄인다.
const DUCKS := {"Own": 1.0, "Blast": 1.0, "Weapons": 0.8, "World": 0.3, "Feel": 0.8}
## 싸움과 상관없이 줄이는 양(dB).
const STEADY := {"Ambience": 3.0, "Music": 5.0}
## 목소리의 크기가 바뀌는 빠르기(dB/초).
const VOICE_SPEED := 10.0
## 밀려 있는 말이 이만큼이면 급하지 않은 말은 버린다.
const MAX_QUEUE := 2
## 급하지 않은 말은 이만큼(초) 기다리다 버린다. 이미 지난 일을 뒤늦게 말하지 않게.
const PATIENCE := 4.0
## 메달은 바로 말하지 못하면 버린다.
const MEDAL_PATIENCE := 1.2
## 같은 말은 이만큼(초) 안에 다시 하지 않는다.
const REPEAT_GAP := 6.0
## 급한 정도(_rank): ALERTS는 3, URGENT는 2(버리지 않고 순서를 앞지른다), 적히지 않은 것은 1, MINOR는 0.
const URGENT := [
	"start", "victory", "defeat", "draw", "one_minute", "thirty_seconds", "ten_seconds", "overtime",
	"match_point", "enemy_match_point", "last_life", "wave_final", "wave_boss",
	"round_won", "round_lost", "round_draw", "infected", "last_survivor",
	"bomb_planted", "bomb_defused", "attack", "defend",
]
## 하던 말을 끊고 바로 하는 말. 늦으면 쓸모가 없으므로 이만큼(초) 안에 못 하면 버린다.
const ALERTS := ["grenade"]
const ALERT_PATIENCE := 0.6
## 자주 나오는 말은 표현이 둘이다(파일 이름 뒤에 _2). 번갈아 쓴다.
const TAKES := [
	"grenade", "zone_a_taken", "zone_b_taken", "zone_c_taken", "zone_a_lost", "zone_b_lost",
	"zone_c_lost", "hill_taken", "hill_lost", "tag_confirmed", "tag_denied", "lead_taken", "lead_lost",
	"uav_ready", "uav_friendly", "uav_enemy", "airstrike_enemy", "wave_start", "wave_cleared",
	"round_won", "round_lost", "victory", "defeat", "match_point", "enemy_match_point", "overtime",
	"one_minute", "thirty_seconds", "ten_seconds",
]
const MINOR := ["zone_taken", "zone_lost", "tag_confirmed", "tag_denied", "lead_taken", "lead_lost"]
## 긴장 음악: 이 시간(초)이 남으면 시작해서 끝날 때까지 커진다.
const TENSION_TIME := 60.0
const TENSION_FROM_DB := -20.0
const TENSION_TO_DB := -9.0

## 말마다 지금까지 한 수(TAKES를 번갈아 고른다). 한 판에 한 번 하는 말도 판마다 바뀌게 판이 끝나도 잊지 않는다.
static var _turns := {}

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
var _speaking := ""
var _ducking := false
var _clock := 0.0


func _ready() -> void:
	add_to_group(&"announcer")
	_voice = _player(Din.CALM_DB, &"Voice")
	_stinger = _player(STINGER_DB, &"Music")
	_horn = _player(HORN_DB, &"UI")


## event: "start", "victory", "defeat", "draw", "zone_taken", "zone_lost", "one_minute"이나 Callouts가
## 돌려준 이름. zone은 거점의 차례(0, 1, 2 = A, B, C). "start"는 실제로 말할 때 방식을 보고 고른다.
func announce(event: String, zone := -1) -> void:
	if event.begins_with(MedalSound.LINE):
		_announce_medal(event)
		return
	if _rank(event) < 2 and _queue.filter(_is_other).size() >= MAX_QUEUE:
		return
	if event in RESULTS:
		_stop_tension()
	if STINGERS.has(event):
		if _stinger != null and music_enabled():
			_stinger.stream = STINGERS[event]
			Mixer.play(_stinger)
	var file := event
	if zone >= 0 and zone < 3:
		file = event.replace("zone_", "zone_%s_" % "abc"[zone])
	_queue.append([event, file, _clock])


## 메달. 기다리는 메달은 하나뿐이고 더 드문 것이 남는다. 다른 말의 자리를 빼앗지 않는다.
func _announce_medal(event: String) -> void:
	for row: Array in _queue:
		if not _is_other(row) and MedalSound.rarity(row[0]) > MedalSound.rarity(event):
			return
	_queue = _queue.filter(_is_other)
	_queue.append([event, event, _clock])


static func _is_other(row: Array) -> bool:
	return not str(row[0]).begins_with(MedalSound.LINE)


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


## 지금 말하는 중인지. 그동안 우리 편은 외치지 않는다(remote_audio.gd).
func talking() -> bool:
	return _voice != null and _voice.playing


## 아직 말하지 않은 차례(테스트에서 무엇을 말하려 했는지 본다).
func pending() -> Array:
	return _queue.map(func(row: Array) -> String: return row[0])


static func music_enabled() -> bool:
	return bool(Settings.read(Settings.MUSIC, true))


func _process(delta: float) -> void:
	_clock += delta
	_make_room(delta)
	if _queue.is_empty():
		return
	var next := next_index(_queue)
	# 급한 경고는 하던 말을 끊는다. 결과나 남은 시간을 말하는 중이면 기다린다.
	var cuts: bool = _queue[next][0] in ALERTS and not _speaking in URGENT
	if _voice.playing and not cuts:
		return
	var row: Array = _queue.pop_at(next)
	if _clock - float(row[2]) > patience(row[0]):
		return
	var line := WorldSound.stream(VOICE + take(_file(row)) + ".ogg")
	_said[row[0]] = _clock
	_speaking = row[0]
	if line == null or not Mixer.audible():
		return
	_voice.stream = line
	_voice.volume_db = Din.voice_db(WorldSound.din_level())
	Mixer.play(_voice)
	_make_room(0.0)


## 말하는 동안 지금 나는 소리의 크기에 맞춰 게임 소리를 낮추고 목소리를 키운다.
func _make_room(delta: float) -> void:
	if not _voice.playing:
		if _ducking:
			_ducking = false
			for bus: String in DUCKS.keys() + STEADY.keys():
				Mixer.hold(bus, 0.0)
		return
	_ducking = true
	var loud := WorldSound.din_level()
	var amount := Din.duck(loud)
	for bus: String in DUCKS:
		Mixer.hold(bus, amount * float(DUCKS[bus]))
	for bus: String in STEADY:
		Mixer.hold(bus, STEADY[bus])
	_voice.volume_db = move_toward(_voice.volume_db, Din.voice_db(loud), VOICE_SPEED * delta)


func _exit_tree() -> void:
	if _ducking:
		for bus: String in DUCKS.keys() + STEADY.keys():
			Mixer.hold(bus, 0.0)


## 이 말을 할 때까지 기다리는 가장 긴 시간(초).
static func patience(event: String) -> float:
	if event in ALERTS:
		return ALERT_PATIENCE
	if event.begins_with(MedalSound.LINE):
		return MEDAL_PATIENCE
	return INF if event in URGENT else PATIENCE


## 표현이 둘인 말이면 번갈아 고른 파일 이름.
func take(file: String) -> String:
	if not file in TAKES:
		return file
	var turn := int(_turns.get(file, 0))
	_turns[file] = turn + 1
	return file + "_2" if turn % 2 == 1 else file


## 다음에 할 말의 차례: 급한 것 먼저, 자주 생기는 일은 맨 나중. 같으면 먼저 온 것.
static func next_index(queue: Array) -> int:
	var best := 0
	for index in queue.size():
		if _rank(queue[index][0]) > _rank(queue[best][0]):
			best = index
	return best


static func _rank(event: String) -> int:
	if event in ALERTS:
		return 3
	if event in URGENT:
		return 2
	return 0 if event in MINOR else 1


func _file(row: Array) -> String:
	if row[0] != "start":
		return row[1]
	return "start_" + (_mode if not _mode.is_empty() else ("dom" if domination else "tdm"))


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
