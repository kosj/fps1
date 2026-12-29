extends RefCounted
## 소리 버스와 음량을 한곳에서 다룬다. 설정 화면은 값을 저장하고 apply()만 부르면 된다.
## 모든 소리는 play()로 튼다. 화면 없이 도는 서버와 봇 경기(headless)에서는 아무것도 틀지 않는다.
##
## 버스는 위에서 아래로만 이어진다:
##   Master ← Effects ← Field ← Own, Blast, Weapons, World, Ambience
##                    ← Feel, UI
##          ← Voice, Music
## Field는 게임 세계의 소리다: Own은 내 총, Blast는 폭발, Weapons는 남의 총과 탄착음, World는 발소리와 몸의 소리.
## 섬광탄에 맞으면 이 버스만 먹먹해진다. Feel은 내 몸의 소리다: 맞힘, 킬,
## 다침, 심장, 장비(player_audio.gd).
##
## 웹에서는 소리를 브라우저가 직접 틀어(샘플 방식) 버스 효과가 듣지 않는다. 그래서 먹먹함과
## 넘침 막기를 브라우저의 필터로 따로 건다(_web_setup).

const Settings := preload("res://game/core/settings.gd")

## [이름, 보낼 버스, 기본 음량(dB)]. 순서가 버스 번호다(보낼 버스가 늘 앞에 있어야 한다).
## Field의 -3은 여유분이다: 총 셋과 폭발 둘이 겹쳐도 넘침 막기에 기대지 않는다(tools/audio/capture.gd의 fight).
const BUSES := [
	["Master", "", 0.0], ["Effects", "Master", 0.0], ["Field", "Effects", -3.0],
	["Own", "Field", 0.0], ["Blast", "Field", 0.0], ["Weapons", "Field", 0.0],
	["World", "Field", 0.0], ["Ambience", "Field", 0.0],
	["Feel", "Effects", 0.0], ["UI", "Effects", 0.0],
	["Voice", "Master", 0.0], ["Music", "Master", 0.0],
]
## 설정 키(0~1) → 그 값이 정하는 버스.
const SLIDERS := {
	"audio/master": "Master", "audio/effects": "Effects",
	"audio/voice": "Voice", "audio/music": "Music",
}
const SILENT_DB := -80.0
const CLEAR_HZ := 20000.0
## 이보다 큰 소리는 누른다(폭발 여러 개가 겹칠 때만 닿는다).
const CEILING_DB := -1.0
## 말이나 큰 소리에 자리를 내줄 때 줄어들고 돌아오는 빠르기(dB/초).
const DUCK_DOWN := 80.0
const DUCK_UP := 12.0
## 작은 스피커(휴대폰, 노트북)나 밤에 작게 들을 때: 큰 소리와 작은 소리의 차이를 줄인다. 발소리를 올리고 총과
## 폭발을 내린 뒤, 줄어든 만큼 Effects에서 모두 다시 키운다. 가장 시끄러운 싸움이 -18 LUFS가 되게 맞췄다(소니
## ASWG-R001이 휴대 기기에 권하는 크기). Master가 아니라 Effects에서 키워야 넘침 막기(Master의 리미터, 웹의
## 압축기)를 지난다. 휴대폰에서는 처음부터 켜져 있다.
const SMALL_KEY := "audio/small_speakers"
const SMALL := {"Effects": 2.0, "World": 5.0, "Own": -2.0, "Blast": -3.0, "Weapons": -2.0,
	"Ambience": -4.0}

const SAMPLE_WAIT := 0.25

## 화면이 없어도 소리를 튼다. 실제 재생을 재는 테스트와 녹음 도구만 켠다.
static var force := false

static var _ready_buses := false
## 버스 이름 → [줄일 양(dB), 남은 시간(초), 지금 줄인 양(dB)].
static var _ducks := {}
## 버스 이름 → 누가 풀 때까지 붙잡고 줄이는 양(dB). hold()가 매 프레임 바꾼다.
static var _held := {}
static var _small := false
## 방금 바꾼 음량의 설정 키와, 그 소리를 들려주기까지 남은 시간(초).
static var _sample := ""
static var _sample_left := 0.0
static var _filter: AudioEffectLowPassFilter


## 소리를 틀 수 있는지. 서버와 화면 없는 봇 경기는 아무도 듣지 않으므로 틀지 않는다.
static func audible() -> bool:
	return force or DisplayServer.get_name() != "headless"


