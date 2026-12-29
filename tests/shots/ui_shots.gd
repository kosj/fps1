extends Node
## UI 화면 캡처: 실제 게임 장면을 띄워 메뉴와 경기 화면의 여러 상태를 PNG로 저장한다(디자인 확인용).
##
##   xvfb-run -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 \
##     --resolution 1280x720 res://tests/shots/ui_shots.tscn -- --shot=menu --out=/tmp/ui
##   ... --resolution 1688x780 ... -- --shot=hud --phone --bots=5 --mode=dom --out=/tmp/ui
##   ... --resolution 494x1069 ... -- --shot=menu --phone --out=/tmp/ui
##
## --phone: 휴대폰처럼(터치 조작, UI 150%) 보이게 한다. 1688x780 창은 가로 휴대폰(844x390)의 두 배다.
## 세로로 긴 창(위의 마지막 줄)은 세워 든 휴대폰이고 파일 이름이 portrait_로 시작한다.
## 메뉴: menu(처음 하는 사람), menu_again(다시 온 사람), menu_custom(규칙 화면),
## menu_custom_weapons(다른 묶음), menu_online, menu_career, settings_<탭>(모든 탭. 긴 탭은 _end도), loadout,
## loadout_kit(장비와 킬스트릭), loading(맵을 받는 화면), 그리고 --phone이면 touch_editor(터치 단추 자리 바꾸기).
## 경기: start(CLICK TO PLAY), hud, calls(팀 신호), call_wheel(말 바퀴), hud_<색>(색 조합마다),
## ads(홀로그래픽 + 소음기 + 확장 탄창), ads_reddot(레드 닷 + 보정기), low_health, jammed, airstrike,
## death(데스캠과 사망 카드), death_follow(1초 뒤), scoreboard, pause, result.
## 화면 하나하나의 배치 검사는 tests/ui/ui_check.tscn이 한다. 여기서는 실제 경기 위에 얹힌 모습을 본다.
## --skip-draw --fixed-fps 60: 찍기 직전에만 그려 소프트웨어 렌더링에서도 빨리 끝난다.
## --fast: 3D 화면만 낮은 해상도로 그린다(UI 확인용. UI는 그대로 선명하다).
## 설정은 따로 둔 파일(STORE)을 쓰므로 내 설정은 그대로다.

const STORE := "user://ui_shots.cfg"
const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Options := preload("res://game/core/options.gd")
const LoadingScreen := preload("res://game/ui/loading_screen.gd")
const TouchEditor := preload("res://game/ui/menu/touch_editor.gd")
const Participant := preload("res://game/net/participant.gd")
## 설정의 탭들. 휴대폰에는 keys가, 컴퓨터에는 touch가 없다.
const SETTINGS_TABS := ["controls", "keys", "touch", "video", "audio", "hud", "credits"]
## 터치 단추를 누를 때 쓰는 손가락 번호.
const FINGER := 7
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
var _steps: Array = []
var _wait := 0.0
var _panel: Node


