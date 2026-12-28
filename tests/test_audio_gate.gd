extends RefCounted
## 모든 소리는 Mixer.play()로 튼다. 화면 없이 도는 서버와 봇 경기에서는 아무 소리도 틀지 않아야
## 하기 때문이다(소리 스레드와 겹쳐 엔진이 죽는 일이 있었다). 새 코드가 플레이어를 직접 틀면 여기서
## 걸린다.

const Mixer := preload("res://game/audio/mixer.gd")
const FOLDERS := ["res://game", "res://maps"]
## play()를 직접 불러도 되는 곳: 소리 플레이어가 아닌 것과 관문 자신.
const NOT_AUDIO := [
	"_throw_rig.play(", "_animation.play(", "_audio.play(", "WorldSound.play(", "Mixer.play(",
	"MedalSound.play(",
]


func test_every_sound_goes_through_the_mixer() -> String:
	var wrong: Array = []
	for path: String in _scripts():
		if path.ends_with("game/audio/mixer.gd"):
			continue
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for index in lines.size():
			if starts_sound(lines[index]):
				wrong.append("%s:%d" % [path.trim_prefix("res://"), index + 1])
	if not wrong.is_empty():
		return "these lines start a sound without Mixer.play(): %s" % ", ".join(wrong)
	return ""


## 검사 자체가 제 일을 하는지.
func test_the_scan_catches_direct_playback() -> String:
	for line: String in ["\tsound.play()", "\t(_cues[key] as AudioStreamPlayer).play()",
		"\tambience.autoplay = true", "\t_ring.playing = true", "\tplay()", "\tvoice.play(0.2)",
		"\tplayer.call(\"play\", 0.0)"]:
		if not starts_sound(line):
			return "the scan misses '%s'" % line.strip_edges()
	for line: String in ["\tMixer.play(sound)", "\t_audio.play(\"land\")", "## sound.play()",
		"func play(key: String) -> void:", "\tif not sound.playing:", "\tplay(\"hurt\")",
		"\t_throw_rig.play(name)", "\tplay(from, stream, point)"]:
		if starts_sound(line):
			return "the scan rejects '%s'" % line.strip_edges()
	return ""


func test_scenes_do_not_start_sounds_by_themselves() -> String:
	for path: String in _files(".tscn"):
		var text := FileAccess.get_file_as_string(path)
		if "AudioStreamPlayer" in text and ("autoplay = true" in text or "playing = true" in text):
			return "%s starts a sound by itself" % path
	return ""


## 화면이 없으면 틀지 않는다. force를 켜면 다시 튼다(녹음 도구).
func test_nothing_plays_without_a_screen() -> String:
	if DisplayServer.get_name() != "headless":
		return ""
	if Mixer.audible():
		return "a headless run should be silent"
	Mixer.force = true
	var forced := Mixer.audible()
	Mixer.force = false
	return "" if forced else "a recording tool should be able to force playback"


## 이 줄이 소리를 직접 트는지.
static func starts_sound(line: String) -> bool:
	var code := line.strip_edges()
	if code.begins_with("#") or code.begins_with("func ") or code.begins_with("static func "):
		return false
	for known: String in NOT_AUDIO:
		code = code.replace(known, "")
	if ".play(" in code or "call(\"play\"" in code or "autoplay = true" in code:
		return true
	return "playing = true" in code or code == "play()"


static func _scripts() -> Array:
	return _files(".gd")


static func _files(ending: String) -> Array:
	var found: Array = []
	var folders: Array = FOLDERS.duplicate()
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for name in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(name))
		for name in DirAccess.get_files_at(folder):
			if name.ends_with(ending):
				found.append(folder.path_join(name))
	return found
