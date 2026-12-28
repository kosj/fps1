extends Node
## 헤드리스 메뉴 테스트: 시작 화면이 뜨고, 버튼으로 봇 대전이 시작되고, 일시 정지 화면이 준비되는지 확인한다.
## 실행: godot --headless --fixed-fps 60 res://tests/smoke/menu_smoke.tscn

const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const Progression := preload("res://game/core/progression.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
## 건스미스에서 저격총에 다는 것: 확장 탄창(붙박이 조준경이라 레드 닷은 무시된다).
const SNIPER_BUILD := 9

var _game: Node
var _tick := 0
var _failures := PackedStringArray()
## 테스트가 바꾼 설정을 끝날 때 되돌린다(같은 기기의 다른 테스트와 실제 플레이에 남지 않게).
var _saved_primary: Variant
var _saved_xp: Variant
var _saved_build: Variant


func _ready() -> void:
	_saved_primary = Settings.read(Settings.PRIMARY, 0)
	_saved_xp = Settings.read(Progression.XP_KEY, 0)
	_saved_build = Settings.read(Attachments.SETTING % 3, "")
	Settings.forget(Attachments.SETTING % 3)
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
				# 레벨 1에서는 저격총이 잠겨 있어 고를 수 없다.
				var locked: Node = menu.call("open_loadout")
				_expect(locked.get("back_button") != null, "the loadout screen has no BACK button")
				locked.call("pick", 3)
				_expect(locked.get("selected") != 3, "a locked weapon was chosen at level 1")
				locked.call("_close")
				# 저격총이 풀리는 레벨이 되면 고르고 경기를 시작한다.
				var needed := Progression.level_start(Progression.unlock_level(3))
				Settings.write(Progression.XP_KEY, needed)
				var panel: Node = menu.call("open_loadout")
				# 건스미스: 저격총에 레드 닷(못 단다)과 확장 탄창을 고르고 EQUIP으로 장착한다.
				panel.call("open_gunsmith", 3)
				panel.call("_choose", 0, Attachments.RED_DOT)
				panel.call("_choose", 2, 1)
				_expect(Attachments.saved_build(3) == SNIPER_BUILD,
					"gunsmith saved build %d for the sniper" % Attachments.saved_build(3))
				panel.call("pick", 3)
				menu.get("bot_count").set("value", 3)
				menu.get("play_button").emit_signal("pressed")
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
					"the gunsmith build was not used (build %s, magazine %d)" % [local.get("build"),
					magazine])
			var count: int = _game.call("participant_count")
			_expect(count == 4, "expected the player and 3 bots, found %d participants" % count)
			var pause: Node = _game.call("pause_menu")
			_expect(pause != null, "no pause menu was created")
			if pause != null:
				_expect(pause.get("resume_button") != null, "pause menu has no resume button")
				pause.call("_on_sensitivity_changed", 1.5)
		40:
			var player: Node = _game.call("local_player")
			var scale: float = player.get("sensitivity_scale")
			_expect(absf(scale - 1.5) < 0.001, "pause menu sensitivity did not reach the player")
			# 시야각과 FPS 표시: 일시 정지 화면에서 바꾸면 바로 플레이어와 HUD에 들어간다.
			var pause: Node = _game.call("pause_menu")
			var default_fov: float = player.get("hip_fov")
			_expect(absf(default_fov - 80.0) < 0.01, "default view should stay at 80 degrees tall")
			pause.call("_on_fov_changed", 90.0)
			var narrow: float = player.get("hip_fov")
			_expect(narrow < 60.0 and narrow > 55.0, "FOV 90 should set about 59 degrees tall")
			pause.call("_on_fps_toggled", true)
			_expect(player.get("hud").get("show_fps"), "the FPS counter did not turn on")
			pause.call("_on_fov_changed", 112.33)
			pause.call("_on_fps_toggled", false)
			# 킬스트릭: 3킬을 채우고 3번 키로 UAV를 쓴다.
			player.set("require_mouse_capture", false)
			# 시작 카운트다운 동안은 킬스트릭도 쓸 수 없으므로 끝낸다.
			(_game.get("_clock") as Object).call("start", 600.0, 0.0)
			var peers: Dictionary = _game.get("_peers")
			for kill in 3:
				_game.get("_streaks").call("on_kill", peers[1], {})
		50:
			Input.action_press("streak_1")
		53:
			Input.action_release("streak_1")
		60:
			var peers: Dictionary = _game.get("_peers")
			var status: Array = _game.get("_streaks").call("status_for", peers[1])
			_expect(float(status[2]) > 0.0, "pressing 3 did not launch the UAV (%s)" % [status])
			var hud: Node = _game.call("local_player").get("hud")
			_expect(hud.get("minimap").get("_uav"), "the minimap did not switch to UAV mode")
			# 공습: 6킬을 더 채우고 5번 키로 부른다.
			for kill in 6:
				_game.get("_streaks").call("on_kill", peers[1], {})
		64:
			Input.action_press("streak_3")
		67:
			Input.action_release("streak_3")
		70:
			var strikes: Array = _game.get("_streaks").get("strikes")
			_expect(strikes.size() == 1, "pressing 5 did not call the airstrike")
		240:
			# 봇 대전이 메뉴에서 시작한 뒤에도 오류 없이 몇 초간 돈다.
			for failure in _failures:
				printerr("MENU SMOKE FAIL ", failure)
			Input.action_release("streak_1")
			Input.action_release("streak_3")
			Settings.write(Settings.PRIMARY, _saved_primary)
			Settings.write(Progression.XP_KEY, _saved_xp)
			if str(_saved_build) == "":
				Settings.forget(Attachments.SETTING % 3)
			else:
				Settings.write(Attachments.SETTING % 3, _saved_build)
			print("menu smoke: %d failures" % _failures.size())
			get_tree().quit(1 if _failures.size() > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("tick %d: %s" % [_tick, message])
