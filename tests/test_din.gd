extends RefCounted
## 아나운서가 말하는 동안 게임 소리를 얼마나 낮추는지(din.gd, mixer.gd)와 메달의 소리(medal_sound.gd).

const Din := preload("res://game/audio/din.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const MedalSound := preload("res://game/audio/medal_sound.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const Medals := preload("res://game/match/medals.gd")
const RemoteAudio := preload("res://game/player/remote_audio.gd")
const Settings := preload("res://game/core/settings.gd")
const RIFLE := -8.6


func _burst(din: Din, db: float, gap: float) -> void:
	for shot in 12:
		din.hear(db, shot * gap)


func test_a_fight_makes_more_room_than_my_own_gun() -> String:
	var quiet := Din.new()
	var alone := Din.new()
	_burst(alone, RIFLE, 0.085)
	var fight := Din.new()
	_burst(fight, RIFLE, 0.085)
	_burst(fight, -10.5, 0.085)
	_burst(fight, -5.3, 0.065)
	fight.hear(4.0, 0.8, Din.BLAST_HOLD)
	var ducks := [Din.duck(quiet.level(0.9)), Din.duck(alone.level(0.9)), Din.duck(fight.level(0.9))]
	if ducks[0] > 2.0:
		return "a quiet map is lowered by %.1f dB" % ducks[0]
	if ducks[1] < 2.0 or ducks[1] > 4.5:
		return "my own burst loses %.1f dB" % ducks[1]
	if ducks[2] < 7.0 or ducks[2] > Din.MOST:
		return "a fight with an explosion loses %.1f dB" % ducks[2]
	return "" if Din.voice_db(fight.level(0.9)) > Din.voice_db(alone.level(0.9)) \
		else "the announcer does not raise his voice"


func test_the_room_closes_when_the_shooting_stops() -> String:
	var din := Din.new()
	_burst(din, RIFLE, 0.085)
	var after := din.level(2.5)
	return "" if Din.duck(after) <= Din.LEAST + 0.01 else "still lowered long after the last shot"


## 총소리가 쏟아져도 폭발을 잊지 않는다.
func test_shots_do_not_push_out_an_explosion() -> String:
	var din := Din.new()
	din.hear(4.0, 0.0, Din.BLAST_HOLD)
	for shot in 60:
		din.hear(-20.0, shot * 0.01)
	return "" if din.level(0.6) > 3.0 else "the explosion was forgotten"


## 붙잡은 양을 따라가고, 풀면 돌아온다. 폭발이 잠깐 누르는 것과는 큰 쪽이 이긴다.
func test_holding_a_bus_down_follows_the_amount() -> String:
	Mixer.apply()
	var index := AudioServer.get_bus_index("Own")
	var usual := AudioServer.get_bus_volume_db(index)
	var heard: Array = []
	for amount: float in [8.0, 3.0, 0.0]:
		Mixer.hold("Own", amount)
		for step in 60:
			Mixer.tick(1.0 / 60.0)
		heard.append(roundf(usual - AudioServer.get_bus_volume_db(index)))
	return "" if heard == [8.0, 3.0, 0.0] else "the bus went down by %s" % [heard]


func test_small_speakers_lift_steps_over_guns() -> String:
	var gap := func() -> float:
		return AudioServer.get_bus_volume_db(AudioServer.get_bus_index("World")) \
			- AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Own"))
	var before := Mixer.small_speakers()
	Mixer.set_small_speakers(false)
	var usual: float = gap.call()
	Mixer.set_small_speakers(true)
	var small: float = gap.call()
	Mixer.set_small_speakers(before)
	Settings.forget(Mixer.SMALL_KEY)
	Mixer.apply()
	return "" if small - usual >= 5.0 else "steps gain only %.1f dB on the guns" % (small - usual)


func test_the_chime_rises_along_a_chain() -> String:
	var last := 0.0
	for medal: String in Medals.MULTI.slice(2):
		if MedalSound.pitch(medal) <= last:
			return "%s does not sound higher than the medal before" % medal
		last = MedalSound.pitch(medal)
	return ""


func test_every_spoken_medal_has_a_line() -> String:
	for medal: String in MedalSound.SPOKEN:
		if not Medals.XP.has(medal):
			return "there is no medal called %s" % medal
		if not ResourceLoader.exists(Announcer.VOICE + MedalSound.line(medal) + ".ogg"):
			return "no voice for %s" % medal
	for medal: String in Medals.MULTI.slice(2):
		if not medal in MedalSound.SPOKEN:
			return "%s is not spoken" % medal
	return ""


## 메달은 더 드문 것 하나만 기다리고, 다른 말의 자리를 빼앗지 않으며, 늦으면 하지 않는다.
func test_medals_wait_alone_and_briefly() -> String:
	var voice := Announcer.new()
	for event in ["medal_double_kill", "medal_triple_kill", "medal_revenge", "uav_ready", "zone_all"]:
		voice.announce(event)
	var pending := voice.pending()
	voice.free()
	if pending != ["medal_triple_kill", "uav_ready", "zone_all"]:
		return "queued %s" % [pending]
	return "" if Announcer.patience("medal_brutal") < 2.0 else "a medal can be announced too late"


func test_every_line_with_two_takes_has_both() -> String:
	for file: String in Announcer.TAKES:
		for name: String in [file, file + "_2"]:
			if not ResourceLoader.exists(Announcer.VOICE + name + ".ogg"):
				return "%s is missing" % name
	return ""


## 뛴 몸은 0.1초 뒤에 느려지고, 턱을 넘는 몸은 고르게 오른다.
func test_a_jump_and_a_climb_sound_different() -> String:
	if RemoteAudio.rise_key(4.5, 3.1) != "jump":
		return "a jump sounds like a climb"
	return "" if RemoteAudio.rise_key(3.3, 3.3) == "vault" else "a climb sounds like a jump"
