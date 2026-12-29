extends SceneTree
## 게임이 실제로 내는 소리를 상황마다 녹음한다(데스크톱의 소리 엔진). 상황은 capture_scenes.gd에 있다.
##
##   godot --headless --script res://tools/audio/capture.gd -- <저장할 폴더> [묶음...]
##   python3 tools/audio/check_levels.py --captures <저장할 폴더>
##
## 묶음은 capture_scenes.gd의 PARTS(fight, reloads, crowd ...). 적지 않으면 모두 녹음한다.
## 데스크톱의 넘침 막기(Master의 리미터)는 끄고 잰다. 웹에는 그것이 없으므로 파일과 표의
## 크기만으로 넘치지 않아야 한다. 브라우저가 내는 소리는 web_capture.sh가 잰다.

const Mixer := preload("res://game/audio/mixer.gd")

## 화면 없이 돌 때의 소리 드라이버가 한 번에 섞는 표본 수. 진짜 드라이버는 훨씬 짧다.
const CHUNK := 4096

var _capture: AudioEffectCapture
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_folder = args[0] if not args.is_empty() else "user://capture"
	DirAccess.make_dir_recursive_absolute(_folder)
	Mixer.force = true
	# 저장된 설정(작은 스피커 모드)과 상관없이 늘 같은 크기로 잰다.
	Mixer.set_small_speakers(false)
	AudioServer.set_bus_effect_enabled(0, 0, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 26.0
	AudioServer.add_bus_effect(0, _capture)
	var scenes: Node = load("res://tools/audio/capture_scenes.gd").new()
	scenes.begin = func(_title: String) -> void: _capture.clear_buffer()
	scenes.finish = _save
	scenes.chunk = CHUNK / AudioServer.get_mix_rate()
	scenes.clock = func() -> float:
		return _capture.get_frames_available() / AudioServer.get_mix_rate() \
			+ AudioServer.get_time_since_last_mix()
	root.add_child(scenes)
	await scenes.run(Array(args.slice(1)))
	for title: String in scenes.facts:
		var file := FileAccess.open(_folder.path_join(title + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(scenes.facts[title]))
	print("captured into %s at %d Hz" % [_folder, int(AudioServer.get_mix_rate())])
	quit()


## 지금까지 나온 소리를 name.f32(스테레오 32비트 실수)로 남긴다.
func _save(title: String) -> void:
	var frames := _capture.get_buffer(_capture.get_frames_available())
	var file := FileAccess.open(_folder.path_join(title + ".f32"), FileAccess.WRITE)
	file.store_buffer(frames.to_byte_array())
