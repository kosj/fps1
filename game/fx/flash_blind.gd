extends ColorRect
## 섬광탄에 눈이 먼 화면: 하얗게 덮였다가 천천히 걷히고, 그동안 소리가 먹먹해지며 귀가 울린다.
## HUD 위에 하나만 만들어 두고 apply()로 다시 쓴다.

const Options := preload("res://game/core/options.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const SfxSynth := preload("res://game/audio/sfx_synth.gd")
const Grenades := preload("res://game/combat/grenades.gd")
## 완전히 하얀 상태로 있는 시간의 비율. 그 뒤로 걷힌다.
const HOLD := 0.35
## 먹먹할 때는 게임 세계의 소리만 이 아래로 깎인다. 귀울림과 아나운서는 그대로 들린다.
const MUFFLED_HZ := 900.0
const RING_DB := -8.0
## 작은 스피커·밤 모드(mixer.gd)에서는 귀울림을 이만큼 더 줄인다.
const SMALL_RING_DB := -8.0

var _left := 0.0
var _total := 1.0
var _strength := 0.0
var _ring: AudioStreamPlayer


## hud(CanvasLayer) 위의 눈부심을 찾아(없으면 만들어) amount(0~1)만큼 눈을 멀게 한다.
static func apply(hud: Node, amount: float) -> void:
	if hud == null or amount <= 0.0:
		return
	var blind := hud.get_node_or_null("FlashBlind")
	if blind == null:
		blind = new()
		blind.name = "FlashBlind"
		hud.add_child(blind)
	blind.call("start", amount)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(1.0, 1.0, 0.97, 0.0)
	_ring = AudioStreamPlayer.new()
	_ring.stream = SfxSynth.ringing(Grenades.FLASH_TIME)
	_ring.bus = &"Effects"
	add_child(_ring)


func start(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	# 이미 눈이 먼 상태면 더 센 쪽을 따른다.
	if amount * Grenades.FLASH_TIME < _left:
		return
	_strength = amount
	color = Color(Options.flash_color(), color.a)
	_total = 0.5 + Grenades.FLASH_TIME * amount
	_left = _total
	_ring.volume_db = linear_to_db(0.25 + 0.75 * amount) + RING_DB
	if Mixer.small_speakers():
		_ring.volume_db += SMALL_RING_DB
	Mixer.play(_ring)
	Mixer.muffle(MUFFLED_HZ)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(_left - delta, 0.0)
	var progress := 1.0 - _left / _total
	var cover := 1.0 if progress < HOLD else 1.0 - (progress - HOLD) / (1.0 - HOLD)
	color.a = clampf(cover * (0.55 + 0.45 * _strength), 0.0, 1.0)
	var hz := lerpf(MUFFLED_HZ, Mixer.CLEAR_HZ, pow(1.0 - cover, 2.0))
	Mixer.muffle(Mixer.CLEAR_HZ if _left <= 0.0 else hz)


func _exit_tree() -> void:
	if _left > 0.0:
		Mixer.muffle(Mixer.CLEAR_HZ)
