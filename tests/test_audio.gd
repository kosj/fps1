extends RefCounted
## 음량(mixer.gd), 재질에 맞는 소리(surface_sound.gd), 소리 표의 파일, 배경음의 자리, 낮은 체력의 소리.

const Mixer := preload("res://game/audio/mixer.gd")
const Table := preload("res://game/audio/sound_table.gd")
const SurfaceSound := preload("res://game/audio/surface_sound.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const Ambience := preload("res://game/audio/ambience.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const PlayerAudio := preload("res://game/player/player_audio.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const UiSound := preload("res://game/audio/ui_sound.gd")
const TickPath := preload("res://game/player/tick_path.gd")


## 배치 상자가 있는 가짜 맵.
class FakeMap:
	extends Node
	var layout_boxes: Array = [
		[Vector3(0.0, 1.0, 0.0), Vector3(4.0, 2.0, 2.0), "container_rust"],
		[Vector3(10.0, 0.5, 0.0), Vector3(2.0, 1.0, 2.0), "crate"],
	]


func test_sliders_are_silent_at_zero_and_unchanged_at_one() -> String:
	if Mixer.slider_db(0.0) > -79.0 or not is_zero_approx(Mixer.slider_db(1.0)):
		return "the ends of the slider are wrong"
	return "" if absf(Mixer.slider_db(0.5) + 12.04) < 0.1 else "half should be about 12 dB quieter"


func test_buses_are_built_once_in_order() -> String:
	Mixer.apply()
	Mixer.apply()
	if AudioServer.bus_count != Mixer.BUSES.size():
		return "there are %d buses" % AudioServer.bus_count
	for index in range(1, Mixer.BUSES.size()):
		var row: Array = Mixer.BUSES[index]
		if AudioServer.get_bus_name(index) != row[0] or AudioServer.get_bus_send(index) != row[1]:
			return "bus %s is not where it should be" % row[0]
		if AudioServer.get_bus_index(row[1]) >= index:
			return "bus %s sends to a later bus" % row[0]
		# 음량 조절이 없는 버스는 줄이는 일이 없어도 처음부터 표의 음량이어야 한다.
		if not row[0] in Mixer.SLIDERS.values() \
				and absf(AudioServer.get_bus_volume_db(index) - float(row[2])) > 0.1:
			return "bus %s starts at %.1f dB" % [row[0], AudioServer.get_bus_volume_db(index)]
	return ""


func test_ducking_comes_back() -> String:
	Mixer.apply()
	var index := AudioServer.get_bus_index("Field")
	var usual := AudioServer.get_bus_volume_db(index)
	Mixer.duck("Field", 6.0, 0.5)
	for step in 30:
		Mixer.tick(1.0 / 60.0)
	if absf(AudioServer.get_bus_volume_db(index) - usual + 6.0) > 0.1:
		return "the field should be 6 dB down, it is %.1f" % AudioServer.get_bus_volume_db(index)
	for step in 60:
		Mixer.tick(1.0 / 60.0)
	if absf(AudioServer.get_bus_volume_db(index) - usual) > 0.1:
		return "the field did not come back"
	return ""


func test_surfaces_choose_the_sound() -> String:
	var wanted := {"container_blue": "metal", "crate": "wood", "ground": "dirt", "snow": "snow",
		"roof_snow": "snow", "barrier": "concrete", "deck": "metal", "planks": "wood",
		"something_new": "concrete"}
	for kind: String in wanted:
		if SurfaceSound.family(kind) != wanted[kind]:
			return "%s sounds like %s" % [kind, SurfaceSound.family(kind)]
	var map := FakeMap.new()
	var heard := [
		SurfaceSound.at(map, Vector3(1.0, 2.0, 0.0), true), SurfaceSound.at(map, Vector3(2.0, 1.0, 0.0)),
		SurfaceSound.at(map, Vector3(9.0, 0.5, 0.0)), SurfaceSound.at(map, Vector3(5.0, 0.0, 5.0), true),
		SurfaceSound.at(map, Vector3(0.0, 0.0, 0.0), true),
	]
	map.free()
	if heard != ["metal", "metal", "wood", "concrete", "concrete"]:
		return "the surfaces were heard as %s" % [heard]
	return ""


func test_every_file_in_the_tables_exists() -> String:
	for path: String in Table.files():
		if not ResourceLoader.exists(path):
			return "%s is missing" % path
	for map: String in Ambience.SPOTS:
		for row: Dictionary in Ambience.SPOTS[map]:
			var count: int = row["count"]
			for index in count:
				var tail := "_%d" % (index + 1) if row.has("every") else ""
				if not ResourceLoader.exists("%s%s%s.ogg" % [Ambience.SFX, row["sound"], tail]):
					return "%s has no file for %s" % [map, row["sound"]]
	for sound: String in UiSound.SOUNDS:
		if not ResourceLoader.exists(UiSound.SFX + UiSound.SOUNDS[sound][0] + ".ogg"):
			return "no file for the %s sound" % sound
	return ""


func test_every_gun_has_its_own_set() -> String:
	for id in Armory.WEAPONS.size():
		var data: Resource = Armory.WEAPONS[id]
		if bool(data.get("blade")):
			continue
		var sound := data.get("shot_sound") as AudioStream
		var set_name := Table.shot_set(data)
		if set_name.is_empty() or Table.shot_path(set_name, 0) != sound.resource_path:
			return "%s fires the %s sounds" % [data.get("display_name"), set_name]
		# 연발총은 같은 소리가 바로 되풀이되지 않게 변형이 셋은 있어야 한다.
		if int(Table.SHOTS[set_name]["near"]) < 3:
			return "%s has too few variants" % set_name
	return ""


## 소음기를 달아도 어느 총인지 들려야 한다: 기관단총, 소총, 저격총은 묶음이 다르고, 묶음을 함께 쓰는 총은
## 크기와 높낮이가 다르다. 원래 소리보다는 늘 작다.
func test_suppressed_guns_keep_their_character() -> String:
	var heard := {}
	for id in Armory.WEAPONS.size():
		var plain: Resource = Armory.WEAPONS[id]
		if Attachments.choices(plain, 1) <= Attachments.SUPPRESSOR:
			continue
		var made: Resource = Attachments.apply(
			plain, Attachments.build_code(0, Attachments.SUPPRESSOR, 0))
		if not bool(made.get("suppressed")):
			return "%s did not take the suppressor" % plain.get("display_name")
		var set_name := Table.shot_set(made)
		var row := Table.quiet(made)
		if set_name == Table.shot_set(plain) or set_name != row[0]:
			return "%s suppressed fires the %s sounds" % [plain.get("display_name"), set_name]
		var own := float(Table.SHOTS[set_name]["own"]) + float(row[1])
		if own > float(Table.SHOTS[Table.gun(plain)]["own"]) - 2.0:
			return "%s is not quieter with a suppressor" % plain.get("display_name")
		if heard.has(row):
			return "%s and %s sound the same when suppressed" % [plain.get("display_name"), heard[row]]
		heard[row] = plain.get("display_name")
	var sets := {}
	for row: Array in heard:
		sets[row[0]] = true
	return "" if sets.size() >= 3 else "only %d suppressed sounds" % sets.size()


func test_the_same_variant_never_comes_twice_in_a_row() -> String:
	var last := -1
	for shot in 200:
		var index := WorldSound.next_variant("test", 3)
		if index == last:
			return "the same variant came twice"
		last = index
	return ""


func test_crossfading_loops_keep_their_power() -> String:
	for at in [0.0, 0.4, 1.0, 1.7, 2.0]:
		var power := pow(LoopPlayer.overlap_gain(at, 2.0, true), 2.0)
		power += pow(LoopPlayer.overlap_gain(at, 2.0, false), 2.0)
		if absf(power - 1.0) > 0.001:
			return "the power is %.2f at %.1f s" % [power, at]
	return ""


func test_ambience_finds_its_places_on_the_map() -> String:
	var map := FakeMap.new()
	var top := Ambience.find_spot(map.layout_boxes, "container")
	var sky := Ambience.find_spot(map.layout_boxes, "tank")
	map.free()
	if top != Vector3(0.0, 2.0, 0.0):
		return "the container is at %s" % top
	return "" if sky.y > 10.0 else "a missing kind should fall back to the sky"


## 맵을 다시 지으면 재질이 사라질 수 있다. 자리의 소리가 찾는 재질이 맵의 글에 있어야 한다.
func test_every_ambience_place_is_on_its_map() -> String:
	for map_name: String in Ambience.SPOTS:
		var text := FileAccess.get_file_as_string("res://maps/%s/%s.gd" % [map_name, map_name])
		for row: Dictionary in Ambience.SPOTS[map_name]:
			var kind: String = row["at"]
			# 컨테이너는 arena_base.gd의 상수(CONTAINER, STACK)로 적기도 한다.
			var named := kind == "container" and (text.contains("CONTAINER") or text.contains("STACK"))
			if kind != "sky" and not named and not text.contains("\"" + kind):
				return "%s has nothing made of %s" % [map_name, row["at"]]
	return ""


func test_stairs_sound_like_what_they_are_made_of() -> String:
	var ramps := [[Vector3(4, 0, 4), Vector3(8, 3, 4), 2.0, "planks", "steps"],
		[Vector3(-4, 0, 9), Vector3(-9, 3, 9), 2.0, "deck", "slope"]]
	if SurfaceSound.ramp_kind(ramps, Vector3(-6.0, 1.5, -4.0)) != "planks":
		return "the turned copy of the wooden stairs should be wood"
	if SurfaceSound.ramp_kind(ramps, Vector3(-6.0, 1.0, 9.0)) != "deck":
		return "the slope should be metal"
	return "" if SurfaceSound.ramp_kind(null, Vector3.ZERO).is_empty() else "no ramps, no kind"


func test_the_heart_beats_faster_when_health_is_low() -> String:
	if PlayerAudio.heart_gap(60.0, 100.0) > 0.0 or PlayerAudio.heart_gap(0.0, 100.0) > 0.0:
		return "a healthy or dead player should hear no heartbeat"
	if PlayerAudio.heart_gap(30.0, 100.0) <= PlayerAudio.heart_gap(5.0, 100.0):
		return "the heartbeat should speed up"
	return ""


## 60 Hz로만 움직이는 몸을 144 Hz로 그려도 떨어지는 빠르기가 끊기지 않는다(끊기면 착지음이 거듭 난다).
func test_falling_reads_smoothly_on_a_fast_screen() -> String:
	var path := TickPath.new()
	var height := 3.0
	var speed := 0.0
	var ticks := 0
	var landings := 0
	var falling := false
	var last := INF
	for frame in 200:
		while ticks * 144 <= frame * 60:
			ticks += 1
			speed = minf(speed + 20.0 / 60.0, 12.0)
			var next := maxf(height - speed / 60.0, 0.0)
			path.step(Vector3(0.0, next, 0.0), 60.0)
			height = next
		var down := -path.velocity.y
		if falling and down < 1.0:
			landings += 1
		falling = down > 1.0
		var shown := path.shown(fposmod(frame * 60.0 / 144.0, 1.0)).y
		if shown > last + 0.001:
			return "the body went back up at frame %d: %.3f after %.3f" % [frame, shown, last]
		last = shown
	return "" if landings == 1 else "one drop landed %d times" % landings


func test_a_respawn_is_not_a_fast_walk() -> String:
	var path := TickPath.new()
	path.step(Vector3.ZERO, 60.0)
	path.step(Vector3(0.1, 0.0, 0.0), 60.0)
	if not path.velocity.is_equal_approx(Vector3(6.0, 0.0, 0.0)):
		return "0.1 m in a tick is 6 m/s, got %s" % path.velocity
	path.shift(Vector3(0.0, 0.0, 1.0))
	if not path.shown(0.5).is_equal_approx(Vector3(0.05, 0.0, 1.0)):
		return "a correction should move the whole path, got %s" % path.shown(0.5)
	path.step(Vector3(30.0, 0.0, 0.0), 60.0)
	if path.velocity != Vector3.ZERO or path.shown(0.0) != Vector3(30.0, 0.0, 0.0):
		return "a respawn should not be walked"
	return ""
