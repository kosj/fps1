extends Node
## 헤드리스 메뉴 테스트: 시작 화면이 뜨고, 버튼으로 봇 대전이 시작되고, 일시 정지와
## 결과 화면이 제대로 움직이는지 확인한다.
## 실행: godot --headless --fixed-fps 60 res://tests/smoke/menu_smoke.tscn

const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const Names := preload("res://game/core/names.gd")
const Progression := preload("res://game/core/progression.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Options := preload("res://game/core/options.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const Participant := preload("res://game/net/participant.gd")
## 모두 되돌리기를 시험할 때만 쓰는 파일(내 설정을 지우지 않는다).
const RESET_STORE := "user://menu_smoke_reset.cfg"
## 로드아웃에서 저격총에 다는 것: 확장 탄창(붙박이 조준경이라 레드 닷은 무시된다).
const SNIPER_BUILD := 9

var _game: Node
var _tick := 0
var _failures := PackedStringArray()
## 테스트가 바꾼 설정을 끝날 때 되돌린다(같은 기기의 다른 테스트와 실제 플레이에 남지 않게).
var _saved := {}


func _ready() -> void:
	for key: String in [
		Settings.PRIMARY, Progression.XP_KEY, Attachments.SETTING % 3, Settings.SENSITIVITY,
		Settings.FOV, Settings.SHOW_FPS, Names.KEY,
	]:
		_saved[key] = Settings.read(key, null)
		Settings.forget(key)
	Settings.write(Progression.XP_KEY, 0)
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _physics_process(_delta: float) -> void:
	_tick += 1
	match _tick:
		5:
			var menu: Node = _game.call("menu")
			_expect(menu != null, "no main menu without command line arguments")
			_expect(not _game.call("is_started"), "match started before a menu choice")
			if menu != null:
				# 레벨 1에서는 저격총이 잠겨 있어 살펴볼 수만 있다.
				var locked: Node = menu.call("open_loadout")
				locked.call("pick", 3)
				_expect(locked.get("selected") != 3, "a locked weapon was chosen at level 1")
				# 저격총이 풀리는 레벨이 되면 고르고 경기를 시작한다.
				var needed := Progression.level_start(Progression.unlock_level(3))
				Settings.write(Progression.XP_KEY, needed)
				var loadout: Node = menu.call("open_loadout")
				# 저격총에 레드 닷(못 단다)과 확장 탄창을 단다.
				loadout.call("pick", 3)
				loadout.call("fit", 0, Attachments.RED_DOT)
				loadout.call("fit", 2, 1)
				_expect(Attachments.saved_build(3) == SNIPER_BUILD,
					"the loadout saved build %d for the sniper" % Attachments.saved_build(3))
				menu.call("show_section", "career")
				_check_name_boxes()
				menu.call("show_section", "play")
				menu.get("bot_count").set("value", 3)
				menu.get("play_button").emit_signal("pressed")
		20:
			# 마우스를 놓친 상태로 만들어 일시 정지 화면이 뜨게 한다(처음이 아니므로 CLICK TO PLAY가 아니다).
			_game.call("pause_menu").set("briefing", false)
			if _game.call("local_player") != null:
				_game.call("local_player").set("require_mouse_capture", true)
		30:
			_expect(_game.call("is_started"), "START MATCH did not start the match")
			_expect(_game.call("menu") == null, "main menu is still open after starting")
			_expect(_game.call("local_player") != null, "no local player after starting")
			if _game.call("local_player") != null:
				var primary: int = _game.call("local_player").get("primary")
				_expect(primary == 3, "the loadout chosen in the menu was not used (primary %d)" % primary)
				var local: Node = _game.call("local_player")
				var magazine: int = local.get("weapon").get("loadout")[0].get("magazine_size")
				_expect(int(local.get("build")) == SNIPER_BUILD and magazine == 7,
					"the attachments were not used (build %s, magazine %d)" % [local.get("build"),
					magazine])
			var count: int = _game.call("peers").size()
			_expect(count == 4, "expected the player and 3 bots, found %d participants" % count)
			var pause: Node = _game.call("pause_menu")
			_expect(pause != null, "no pause menu was created")
			if pause != null:
				_expect(pause.get("resume_button") != null, "pause menu has no resume button")
				pause.call("show_tab", "settings")
				_set_in_pause(Settings.SENSITIVITY, 1.5)
		40:
			var player: Node = _game.call("local_player")
			var scale: float = player.get("sensitivity_scale")
			_expect(absf(scale - 1.5) < 0.001, "pause menu sensitivity did not reach the player")
			# 시야각과 FPS 표시: 일시 정지 화면에서 바꾸면 바로 플레이어와 HUD에 들어간다.
			var default_fov: float = player.get("hip_fov")
			_expect(absf(default_fov - 80.0) < 0.01, "default view should stay at 80 degrees tall")
			_set_in_pause(Settings.FOV, 90.0)
			var narrow: float = player.get("hip_fov")
			_expect(narrow < 60.0 and narrow > 55.0, "FOV 90 should set about 59 degrees tall")
			_set_in_pause(Settings.SHOW_FPS, true)
			_expect(player.get("hud").get("show_fps"), "the FPS counter did not turn on")
			_check_reset()
			# 킬스트릭: 3킬을 채우고 3번 키로 UAV를 쓴다.
			player.set("require_mouse_capture", false)
			# 시작 카운트다운 동안은 킬스트릭도 쓸 수 없으므로 끝낸다.
			(_game.get("_clock") as Object).call("start", 600.0, 0.0)
			var peers: Dictionary[int, Participant] = _game.get("_peers")
			for kill in 3:
				_game.get("_streaks").call("on_kill", peers[1], Participant.new())
		50:
			Input.action_press("streak_1")
		53:
			Input.action_release("streak_1")
		60:
			var peers: Dictionary[int, Participant] = _game.get("_peers")
			var status: Array = _game.get("_streaks").call("status_for", peers[1])
			_expect(float(status[2]) > 0.0, "pressing 3 did not launch the UAV (%s)" % [status])
			var hud: Node = _game.call("local_player").get("hud")
			_expect(hud.get("minimap").get("_uav"), "the minimap did not switch to UAV mode")
			# 공습: 6킬을 더 채우고 5번 키로 부른다.
			for kill in 6:
				_game.get("_streaks").call("on_kill", peers[1], Participant.new())
		64:
			Input.action_press("streak_3")
		67:
			Input.action_release("streak_3")
		70:
			var strikes: Array = _game.get("_streaks").get("strikes")
			_expect(strikes.size() == 1, "pressing 5 did not call the airstrike")
		200:
			# 판을 끝내면 결과 화면이 뜨고, CONTINUE를 누르면 남은 시간을 기다리지 않고 다음 판이 열린다.
			_game.set("_team_scores", [99, 0])
			(_game.get("_clock") as Object).set("time_left", 0.05)
		240:
			var result: Node = _game.call("local_player").get("hud").get("result")
			_expect(result.get("visible"), "the result screen did not open")
			_expect(result.get("buttons").has("continue"), "the result screen has no CONTINUE")
			_expect(not (_game.call("pause_menu") as CanvasLayer).visible,
				"the pause screen covers the result screen")
		330:
			var result: Node = _game.call("local_player").get("hud").get("result")
			result.get("buttons")["continue"].emit_signal("pressed")
		345:
			var result: Node = _game.call("local_player").get("hud").get("result")
			_expect(not (_game.get("_clock") as Object).call("is_over"), "CONTINUE did not skip the wait")
			_expect(not result.get("visible"), "the result screen stayed open")
		400:
			_finish()


## 이름표와 CAREER의 이름 칸은 한쪽을 고치면 다른 쪽도 바뀐다.
func _check_name_boxes() -> void:
	var fields := get_tree().get_nodes_in_group(&"name_fields")
	_expect(fields.size() == 2, "expected two name boxes, found %d" % fields.size())
	fields[0].set("text", "Rook")
	fields[0].emit_signal("text_changed", "Rook")
	_expect(str(fields[-1].get("text")) == "Rook" and Names.saved() == "Rook",
		"the other name box still says %s" % fields[-1].get("text"))


func _set_in_pause(key: String, value: Variant) -> void:
	_game.call("pause_menu").get("_settings").call("_save", value, key)


## 설정의 RESET ALL: 두 번 눌러야 하고, 설정은 처음 값이 되어 내 플레이어에도 들어가며, 이름은 남는다.
func _check_reset() -> void:
	Settings.path = RESET_STORE
	Settings.write("player/name", "Keeper")
	_set_in_pause(Settings.SENSITIVITY, 2.0)
	Options.store("palette", "blue_orange")
	var settings: Node = _game.call("pause_menu").get("_settings")
	# 모두 되돌리기는 마지막 탭의 끝에만 있다. 탭마다 있는 것은 그 탭만 되돌린다.
	settings.call("show_tab", "hud")
	var button: Button = null
	for found: Button in settings.find_children("*", "Button", true, false):
		if found.text == "RESET ALL":
			button = found
	_expect(button != null, "the settings have no RESET ALL")
	if button != null:
		button.emit_signal("pressed")
		_expect(Settings.sensitivity() == 2.0, "RESET ALL did not ask first")
		button.emit_signal("pressed")
		var player: Node = _game.call("local_player")
		_expect(Settings.sensitivity() == 1.0 and player.get("sensitivity_scale") == 1.0,
			"RESET ALL left the sensitivity at %s" % player.get("sensitivity_scale"))
		_expect(str(Options.value("palette")) == "standard", "RESET ALL left the colours")
		_expect(Settings.read("player/name", "") == "Keeper", "RESET ALL erased the name")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(RESET_STORE))
	Settings.path = Settings.PATH
	KeyBindings.apply()


func _finish() -> void:
	for failure in _failures:
		printerr("MENU SMOKE FAIL ", failure)
	Input.action_release("streak_1")
	Input.action_release("streak_3")
	for key: String in _saved:
		if _saved[key] == null:
			Settings.forget(key)
		else:
			Settings.write(key, _saved[key])
	print("menu smoke: %d failures" % _failures.size())
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("tick %d: %s" % [_tick, message])
