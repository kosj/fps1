extends RefCounted
## 재장전 소리가 화면의 손과 맞는지: 탄창이 꽂혀 총이 울리는 순간과 그 소리의 순간이 50 ms 안에 있어야 한다.
## 소리가 난 때는 60 fps로 재장전을 흘려보내며 재고, 동작의 때는 reload_track.gd를 1 ms마다 읽어 잰다.

const Armory := preload("res://game/weapons/armory.gd")
const ReloadCues := preload("res://game/audio/reload_cues.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const Table := preload("res://game/audio/sound_table.gd")
const FRAME := 1.0 / 60.0
const TOLERANCE := 0.05
## 탄을 넣은 뒤에 덮개나 실린더를 닫는 동작. 울림이 두 번 온다.
const COVERED := ["belt", "revolver"]


func _guns() -> Array:
	return Armory.WEAPONS.filter(func(data: Resource) -> bool: return not bool(data.get("blade")))


static func _length(data: Resource, empty: bool) -> float:
	return float(data.get("reload_time")) * (float(data.get("empty_reload_scale")) if empty else 1.0)


## 순간의 이름 → 그 순간이 귀에 들리는 때(초). 파일 안의 늦은 시작까지 더한다.
func _heard(data: Resource, empty: bool) -> Dictionary:
	var cues := ReloadCues.new()
	var total := _length(data, empty)
	cues.begin(data, total, empty)
	var heard := {}
	for frame in int(total / FRAME) + 1:
		for row: Array in cues.advance(FRAME):
			heard[row[0]] = frame * FRAME + float(ReloadCues.pick(data, row[0])[1])
	return heard


## 동작에서 직접 잰 때: 탄창이 돌아와 울림이 가장 큰 때(seat), 덮개가 닫혀 울리는 때(shut), 노리쇠가
## 앞으로 돌아온 때(home), 탄창이 움직이기 시작한 때(out). 없으면 -1.
func _seen(data: Resource, empty: bool) -> Dictionary:
	var track := ReloadTrack.new()
	var seen := {"seat": -1.0, "shut": -1.0, "home": -1.0, "out": -1.0}
	var gone := false
	var strongest := 0.0
	var pulled := false
	for step in int(_length(data, empty) * 1000.0):
		var now := step * 0.001
		track.sample(data.get("reload_style"), now, data.get("reload_time"), _length(data, empty), empty)
		if track.drop > 0.03 and seen["out"] < 0.0:
			seen["out"] = now
		gone = gone or track.drop > 0.99
		if gone and track.drop < 0.001 and seen["home"] < 0.0:
			if track.bump > strongest + 0.0001:
				strongest = track.bump
				seen["shut" if data.get("reload_style") in COVERED else "seat"] = now
			elif data.get("reload_style") in COVERED and seen["seat"] < 0.0:
				seen["seat"] = now
		pulled = pulled or track.pull > 0.95
		if gone and pulled and track.pull < 0.05 and seen["home"] < 0.0:
			seen["home"] = now
	return seen


func test_sounds_land_when_the_hands_do() -> String:
	for data: Resource in _guns():
		if data.call("loads_shells"):
			continue
		for empty in [false, true]:
			var heard := _heard(data, empty)
			var seen := _seen(data, empty)
			var pairs := [["in", "seat"]]
			if data.get("reload_style") != "revolver":
				pairs.append(["out", "out"])
			if data.get("reload_style") in COVERED:
				pairs.append(["close", "shut"])
			if empty and not data.get("reload_style") in ["bolt", "revolver"]:
				pairs.append(["slam", "home"])
			for pair: Array in pairs:
				if not heard.has(pair[0]) or seen[pair[1]] < 0.0:
					return "%s (empty: %s) has no %s" % [data.get("display_name"), empty, pair[0]]
				var late: float = heard[pair[0]] - seen[pair[1]]
				if absf(late) > TOLERANCE:
					return "%s: the %s sound is %d ms off" % [
						data.get("display_name"), pair[0], int(late * 1000.0)]
	return ""


func test_only_an_empty_gun_is_racked() -> String:
	for data: Resource in _guns():
		if data.call("loads_shells"):
			continue
		if data.get("reload_style") == "revolver":
			continue
		var partial := _heard(data, false)
		var empty := _heard(data, true)
		var racked := "close" if data.get("reload_style") == "bolt" else "slam"
		if partial.has("rack") or partial.has("slam") or not empty.has(racked):
			return "%s racks at the wrong time" % data.get("display_name")
	return ""


func test_every_moment_has_a_sound_of_its_own_gun() -> String:
	var used := {}
	for data: Resource in _guns():
		if not Table.GEAR.has(Table.gun(data)):
			return "%s has no hand sounds" % data.get("display_name")
		var total := _length(data, true)
		if data.call("loads_shells"):
			total += float(data.get("shell_time")) * int(data.get("magazine_size"))
		for cue: Array in ReloadCues.find(data, total, true):
			var sound := ReloadCues.pick(data, cue[0])
			if sound.is_empty() or not ResourceLoader.exists(sound[0]):
				return "%s has no sound for %s" % [data.get("display_name"), cue[0]]
			if cue[0] in ["in", "out"]:
				if used.has(sound[0]):
					return "%s and %s share a magazine" % [data.get("display_name"), used[sound[0]]]
				used[sound[0]] = data.get("display_name")
	return ""


func test_shells_sound_when_they_go_in() -> String:
	for data: Resource in _guns():
		if not data.call("loads_shells"):
			continue
		var lead := float(data.get("reload_time")) * 0.5
		var step := float(data.get("shell_time"))
		var times: Array = []
		for cue: Array in ReloadCues.find(data, lead * 2.0 + step * 3.0, false):
			if cue[0] == "shell":
				times.append(cue[1])
		if times.size() != 3:
			return "three shells made %d sounds" % times.size()
		for index in 3:
			if absf(times[index] - lead - step * (index + 1)) > 0.001:
				return "shell %d sounds at %.2f s" % [index + 1, times[index]]
	return ""


func test_a_stopped_reload_goes_silent() -> String:
	var cues := ReloadCues.new()
	var data: Resource = _guns()[0]
	cues.begin(data, _length(data, true), true)
	cues.advance(0.3)
	cues.stop()
	return "" if cues.advance(5.0).is_empty() else "the magazine still clicks after the reload stopped"
