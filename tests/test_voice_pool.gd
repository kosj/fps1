extends RefCounted
## 소리의 자리가 모자랄 때: 폭발은 끝까지 들리고, 한 사람이 자리를 다 차지하지 못하고, 덜 중요한 소리가
## 먼저 비켜 준다.

const Table := preload("res://game/audio/sound_table.gd")
const VoicePool := preload("res://game/audio/voice_pool.gd")
const TICK := 0.005
## 소리의 길이(초). 실제 파일과 비슷하다.
const FAR_LENGTH := 1.15
const NEAR_LENGTH := 0.38
const BLAST_LENGTH := 2.4


## 셋이 24~40 m에서 3초 동안 연사하고 탄착음과 발소리가 섞이는 가운데 폭발이 난다. 폭발마다 실제로
## 들린 시간(초)과 끊긴 발소리의 수를 돌려준다. 줄: [중요도, 사람, 종류, dB, 시작, 길이].
func _fight(limit: int) -> Array:
	var busy: Array[Array] = []
	var blasts: Array = []
	var steps_lost := 0
	for tick in int(4.0 / TICK):
		var now := tick * TICK
		busy = _still_playing(busy, now)
		var fresh: Array = []
		for shooter in 3:
			if fmod(now + shooter * 0.03, 0.085) < TICK and now < 3.0:
				fresh.append([Table.RANK_SHOT, shooter, "shot", -32.0, now, NEAR_LENGTH])
				fresh.append([Table.RANK_FAR, shooter, "far", -34.0, now, FAR_LENGTH])
				fresh.append([Table.RANK_SMALL, 9, "impact", -30.0, now, 0.45])
		if fmod(now, 0.4) < TICK:
			fresh.append([Table.RANK_BODY, 7, "step", -36.0, now, 0.3])
		if tick in [int(0.5 / TICK), int(0.9 / TICK)]:
			fresh.append([Table.RANK_BLAST, 8, "explosion", -20.0, now, BLAST_LENGTH])
		for row: Array in fresh:
			var index := VoicePool.choose(_as_heard(busy, now), limit, row)
			if index == VoicePool.DROP:
				steps_lost += int(row[2] == "step")
				continue
			if index >= 0:
				if busy[index][2] == "explosion":
					blasts.append(now - float(busy[index][4]))
				steps_lost += int(busy[index][2] == "step")
				busy.remove_at(index)
			busy.append(row)
	for row: Array in busy:
		if row[2] == "explosion":
			blasts.append(BLAST_LENGTH)
	return [blasts, steps_lost]


func _still_playing(busy: Array[Array], now: float) -> Array[Array]:
	return busy.filter(func(row: Array) -> bool:
		return row[2] == "explosion" or now - float(row[4]) < float(row[5]))


func _as_heard(busy: Array[Array], now: float) -> Array[Array]:
	var heard: Array[Array] = []
	for row: Array in busy:
		heard.append([row[0], row[1], row[2],
			float(row[3]) - VoicePool.faded(now - float(row[4]), float(row[5]))])
	return heard


func test_explosions_ring_out_in_the_middle_of_a_fight() -> String:
	for limit in [32, 20]:
		var found := _fight(limit)
		if found[0].size() != 2 or found[0].min() < BLAST_LENGTH:
			return "with %d voices the explosions lasted %s s" % [limit, found[0]]
		if found[1] > 0:
			return "with %d voices %d footsteps were cut" % [limit, found[1]]
	return ""


func test_one_shooter_keeps_only_a_few_voices() -> String:
	var busy: Array[Array] = []
	for shot in int(VoicePool.CAPS["far"]):
		busy.append([Table.RANK_FAR, 1, "far", -30.0 - shot])
	var last := busy.size() - 1
	if VoicePool.choose(busy, 32, [Table.RANK_FAR, 1, "far", -30.0]) != last:
		return "the quietest shot of the same shooter should make room"
	if VoicePool.choose(busy, 32, [Table.RANK_FAR, 2, "far", -30.0]) != VoicePool.NEW:
		return "another shooter should get a free voice"
	return ""


func test_less_important_sounds_make_room() -> String:
	var busy: Array[Array] = [[Table.RANK_BLAST, 1, "explosion", -60.0],
		[Table.RANK_SHOT, 2, "shot", -20.0], [Table.RANK_SMALL, 3, "impact", -10.0]]
	if VoicePool.choose(busy, 3, [Table.RANK_BODY, 4, "step", -40.0]) != 2:
		return "the impact should make room for the footstep"
	busy.remove_at(2)
	if VoicePool.choose(busy, 2, [Table.RANK_SMALL, 3, "impact", -5.0]) != VoicePool.DROP:
		return "an impact should not cut a shot or an explosion"
	if VoicePool.choose(busy, 2, [Table.RANK_SHOT, 5, "shot", -40.0]) != VoicePool.DROP:
		return "a quieter shot should not cut a louder one"
	return ""
