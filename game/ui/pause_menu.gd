extends CanvasLayer
## 경기 중에 조작이 멈추면 뜨는 화면. 두 가지다.
## - 아직 시작 전(마우스를 못 잡았거나 결과 화면 다음): CLICK TO PLAY. 방식과 맵, 이기는 법, 주요 키를
##   보이고 아무 데나 누르면 시작한다.
## - 그 밖(Esc, 일시 정지 단추): PAUSED. 왼쪽에 할 일, 오른쪽에 이 판(이기는 법과 점수판)·조작법·로드아웃·설정.
## 결과 화면(hud/result_screen.gd)의 단추도 여기서 듣는다: 로드아웃을 고르면 이 화면이 그 위에 뜬다.
## 네트워크 대전은 멈추지 않으므로 화면만 가리고 조작을 쉰다. 설정은 바꾸는 대로 내 플레이어에 적용한다.

signal menu_requested
## 색 조합을 바꿨다. 이미 서 있는 병사들의 옷 색도 바꿔야 한다.
signal colors_changed

const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const Settings := preload("res://game/core/settings.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Catalog := preload("res://maps/catalog.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const LoadoutView := preload("res://game/ui/menu/loadout_view.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
const SettingsSection := preload("res://game/ui/menu/settings_section.gd")
const ControlsHelp := preload("res://game/ui/menu/controls_help.gd")
const MatchPage := preload("res://game/ui/menu/match_page.gd")
const CustomSection := preload("res://game/ui/menu/custom_section.gd")
const ProposeSection := preload("res://game/ui/menu/propose_section.gd")
const LiveSettings := preload("res://game/ui/menu/live_settings.gd")
const TouchEditor := preload("res://game/ui/menu/touch_editor.gd")
const ServerProbe := preload("res://game/net/server_probe.gd")
const Connector := preload("res://game/net/connector.gd")
const Invite := preload("res://game/ui/invite.gd")
## 시작하고 이만큼(초)은 브라우저가 마우스를 잡아 주기를 기다린다. 그래도 안 되면 CLICK TO PLAY를 띄운다.
const GRACE := 0.6
## 계속하기를 누른 뒤 이만큼(초) 동안 마우스 잡기를 되풀이해 청한다. 크롬은 Esc로 푼 직후 1초 남짓
## 거절하고, 누른 지 5초 안에는 다시 청할 수 있다.
const CAPTURE_TIME := 2.4
const CAPTURE_EVERY := 0.3
const TABS := [
	["match", "MATCH"], ["controls", "CONTROLS"], ["loadout", "LOADOUT"], ["settings", "SETTINGS"],
]
const LEAVE := "LEAVE MATCH"
const LEAVE_SURE := "SURE? LEAVE"
## 시작 화면에 보이는 키: [동작, 하는 일].
const FIRST_KEYS := [
	["fire", "Fire"], ["aim", "Aim"], ["reload", "Reload"], ["sprint", "Sprint"],
	["crouch", "Slide"], ["jump", "Jump, climb"], ["grenade", "Frag"], ["scoreboard", "Scores"],
]

## 지금의 내 플레이어를 돌려주는 함수(없으면 null). 세션이 넣어 준다.
var local_player := Callable()
## 주무기를 고르는 함수(번호 -> 바로 바뀌었는지). 세션이 넣어 준다.
var choose_primary := Callable()
## 지금 판이 커스텀 게임이면 그 규칙(CustomRules)을 돌려주는 함수. 아니면 null.
var custom_rules := Callable()
## 다음 판의 규칙 코드를 서버에 제안하는 함수. 접속했을 때만 있고, 그때 PROPOSE 탭이 생긴다.
var propose := Callable()
## 지금의 순위를 돌려주는 함수(match_view.gd의 standings).
var standings := Callable()
## 우리 편 한 사람의 신호를 끄거나 다시 듣는 함수. 접속했을 때만 있다.
var mute := Callable()
## 봇과 놀며 기다리는 공용 서버(ONLINE 판의 BOT MATCH WHILE YOU WAIT). 기다리지 않으면 null.
var waited_server: ServerProbe
var resume_button: Button
## 아직 한 번도 조작하지 못했는지(CLICK TO PLAY를 띄울 때인지).
var briefing := true

var _root: Control
var _shape := Vector3i(-1, -1, -1)
var _built_briefing := false
var _canvas := Vector2(1280.0, 720.0)
var _room := 0.0
var _content: VBoxContainer
var _tab := "controls"
var _tabs := {}
var _settings: SettingsSection
var _waited := 0.0
var _capture_left := 0.0
var _capture_next := 0.0
## 결과 화면에서 LOADOUT을 눌러 연 상태.
var _opened := false
## 신호를 끈 사람(match_page.gd).
var _muted := {}
## 공용 서버가 깨어났다고 알렸는지.
var _told := false


func _ready() -> void:
	layer = 10
	visibility_changed.connect(_on_visibility_changed)
	get_viewport().size_changed.connect(_on_resized)
	var probe: ServerProbe = ServerProbe.find(get_tree())
	if probe != null and probe.promised and not propose.is_valid():
		waited_server = probe


## 지금 이 화면이 떠야 하는지. 세션이 매 프레임 묻는다.
func wanted(player) -> bool:
	if not player.hud.result.requested.is_connected(_on_result_request):
		player.hud.result.requested.connect(_on_result_request)
	if _opened:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return true
	if player.input_active():
		briefing = false
		_waited = 0.0
		return false
	if player.hud.is_result_open():
		# 결과 화면이 마우스를 쓴다. 다음 판에서 마우스를 못 잡았으면 다시 CLICK TO PLAY부터.
		briefing = true
		_waited = 0.0
		return false
	return visible or not briefing or _waited > GRACE


func _process(delta: float) -> void:
	_tell_server_ready()
	if not visible:
		_waited = _waited + delta if _player() != null else 0.0
		return
	_try_capture(delta)


func _is_server_ready() -> bool:
	return is_instance_valid(waited_server) and waited_server.state == ServerProbe.READY


## 기다리던 공용 서버가 깨어나면 한 번 알린다. 들어가는 단추는 PAUSED 화면에 있다.
func _tell_server_ready() -> void:
	var player = _player()
	if _told or not _is_server_ready() or player == null or player.hud.is_result_open():
		return
	_told = true
	player.hud.show_notice("The server is ready. Pause to join it", "Online")


func _join_online() -> void:
	Connector.next = waited_server.address
	waited_server.stop()
	menu_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _capture_left > 0.0:
		return
	if event.is_action_pressed("ui_cancel") and not _is_editing():
		get_viewport().set_input_as_handled()
		resume()


## 게임으로 돌아간다. 마우스는 브라우저가 허락할 때까지 잠시 되풀이해 잡는다.
func resume() -> void:
	var player = _player()
	if _opened:
		_opened = false
		if player != null and player.hud.is_result_open():
			return
	if player != null and (player.touch != null or player.input.on_pad()):
		player.set_paused(false)
		return
	_capture_left = CAPTURE_TIME
	_capture_next = 0.0
	_try_capture(0.0)


func _try_capture(delta: float) -> void:
	if _capture_left <= 0.0:
		return
	_capture_left -= delta
	_capture_next -= delta
	if _capture_next <= 0.0:
		_capture_next = CAPTURE_EVERY
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _capture_left > 0.0:
		return
	# 끝내 잡지 못했고 터치 화면이 있으면 휴대폰으로 보고 터치 조작을 켠다
	# (기기 판단이 틀렸을 때 이 화면에 갇히지 않게).
	var player = _player()
	if player != null and player.touch == null and InputSetup.device == InputSetup.TOUCH:
		player.set_touch(true)
		player.set_paused(false)


func _on_visibility_changed() -> void:
	_capture_left = 0.0
	var player = _player()
	if player != null and player.hud != null:
		player.hud.behind_menu = visible
	if visible:
		_tab = "loadout" if _opened else str(_first_tabs()[0][0])
		_build()
	elif _root != null:
		remove_child(_root)
		_root.queue_free()
		_root = null
		_settings = null


func _on_resized() -> void:
	if visible and UiScreen.shape(UiScreen.view(self)) != _shape:
		_build.call_deferred()


func _build() -> void:
	if not visible or not is_inside_tree():
		return
	if _root != null:
		remove_child(_root)
		_root.queue_free()
	_canvas = UiScreen.view(self)
	_shape = UiScreen.shape(_canvas)
	_settings = null
	_tabs.clear()
	_root = MenuKit.shade(self, Color(0.01, 0.015, 0.02, 0.6 if briefing and not _opened else 0.86))
	_built_briefing = briefing and not _opened
	if _built_briefing:
		_build_briefing()
	else:
		_build_pause()


func _player():
	return local_player.call() if local_player.is_valid() else null


func _touch() -> bool:
	var player = _player()
	return Settings.touch_enabled() or (player != null and player.touch != null)


## 지금 판의 정보(hud.gd의 match_info): mode, limit, map, own, other.
func _info() -> Dictionary:
	var player = _player()
	return player.hud.match_info if player != null and player.hud != null else {}


# ---------------------------------------------------------------- CLICK TO PLAY


func _build_briefing() -> void:
	var short := UiScreen.is_short(_canvas)
	_root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.is_pressed():
			resume())
	_root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var column := UiStyle.column(6 if short else 12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)
	var info := _info()
	var mode := str(info.get("mode", ""))
	if not mode.is_empty():
		var small := short or UiScreen.is_narrow(_canvas)
		var title := UiStyle.label(ModeLine.title(mode), 44 if small else 64, Color.WHITE,
			UiStyle.display_font())
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(title)
		var goal := UiStyle.caption("%s  ·  %s" % [_map_title(info),
			ModeLine.goal(mode, int(info.get("limit", 0)))], UiStyle.TEXT, UiStyle.SIZE_S)
		goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		goal.custom_minimum_size.x = minf(_canvas.x - 60.0, 760.0)
		column.add_child(goal)
	else:
		column.add_child(UiStyle.label("SHOOTING RANGE", 44, Color.WHITE, UiStyle.display_font()))
	column.add_child(UiStyle.spacer(0.0, 4.0 if short else 14.0))
	var touch := _touch()
	resume_button = MenuKit.icon_button("TAP TO PLAY" if touch else "CLICK TO PLAY",
		"hand-pointer" if touch else "computer-mouse", "PrimaryButton")
	resume_button.custom_minimum_size = Vector2(320.0, 58.0 if short else 68.0)
	resume_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume_button.pressed.connect(resume)
	MenuKit.first_focus(resume_button)
	column.add_child(resume_button)
	column.add_child(UiStyle.spacer(0.0, 4.0 if short else 14.0))
	if not touch:
		column.add_child(_first_keys())
	var back := MenuKit.icon_button("MENU", "right-from-bracket", "GhostButton")
	back.pressed.connect(func() -> void: menu_requested.emit())
	var inset := UiScreen.insets(self)
	back.position = Vector2(inset.x + 16.0, inset.y + 12.0)
	_root.add_child(back)