## AudioStreamPlayer, 2D, 3D 어느 것이든 튼다. 틀었으면 true.
static func play(player: Node, from := 0.0) -> bool:
	if player == null or not audible() or not player.is_inside_tree():
		return false
	player.call("play", from)
	return true


## 버스를 만들고(처음 한 번) 저장된 음량을 옮긴다. 설정이 바뀔 때마다 불러도 된다.
static func apply() -> void:
	_build()
	_small = small_speakers()
	# 음량 조절이 없는 버스에도 기본 음량(Field의 여유분)이 있다.
	for row: Array in BUSES:
		_refresh(row[0])


## 저장된 음량(0~1). 예전 음악 설정은 켜고 끄는 값이었다: 참은 1, 거짓은 0.
static func volume(key: String) -> float:
	return clampf(float(Settings.read(key, 1.0)), 0.0, 1.0)


## 음량을 저장하고 바로 옮긴다.
static func set_volume(key: String, value: float) -> void:
	Settings.write(key, clampf(value, 0.0, 1.0))
	apply()
	_sample = key
	_sample_left = SAMPLE_WAIT


## 음량을 바꾸고 손을 멈춘 지 SAMPLE_WAIT초가 되면 한 번 그 설정 키를, 아니면 빈 글을 돌려준다.
## 자동 로드 UiSound가 바뀐 크기를 들려주는 데 쓴다.
static func sample_due(delta: float) -> String:
	if _sample_left <= 0.0:
		return ""
	_sample_left -= delta
	return _sample if _sample_left <= 0.0 else ""


## 작은 스피커 모드인지. 고른 적이 없으면 휴대폰에서만 켠다.
static func small_speakers() -> bool:
	return bool(Settings.read(SMALL_KEY, Settings.is_mobile()))


static func set_small_speakers(on: bool) -> void:
	Settings.write(SMALL_KEY, on)
	apply()


## 0~1을 dB로. 귀는 비율로 듣기 때문에 제곱해서, 가운데가 절반쯤 크기로 들리게 한다.
static func slider_db(value: float) -> float:
	return SILENT_DB if value <= 0.0 else maxf(linear_to_db(value * value), SILENT_DB)


## bus를 seconds 동안 amount dB만큼 줄인다(아나운서가 말하는 동안 총소리를 낮추는 식).
static func duck(bus: String, amount: float, seconds: float) -> void:
	var now: Array = _ducks.get(bus, [0.0, 0.0, 0.0])
	_ducks[bus] = [maxf(amount, now[0] if now[1] > 0.0 else 0.0), maxf(seconds, now[1]), now[2]]


## bus를 다시 부를 때까지 amount dB만큼 줄인 채 둔다. 0이면 푼다. 아나운서가 싸움의 크기를 따라 바꾼다.
static func hold(bus: String, amount: float) -> void:
	_held[bus] = amount
	if amount > 0.0 and not _ducks.has(bus):
		_ducks[bus] = [0.0, 0.0, 0.0]


## 매 프레임 줄인 음량을 움직인다(자동 로드 UiSound가 부른다).
static func tick(delta: float) -> void:
	for bus: String in _ducks.keys():
		var state: Array = _ducks[bus]
		state[1] = maxf(state[1] - delta, 0.0)
		var goal: float = maxf(state[0] if state[1] > 0.0 else 0.0, _held.get(bus, 0.0))
		state[2] = move_toward(state[2], goal, (DUCK_DOWN if goal > state[2] else DUCK_UP) * delta)
		_refresh(bus)
		if state[1] <= 0.0 and state[2] <= 0.0 and goal <= 0.0:
			_ducks.erase(bus)


## 게임 세계의 소리를 hz 아래만 들리게 한다. CLEAR_HZ 이상이면 되돌린다.
static func muffle(hz: float) -> void:
	_build()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.fps1Audio && window.fps1Audio.muffle(%f)" % hz, true)
		return
	var bus := AudioServer.get_bus_index("Field")
	if _filter == null:
		_filter = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(bus, _filter)
	_filter.cutoff_hz = hz
	AudioServer.set_bus_effect_enabled(bus, 0, hz < CLEAR_HZ)


static func _refresh(bus: String) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index < 0:
		return
	var level := 0.0
	for row: Array in BUSES:
		if row[0] == bus:
			level = row[2]
	for key: String in SLIDERS:
		if SLIDERS[key] == bus:
			level += slider_db(volume(key))
	if _small:
		level += float(SMALL.get(bus, 0.0))
	if _ducks.has(bus):
		level -= float(_ducks[bus][2])
	AudioServer.set_bus_volume_db(index, maxf(level, SILENT_DB))


