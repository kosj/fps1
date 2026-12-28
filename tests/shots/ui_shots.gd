extends Node
## UI 화면 캡처: 실제 게임 장면을 띄워 메뉴와 경기 화면의 여러 상태를 PNG로 저장한다(디자인 확인용).
##
##   xvfb-run -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##     --resolution 1280x720 res://tests/shots/ui_shots.tscn -- --shot=menu --out=/tmp/ui
##   ... --resolution 1688x780 ... -- --shot=hud --phone --bots=5 --mode=dom --out=/tmp/ui
##
## --phone: 휴대폰처럼(터치 조작, UI 150%) 보이게 한다. 1688x780 창은 가로 휴대폰(844x390)의 두 배다.
## 메뉴: menu, menu_custom(규칙 화면), menu_custom_weapons(다른 묶음), menu_online, menu_settings,
## loadout, gunsmith
## 경기: hud, ads(홀로그래픽 + 소음기 + 확장 탄창), ads_reddot(레드 닷 + 보정기), jammed, airstrike,
## death(데스캠과 사망 카드), death_follow(1초 뒤), scoreboard, pause, result.
## --skip-draw --fixed-fps 60: 찍기 직전에만 그려 소프트웨어 렌더링에서도 빨리 끝난다.
## --fast: 3D 화면만 낮은 해상도로 그린다(UI 확인용. UI는 그대로 선명하다).
## 바꾼 설정은 끝날 때 되돌린다.

const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
## 캡처용 부착물: 소총은 홀로그래픽 + 소음기 + 확장 탄창, 기관단총은 레드 닷 + 보정기.
const RIFLE_BUILD := 14
const SMG_BUILD := 7
const RED_DOT_BUILD := 7
## --skip-draw일 때, 다음 동작(대개 찍기) 이만큼(초) 전부터 그린다.
const DRAW_LEAD := 0.07

var _args := {}
var _game: Node
var _out := "/tmp/ui"
var _prefix := ""
var _saved := {}
var _steps: Array = []
var _wait := 0.0
var _panel: Node


func _ready() -> void:
	_args = LaunchArgs.parse()
	_out = str(_args.get("out", _out))
	DirAccess.make_dir_recursive_absolute(_out)
	var phone := _args.has("phone")
	_prefix = "phone_" if phone else "desktop_"
	for key: String in [Settings.TOUCH_MODE, Settings.UI_SCALE, Attachments.SETTING % 0,
			Attachments.SETTING % 1]:
		_saved[key] = Settings.read(key, "")
	Settings.write(Settings.TOUCH_MODE, "on" if phone else "off")
	Settings.write(Settings.UI_SCALE, 1.5 if phone else 1.0)
	Attachments.save_build(0, RIFLE_BUILD)
	Attachments.save_build(1, SMG_BUILD)
	Settings._mobile = 1 if phone else 0
	_game = MAIN_SCENE.instantiate()
	add_child(_game)
	if str(_args.get("shot", "menu")) == "menu":
		_steps = [
			[1.5, _snap.bind("menu")],
			[0.1, _menu_section.bind("custom")],
			[0.6, _snap.bind("menu_custom")],
			[0.1, _custom_preset.bind(9, 3)],
			[0.6, _snap.bind("menu_custom_weapons")],
			[0.1, _menu_section.bind("online")],
			[0.6, _snap.bind("menu_online")],
			[0.1, _menu_section.bind("settings")],
			[0.6, _snap.bind("menu_settings")],
			[0.1, _menu_section.bind("play")],
			[0.1, _open_loadout],
			[0.8, _snap.bind("loadout")],
			[0.1, func() -> void: _panel.call("open_gunsmith", 0)],
			[0.6, _snap.bind("gunsmith")],
			[0.1, _finish],
		]
	else:
		_steps = [
			[0.5, _no_mouse_lock],
			[0.1, _hold_zone_a],
			[0.1, _fit.bind(RIFLE_BUILD)],
			[7.0, _fill_hud],
			[0.6, _snap.bind("hud")],
			[0.1, Input.action_press.bind("aim")],
			[0.8, _snap.bind("ads")],
			[0.1, Input.action_release.bind("aim")],
			[0.1, _fit.bind(RED_DOT_BUILD)],
			[0.6, Input.action_press.bind("aim")],
			[0.8, _snap.bind("ads_reddot")],
			[0.1, Input.action_release.bind("aim")],
			[0.1, _jam_me],
			[0.6, _snap.bind("jammed")],
			[0.1, _call_strike],
			[3.35, _snap.bind("airstrike")],
			[0.1, _die],
			[1.2, _snap.bind("death")],
			[1.0, _snap.bind("death_follow")],
			[0.1, Input.action_press.bind("scoreboard")],
			[0.5, _snap.bind("scoreboard")],
			[0.1, Input.action_release.bind("scoreboard")],
			[0.1, _pause.bind(true)],
			[0.6, _snap.bind("pause")],
			[0.1, _pause.bind(false)],
			[0.3, _show_result],
			[0.8, _snap.bind("result")],
			[0.1, _finish],
		]


