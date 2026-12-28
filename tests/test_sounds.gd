extends RefCounted
## 효과음 연결: 무기마다 장전 소리, 내 캐릭터 소리 파일, 손으로 넘기는 무기의 펌프·노리쇠 소리.

const Armory := preload("res://game/weapons/armory.gd")
const PlayerAudio := preload("res://game/player/player_audio.gd")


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
