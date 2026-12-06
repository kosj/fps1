extends Node
## 메뉴 버튼 소리(자동 로드). 장면에 들어오는 모든 버튼(BaseButton)의 pressed에 딸깍 소리를 붙인다.
## 화면마다 따로 붙이지 않아도 새로 만든 버튼까지 같은 소리가 난다. 소리를 빼려면 버튼에
## silent 메타를 true로 둔다.

## 자동 로드는 처음 가져오기(import) 때 소리 파일보다 먼저 컴파일되므로 preload하지 않고 시작할 때 읽는다.
const CLICK := "res://game/audio/sfx/ui_click.ogg"

var _player: AudioStreamPlayer


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.stream = load(CLICK) as AudioStream
	_player.volume_db = -12.0
	_player.max_polyphony = 2
	add_child(_player)
	get_tree().node_added.connect(_on_node_added)


func click() -> void:
	_player.pitch_scale = randf_range(0.97, 1.03)
	_player.play()


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	# 트리에 다시 들어올 때(옮겨 붙일 때) 두 번 붙지 않게 표시해 둔다.
	if button != null and not button.has_meta(&"ui_sound"):
		button.set_meta(&"ui_sound", true)
		button.pressed.connect(_on_pressed.bind(button))


func _on_pressed(button: BaseButton) -> void:
	if not bool(button.get_meta(&"silent", false)):
		click()
