extends RefCounted

const Spring := preload("res://game/core/spring.gd")
const Recoil := preload("res://game/weapons/recoil.gd")
const Settings := preload("res://game/core/settings.gd")
const Dressing := preload("res://maps/dressing.gd")
const AssetPack := preload("res://game/core/asset_pack.gd")
const OldSave := preload("res://game/core/old_save.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const PerfLog := preload("res://game/core/perf_log.gd")
const FovMath := preload("res://game/player/fov_math.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const Armory := preload("res://game/weapons/armory.gd")
const MakeAssetPack := preload("res://tools/web/make_asset_pack.gd")


func test_spring_returns_to_target() -> String:
	var spring := Spring.new(170.0, 17.0)
	spring.add_impulse(Vector3(0.0, 0.0, 1.0))
	var peak := 0.0
	for i in 180:
		spring.update(Vector3.ZERO, 1.0 / 60.0)
		peak = maxf(peak, spring.value.length())
	if peak < 0.01:
		return "impulse did not move the spring"
	if spring.value.length() > 0.001:
		return "spring did not settle, still at %s" % spring.value
	return ""


func test_spring_is_stable_with_long_frames() -> String:
	var spring := Spring.new(170.0, 17.0)
	spring.add_impulse(Vector3(0.0, 0.0, 1.0))
	for i in 20:
		spring.update(Vector3.ZERO, 0.2)
	if not is_finite(spring.value.length()) or spring.value.length() > 0.01:
		return "spring diverged with long frames: %s" % spring.value
	return ""


func test_recoil_kicks_up_then_recovers() -> String:
	var recoil := Recoil.new()
	recoil.add_kick(Vector2(0.0, 1.0))
	var peak := 0.0
	for i in 120:
		recoil.update(1.0 / 60.0, 9.0)
		peak = maxf(peak, recoil.offset.y)
	if peak < 0.3:
		return "recoil peak %f is too small" % peak
	if recoil.offset.length() > 0.01:
		return "recoil did not recover, still at %s" % recoil.offset
	return ""


func test_ui_scale_grows_in_portrait() -> String:
	# 가로 화면은 저장된 배율 그대로.
	if not is_equal_approx(Settings.scale_for(Vector2(844.0, 390.0), 1.5), 1.5):
		return "landscape scale should stay at the saved value"
	# 세로 화면(390x844): 엔진 배율 390/1280에 곱해져 UI 폭이 720/1.5 = 480이 되어야 한다.
	var factor := Settings.scale_for(Vector2(390.0, 844.0), 1.5)
	var ui_width := 390.0 / ((390.0 / 1280.0) * factor)
	if absf(ui_width - 480.0) > 1.0:
		return "portrait UI width should be 480, got %.1f" % ui_width
	return ""


## 하늘 사진의 (u, v)를 Godot 하늘 셰이더와 같은 방향으로 읽어야 해와 조명이 맞는다.
func test_sky_direction_matches_godot_panorama() -> String:
	var cases := [
		[Vector2(0.0, 0.5), Vector3(0, 0, -1)],
		[Vector2(0.25, 0.5), Vector3(1, 0, 0)],
		[Vector2(0.5, 0.5), Vector3(0, 0, 1)],
		[Vector2(0.75, 0.5), Vector3(-1, 0, 0)],
		[Vector2(0.3, 0.0), Vector3(0, 1, 0)],
	]
	for item: Array in cases:
		var got := Dressing.sky_direction(item[0])
		if not got.is_equal_approx(item[1]):
			return "uv %s should point %s, got %s" % [item[0], item[1], got]
	var raised := Dressing.sky_direction(Vector2(0.25, 0.49), 30.0)
	if absf(raised.y - 0.5) > 0.001 or raised.x <= 0.0:
		return "elevation override should keep the azimuth and set 30 degrees, got %s" % raised
	return ""


## 접지 그림자는 바닥에 닿은 물체에만 깐다.
func test_contact_shadow_only_for_grounded_boxes() -> String:
	var parent := Node3D.new()
	Dressing.add_contact_shadow(parent, Vector3(0, 1, 0), Vector3(2, 2, 2))
	Dressing.add_contact_shadow(parent, Vector3(0, 3, 0), Vector3(2, 2, 2))
	var count := parent.get_child_count()
	parent.free()
	if count != 1:
		return "expected one shadow for the grounded box, got %d" % count
	return ""


## 웹 에셋 팩의 UID 목록: 모르는 UID만 등록하고, 이미 아는 것과 잘못된 줄은 건너뛴다.
func test_asset_pack_registers_unknown_uids() -> String:
	var known := ResourceUID.create_id()
	ResourceUID.add_id(known, "res://already.png")
	var fresh := ResourceUID.create_id()
	var text := "%s res://fresh.png\n%s res://other.png\nnot-a-line\n" % [
		ResourceUID.id_to_text(fresh), ResourceUID.id_to_text(known)
	]
	var added := AssetPack.register_uids(text)
	var path := ResourceUID.get_id_path(fresh) if ResourceUID.has_id(fresh) else ""
	var kept := ResourceUID.get_id_path(known)
	ResourceUID.remove_id(fresh)
	ResourceUID.remove_id(known)
	if added != 1 or path != "res://fresh.png":
		return "expected only the unknown uid to be added, added %d path %s" % [added, path]
	if kept != "res://already.png":
		return "a known uid must keep its path, got %s" % kept
	return ""


## 웹 에셋 팩 나누기: 소리·음성·UI는 가벼운 팩, 맵·모델·음악은 무거운 팩. UID 목록 경로는 양쪽이 같아야 한다.
func test_links_only_carry_known_values() -> String:
	var good := LaunchArgs.from_address("?map=harbor&mode=dom&bots=9&perf=1")
	if good != {"map": "harbor", "mode": "dom", "bots": "9", "perf": "1"}:
		return "a good link read as %s" % good
	var bad := LaunchArgs.from_address(
		"?map=res%3A%2F%2Fx.tscn&mode=what&bots=99999&server=1&rules=A&bot")
	if bad != {"bots": "11"}:
		return "a bad link read as %s" % bad
	return ""


func test_asset_packs_split_light_and_heavy_assets() -> String:
	var light := ["res://game/audio/sfx/step.ogg", "res://game/ui/icons/rifle_vk7.png",
		"res://game/ui/fonts/icons.ttf", "res://game/ui/maps/depot.jpg",
		"res://game/audio/music/victory.ogg"]
	var heavy := ["res://game/audio/music/menu_loop.ogg", "res://maps/textures/asphalt_02_diff.jpg",
		"res://game/weapons/models/rifle_vk7.glb", "res://game/uix/not_ui.png"]
	for path: String in light:
		if not MakeAssetPack.is_light(path):
			return "%s should go to the light pack" % path
	for path: String in heavy:
		if MakeAssetPack.is_light(path):
			return "%s should go to the heavy pack" % path
	return ""


## 맵이 쓰는 에셋은 "같은 맵들이 쓰는 것"끼리 맵 팩에, 아무도 쓰지 않거나 너무 작은 묶음은 무거운 팩에 간다.
func test_map_assets_go_to_packs_shared_by_their_maps() -> String:
	var sources: Array[String] = ["res://game/weapons/models/rifle.glb", "res://maps/sky/a.jpg",
		"res://maps/textures/both.jpg", "res://maps/textures/unused.jpg", "res://maps/props/pin.glb"]
	var users := {"res://maps/sky/a.jpg": ["depot"], "res://maps/textures/both.jpg":
		["depot", "harbor"], "res://maps/props/pin.glb": ["harbor"]}
	var sizes := {"res://maps/props/pin.glb": 1000}
	var groups: Dictionary = MakeAssetPack.merge_small(MakeAssetPack.split(sources, users),
		func(path: String) -> int: return int(sizes.get(path, 1_000_000)))
	if groups.get("map_depot") != ["res://maps/sky/a.jpg"]:
		return "the sky went elsewhere: %s" % [groups]
	if groups.get("map_depot_harbor") != ["res://maps/textures/both.jpg"]:
		return "the shared texture went elsewhere: %s" % [groups]
	if groups["heavy"] != ["res://game/weapons/models/rifle.glb", "res://maps/props/pin.glb",
			"res://maps/textures/unused.jpg"]:
		return "heavy pack holds %s" % [groups["heavy"]]
	return ""


## 처음 보는 데 필요 없는 것(음악, 음성, 처음 드는 총이 아닌 총)은 뒤에서 하나씩 받는다.
func test_only_the_first_guns_come_with_the_map() -> String:
	var models := "res://game/weapons/models/"
	var sources: Array[String] = ["res://game/audio/music/menu_loop.ogg",
		"res://game/audio/music/victory.ogg", "res://game/audio/voice/uav_ready.ogg",
		models + "arms.glb", models + "rifle_vk7.glb", models + "rifle_vk7_rifle_vk7_albedo.jpg",
		models + "sniper_lr12.glb", models + "sniper_lr12_sniper_lr12_albedo.jpg"]
	var groups: Dictionary = MakeAssetPack.split(sources, {})
	if groups["heavy"] != [models + "arms.glb", models + "rifle_vk7.glb",
			models + "rifle_vk7_rifle_vk7_albedo.jpg"]:
		return "the download for every match holds %s" % [groups["heavy"]]
	if groups["gun_sniper_lr12"].size() != 2:
		return "the sniper rifle and its picture were separated: %s" % [groups]
	var order := MakeAssetPack.later_packs(groups.keys())
	return "" if order == ["music", "voice", "gun_sniper_lr12"] else "downloaded as %s" % [order]


## 늦게 받는 파일을 스크립트가 preload하거나 장면이 바로 물고 있으면, 데스크톱에서는 되고 웹에서만 깨진다.
func test_nothing_loads_a_late_asset_at_boot() -> String:
	var sources := _files("res://game", ["glb", "jpg", "png", "ogg", "wav"])
	var groups: Dictionary = MakeAssetPack.split(sources, {})
	var late := {}
	for pack: String in MakeAssetPack.later_packs(groups.keys()) + ["heavy"]:
		for source: String in groups[pack]:
			late[source] = pack
	if late.size() < 20:
		return "only %d late assets were found" % late.size()
	for file in _files("res://game", ["gd", "tscn", "tres"]) + _files("res://maps", ["gd", "tscn"]):
		var text := FileAccess.get_file_as_string(file)
		for source: String in late:
			if text.contains('preload("%s")' % source) or text.contains('path="%s"' % source):
				return "%s needs %s at boot, but the web gets it later" % [file, source]
	return ""


## 아직 오지 않은 총은 소총이 대신하고, 정조준하면 그 총의 조준선 자리에 소총의 조준선이 온다.
func test_a_gun_that_has_not_arrived_is_held_as_a_rifle() -> String:
	var missing := "res://game/weapons/models/not_there_yet.glb"
	var held := GunModels.scene(missing)
	if held == null or held != GunModels.scene(GunModels.STAND_IN):
		return "nothing stands in for a missing gun"
	var rifle: Resource = Armory.WEAPONS[0]
	if rifle.model_path != GunModels.STAND_IN or rifle.sight_height != GunModels.STAND_IN_SIGHT:
		return "the stand-in is not the starting rifle any more"
	if absf(GunModels.lift(missing, 0.056) + GunModels.STAND_IN_SIGHT - 0.056) > 0.0001:
		return "the stand-in's sights are off the aim line"
	for data: Resource in Armory.WEAPONS:
		if not GunModels.arrived(data.model_path) or GunModels.lift(data.model_path, 0.05) != 0.0:
			return "%s is missing on this machine" % data.model_path
		var pack := GunModels.pack_of(data.model_path)
		if GunModels.path_of(pack) != data.model_path:
			return "%s would be looked for in %s" % [data.model_path, GunModels.path_of(pack)]
	return ""


## 권총 자리에 소총이 대신 들리면 이상하다: 늦게 받는 권총류는 권총이 대신한다.
func test_a_handgun_that_has_not_arrived_is_held_as_a_pistol() -> String:
	var pistol: Resource = Armory.WEAPONS[Armory.SIDEARM]
	if pistol.model_path != GunModels.SMALL_STAND_IN \
			or pistol.sight_height != GunModels.SMALL_STAND_IN_SIGHT:
		return "the small stand-in is not the starting pistol any more"
	for id: int in Armory.SIDEARMS:
		var name: String = Armory.WEAPONS[id].model_path.get_file().get_basename()
		if not name in GunModels.BOOT and not name in GunModels.HANDGUNS:
			return "a rifle would stand in for %s" % name
	return ""


## 시야각: 16:9 가로와 세로 변환, 기본값은 원래 카메라(세로 80도)와 그 정조준.
func test_fov_settings_keep_the_old_view_and_zoom() -> String:
	var horizontal := FovMath.horizontal_from_vertical(80.0)
	if absf(horizontal - 112.33) > 0.05:
		return "vertical 80 should be about 112 degrees wide at 16:9, got %.2f" % horizontal
	if absf(FovMath.vertical_from_horizontal(horizontal) - 80.0) > 0.001:
		return "converting back should give 80 degrees"
	if absf(FovMath.ads_fov(80.0, 55.0, 80.0) - 55.0) > 0.001:
		return "at the default view the rifle should aim at its own 55 degrees"
	return ""


## 맨눈 시야를 좁혀도 정조준은 같은 배율(반각 탄젠트 비)로 당기고, 총 모델은 모습을 유지한다.
func test_narrow_fov_keeps_ads_zoom_and_gun_look() -> String:
	var hip := FovMath.vertical_from_horizontal(90.0)
	var ads := FovMath.ads_fov(hip, 55.0, 80.0)
	var zoom_default := tan(deg_to_rad(80.0) / 2.0) / tan(deg_to_rad(55.0) / 2.0)
	var zoom_now := tan(deg_to_rad(hip) / 2.0) / tan(deg_to_rad(ads) / 2.0)
	if absf(zoom_default - zoom_now) > 0.001 or ads >= hip:
		return "aiming should magnify by %.3f, got %.3f" % [zoom_default, zoom_now]
	if absf(FovMath.view_model_scale(80.0, 80.0) - 1.0) > 0.0001:
		return "the gun model must not change at the default view"
	if FovMath.view_model_scale(hip, 80.0) >= 1.0:
		return "a narrower view should squeeze the gun model to keep its look"
	return ""


## 조준기가 가운데 온 순간(aim 1)에 화면도 다 당겨져 있고, 달리기로 넓어진 시야는 프레임 속도와 상관없이
## 같은 시간에 풀린다.
func test_zoom_is_done_when_the_sights_are_up() -> String:
	if not is_equal_approx(FovMath.shown(80.0, 55.0, 1.0, 4.0), 55.0):
		return "fully aimed the view is %.1f degrees" % FovMath.shown(80.0, 55.0, 1.0, 4.0)
	if not is_equal_approx(FovMath.shown(80.0, 55.0, 0.0, 4.0), 84.0):
		return "running does not widen the view"
	var views: Array = []
	for frames: int in [30, 144]:
		var rush := 4.0
		for frame in floori(frames / 6.0):
			rush = FovMath.ease_rush(rush, 0.0, 1.0 / frames)
		views.append(rush)
	if absf(views[0] - views[1]) > 0.02:
		return "the sprint view eases differently at 30 and 144 frames per second: %s" % [views]
	return ""


## 새 설정들은 범위를 벗어난 값을 잘라 읽고, 저장하지 않았으면 기본값을 쓴다.
func test_display_and_aim_settings_are_clamped() -> String:
	var keys := [Settings.FOV, Settings.RENDER_SCALE, Settings.ADS_SENSITIVITY, Settings.TOUCH_OPACITY,
		Settings.SHOW_FPS, Settings.LOW_GRAPHICS]
	var saved := {}
	for key: String in keys:
		saved[key] = Settings.read(key, null)
		Settings.forget(key)
	var message := ""
	Settings.write(Settings.LOW_GRAPHICS, true)
	if absf(Settings.render_scale() - Settings.LOW_RENDER_SCALE) > 0.001 or Settings.show_fps():
		message = "low graphics should default to 75 percent 3D resolution and FPS should be off"
	Settings.write(Settings.FOV, 200.0)
	Settings.write(Settings.RENDER_SCALE, 0.1)
	Settings.write(Settings.ADS_SENSITIVITY, 9.0)
	Settings.write(Settings.TOUCH_OPACITY, 0.0)
	var values := [Settings.fov(), Settings.render_scale(), Settings.ads_sensitivity(),
		Settings.touch_opacity()]
	var wanted := [Settings.MAX_FOV, Settings.MIN_RENDER_SCALE, Settings.MAX_ADS_SENSITIVITY,
		Settings.MIN_TOUCH_OPACITY]
	if message.is_empty() and values != wanted:
		message = "settings should clamp to %s, got %s" % [wanted, values]
	for key: String in keys:
		Settings.forget(key)
		if saved[key] != null:
			Settings.write(key, saved[key])
	return message


func test_frame_summary_reports_the_slow_tail() -> String:
	var frames := PackedFloat32Array()
	frames.resize(98)
	frames.fill(10.0)
	frames.append_array([40.0, 50.0])
	var text := PerfLog.summary(frames, 1.07)
	return "" if text == "93.5 fps | frame p50 10.0 p95 10.0 p99 50.0 ms | slow 2.0 %" else text


func test_the_save_file_follows_the_new_game_name() -> String:
	var root := OS.get_cache_dir().path_join("rename_test_%d" % Time.get_ticks_usec())
	var old := root.path_join(OldSave.OLD_NAMES[0])
	var new := root.path_join("NEW")
	DirAccess.make_dir_recursive_absolute(old)
	FileAccess.open(old.path_join(OldSave.FILE), FileAccess.WRITE).store_string("xp=1200")
	var moved := OldSave.bring(new)
	var text := FileAccess.get_file_as_string(new.path_join(OldSave.FILE))
	FileAccess.open(new.path_join(OldSave.FILE), FileAccess.WRITE).store_string("xp=1500")
	var again := OldSave.bring(new)
	var kept := FileAccess.get_file_as_string(new.path_join(OldSave.FILE))
	for file: String in [old.path_join(OldSave.FILE), new.path_join(OldSave.FILE), old, new, root]:
		DirAccess.remove_absolute(file)
	if not moved or text != "xp=1200":
		return "the old save was not brought over: '%s'" % text
	return "a newer save was overwritten" if again or kept != "xp=1500" else ""


static func _files(folder: String, extensions: Array) -> Array[String]:
	var found: Array[String] = []
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() in extensions:
			found.append(folder.path_join(name))
	for sub in DirAccess.get_directories_at(folder):
		found.append_array(_files(folder.path_join(sub), extensions))
	return found
