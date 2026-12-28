extends Node
## 메뉴 소리(자동 로드). 장면에 들어오는 모든 버튼(BaseButton)에 누르는 소리와, 마우스나 게임패드로
## 고를 때의 작은 소리를 붙인다. 화면마다 따로 붙이지 않아도 새로 만든 버튼까지 같은 소리가 난다.
## 소리를 바꾸려면 버튼의 sound 메타에 SOUNDS의 이름을, 빼려면 silent 메타를 true로 둔다.
## 게임이 켜져 있는 내내 있으므로 소리 버스를 만들고(Mixer.apply) 매 프레임 움직이는 일도 맡는다.

const Mixer := preload("res://game/audio/mixer.gd")
const SFX := "res://game/audio/sfx/"
## 이름 → [파일, 음량(dB)]. 자동 로드는 처음 가져오기(import) 때 소리 파일보다 먼저 컴파일되므로
## preload하지 않고 시작할 때 읽는다.
const SOUNDS := {
	"click": ["ui_click", -8.0], "back": ["ui_back", -9.0],
	"denied": ["ui_denied", -12.0], "hover": ["ui_hover", -13.0],
}
## 이 글자가 적힌 버튼은 뒤로 가는 버튼으로 본다.
const BACK_WORDS := ["back", "cancel", "close", "leave", "quit"]

## 음량 설정의 키 → 그 크기로 들려줄 [파일, 음량(dB), 버스]. 경기에서 나는 크기와 같다.
const SAMPLES := {
	"audio/effects": [SFX + "shot_rifle.ogg", -8.6, &"Own"],
	"audio/voice": ["res://game/audio/voice/get_ready.ogg", -3.0, &"Voice"],
}

var _players := {}
var _sampler: AudioStreamPlayer
## 터치로 누른 뒤에는 고르는 소리를 내지 않는다.
var _touched := false


func _ready() -> void:
	Mixer.apply()
	for sound: String in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = load(SFX + SOUNDS[sound][0] + ".ogg") as AudioStream
		player.volume_db = SOUNDS[sound][1]
		player.max_polyphony = 2
		player.bus = &"UI"
		add_child(player)
		_players[sound] = player
	get_tree().node_added.connect(_on_node_added)


func _process(delta: float) -> void:
	Mixer.tick(delta)
	var changed := Mixer.sample_due(delta)
	if SAMPLES.has(changed):
		_play_sample(changed)


## 음량을 바꾼 뒤 그 크기로 한 번 들려준다. 음악과 전체 음량은 들리는 음악으로 안다.
func _play_sample(key: String) -> void:
	var row: Array = SAMPLES[key]
	# 웹에서 음성을 아직 받지 못했으면(asset_pack.gd) 넘어간다.
	if not ResourceLoader.exists(row[0]):
		return
	if _sampler == null:
		_sampler = AudioStreamPlayer.new()
		add_child(_sampler)
	_sampler.stream = load(row[0]) as AudioStream
	_sampler.volume_db = row[1]
	_sampler.bus = row[2]
	Mixer.play(_sampler)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touched = true
	elif event is InputEventKey or event is InputEventJoypadButton:
		_touched = false


func click() -> void:
	play("click")


## SOUNDS의 소리를 낸다.
func play(sound: String) -> void:
	var player: AudioStreamPlayer = _players[sound]
	player.pitch_scale = randf_range(0.97, 1.03)
	Mixer.play(player)


## 버튼을 눌렀을 때 낼 소리의 이름.
static func sound_for(button: BaseButton) -> String:
	if button.has_meta(&"sound"):
		return str(button.get_meta(&"sound"))
	var words := str(button.get("text")).to_lower().strip_edges() if button is Button else ""
	return "back" if words in BACK_WORDS else "click"


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	# 트리에 다시 들어올 때(옮겨 붙일 때) 두 번 붙지 않게 표시해 둔다.
	if button != null and not button.has_meta(&"ui_sound"):
		button.set_meta(&"ui_sound", true)
		button.pressed.connect(_on_pressed.bind(button))
		button.mouse_entered.connect(_on_hover.bind(button))
		button.focus_entered.connect(_on_hover.bind(button))


func _on_pressed(button: BaseButton) -> void:
	if not bool(button.get_meta(&"silent", false)):
		play(sound_for(button))


func _on_hover(button: BaseButton) -> void:
	if _touched or button.disabled or button.button_pressed:
		return
	if not bool(button.get_meta(&"silent", false)):
		play("hover")
