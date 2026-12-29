extends RefCounted
## 재장전 소리를 낼 순간. 화면의 손과 부품이 움직이는 값(game/weapons/reload_track.gd)을 그대로 읽어
## 탄창이 빠지고, 꽂히고, 노리쇠가 당겨지고, 덮개가 닫히는 때를 찾는다. 동작의 시각을 여기에 옮겨 적지
## 않으므로 동작이 바뀌면 소리도 따라 바뀐다. 순수 계산이라 단위 테스트한다(tests/test_reload_sounds.gd).
##
## 쓰는 쪽(player_audio.gd, remote_audio.gd)은 begin()으로 줄을 세우고 매 프레임 advance()가 돌려주는
## 소리를 튼다. 파일 안에서 중요한 순간이 늦게 오는 소리는 그만큼 먼저 돌려준다.

const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const Table := preload("res://game/audio/sound_table.gd")
## 동작을 훑는 간격(초).
const STEP := 0.01
## 탄창이 꽂히는 순간의 울림을 이 시간(초) 안에서 찾는다.
const NEAR := 0.2

static var _found := {}

var _left: Array = []
var _clock := 0.0


## 재장전을 시작한다. total은 이번 재장전의 길이(초), empty는 다 비운 채 시작했는지.
func begin(data: Resource, total: float, empty: bool) -> void:
	_clock = 0.0
	_left.clear()
	for row: Array in find(data, total, empty):
		var sound := pick(data, row[0])
		if not sound.is_empty():
			_left.append([maxf(row[1] - sound[1], 0.0), row[0], sound[0]])
	_left.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## 이번 프레임에 틀 소리들 [순간의 이름, 파일 경로나 AudioStream].
func advance(delta: float) -> Array:
	var due: Array = []
	if _left.is_empty():
		return due
	# 화면이 바뀌는 간격의 절반만큼 앞을 본다. 소리가 늘 한 프레임 늦지 않게 한다.
	while not _left.is_empty() and float(_left[0][0]) <= _clock + delta * 0.5:
		var row: Array = _left.pop_front()
		due.append([row[1], row[2]])
	_clock += delta
	return due


func stop() -> void:
	_left.clear()


## 순간에 맞는 소리 [파일 경로나 AudioStream, 파일 안에서 그 순간이 오는 때]. 없으면 빈 줄.
## 표(sound_table.gd의 GEAR)에 없는 총은 무기 데이터의 장전 소리를 쓴다.
static func pick(data: Resource, cue: String) -> Array:
	if Table.HANDS.has(cue):
		var hand: Array = Table.HANDS[cue]
		return [Table.path(hand[0], hand[2], randi() % int(hand[2])), hand[1]]
	var gear: Dictionary = Table.GEAR.get(Table.gun(data), {})
	if gear.has(cue):
		return [Table.path(gear[cue][0], 1, 0), gear[cue][1]]
	var spare: Resource = null
	if gear.is_empty() and cue in ["out", "in"]:
		spare = data.get("reload_start_sound" if cue == "out" else "reload_end_sound")
	return [] if spare == null else [spare, 0.0]


## 동작에서 찾은 순간들 [이름, 시각(초)], 이른 차례로.
static func find(data: Resource, total: float, empty: bool) -> Array:
	var full := float(data.get("reload_time"))
	var shell := float(data.get("shell_time"))
	var style := str(data.get("reload_style"))
	var key := "%s %.3f %.3f %.3f %s" % [style, full, shell, total, empty]
	if not _found.has(key):
		_found[key] = _shells(total, full * 0.5, shell, empty) if shell > 0.0 \
			else _magazine(style, full, total, empty)
	return _found[key]


static func _magazine(style: String, full: float, total: float, empty: bool) -> Array:
	var track := ReloadTrack.new()
	var parts := {"drop": [], "bump": [], "cover": [], "lid": [], "pull": []}
	for step in int(total / STEP) + 1:
		track.sample(style, step * STEP, full, total, empty)
		for name: String in parts:
			parts[name].append(track.get(name))
	var out := _cross(parts["drop"], 0.03, 0, true)
	var gone := _cross(parts["drop"], ReloadTrack.OFF_SCREEN, out, true)
	var home := _cross(parts["drop"], 0.002, gone, false)
	var seat := _peak(parts["bump"], home)
	var cues: Array = []
	# 리볼버의 탄피는 실린더를 젖히는 소리 안에서 떨어진다.
	if style != "revolver":
		_add(cues, "out", out)
	_add(cues, "pouch", gone)
	_add(cues, "in", seat)
	# 경기관총: 덮개를 열고, 탄띠를 얹고, 덮개를 닫는다.
	_add(cues, "open", _cross(parts["cover"], 0.03, 0, true))
	_add(cues, "belt", _cross(parts["lid"], 0.9, home, true) if parts["cover"].max() > 0.5 else -1)
	_add(cues, "close", _peak(parts["bump"], _cross(parts["cover"], 0.02, home, false)))
	# 노리쇠: 볼트액션은 장전하기 전에 끝까지 열고 뒤에 닫는다. 나머지는 끝에 당겼다 놓는다.
	if style == "bolt":
		_add(cues, "open", _cross(parts["pull"], 0.95, 0, true))
		_add(cues, "close", _cross(parts["pull"], 0.95, home, false))
	else:
		_add(cues, "rack", _cross(parts["pull"], 0.05, home, true))
		_add(cues, "slam", _cross(parts["pull"], 0.05, home, false))
	cues.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return cues


## 한 발씩 넣는 총. 탄은 step이 끝나는 순간 들어간다. 마지막에 펌프를 당기는 동작이 있으면 그 소리를,
## 없으면 손이 덮개로 돌아가는 소리를 낸다.
static func _shells(total: float, lead: float, step: float, empty: bool) -> Array:
	var cues: Array = []
	for index in roundi((total - lead * 2.0) / step):
		cues.append(["shell", lead + step * (index + 1)])
	var track := ReloadTrack.new()
	var last := total - lead
	var at := last
	while at < total:
		track.sample_shells(at, total, lead, step, empty)
		if track.pull > 0.05:
			cues.append(["pump", at])
			return cues
		at += STEP
	cues.append(["grip", last + lead * 0.6])
	return cues


static func _add(cues: Array, cue: String, step: int) -> void:
	if step >= 0:
		cues.append([cue, step * STEP])


## values가 from 뒤에서 level을 처음 넘는(up) 또는 그 아래로 내려오는 차례. 없으면 -1.
static func _cross(values: Array, level: float, from: int, up: bool) -> int:
	if from < 0:
		return -1
	for index in range(maxi(from, 1), values.size()):
		var was: bool = values[index - 1] > level
		var now: bool = values[index] > level
		if was != now and now == up:
			return index
	return -1


## around 가까이에서 울림이 가장 큰 차례. 울림이 없으면 around.
static func _peak(values: Array, around: int) -> int:
	if around < 0:
		return -1
	var reach := int(NEAR / STEP)
	var best := around
	for index in range(maxi(around - reach, 0), mini(around + reach, values.size())):
		if values[index] > values[best] + 0.001:
			best = index
	return best if values[best] > 0.5 else around