func _ready() -> void:
	_args = LaunchArgs.parse()
	_out = str(_args.get("out", _out))
	DirAccess.make_dir_recursive_absolute(_out)
	var phone := _args.has("phone")
	_prefix = "phone_" if phone else "desktop_"
	var window := get_window().size
	if phone and window.y > window.x:
		_prefix = "portrait_"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE))
	Settings.path = STORE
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
			[0.1, _forget_offer],
			[0.6, _snap.bind("menu_again")],
			[0.1, _menu_section.bind("custom")],
			[0.6, _snap.bind("menu_custom")],
			[0.1, _custom_preset.bind(9, 3)],
			[0.6, _snap.bind("menu_custom_weapons")],
			[0.1, _menu_section.bind("online")],
			[0.6, _snap.bind("menu_online")],
			[0.1, _menu_section.bind("career")],
			[0.6, _snap.bind("menu_career")],
			[0.1, _menu_section.bind("settings")],
		]
		for tab: String in SETTINGS_TABS:
			if tab == ("keys" if phone else "touch"):
				continue
			_steps.append([0.1, _settings_tab.bind(tab)])
			_steps.append([0.6, _snap.bind("settings_" + tab)])
			if tab == ("touch" if phone else "controls"):
				_steps.append([0.1, _settings_end])
				_steps.append([0.6, _snap.bind("settings_%s_end" % tab)])
		if phone:
			_steps.append([0.1, _cover.bind(TouchEditor)])
			_steps.append([0.6, _snap.bind("touch_editor")])
			_steps.append([0.1, _uncover])
		_steps.append_array([
			[0.1, _menu_section.bind("play")],
			[0.1, _open_loadout],
			[0.8, _snap.bind("loadout")],
			[0.1, _open_kit],
			[0.5, _snap.bind("loadout_kit")],
			[0.1, _show_loading],
			[0.6, _snap.bind("loading")],
			[0.1, _finish],
		])
	else:
		_steps = [
			[0.5, _brief],
			[2.5, _snap.bind("start")],
			[0.1, _pause.bind(false)],
			[0.1, _hold_zone_a],
			[0.1, _fit.bind(RIFLE_BUILD)],
			[7.0, _fill_hud],
			[0.6, _snap.bind("hud")],
			[0.1, _call_team],
			[0.7, _snap.bind("calls")],
			[0.1, _wheel.bind(true)],
			[0.5, _snap.bind("call_wheel")],
			[0.1, _wheel.bind(false)],
			[0.1, _palette.bind("blue_orange")],
			[0.6, _snap.bind("hud_blue_orange")],
			[0.1, _palette.bind("blue_yellow")],
			[0.6, _snap.bind("hud_blue_yellow")],
			[0.1, _palette.bind("standard")],
			[0.1, _aim.bind(true)],
			[0.8, _snap.bind("ads")],
			[0.1, _aim.bind(false)],
			[0.1, _fit.bind(RED_DOT_BUILD)],
			[0.6, _aim.bind(true)],
			[0.8, _snap.bind("ads_reddot")],
			[0.1, _aim.bind(false)],
			[0.1, _hurt],
			[0.8, _snap.bind("low_health")],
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


## 처음 하는 사람에게만 뜨는 사격장 안내를 닫는다.
func _forget_offer() -> void:
	_game.call("menu").call("section", "play").call("_dismiss")


func _settings_tab(tab: String) -> void:
	_game.call("menu").call("section", "settings").call("show_tab", tab)


## 긴 탭의 맨 아래(모두 되돌리기 단추가 있는 곳).
func _settings_end() -> void:
	var section: Object = _game.call("menu").call("section", "settings")
	(section.get("_scroll") as ScrollContainer).scroll_vertical = 100000


func _cover(screen: GDScript) -> void:
	_panel = screen.new()
	_game.call("menu").add_child(_panel)


func _uncover() -> void:
	_panel.queue_free()
	_panel = null


func _show_loading() -> void:
	var screen := LoadingScreen.new()
	add_child(screen)
	screen.setup("harbor", "DOMINATION")
	screen.progress = 0.64


func _open_loadout() -> void:
	var menu: Node = _game.call("menu")
	if menu != null:
		_panel = menu.call("open_loadout")


func _open_kit() -> void:
	if _panel != null:
		_panel.call("open_kit")


## 경기 중에 소총 부착물을 바꾼다(build는 빌드 코드).
func _fit(build: int) -> void:
	var player: Node = _game.call("local_player")
	if player != null:
		player.call("set_primary", Attachments.pack(0, build))


## 판에 막 들어온 모습: 아직 조작을 시작하지 않아 CLICK TO PLAY가 뜬다.
func _brief() -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	_game.call("_add_pause_menu")
	_pause(true)


## 정조준을 켜거나 끈다. 터치 조작은 입력 액션이 아니라 화면의 AIM 단추만 읽는다.
## 내가 보는 곳을 핑하고, 우리 편 봇 하나가 적을 알리고 하나가 도움을 청한 것처럼 보인다.
func _call_team() -> void:
	var player: Node3D = _game.call("local_player")
	if player == null:
		return
	var radio := _game.get_node("TeamRadio")
	radio.call("say", 0)
	var mates := _bots(true)
	var ahead := -player.global_transform.basis.z
	var side := ahead.cross(Vector3.UP)
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	radio.call("tell", [mates[0], 0, peers[mates[0]].name, "",
		player.global_position + ahead * 22.0 + side * 6.0])
	radio.call("tell", [mates[1], 6, peers[mates[1]].name, "", player.global_position - ahead * 14.0])


## 말 바퀴를 열어 오른쪽을 가리킨다.
func _wheel(on: bool) -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	var calls: Object = (player.get("input") as Object).get("calls")
	if on:
		calls.call("press")
		calls.call("tick", 1.0)
		calls.call("steer", Vector2(40.0, 0.0))
	else:
		calls.call("cancel")


func _aim(on: bool) -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	var touch: Object = player.get("touch")
	if touch != null:
		# 누를 때마다 켜고 끄는 단추라 켤 때와 끌 때 똑같이 한 번 누른다.
		var at: Vector2 = touch.call("places")["aim"][0]
		touch.call("handle_touch", FINGER, at, true)
		touch.call("handle_touch", FINGER, at, false)
	elif on:
		Input.action_press("aim")
	else:
		Input.action_release("aim")


## 색 조합을 바꾸고(일시 정지 화면에서 바꾼 것처럼), 뜰 때의 색을 그대로 쓰는 킬 로그를 새로 띄운다.
func _palette(name_of: String) -> void:
	Options.store("palette", name_of)
	var player: Node = _game.call("local_player")
	if player == null:
		return
	_game.call("_recolor_avatars")
	var hud: Node = player.get("hud")
	var view: Object = _game.get("_view")
	var foes := _bots(false)
	var own := int(view.get("own_team"))
	view.call("show_kill", hud, 1, foes[0], own, false, 1)
	view.call("show_kill", hud, foes[1], _bots(true)[0], 1 - own, false, 1)
	view.call("show_kill", hud, foes[0], 1, 1 - own, false, 1)


## 적에게 맞아 체력이 조금만 남은 모습.
func _hurt() -> void:
	var player: Node3D = _game.call("local_player")
	if player != null:
		(_game.get("_combat") as Object).call("apply_damage", _bots(false)[0], 1,
			float(player.get("health")) - 18.0, false, player.global_position + Vector3.UP * 1.2)


## 경기 화면 캡처용: 내 플레이어를 거점 A(맵 가운데 줄)로 옮기고 맞지 않게 한다.
## 미니맵에 맵 구조와 아군·적 표시가 넉넉히 보이고, 캡처 전에 죽지 않는다.
func _hold_zone_a() -> void:
	var player: Node3D = _game.call("local_player")
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	var map: Node = _game.get("_map")
	if player == null or not peers.has(1) or map == null or not map.has_method("capture_zones"):
		return
	peers[1].protected = 1.0e6
	var zones: Array = map.call("capture_zones")
	# 하드포인트는 B가 먼저 열리므로 B에 선다.
	var rules: Object = _game.get("_rules")
	var index := 1 if rules != null and str(rules.get("mode")) == "hp" else 0
	player.global_position = (zones[index][1] as Vector3) + Vector3.UP * 0.2


## 우리 편(ours) 또는 적 봇들의 번호.
func _bots(ours: bool) -> Array:
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	return peers.keys().filter(func(id: int) -> bool:
		return id != 1 and (peers[id].team == peers[1].team) == ours)


## 킬 로그, 경험치 알림, 피격 표시처럼 잠깐 뜨는 것들을 한꺼번에 띄운다.
func _fill_hud() -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	var view: Object = _game.get("_view")
	var hud: Node = player.get("hud")
	# 첫 킬(FIRST BLOOD), 우리 편을 죽인 적을 곧바로(DOUBLE KILL, AVENGER), 그리고 내가 죽는다.
	var foes := _bots(false)
	var own := int(view.get("own_team"))
	view.call("show_kill", hud, 1, foes[0], own, true, 1)
	view.call("show_kill", hud, foes[1], _bots(true)[0], 1 - own, false, 1)
	view.call("show_kill", hud, 1, foes[1], own, false, 1)
	view.call("show_kill", hud, foes[2 % foes.size()], 1, 1 - own, false, 1)
	# 킬스트릭: 4킬로 UAV와 카운터 UAV를 얻고 UAV를 쓴다(카운터 UAV는 준비된 채로 둔다).
	var streaks: Object = _game.get("_streaks")
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	if streaks != null and peers.has(1):
		for kill in 4:
			streaks.call("on_kill", peers[1], Participant.new())
		streaks.call("use", peers[1], "uav")
	# 킬 컨펌드면 내 앞에 적 군번줄과 아군 군번줄을 하나씩 떨어뜨린다.
	var rules: Object = _game.get("_rules")
	if rules != null and rules.get("tags") != null and peers.has(1):
		var ahead := -(player as Node3D).global_transform.basis.z
		var side := ahead.cross(Vector3.UP)
		var feet := (player as Node3D).global_position
		var team := peers[1].team
		rules.get("tags").call("drop", feet + ahead * 4.0 + side * 0.8, 1 - team)
		rules.get("tags").call("drop", feet + ahead * 7.0 - side * 1.5, team)
	hud.call("show_hit", true, false, 46.0, false)
	hud.call("flash_damage")
	hud.get("crosshair").set("damage_marks", [[0.8, 1.0]])


## 상대 카운터 UAV에 미니맵이 막힌 모습. 다음 캡처 전에 되돌린다.
func _jam_me() -> void:
	var streaks: Object = _game.get("_streaks")
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	if streaks == null or not peers.has(1):
		return
	var jam: Array = streaks.get("jam_left")
	jam[peers[1].team] = 3.0


## 내 앞 35 m에 우리 편 공습을 부른다(제트기와 폭발이 화면에 들어오게).
func _call_strike() -> void:
	var streaks: Object = _game.get("_streaks")
	var peers: Dictionary[int, Participant] = _game.get("_peers")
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
	streaks.call("call_strike", 1, peers[1].team, points)


## 적 봇 하나를 내 앞 오른쪽 14 m에 두고 그 봇이 나를 헤드샷으로 쓰러뜨린다(데스캠이 돌아 비춘다).
func _die() -> void:
	var player: Node3D = _game.call("local_player")
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	if player == null or not peers.has(1):
		return
	for id: int in peers:
		if peers[id].team == peers[1].team:
			continue
		var ahead := -player.global_transform.basis.z
		ahead.y = 0.0
		var side := ahead.normalized().cross(Vector3.UP)
		var killer: Node3D = peers[id].player
		killer.global_position = player.global_position + ahead.normalized() * 12.0 + side * 7.0
		peers[1].protected = 0.0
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
		# 이미 뛰고 있던 판이므로 시작 안내(CLICK TO PLAY)가 아니라 일시 정지 화면이 떠야 한다.
		(_game.call("pause_menu") as Object).set("briefing", false)
	if player.get("touch") != null:
		player.call("set_paused", paused)
	else:
		player.set("require_mouse_capture", paused)


## 판을 끝낸다. 결과 화면은 실제 상태로 뜬다.
func _show_result() -> void:
	var player: Node = _game.call("local_player")
	if player == null:
		return
	player.set("require_mouse_capture", false)
	_game.set("_team_scores", [99, 62])
	# 점령전은 매 틱 제 점수로 덮어쓴다.
	var domination: Object = (_game.get("_rules") as Object).get("domination")
	if domination != null:
		domination.set("scores", [99.0, 62.0])
	(_game.get("_clock") as Object).set("time_left", 0.05)


func _finish() -> void:
	get_tree().quit()