static func _build() -> void:
	if _ready_buses and AudioServer.bus_count >= BUSES.size():
		return
	_ready_buses = true
	# add_bus()는 웹에서 새 버스를 Master 앞에 끼워 넣는다. 개수를 정하면 뒤에 차례로 생긴다.
	AudioServer.bus_count = BUSES.size()
	for index in range(1, BUSES.size()):
		AudioServer.set_bus_name(index, BUSES[index][0])
	if OS.has_feature("web"):
		_web_setup()
	for index in range(1, BUSES.size()):
		AudioServer.set_bus_send(index, BUSES[index][1])
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.fps1Audio && window.fps1Audio.done()", true)
		return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING_DB
	AudioServer.add_bus_effect(0, limiter)


## 웹: 버스끼리 이을 때(set_bus_send) 그 사이에 브라우저의 필터를 끼운다. Field → Effects에는
## 저역 통과, Master로 가는 길에는 넘침을 누르는 압축기. 잇는 일이 끝나면 done()이 그만두게 한다.
## 맵에서 나는 소리의 첫머리가 잘리지 않게도 한다.
static func _web_setup() -> void:
	JavaScriptBridge.eval("""(function () {
	if (window.fps1Audio) { return; }
	var join = AudioNode.prototype.connect, order = %s, step = 0, low = null, squash = null;
	AudioNode.prototype.connect = function (to) {
		var via = order[step++];
		if (!(to instanceof AudioNode) || !via) { return join.apply(this, arguments); }
		var ctx = this.context;
		if (via === 'low') {
			low = ctx.createBiquadFilter();
			low.type = 'lowpass'; low.frequency.value = %f; low.Q.value = 0.5;
			join.call(this, low); return join.call(low, to);
		}
		if (!squash) {
			squash = ctx.createDynamicsCompressor();
			squash.threshold.value = -8; squash.knee.value = 6; squash.ratio.value = 20;
			squash.attack.value = 0.002; squash.release.value = 0.12;
			var back = ctx.createGain(); back.gain.value = %f;
			join.call(squash, back); join.call(back, to);
		}
		return join.call(this, squash);
	};
	// 엔진은 맵의 소리(3D)를 음량 0으로 시작하고 다음 화면에서야 음량을 넣는다. 그대로 두면 첫 16~70 ms가,
	// 곧 총소리의 첫머리가 잘린다. 음량이 들어올 때까지 시작을 미룬다.
	var start = AudioBufferSourceNode.prototype.start, stop = AudioBufferSourceNode.prototype.stop;
	var watch = function (to) {
		var list = this instanceof ChannelSplitterNode && to instanceof GainNode ? 'gains'
			: this instanceof AudioBufferSourceNode && to instanceof ChannelSplitterNode ? 'splits' : '';
		if (list) { (this[list] = this[list] || []).push(to); }
		return join.apply(this, arguments);
	};
	var mute = function (source) {
		return !!source.splits && source.splits.every(function (split) {
			return !!split.gains && split.gains.every(function (node) { return node.gain.value === 0; });
		});
	};
	AudioBufferSourceNode.prototype.start = function () {
		var self = this, args = arguments, tries = 6;
		if (!mute(self)) { return start.apply(self, args); }
		self.held = true;
		var look = function () {
			if (!self.held) { return; }
			if (mute(self) && --tries > 0) { requestAnimationFrame(look); return; }
			self.held = false;
			start.apply(self, args);
		};
		requestAnimationFrame(look);
	};
	AudioBufferSourceNode.prototype.stop = function () {
		if (this.held) { this.held = false; return; }
		return stop.apply(this, arguments);
	};
	window.fps1Audio = {
		done: function () { AudioNode.prototype.connect = watch; },
		muffle: function (hz) {
			if (low) { low.frequency.setTargetAtTime(Math.min(hz, 20000), low.context.currentTime, 0.02); }
		}
	};
})()""" % [JSON.stringify(_web_route()), CLEAR_HZ, db_to_linear(-3.4)], true)


## 버스를 잇는 차례대로, 그 사이에 끼울 것: "low"(저역 통과), "squash"(압축기), ""(없음).
static func _web_route() -> Array:
	var route: Array = []
	for index in range(1, BUSES.size()):
		if BUSES[index][0] == "Field":
			route.append("low")
		else:
			route.append("squash" if BUSES[index][1] == "Master" else "")
	return route
