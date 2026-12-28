extends RefCounted
## 효과음 연결: 무기마다 장전 소리, 내 캐릭터 소리 파일, 손으로 넘기는 무기의 펌프·노리쇠 소리.
## 소리 파일의 크기도 풀어서 재 본다. 귀에 맞춘 음량(LUFS)은 tools/audio/check_levels.py가 더 자세히 본다.

const Armory := preload("res://game/weapons/armory.gd")
const PlayerAudio := preload("res://game/player/player_audio.gd")
const FOLDERS := ["res://game/audio/sfx/", "res://game/audio/voice/"]
## 웹에는 넘침을 막는 효과가 없어서 파일부터 여유가 있어야 한다(dBFS).
const PEAK_LIMIT := -1.0
## 번호만 다른 변형끼리 이보다 크기가 다르면 거리를 귀로 가늠할 수 없다(dB, 가장 큰 50 ms).
const SPREAD_LIMIT := 4.5
## 총소리는 방아쇠를 당기자마자 나야 한다(초).
const SHOT_START := 0.005


func test_every_weapon_has_reload_sounds() -> String:
	for id in Armory.WEAPONS.size():
		var data: Resource = Armory.WEAPONS[id]
		if bool(data.get("blade")):
			continue
		# 한 발씩 넣는 총은 시작음 대신 넣을 때마다 소리가 난다(player.gd의 shell_loaded).
		var starts: bool = data.get("reload_start_sound") != null or data.call("loads_shells")
		if not starts or data.get("reload_end_sound") == null:
			return "%s has no reload sounds" % data.get("display_name")
	return ""


## 한 발씩 손으로 넘기는 산탄총과 저격총은 쏜 뒤 펌프·노리쇠 소리가 난다. 자동 화기는 나지 않는다.
func test_manual_actions_cycle_after_each_shot() -> String:
	for id in Armory.WEAPONS.size():
		var data: Resource = Armory.WEAPONS[id]
		if bool(data.get("blade")):
			continue
		var manual := float(data.get("fire_interval")) >= 0.5
		if manual != (data.get("cycle_sound") != null):
			return "%s cycle sound does not match its action" % data.get("display_name")
		if data.get("cycle_sound") != null and float(data.get("fire_interval")) < PlayerAudio.CYCLE_DELAY:
			return "%s fires before its action is cycled" % data.get("display_name")
	return ""


func test_player_sound_files_exist() -> String:
	for key: String in PlayerAudio.SOUNDS:
		for file: String in PlayerAudio.SOUNDS[key][0]:
			if not ResourceLoader.exists(PlayerAudio.SFX + file + ".ogg"):
				return "missing sound %s for %s" % [file, key]
	return ""


func test_files_have_headroom_and_matching_variants() -> String:
	var sets := {}
	for folder: String in FOLDERS:
		for file in ResourceLoader.list_directory(folder):
			if not file.ends_with(".ogg") or file.begins_with("ambience"):
				continue
			var found := measure(load(folder + file))
			if found[0] > PEAK_LIMIT:
				return "%s peaks at %.1f dBFS" % [file, found[0]]
			if file.begins_with("shot_") and found[2] > SHOT_START:
				return "%s starts %.0f ms late" % [file, found[2] * 1000.0]
			var set_name := file.get_basename().rstrip("0123456789").trim_suffix("_")
			sets.get_or_add(set_name, []).append(found[1])
	for set_name: String in sets:
		var spread: float = sets[set_name].max() - sets[set_name].min()
		if spread > SPREAD_LIMIT:
			return "the variants of %s differ by %.1f dB" % [set_name, spread]
	return ""


## 소리를 풀어 [봉우리(dBFS), 가장 큰 50 ms의 세기(dB), 소리가 시작하는 때(초)]를 잰다.
static func measure(stream: AudioStream) -> Array:
	var rate := AudioServer.get_mix_rate()
	var window := int(rate * 0.05)
	var playback := stream.instantiate_playback()
	playback.start(0.0)
	var frames := playback.mix_audio(1.0, int(minf(stream.get_length(), 3.0) * rate))
	playback.stop()
	var peak := 0.0
	var loudest := 0.0
	var sum := 0.0
	for index in frames.size():
		var value := absf(frames[index].x)
		peak = maxf(peak, value)
		sum += value * value
		if index % window == window - 1 or index == frames.size() - 1:
			loudest = maxf(loudest, sum)
			sum = 0.0
	var start := 0
	while start < frames.size() and absf(frames[start].x) < peak * 0.1:
		start += 1
	return [linear_to_db(peak), linear_to_db(sqrt(loudest / window)), start / rate]
