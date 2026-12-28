extends Node
## 시작 화면 음악. 92초짜리 이음매 없는 반복이다(tools/audio/loop_music.py로 만들었다).
## 설정에서 음악을 끄면 조용히 멈추고, 켜면 천천히 커진다. 크기는 Music 버스가 정한다.

const Settings := preload("res://game/core/settings.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const LOOP := preload("res://game/audio/music/menu_loop.ogg")
const VOLUME_DB := -16.0
const FADE_IN := 2.0
const FADE_OUT := 0.5

var _loop: LoopPlayer


func _ready() -> void:
	_loop = LoopPlayer.new()
	add_child(_loop)
	_loop.setup(LOOP, &"Music", 0.05)
	refresh()


## 설정을 다시 읽어 켜거나 끈다.
func refresh() -> void:
	if bool(Settings.read(Settings.MUSIC, true)):
		_loop.start(VOLUME_DB, FADE_IN)
	else:
		_loop.stop(FADE_OUT)