func _first_keys() -> Control:
	var grid := GridContainer.new()
	grid.columns = 4 if _canvas.x > 700.0 else 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 8)
	for item: Array in FIRST_KEYS:
		var row := UiStyle.row(8)
		var cap := KeyCap.of_action(item[0])
		cap.custom_minimum_size.x = 48.0
		row.add_child(cap)
		row.add_child(UiStyle.label(item[1], UiStyle.SIZE_S))
		grid.add_child(row)
	return grid


func _map_title(info: Dictionary) -> String:
	var at := Catalog.names().find(str(info.get("map", "")))
	return Catalog.titles()[at] if at >= 0 else "Shooting range"


# ---------------------------------------------------------------- PAUSED


func _build_pause() -> void:
	var short := UiScreen.is_short(_canvas)
	var tall := _canvas.y > _canvas.x
	var wide := not short and not UiScreen.is_narrow(_canvas)
	var margin := MenuKit.page_margin(_root, self, Vector2(48.0, 34.0) if wide else Vector2(14, 10))
	var page := UiStyle.column(18 if wide else 8)
	page.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(page)
	page.add_child(_head(wide))
	var body: BoxContainer = UiStyle.column(10) if tall else UiStyle.row(28 if wide else 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	page.add_child(body)
	var side := 230.0 if wide else 190.0
	body.add_child(_actions(side, tall))
	var style := UiStyle.cut_box(Color(0.05, 0.055, 0.07, 0.9), 18, UiStyle.LINE, 1)
	var panel := UiStyle.panel(UiStyle.margins(style, 24, 18) if wide
		else UiStyle.margins(style, 12, 9))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(panel)
	_content = UiStyle.column(0)
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(_content)
	_room = _canvas.x - float(margin.get_theme_constant("margin_left")
		+ margin.get_theme_constant("margin_right")) - (48.0 if wide else 24.0)
	if not tall:
		_room -= side + 16.0 + (28.0 if wide else 12.0)
	show_tab(_tab)


func _head(wide: bool) -> Control:
	var row := UiStyle.row(16)
	row.add_child(UiStyle.label("LOADOUT" if _opened else "PAUSED", 52 if wide else 30,
		Color.WHITE, UiStyle.display_font()))
	var info := _info()
	var where := "SHOOTING RANGE"
	if info.has("mode"):
		where = "%s  ·  %s" % [ModeLine.title(str(info["mode"])), _map_title(info).to_upper()]
	var about := UiStyle.caption(where, UiStyle.TEXT_DIM, UiStyle.SIZE_S)
	about.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(MenuKit.trimmed(about, true))
	if info.has("own"):
		var score := UiStyle.row(10)
		score.add_child(UiStyle.label(str(info["own"]), UiStyle.SIZE_XL if wide else UiStyle.SIZE_L,
			UiStyle.ally(), UiStyle.display_font()))
		score.add_child(UiStyle.label("-", UiStyle.SIZE_L, UiStyle.TEXT_DIM, UiStyle.display_font()))
		score.add_child(UiStyle.label(str(info["other"]), UiStyle.SIZE_XL if wide else UiStyle.SIZE_L,
			UiStyle.enemy(), UiStyle.display_font()))
		row.add_child(score)
	return row


## 할 일: 계속하기, 오른쪽 판 고르기, 규칙 나누기, 나가기(두 번 눌러야 나간다).
func _actions(side: float, tall: bool) -> Control:
	var short := UiScreen.is_short(_canvas)
	var parts := MenuKit.scroll_column(4 if short else 8)
	var scroll: ScrollContainer = parts[0]
	var list: VBoxContainer = parts[1]
	scroll.size_flags_horizontal = Control.SIZE_FILL
	scroll.custom_minimum_size.x = side + 16.0
	resume_button = MenuKit.icon_button("RESUME", "play", "PrimaryButton")
	resume_button.custom_minimum_size.y = UiScreen.tap(50.0 if short else 58.0)
	resume_button.pressed.connect(resume)
	MenuKit.first_focus(resume_button)
	list.add_child(resume_button)
	if _drill() != null:
		var begin := MenuKit.icon_button("START MATCH", "forward")
		begin.custom_minimum_size.y = UiScreen.tap(44.0)
		begin.pressed.connect(_begin_match)
		list.add_child(begin)
	if _is_server_ready():
		var join := MenuKit.icon_button("JOIN ONLINE", "wifi")
		join.custom_minimum_size.y = UiScreen.tap(44.0)
		join.pressed.connect(_join_online)
		list.add_child(join)
	var tabs: BoxContainer = UiStyle.row(2) if tall else UiStyle.column(2)
	list.add_child(tabs)
	var group := ButtonGroup.new()
	var names := _first_tabs() + ([["propose", "PROPOSE"]] if _may_propose() else [])
	for tab: Array in names:
		var button := Button.new()
		button.text = tab[1]
		button.theme_type_variation = "TabButton" if tall or short else "NavButton"
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER if tall else HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = UiScreen.tap(40.0)
		button.pressed.connect(show_tab.bind(tab[0]))
		tabs.add_child(button)
		if tall and names.size() > 4:
			MenuKit.tighten(button)
		_tabs[tab[0]] = button
	var last: BoxContainer = UiStyle.row(8) if tall else UiStyle.column(6)
	last.size_flags_vertical = Control.SIZE_EXPAND_FILL if not tall else Control.SIZE_FILL
	last.alignment = BoxContainer.ALIGNMENT_END
	list.add_child(last)
	if _rules() != null:
		var share := MenuKit.icon_button("COPY RULES", "copy")
		share.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		share.pressed.connect(func() -> void:
			_share()
			(share.find_children("*", "Label", true, false)[1] as Label).text = "COPIED")
		last.add_child(share)
	if propose.is_valid() and Invite.possible():
		var invite := MenuKit.icon_button("INVITE", "link")
		invite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		invite.pressed.connect(func() -> void:
			MenuKit.rename(invite, "COPIED" if Invite.send(Connector.last) == Invite.COPIED
				else "INVITE"))
		last.add_child(invite)
	last.add_child(_leave_button())
	if tall:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_FILL
	return scroll


## 사격장의 단계 카드(사격장이 아니면 null).
func _drill() -> Node:
	var player = _player()
	return player.hud.drill if player != null and player.hud != null else null


## 사격장에서 바로 경기로. 누른 그 순간에 마우스를 잡아야 브라우저가 허락한다.
func _begin_match() -> void:
	if not _touch() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_drill().start()


func _leave_button() -> Button:
	var leave := MenuKit.icon_button(LEAVE_SURE, "right-from-bracket")
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text: Label = leave.find_children("*", "Label", true, false)[1]
	text.text = LEAVE
	leave.pressed.connect(func() -> void:
		if text.text == LEAVE_SURE:
			menu_requested.emit()
			return
		text.text = LEAVE_SURE
		text.add_theme_color_override("font_color", UiStyle.enemy()))
	leave.focus_exited.connect(func() -> void:
		text.text = LEAVE
		text.add_theme_color_override("font_color", UiStyle.TEXT))
	return leave


## 사격장에는 순위가 없다.
func _first_tabs() -> Array:
	return TABS if _info().has("mode") else TABS.slice(1)


## 오른쪽 판을 바꾼다(match, controls, loadout, settings).
func show_tab(tab: String) -> void:
	_tab = tab
	if _content == null or _built_briefing:
		return
	(_tabs[tab] as Button).button_pressed = true
	MenuKit.clear(_content)
	_settings = null
	match tab:
		"match":
			var page := MatchPage.new(_canvas, _room, _info(), _standings)
			page.mute = mute
			page.muted = _muted
			_content.add_child(page)
		"loadout":
			var player = _player()
			var held: int = player.primary if player != null else Armory.DEFAULT_PRIMARY
			var view := LoadoutView.new(_canvas, _room, held)
			view.chosen.connect(_on_primary_chosen)
			view.fitted.connect(func(id: int) -> void:
				if id == view.selected:
					_on_primary_chosen(id))
			_content.add_child(view)
		"settings":
			_settings = SettingsSection.new(_canvas, _room)
			_settings.changed.connect(_on_setting_changed)
			_settings.touch_editor_requested.connect(func() -> void: add_child(TouchEditor.new()))
			_content.add_child(_settings)
		"propose":
			_content.add_child(ProposeSection.new(_room, _next_state, propose))
		_:
			_content.add_child(ControlsHelp.new(_canvas, _room, _touch()))


func _standings() -> Dictionary:
	var now: Dictionary = standings.call() if standings.is_valid() else {}
	if not now.is_empty() and _info().has("own"):
		now["totals"] = [_info()["own"], _info()["other"]]
	return now


## 지금 열려 있는 판의 내용.
func section() -> Control:
	return _content.get_child(0) if _content != null and _content.get_child_count() > 0 else null


## 규칙 하나로 켜 둔 커스텀 서버에서는 제안할 것이 없다(제안으로 하는 판과 친구끼리 쓰는 방은 보인다).
func _may_propose() -> bool:
	return propose.is_valid() and (_rules() == null or _next_state().has("special")
		or _next_state().has("host"))


func _next_state() -> Dictionary:
	return _info().get("next", {})


func _is_editing() -> bool:
	return _settings != null and _settings.is_busy()


func _on_setting_changed(key: String) -> void:
	LiveSettings.apply(self, _player(), key)
	if key == "palette":
		colors_changed.emit()
	if key == Settings.TOUCH_MODE:
		_build.call_deferred()


## 막 태어났으면 바로, 아니면 다음 리스폰 때 바뀐다.
func _on_primary_chosen(id: int) -> void:
	var now: bool = choose_primary.call(id) if choose_primary.is_valid() else false
	var player = _player()
	if player != null and player.hud != null and not now:
		player.hud.show_notice("%s on your next spawn" % Armory.title(id))


func _rules():
	return custom_rules.call() if custom_rules.is_valid() else null


func _share() -> void:
	DisplayServer.clipboard_set(CustomSection.share_text(_rules()))


func _on_result_request(what: String) -> void:
	match what:
		"leave":
			menu_requested.emit()
		"rules":
			_share()
		"loadout":
			_opened = true
