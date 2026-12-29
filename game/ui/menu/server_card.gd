extends PanelContainer
## ONLINE 판 맨 위의 카드: 들어가면 무엇이 있는지(맵 사진, 방식, 사람과 봇, 남은 시간, 응답 시간).
## 자고 있던 서버가 깨어나는 동안에는 봇과 놀며 기다리게 하고, 답이 없으면 다시 묻는 단추를 보인다.
## 상태는 net/server_probe.gd가, 글은 net/server_facts.gd가 정한다.

signal retry_requested
signal bots_requested

const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const ServerFacts := preload("res://game/net/server_facts.gd")
const ServerProbe := preload("res://game/net/server_probe.gd")
const THUMBS := "res://game/ui/maps/%s.jpg"
const BACKDROP := "res://game/ui/maps/backdrop.jpg"
## 묻기 전. 자동 검사가 서버를 두드리지 않을 때의 모습이다.
const IDLE := "idle"

var _picture: TextureRect
var _dot: ColorRect
var _status: Label
var _title: Label
var _chips: Container
var _about: Label
var _retry: Button
var _bots: Button
var _shown := ""


func _init(room: float, short: bool) -> void:
	add_theme_stylebox_override("panel",
		UiStyle.margins(UiStyle.box(Color(1, 1, 1, 0.05), UiStyle.LINE, 1), 0, 0))
	mouse_filter = Control.MOUSE_FILTER_PASS
	var stacked := room < 560.0
	var row: BoxContainer = UiStyle.column(0) if stacked else UiStyle.row(0)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(row)
	_picture = MenuKit.picture(null, Vector2(0.0, 118.0) if stacked
		else Vector2(200.0 if short else 268.0, 0.0), true)
	_picture.clip_contents = true
	row.add_child(_picture)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side,
			(14 if short or stacked else 20) if side in ["left", "right"] else (8 if short else 14))
	row.add_child(margin)
	var column := UiStyle.column(4 if short else 8)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(column)
	column.add_child(_status_line())
	_title = UiStyle.label("", UiStyle.SIZE_L + 4 if short or stacked else UiStyle.SIZE_XL,
		Color.WHITE, UiStyle.display_font())
	column.add_child(MenuKit.trimmed(_title))
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 16 if stacked else 24)
	_chips.add_theme_constant_override("v_separation", 4)
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_chips)
	_about = MenuKit.note("", UiStyle.TEXT_DIM, UiStyle.SIZE_S)
	column.add_child(_about)
	_bots = MenuKit.icon_button("BOT MATCH WHILE YOU WAIT", "robot")
	_bots.pressed.connect(func() -> void: bots_requested.emit())
	_retry = MenuKit.icon_button("RETRY", "rotate")
	_retry.pressed.connect(func() -> void: retry_requested.emit())
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	actions.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(actions)
	for button: Button in [_retry, _bots]:
		button.visible = false
		actions.add_child(button)
	show_state(IDLE)


func _status_line() -> Control:
	var row := UiStyle.row(10)
	_dot = ColorRect.new()
	_dot.custom_minimum_size = Vector2(12.0, 12.0)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_dot)
	_status = MenuKit.note("", UiStyle.TEXT, UiStyle.SIZE_S)
	row.add_child(_status)
	return row


## 상태를 그린다. facts는 서버의 답(옛 서버면 비어 있다), waited는 깨어나길 기다린 시간, age는 답을 받은
## 뒤의 시간(초). 되풀이해 불러도 달라진 것이 없으면 아무것도 하지 않는다.
func show_state(state: String, facts := {}, ping := -1, waited := 0.0, age := 0.0) -> void:
	var known := state == ServerProbe.READY and not facts.is_empty()
	var clock := ServerFacts.clock(facts, age) if known else ""
	var now := str([state, facts, ping, int(waited), clock])
	if now == _shown:
		return
	_shown = now
	_retry.visible = state == ServerProbe.DOWN
	_bots.visible = state in [ServerProbe.WAKING, ServerProbe.DOWN]
	_chips.visible = known
	_picture.texture = _photo(str(facts.get("map", "")))
	_picture.modulate = Color.WHITE if known else Color(0.45, 0.47, 0.5)
	if known:
		_show_match(facts, ping, clock)
		return
	var texts: Array = {
		IDLE: ["PUBLIC SERVER", "Public server", UiStyle.TEXT_FAINT, ""],
		ServerProbe.ASKING: ["PUBLIC SERVER", "Looking for the public server...", UiStyle.ACCENT, ""],
		ServerProbe.WAKING: ["WAKING UP", "%d seconds so far, usually under a minute" % int(waited),
			UiStyle.ACCENT, "The free server sleeps when nobody plays. "
			+ "Play against bots meanwhile: you are told when it is ready."],
		ServerProbe.READY: ["PUBLIC SERVER", "The public server is ready", UiStyle.GOOD,
			"Press PLAY ONLINE to join the match in progress."],
		ServerProbe.DOWN: ["NO ANSWER", "The public server did not answer", UiStyle.ENEMY,
			"It may be starting up. You can still try to join."],
	}[state]
	_title.text = texts[0]
	_status.text = texts[1]
	_dot.color = texts[2]
	_about.text = texts[3]
	_about.visible = not str(texts[3]).is_empty()


func _show_match(facts: Dictionary, ping: int, clock: String) -> void:
	var people := int(facts["people"])
	var refusal := ServerFacts.refusal(facts)
	_title.text = "%s ON %s" % [ModeLine.title(str(facts["mode"])),
		ServerFacts.place(facts).to_upper()]
	_status.text = "%s playing now" % ServerFacts.crowd(facts)
	_dot.color = UiStyle.GOOD
	_about.text = refusal
	if people == 0:
		_status.text = "Ready. Nobody else is here yet"
		_about.text = "You start with %s, and others can join you." % ServerFacts.crowd(facts)
	if not refusal.is_empty():
		_dot.color = UiStyle.ENEMY
		_about.text = refusal
	elif bool(facts["custom"]):
		_about.text = "This match has custom rules."
	_about.visible = not _about.text.is_empty()
	MenuKit.clear(_chips)
	_chip("users", "%d of %d" % [people, int(facts["seats"])], UiStyle.TEXT)
	_chip("robot", "1 bot" if int(facts["bots"]) == 1 else "%d bots" % int(facts["bots"]),
		UiStyle.TEXT)
	_chip("clock", clock, UiStyle.TEXT)
	if ping >= 0:
		_chip("signal", "%d ms" % ping, UiStyle.GOOD if ping < 90
			else (UiStyle.ACCENT if ping < 180 else UiStyle.ENEMY))


func _chip(icon: String, text: String, color: Color) -> void:
	var row := UiStyle.row(8)
	row.add_child(UiStyle.icon(icon, UiStyle.SIZE_S,
		UiStyle.ACCENT if color == UiStyle.TEXT else color))
	row.add_child(UiStyle.label(text, UiStyle.SIZE_M, color, UiStyle.FONT_BOLD))
	_chips.add_child(row)


static func _photo(map_name: String) -> Texture2D:
	var path := THUMBS % map_name
	if map_name.is_empty() or not ResourceLoader.exists(path):
		path = BACKDROP
	return load(path) if ResourceLoader.exists(path) else null
