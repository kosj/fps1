extends RefCounted
## ui_check가 띄우는 화면의 목록과 상태. 진짜 화면 스크립트를 그대로 쓰고 경기 상태만 꾸며 넣는다.
## 화면을 새로 만들면 여기에 이름을 더한다.

const Settings := preload("res://game/core/settings.gd")
const MainMenu := preload("res://game/ui/main_menu.gd")
const LoadoutPanel := preload("res://game/ui/loadout_panel.gd")
const TouchEditor := preload("res://game/ui/menu/touch_editor.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const Progression := preload("res://game/core/progression.gd")
const PauseMenu := preload("res://game/ui/pause_menu.gd")
const Hud := preload("res://game/ui/hud.gd")
const AreaLabel := preload("res://game/ui/hud/area_label.gd")
const XpFeed := preload("res://game/ui/xp_feed.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const ResultScreen := preload("res://game/ui/hud/result_screen.gd")
const InputReader := preload("res://game/player/input_reader.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const BombPrompt := preload("res://game/ui/hud/bomb_prompt.gd")
const BombView := preload("res://game/match/bomb_view.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
const ServerProbe := preload("res://game/net/server_probe.gd")
const SpectateBar := preload("res://game/ui/hud/spectate_bar.gd")
const Career := preload("res://game/match/career.gd")
const Challenges := preload("res://game/match/challenges.gd")
const CareerData := preload("res://game/ui/menu/career_data.gd")
const LoadingScreen := preload("res://game/ui/loading_screen.gd")
const ConnectScreen := preload("res://game/ui/connect_screen.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const DrillCard := preload("res://game/ui/hud/drill_card.gd")
const DrillRules := preload("res://game/ui/hud/drill_rules.gd")
const ServerCard := preload("res://game/ui/menu/server_card.gd")
const FriendsDialog := preload("res://game/ui/menu/friends_dialog.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const ScreenRules := preload("res://tests/ui/screen_rules.gd")
const MENU := [
	"menu_play", "menu_play_new", "menu_online", "menu_online_down",
	"menu_online_ready", "menu_online_empty", "menu_online_old", "menu_online_waking",
	"menu_custom", "menu_custom_rounds", "menu_custom_players",
	"menu_loadout", "menu_loadout_locked", "menu_loadout_kit",
	"menu_career", "menu_career_goals", "menu_career_record", "menu_career_weapons",
	"menu_career_backup", "menu_notice",
]
const PAUSE := [
	"pause_briefing", "pause_match", "pause_match_online", "pause_join", "pause_controls",
	"pause_loadout", "pause_settings", "pause_custom", "pause_propose",
]
const HUD := [
	"hud_tdm", "hud_dom", "hud_hp", "hud_start", "hud_dead", "hud_dead_board", "hud_board",
	"hud_solo_board", "hud_online_board", "hud_result", "hud_result_online", "hud_range",
	"hud_range_done", "hud_watch", "hud_bomb", "hud_calls",
]
const WAIT := ["loading", "connecting", "friends"]
const NAMES := ["SilverFalcon77", "Moss", "Kestrel_Actual", "Bram", "Night Heron", "Ilse", "Tor",
	"WWWWWWWWWWWWWW", "Ada", "Quill", "Rook", "Vesper"]
const SETTINGS_TABS := ["controls", "keys", "video", "audio", "hud", "credits"]

var _port: SubViewport
var _touch := false
var _node: Node
var _hud: Hud
var _pad: TouchControls


func _init(port: SubViewport, touch: bool) -> void:
	_port = port
	_touch = touch


static func names(touch: bool) -> Array:
	var list: Array = MENU.duplicate()
	for tab: String in SETTINGS_TABS:
		if tab != "keys" or not touch:
			list.append("settings_" + tab)
	if touch:
		list.append_array(["settings_touch", "touch_editor"])
	list.append("loadout_panel")
	for group: Array in [PAUSE, HUD, WAIT]:
		for screen: String in group:
			if screen != "pause_briefing" or not touch:
				list.append(screen)
	return list


func show(screen: String) -> void:
	var xp := 2700
	if screen.begins_with("menu_career"):
		xp = 330000
		CareerData.sample = career_sample()
		Settings.write(CallingCard.TITLE_KEY, "SHARPSHOOTER")
		Settings.write(CallingCard.CARD_KEY, "ember")
	Settings.write(Progression.XP_KEY, 0 if screen.ends_with("_locked") or screen.ends_with("_new")
		else xp)
	if screen.begins_with("menu_") or screen.begins_with("settings_"):
		_show_menu(screen)
	elif screen == "loadout_panel":
		_node = LoadoutPanel.new()
		_port.add_child(_node)
	elif screen == "touch_editor":
		_node = TouchEditor.new()
		_port.add_child(_node)
	elif screen.begins_with("pause_"):
		_show_pause(screen.trim_prefix("pause_"))
	elif screen.begins_with("hud_"):
		_show_hud(screen.trim_prefix("hud_"))
	elif screen == "loading":
		var loading := LoadingScreen.new()
		_port.add_child(loading)
		loading.setup("refinery", "KILL CONFIRMED")
		loading.progress = 0.42
		loading.offer_back()
	elif screen == "friends":
		_port.add_child(FriendsDialog.new())
	elif screen == "connecting":
		var waiting := ConnectScreen.new()
		_port.add_child(waiting)
		waiting.show_wait(31.0)


## 배치가 자리 잡은 뒤 한 번 더 바꿀 것.
func settle(_screen: String) -> void:
	pass


## 컨트롤 트리에 없는 것(직접 그리는 HUD 칸과 터치 단추)의 겹침과 넘침.
func extra_problems(canvas: Vector2) -> PackedStringArray:
	var found := PackedStringArray()
	if _node is MainMenu:
		ScreenRules.check_maps(found, _node, canvas)
	if _hud == null:
		return found
	if _hud.is_result_open():
		ScreenRules.check_rewards(found, _hud.result)
		return found
	ScreenRules.check_center(found, _hud, canvas)
	var rects := hud_rects(_hud)
	var inset := UiScreen.insets(_port.get_child(0))
	var safe := Rect2(Vector2(inset.x, inset.y),
		canvas - Vector2(inset.x + inset.z, inset.y + inset.w)).grow(1.0)
	var names: Array = rects.keys()
	for index in names.size():
		var rect: Rect2 = rects[names[index]]
		if not safe.encloses(rect):
			found.append("hud %s leaves the safe area: %s" % [names[index], rect])
		for other in index:
			var shared := rect.intersection(rects[names[other]])
			if shared.size.x > 1.5 and shared.size.y > 1.5:
				found.append("hud %s overlaps %s by %s" % [names[index], names[other],
					shared.size.ceil()])
		if rect.intersects(Rect2(canvas * 0.5 - Vector2(40, 40), Vector2(80, 80))) \
				and not str(names[index]) in ["scoreboard", "banner", "notices"]:
			found.append("hud %s covers the crosshair" % names[index])
		if _pad != null:
			_check_touch(found, names[index], rect)
	return found


func _check_touch(found: PackedStringArray, part: String, rect: Rect2) -> void:
	var places := _pad.places()
	for button: String in places:
		if _pad.covered and not button in TouchControls.ALWAYS:
			continue
		var center: Vector2 = places[button][0] + _pad.position
		var near := center.clamp(rect.position, rect.end)
		if near.distance_to(center) < float(places[button][1]) - 1.0:
			found.append("hud %s is under the %s button" % [part, button])


## 지금 보이는 HUD 칸의 자리(이름 -> 사각형).
static func hud_rects(hud: Hud) -> Dictionary:
	var rects := {}
	var parts: Dictionary = hud._parts.duplicate()
	parts.erase("top")
	parts["area"] = hud._root.find_children("*", "Control", false, false).filter(
		func(node: Node) -> bool: return node is AreaLabel)[0]
	parts.merge({"score": hud._score, "notices": hud._notices._panel, "banner": hud.banner,
		"scoreboard": hud._scoreboard})
	for feed in hud.get_tree().get_nodes_in_group(&"hud_popups"):
		if hud.is_ancestor_of(feed) and feed.visible:
			parts["awards"] = feed._awards
	for child in hud.get_children():
		if child is BombPrompt:
			parts["prompt"] = child
	for part: String in parts:
		var node: Control = parts[part]
		if node == null or not node.is_visible_in_tree() or node.modulate.a < 0.05:
			continue
		if node.get_parent() is Control and (node.get_parent() as Control).modulate.a < 0.05:
			continue
		if node.size.x > 1.0 and node.size.y > 1.0:
			rects[part] = node.get_global_rect()
	return rects


## 경기 화면 뒤에 까는 밝은 맵 사진(글자가 읽히는지 그림으로 볼 때).
func _add_picture() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -10
	_port.add_child(layer)
	var picture := TextureRect.new()
	picture.texture = load("res://game/ui/maps/outpost.jpg")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(picture)


## 가짜 플레이어 밑에 진짜 HUD를 달고, 터치면 진짜 터치 조작도 단다.
func _add_player() -> FakePlayer:
	_add_picture()
	_port.add_child(FakeMap.new())
	var player := FakePlayer.new()
	player.hud = Hud.new()
	player.add_child(player.hud)
	_port.add_child(player)
	_hud = player.hud
	var feed := XpFeed.new()
	_hud.add_child(feed)
	_hud.move_child(feed, 0)
	player.input.calls.enabled = true
	_hud.calls.wheel.input = player.input.calls
	if _touch:
		_pad = TouchControls.new()
		_pad.calls = player.input.calls
		_hud.add_child(_pad)
		_hud.use_touch_layout(_pad)
		player.touch = _pad
	else:
		_hud.use_touch_layout(null)
	return player


func _show_pause(screen: String) -> void:
	var player := _add_player()
	_hud.follow(info({"mode": "dom", "limit": 150, "own": 86, "other": 112, "next": {"proposal": [
		CustomCode.encode(CustomPresets.rules(3)), "WWWWWWWWWWWWWW", 1, 7]}}))
	var pause := PauseMenu.new()
	pause.visible = false
	pause.local_player = func() -> FakePlayer: return player
	pause.briefing = screen == "briefing"
	if screen == "custom":
		var rules := CustomRules.new()
		rules.custom = true
		pause.custom_rules = func() -> CustomRules: return rules
	var online := screen in ["propose", "match_online"]
	if online:
		pause.propose = func(_code: String) -> void: pass
		pause.mute = func(_id: int, _on: bool) -> void: pass
	pause.standings = func() -> Dictionary:
		return {"lines": lines(6, online), "team": 0, "solo": false, "objective": "CAPS",
			"friends": [[2, NAMES[0]], [4, NAMES[4]]]}
	if screen == "join":
		var probe := ServerProbe.new()
		probe.state = ServerProbe.READY
		pause.waited_server = probe
	_port.add_child(pause)
	pause.visible = true
	if screen in ["controls", "loadout", "settings", "propose"]:
		pause.show_tab(screen)
	_node = pause


## 사격장: 점수판 자리에 단계 카드가 온다. 절반쯤 한 모습과 다 한 모습.
func _show_range(done: bool) -> void:
	DrillRules.forget()
	_hud.set_weapon(3, 0)
	_hud.set_ammo(30, 30)
	_hud.set_health(100.0, 100.0)
	_hud.set_grenades(2, 1)
	_hud.drill = DrillCard.new()
	var seen := {"walked": 9.0, "turned": 4.0, "aim": true, "fire": true, "reload": true}
	if done:
		seen.merge({"slide": true, "throw": true})
	_hud.drill.follow(seen, 0.0)
	_hud.drill.follow(seen, DrillCard.PRAISE + 0.1)
	_hud.crosshair.damage_marks = [[0.0, 1.0, 1.0]]


func _show_hud(state: String) -> void:
	_add_player()
	if state.begins_with("range"):
		_show_range(state == "range_done")
		return
	_hud.show_fps = true
	_hud.crosshair.damage_marks = [[0.0, 1.0, 1.0], [1.9, 0.8, 0.4]]
	_hud.set_weapon(3, 0)
	_hud.set_ammo(4, 30)
	_hud.set_health(64.0, 100.0)
	_hud.set_grenades(2, 1)
	_hud.streaks.set_status([4, 3, 0.0, 0.0, 0.0, 0.0, []])
	for index in 5:
		_hud.add_kill(NAMES[index], UiStyle.ally(), NAMES[7 - index], UiStyle.enemy(),
			index == 1, index == 2)
	var mode: String = {"dom": "dom", "hp": "hp", "dead_board": "dom", "board": "hp",
		"solo_board": "ffa", "result": "dom", "start": "kc", "bomb": "bomb"}.get(state, "tdm")
	var data := info({"mode": mode, "limit": 150 if mode == "dom" else 45})
	_hud.set_match_score(128, 97, 251, data["limit"], ModeLine.text(mode, data["limit"], {}))
	if mode == "dom":
		_hud.set_zones([["A", UiStyle.ally(), true, UiStyle.ally(), 0.0],
			["B", UiStyle.enemy(), true, UiStyle.ally(), 0.6],
			["C", UiStyle.NEUTRAL, false, UiStyle.NEUTRAL, 0.0]])
	if mode == "hp":
		_hud.hill.visible = true
	match state:
		"tdm":
			_hud.show_notice(_hud.streaks.ready_text("airstrike"), "")
			_award()
		"dom":
			_hud.show_notice("Sniper rifle unlocked", "Level 3")
			_award()
		"hp":
			_hud.hill.set_state("B", "CONTESTED", UiStyle.ally(), true, 34, 0.6, "")
			_tip("objective", mode)
		"start":
			_hud.banner.show_state(mode, 25, {"start": 3.0})
		"bomb":
			_hud.hill.visible = true
			_hud.hill.set_state("B", BombView.duty(false, 1, "B"), UiStyle.enemy(), true, 34, 0.7,
				"", "N WAREHOUSE")
			var prompt := BombPrompt.new()
			_hud.add_child(prompt)
			# 터치 화면은 내가 해체할 수 있는 모습(재장전 단추가 DEFUSE), 나머지는 우리 편이 하는 모습.
			prompt.show_job(false, true, 0 if _touch else 2, 0.6)
			if _touch:
				_pad.job = prompt.job
			_hud.show_notice("BOMB PLANTED")
		"calls":
			_hud.calls.add([1001, TeamCalls.Kind.ENEMY, NAMES[7], "", Vector3.ZERO], false)
			_hud.calls.add([1, TeamCalls.Kind.ATTACK, NAMES[0], "B", Vector3.ZERO], true)
			_hud.calls.add([1002, TeamCalls.Kind.COMING, NAMES[2], "", Vector3.ZERO], false)
			var calls := _hud.calls.wheel.input
			calls.press()
			calls.tick(1.0)
			calls.steer(Vector2(40.0, 0.0))
		"watch":
			var bar := SpectateBar.new()
			_hud.add_child(bar)
			bar.show_watched("OUT OF LIVES", "WWWWWWWWWWWWWW", UiStyle.ally(), true, _touch)
			_hud.set_rule("watching", true)
			_hud.set_death(true, "")
	var online := state == "online_board"
	var board := state in ["dead_board", "board", "solo_board", "online_board"]
	if online:
		_hud.link.follow(0.4, 86, 0.0)
	if state.begins_with("dead"):
		_hud.set_scoreboard(board, lines(6), 0, "CAPS" if board else "")
		_hud.set_death(true, "WWWWWWWWWWWWWW", [1001, "gun", 3, 64, 23, true, 1], UiStyle.enemy(),
			badge(6))
		data["extra"]["respawn"] = 2.4
	if state.begins_with("result"):
		_hud.result.can_skip = true
		_hud.result.online = state == "result_online"
		data["custom"] = state == "result"
		data["extra"]["next"] = 9.0
		data["over"] = true
		data["next"] = {"map": "refinery", "mode": "dom", "lead": 0,
			"mine": 2 if state == "result_online" else -1, "votes": [2, 0, 1],
			"options": [["refinery", "dom"], ["compound", "tdm"], ["harbor", "gun"]]}
		if state == "result_online":
			data["next"]["proposal"] = [
				CustomCode.encode(CustomPresets.rules(3)), "WWWWWWWWWWWWWW", 1, 7]
		_hud.set_result("victory" if state == "result" else "defeat", 150, 97, [
			["SilverFalcon77", true, 2450, 21, 8, true, badge(2)],
			["WWWWWWWWWWWWWW", false, 1900, 17, 9, false, badge(6)],
			["Moss", true, 1500, 12, 11, false, 0]])
	if board or state.begins_with("result"):
		_hud.set_rule("solo", state == "solo_board")
		_hud.set_scoreboard(true, lines(6, online), 0, {"dom": "CAPS", "hp": "TIME"}.get(mode, ""))
	_hud.follow(data)
	if state.begins_with("result"):
		_hud.result._process(ResultScreen.READY_TIME + 0.1)


func _award() -> void:
	for feed in _port.get_tree().get_nodes_in_group(&"hud_popups"):
		if _port.is_ancestor_of(feed):
			feed.show_award("+100  KILL")
			feed.show_award("+50  HEADSHOT")
			feed.show_award("+150  DOUBLE KILL", true)


func _tip(hint: String, mode: String) -> void:
	_hud._tip.call("_show", hint, {"touch": _touch}, mode)
	_hud._tip.set("_shown", 1.0)
	_hud._tip.modulate.a = 1.0
	_hud._tip_left = 1000.0


## 점수판 줄: 팀마다 count명. online이면 봇이 아닌 사람 넷에게 핑이 있다.
static func lines(count: int, online := false) -> Array:
	var found: Array = []
	for index in count * 2:
		found.append([index % 2, NAMES[index], 21 - index, 8 + index, index == 2,
			index > 3 if online else index != 2, 2450 - index * 170, 65 + index * 7, 12 - index,
			18 + index * 91 if online and index < 4 else -1,
			badge(index) if index % 2 == 0 else 0])
	return found


## 사람마다 다른 레벨, 칭호(가장 긴 것부터), 명함.
static func badge(index: int) -> int:
	var titles := CallingCard.names_of("title")
	titles.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var cards := CallingCard.names_of("card")
	return CallingCard.pack(99 - index * 7, titles[index % titles.size()], cards[index % cards.size()])


## 한참 한 사람의 전적(가장 긴 글과 끝낸 과제가 섞이게).
static func career_sample() -> Dictionary:
	var career := Career.new()
	Challenges.refresh(career.challenges, 20450, 13)
	for item: Array in [["kills", 1240], ["deaths", 980], ["headshots", 260], ["matches", 118],
			["wins", 61], ["seconds", 31800], ["medals", 402], ["captures", 58], ["TRIPLE KILL", 4]]:
		career.count(item[0], item[1])
	for item: Array in [["best_streak", 14], ["best_kills", 31], ["longest_kill", 74]]:
		career.record(item[0], item[1])
	for index in 118:
		career.finish_match(["tdm", "dom", "kc", "ffa"][index % 4], index % 2 == 0)
	for index in 90:
		career.weapon_kill([0, 0, 2, 3][index % 4], index % 5 == 0, 12 + index)
	return career.summary()


## match_view.gd의 _hud_info와 같은 꼴.
static func info(changes: Dictionary) -> Dictionary:
	var data := {
		"mode": "tdm", "limit": 45, "map": "outpost", "own": 128,
		"other": 97, "over": false, "time": 251.0, "zones": [], "team": 0,
		"row": [1, 0, 21, 8, false, "SilverFalcon77", 2450, 5, 9, 410], "rank": 1, "players": 12,
		"objective": "CAPS", "medals": 6, "custom": false, "extra": {},
		"career": {"xp": 2700, "earned": 4650, "level": 3, "progress": [700, 1200],
			"next": CareerData.next_unlock(1000),
			"sources": [["KILL", 21, 2100], ["CHALLENGE", 1, 700], ["VICTORY", 1, 500],
				["HEADSHOT", 5, 250], ["CAPTURE", 5, 1000], ["DOUBLE KILL", 2, 100]],
			"unlocked": CareerData.Progression.rewards_at(3),
			"challenges": [["Capture 4 zones in Domination", 700]]},
	}
	data.merge(changes, true)
	return data


func _show_menu(screen: String) -> void:
	if screen == "menu_notice":
		MainMenu.notice = "The server is full. Try again in a few minutes."
	var menu := MainMenu.new()
	_port.add_child(menu)
	_node = menu
	if screen.begins_with("settings_"):
		menu.show_section("settings")
		menu.section("settings").show_tab(screen.trim_prefix("settings_"))
		return
	match screen:
		"menu_online", "menu_career", "menu_loadout":
			menu.show_section(screen.trim_prefix("menu_"))
		"menu_online_down", "menu_online_ready", "menu_online_empty", "menu_online_old", \
				"menu_online_waking":
			menu.show_section("online")
			_show_server(menu.section("online").card, screen.trim_prefix("menu_online_"))
		"menu_career_goals", "menu_career_record", "menu_career_weapons", "menu_career_backup":
			menu.show_section("career")
			menu.section("career").show_tab(
				["goals", "record", "weapons", "backup"].find(screen.trim_prefix("menu_career_")) + 1)
		"menu_custom":
			menu.custom.load_rules(CustomPresets.rules(3))
			menu.show_section("custom")
		"menu_custom_rounds":
			menu.custom.load_rules(CustomPresets.build({"mode": "bomb", "score": 3,
				"round_time": 180, "fuse": 60, "swap": 0}))
			menu.show_section("custom")
		"menu_custom_players":
			menu.custom.load_rules(CustomPresets.rules(9))
			menu.custom.rules.step("heal", 1)
			menu.custom.refresh()
			menu.custom.call("_show_tab", 1)
			menu.show_section("custom")
		"menu_loadout_locked":
			menu.open_loadout().pick(3)
		"menu_loadout_kit":
			menu.open_loadout().open_kit().press_streak("uav")


## 공용 서버의 답을 꾸며 넣는다. old는 답을 줄 줄 모르는 옛 서버다.
func _show_server(card: ServerCard, state: String) -> void:
	var facts := {"version": Protocol.VERSION, "people": 3, "seats": 12, "bots": 4, "mode": "bomb",
		"map": "refinery", "left": 221, "over": false, "custom": state == "ready", "room": false}
	match state:
		"ready":
			card.show_state("ready", facts, 48)
		"empty":
			facts.merge({"people": 0, "bots": 5, "mode": "dom", "map": "harbor"}, true)
			card.show_state("ready", facts, 212)
		"old":
			card.show_state("ready")
		_:
			card.show_state(state, {}, -1, 23.0)


## 미니맵이 그릴 맵.
class FakeMap:
	extends Node3D

	var arena_size := Vector2(48.0, 32.0)
	var layout_boxes: Array = [[Vector3(4, 1.5, 3), Vector3(6, 3, 2)], [Vector3(-9, 1, -5),
		Vector3(3, 2, 7)], [Vector3(12, 0.5, -8), Vector3(5, 1, 2)]]

	func _init() -> void:
		add_to_group(&"arena")


## 일시 정지 화면과 HUD가 읽는 만큼만 흉내 낸 플레이어.
class FakePlayer:
	extends Node3D

	var hud: Hud
	var touch: TouchControls
	var input := InputReader.new()
	var primary := 0
	var move_state := 0
	var require_mouse_capture := false

	func input_active() -> bool:
		return false

	func set_paused(_paused: bool) -> void:
		pass

	func horizontal_speed() -> float:
		return 0.0

	func is_sprinting() -> bool:
		return false
