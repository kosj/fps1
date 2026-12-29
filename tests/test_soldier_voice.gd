extends RefCounted
## 싸우는 사람들의 목소리(soldier_voice.gd): 파일이 다 있고, 여럿이 싸워도 말이 쏟아지지 않고, 맞은 사람은 말보다
## 자주 소리를 내고, 같은 사람은 늘 같은 목소리다.

const SoldierVoice := preload("res://game/audio/soldier_voice.gd")
const Table := preload("res://game/audio/sound_table.gd")
const Names := preload("res://game/core/names.gd")
const VoicePool := preload("res://game/audio/voice_pool.gd")


func test_every_voice_has_every_line() -> String:
	for voice in Table.VOICES.size():
		for line: String in SoldierVoice.CHANCE:
			if int(Table.LINES.get(line, 0)) < 1:
				return "%s has no recordings" % line
			for index in int(Table.LINES[line]):
				var path := Table.person_path(voice, line, index)
				if not ResourceLoader.exists(path):
					return "%s is missing" % path
	return ""


## 우리 편 다섯이 저마다 0.3초마다 할 말이 생겨도 1분에 한꺼번에 둘이 말하지 않고, 스물 몇 마디를 넘지 않는다.
func test_a_busy_team_does_not_talk_all_the_time() -> String:
	var mouths := SoldierVoice.new()
	var said := 0
	var last := -INF
	var spoke := {}
	for tick in 200:
		var now := tick * 0.3
		for who in 5:
			var line: String = ["reload", "grenade", "down"][(tick + who) % 3]
			if not mouths.allows(who, line, now):
				continue
			if now - last < SoldierVoice.CALL_GAP:
				return "two callouts %.1f s apart" % (now - last)
			if now - float(spoke.get(who, -INF)) < SoldierVoice.PERSON_GAP:
				return "one person called out twice in %.1f s" % (now - float(spoke[who]))
			last = now
			spoke[who] = now
			said += 1
	return "" if said >= 8 and said <= 24 else "%d callouts in a minute" % said


## 연발총에 맞는 동안 신음은 한 사람이 한 번이고, 그 뒤에 쓰러지면 비명은 바로 난다.
func test_a_burst_makes_one_groan_and_a_death_is_still_heard() -> String:
	var mouths := SoldierVoice.new()
	var groans := 0
	for hit in 6:
		groans += int(mouths.allows(7, "hurt", 10.0 + hit * 0.08))
	if groans != 1:
		return "%d groans in one burst" % groans
	if not mouths.allows(7, "death", 10.6):
		return "the death cry was held back"
	return "" if mouths.allows(8, "hurt", 11.0) else "another person could not groan"


func test_a_groan_does_not_block_a_callout() -> String:
	var mouths := SoldierVoice.new()
	mouths.allows(1, "hurt", 5.0)
	return "" if mouths.allows(2, "reload", 5.0) else "a groan held back a callout"


func test_not_every_hit_makes_a_sound() -> String:
	var mouths := SoldierVoice.new()
	return "a high roll still spoke" if mouths.allows(1, "hurt", 5.0, 0.99) else ""


func test_people_keep_their_own_voice() -> String:
	var used := {}
	for index in 40:
		var person := "Soldier %d" % index
		var voice := SoldierVoice.of(person)
		if voice != SoldierVoice.of(person):
			return "%s changed voice" % person
		if absf(float(voice[1]) - 1.0) > SoldierVoice.PITCH + 0.001:
			return "%s speaks at %.2f times the pitch" % [person, voice[1]]
		used[voice[0]] = int(used.get(voice[0], 0)) + 1
	for voice in Table.VOICES.size():
		if int(used.get(voice, 0)) < 5:
			return "voice %d is used by %d of 40 people" % [voice, used.get(voice, 0)]
	return ""


## 봇 아홉과 하는 경기에서도 목소리 셋이 다 들린다.
func test_the_bots_of_one_match_use_every_voice() -> String:
	var used := {}
	for index in 9:
		used[SoldierVoice.of(Names.bot_name(index))[0]] = true
	return "" if used.size() == Table.VOICES.size() else "only %d voices" % used.size()


## 한 사람은 한 번에 한 마디만 한다.
func test_one_person_has_one_mouth() -> String:
	return "" if int(VoicePool.CAPS.get("mouth", 0)) == 1 else "a person can say two things at once"
