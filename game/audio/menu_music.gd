extends Node
## 시작 화면 음악. 92초짜리 이음매 없는 반복이다(tools/audio/loop_music.py로 만들었다).
## 웹에서는 메뉴가 뜬 뒤에 오므로, 오면 그때 천천히 켠다(game/core/asset_pack.gd).
## 설정에서 음악을 끄면 조용히 멈추고, 켜면 천천히 커진다. 크기는 Music 버스가 정한다.
## 파일이 -14.7 LUFS라 VOLUME_DB를 더하면 -23 LUFS다: 경기(-20~-25)와 같은 크기로 들린다.

const Settings := preload("res://game/core/settings.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const LOOP := "res://game/audio/music/menu_loop.ogg"
const VOLUME_DB := -8.4
const FADE_IN := 2.0
const FADE_OUT := 0.5

var _loop: LoopPlayer


func _ready() -> void:
	add_to_group(&"late_assets")
	late_asset("music")


func late_asset(pack: String) -> void:
	if pack != "music" or _loop != null or not ResourceLoader.exists(LOOP):
		return
	_loop = LoopPlayer.new()
	add_child(_loop)
	_loop.setup(load(LOOP), &"Music", 0.05)
	refresh()


## 설정을 다시 읽어 켜거나 끈다.
func refresh() -> void:
	if _loop == null:
		return
	if bool(Settings.read(Settings.MUSIC, true)):
		_loop.start(VOLUME_DB, FADE_IN)
	else:
		_loop.stop(FADE_OUT)