func _process(delta: float) -> void:
	if _steps.is_empty():
		return
	_wait += delta
	var step: Array = _steps[0]
	# GPU가 없는 환경에서 빨리 찍도록 기다리는 동안은 그리지 않고, 찍기 직전 몇 프레임만 그린다.
	# --fixed-fps 60과 함께 쓴다. GPU 파티클을 쓰게 되면 이 줄을 없애야 한다(그린 프레임에서만 움직인다).
	var snapping: bool = (step[1] as Callable).get_method() == "_snap"
	RenderingServer.render_loop_enabled = (
		not _args.has("skip-draw") or (snapping and float(step[0]) - _wait < DRAW_LEAD)
	)
	if _args.has("fast"):
		get_viewport().scaling_3d_scale = 0.25
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	if _wait < float(step[0]):
		return
	_wait = 0.0
	_steps.pop_front()
	(step[1] as Callable).call()


func _snap(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s%s.png" % [_out, _prefix, shot_name]
	image.save_png(path)
	print("UI SHOT ", path, " ", image.get_size())


func _menu_section(section: String) -> void:
	var menu: Node = _game.call("menu")
	if menu != null and menu.has_method("show_section"):
		menu.call("show_section", section)


## 커스텀 화면에서 미리 만든 규칙과 규칙 묶음을 고른 모습.
func _custom_preset(preset: int, tab: int) -> void:
	var custom: Object = _game.call("menu").get("custom")
	custom.call("load_rules", preload("res://game/match/custom_presets.gd").rules(preset))
	custom.call("_show_tab", tab)


func _open_loadout() -> void:
	var menu: Node = _game.call("menu")
	if menu != null:
		_panel = menu.call("open_loadout")


## 경기 중에 소총 부착물을 바꾼다(build는 빌드 코드).
func _fit(build: int) -> void:
	var player: Node = _game.call("local_player")
	if player != null:
		player.call("set_primary", Attachments.pack(0, build))


func _no_mouse_lock() -> void:
	var player: Node = _game.call("local_player")
	if player != null:
		player.set("require_mouse_capture", false)


## 경기 화면 캡처용: 내 플레이어를 거점 A(맵 가운데 줄)로 옮기고 맞지 않게 한다.
## 미니맵에 맵 구조와 아군·적 표시가 넉넉히 보이고, 캡처 전에 죽지 않는다.
func _hold_zone_a() -> void:
	var player: Node3D = _game.call("local_player")
	var peers: Dictionary = _game.get("_peers")
	var map: Node = _game.get("_map")
	if player == null or not peers.has(1) or map == null or not map.has_method("capture_zones"):
		return
	peers[1]["protected"] = 1.0e6
	var zones: Array = map.call("capture_zones")
	# 하드포인트는 B가 먼저 열리므로 B에 선다.
	var rules: Object = _game.get("_rules")
	var index := 1 if rules != null and str(rules.get("mode")) == "hp" else 0
	player.global_position = (zones[index][1] as Vector3) + Vector3.UP * 0.2


## 킬 로그, 경험치 알림, 피격 표시처럼 잠깐 뜨는 것들을 한꺼번에 띄운다.
func _fill_hud() -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	var view: Object = _game.get("_view")
	var hud: Node = player.get("hud")
	# 첫 킬(FIRST BLOOD), 우리 편을 죽인 적을 곧바로(DOUBLE KILL, AVENGER), 그리고 내가 죽는다.
	view.call("show_kill", hud, 1, 1001, 0, true, 1)
	view.call("show_kill", hud, 1003, 1002, 1, false, 1)
	view.call("show_kill", hud, 1, 1003, 0, false, 1)
	view.call("show_kill", hud, 1004, 1, 1, false, 1)
	# 킬스트릭: 4킬로 UAV와 카운터 UAV를 얻고 UAV를 쓴다(카운터 UAV는 준비된 채로 둔다).
	var streaks: Object = _game.get("_streaks")
	var peers: Dictionary = _game.get("_peers")
	if streaks != null and peers.has(1):
		for kill in 4:
			streaks.call("on_kill", peers[1], {})
		streaks.call("use", peers[1], "uav")
	# 킬 컨펌드면 내 앞에 적 군번줄과 아군 군번줄을 하나씩 떨어뜨린다.
	var rules: Object = _game.get("_rules")
	if rules != null and rules.get("tags") != null and peers.has(1):
		var ahead := -(player as Node3D).global_transform.basis.z
		var side := ahead.cross(Vector3.UP)
		var feet := (player as Node3D).global_position
		var team := int(peers[1]["team"])
		rules.get("tags").call("drop", feet + ahead * 4.0 + side * 0.8, 1 - team)
		rules.get("tags").call("drop", feet + ahead * 7.0 - side * 1.5, team)
	hud.call("show_hit", true, false)
	hud.call("flash_damage")
	hud.call("set_damage_marks", [[0.8, 1.0]])


## 상대 카운터 UAV에 미니맵이 막힌 모습. 다음 캡처 전에 되돌린다.
func _jam_me() -> void:
	var streaks: Object = _game.get("_streaks")
	var peers: Dictionary = _game.get("_peers")
	if streaks == null or not peers.has(1):
		return
	var jam: Array = streaks.get("jam_left")
	jam[int(peers[1]["team"])] = 3.0


## 내 앞 35 m에 우리 편 공습을 부른다(제트기와 폭발이 화면에 들어오게).
func _call_strike() -> void:
	var streaks: Object = _game.get("_streaks")
	var peers: Dictionary = _game.get("_peers")
	var player: Node3D = _game.call("local_player")
	if streaks == null or player == null or not peers.has(1):
		return
	var ahead := -player.global_transform.basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var points: Array = []
	for index in 5:
		var at := player.global_position + ahead * (25.0 + index * 5.0)
		points.append(Vector3(at.x, 0.0, at.z))
	streaks.call("call_strike", 1, int(peers[1]["team"]), points)


## 적 봇 하나를 내 앞 오른쪽 14 m에 두고 그 봇이 나를 헤드샷으로 쓰러뜨린다(데스캠이 돌아 비춘다).
func _die() -> void:
	var player: Node3D = _game.call("local_player")
	var peers: Dictionary = _game.get("_peers")
	if player == null or not peers.has(1):
		return
	for id: int in peers:
		if int(peers[id]["team"]) == int(peers[1]["team"]):
			continue
		var ahead := -player.global_transform.basis.z
		ahead.y = 0.0
		var side := ahead.normalized().cross(Vector3.UP)
		var killer: Node3D = peers[id]["player"]
		killer.global_position = player.global_position + ahead.normalized() * 12.0 + side * 7.0
		peers[1]["protected"] = 0.0
		var combat: Object = _game.get("_combat")
		var hit_at := player.global_position + Vector3.UP * 1.6
		combat.call("apply_damage", id, 1, 1000.0, true, hit_at)
		return


func _pause(paused: bool) -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	if _game.call("pause_menu") == null:
		_game.call("_add_pause_menu")
	if player.get("touch") != null:
		player.call("set_paused", paused)
	else:
		player.set("require_mouse_capture", paused)


## 판이 끝난 화면: 세션을 멈추고 결과와 점수판을 직접 그린다.
func _show_result() -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	_game.process_mode = Node.PROCESS_MODE_DISABLED
	var view: Object = _game.get("_view")
	var hud: Node = player.get("hud")
	# 경기는 멈춰도 HUD는 실제처럼 돌아야 한다(결과가 뜨면 터치 버튼이 흐려진다).
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	# 점수판 줄을 먼저 받아야 결과 화면에 상위 3명이 나온다(실제로는 매 프레임 둘 다 부른다).
	var rows: Array = [
		[1, 0, 14, 6, false, "Soldier3777", 2150, 3], [1001, 0, 9, 7, true, "Viper", 1100, 1],
		[1002, 1, 8, 9, true, "Rook", 1000, 2], [1003, 1, 11, 8, true, "Ghost", 1300, 0],
	]
	view.call("show_scores", hud, rows, 1, true)
	view.call("show_match", hud, [0, 30, 24, 0.0, true, 14, 6, true])


func _finish() -> void:
	for key: String in _saved:
		if str(_saved[key]) == "":
			Settings.forget(key)
		else:
			Settings.write(key, _saved[key])
	get_tree().quit()
