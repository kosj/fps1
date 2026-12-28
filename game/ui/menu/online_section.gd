extends VBoxContainer
## 시작 화면의 ONLINE 판: 공용 서버로 바로 들어가는 큰 단추 하나와 서버 상태, 친구에게 보낼 링크.
## 공용 서버(Render 무료 요금제)는 아무도 없으면 잠든다. 이 판을 열면 미리 깨우고, 깨어났는지 알려 준다.
## 주소를 직접 적어 다른 서버에 들어가는 칸은 "Other server" 아래에 접어 둔다.

signal start_requested(options: Dictionary)

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const Catalog := preload("res://maps/catalog.gd")
const THUMBS := "res://game/ui/maps/%s.jpg"
const DEFAULT_ADDRESS := "wss://fps1-server.onrender.com"
## 예전 기본값(내 PC). 저장돼 있으면 공용 서버로 바꿔 보여 준다.
const OLD_DEFAULT_ADDRESS := "127.0.0.1:7777"
const FACTS := [
	["users", "Up to 12 players. Bots fill the empty seats."],
	["shuffle", "Vote for the next map and mode, or propose your own rules."],
	["shield-halved", "The server decides every hit, so nobody can fake one."],
]
## 응답이 이보다 늦으면 자다가 깨어나는 중이다(초).
const SLOW := 4.0
const GIVE_UP := 90.0

## 자동 검사에서는 서버를 두드리지 않는다.
static var probe := true

var join_button: Button
var address_edit: LineEdit

var _state := ""
var _waited := 0.0
var _dot: ColorRect
var _status: Label
var _retry: Button
var _advanced: Control
var _request: HTTPRequest


func _init(canvas: Vector2, room: float) -> void:
	var short := UiScreen.is_short(canvas)
	add_theme_constant_override("separation", 10 if short else 18)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var parts := MenuKit.scroll_column(8 if short else 14)
	add_child(parts[0])
	var top: VBoxContainer = parts[1]
	top.add_child(_status_line())
	for fact: Array in FACTS:
		var row := UiStyle.row(14)
		var icon := UiStyle.icon(fact[0], UiStyle.SIZE_M, UiStyle.ACCENT)
		icon.custom_minimum_size.x = 26.0
		row.add_child(icon)
		row.add_child(MenuKit.note(fact[1], UiStyle.TEXT, UiStyle.SIZE_S if short else UiStyle.SIZE_M))
		top.add_child(row)
	if not short:
		top.add_child(UiStyle.caption("Maps in rotation"))
	top.add_child(_map_strip(room, 74.0 if short else 108.0))
	var more := Button.new()
	more.theme_type_variation = "GhostButton"
	more.text = "OTHER SERVER"
	more.toggle_mode = true
	more.alignment = HORIZONTAL_ALIGNMENT_LEFT
	more.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	more.custom_minimum_size.y = UiScreen.row_height()
	top.add_child(more)
	_advanced = _address_row()
	_advanced.visible = false
	more.toggled.connect(func(on: bool) -> void: _advanced.visible = on)
	top.add_child(_advanced)
	var stacked := room < 560.0
	var footer: BoxContainer = UiStyle.column(8) if stacked else UiStyle.row(10)
	add_child(footer)
	join_button = MenuKit.icon_button("PLAY ONLINE", "wifi", "PrimaryButton")
	join_button.custom_minimum_size.y = UiScreen.tap(50.0 if short else 58.0)
	join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_button.pressed.connect(_join.bind(DEFAULT_ADDRESS))
	footer.add_child(join_button)
	if OS.has_feature("web"):
		var invite := MenuKit.icon_button("COPY INVITE LINK", "link")
		invite.custom_minimum_size.y = join_button.custom_minimum_size.y
		invite.pressed.connect(_copy_invite)
		footer.add_child(invite)
	visibility_changed.connect(_on_shown)
	_set_state("idle")


func _process(delta: float) -> void:
	if _state != "asking" and _state != "waking":
		return
	_waited += delta
	if OS.has_feature("web"):
		var told := str(JavaScriptBridge.eval("window.fps1Ping || ''", true))
		if told == "up":
			_set_state("awake")
			return
	if _waited > GIVE_UP:
		_set_state("down")
	elif _waited > SLOW and _state == "asking":
		_set_state("waking")
	elif _state == "waking":
		_status.text = "Waking the server up. %d seconds so far, usually under a minute." % int(_waited)


## 판이 보이면 서버를 깨운다. 아무 주소나 두드리지 않고 공용 서버만 확인한다.
func _on_shown() -> void:
	if not is_visible_in_tree() or _state != "idle" or not probe:
		return
	_waited = 0.0
	_set_state("asking")
	var address := DEFAULT_ADDRESS.replace("wss://", "https://")
	if OS.has_feature("web"):
		# 다른 주소의 응답 내용은 볼 수 없지만, 응답이 왔다는 것만으로 깨어 있음을 안다.
		JavaScriptBridge.eval(("window.fps1Ping='';fetch('%s',{mode:'no-cors',cache:'no-store'})"
			+ ".then(()=>{window.fps1Ping='up'}).catch(()=>{window.fps1Ping='down'})") % address, true)
		return
	_request = HTTPRequest.new()
	_request.timeout = GIVE_UP
	add_child(_request)
	_request.request_completed.connect(
		func(result: int, _code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
			# 웹소켓 전용 서버라 정상 응답 대신 바로 끊는다. 연결 자체가 됐으면 깨어 있다.
			_set_state("down" if result in [HTTPRequest.RESULT_CANT_CONNECT,
				HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_TIMEOUT] else "awake"))
	_request.request(address)


## 답이 없던 서버에 다시 물어본다.
func _ask_again() -> void:
	if _request != null:
		_request.queue_free()
		_request = null
	_set_state("idle")
	_on_shown()


func _set_state(state: String) -> void:
	_state = state
	_retry.visible = state == "down"
	var texts := {
		"idle": ["Public server", UiStyle.TEXT_FAINT],
		"asking": ["Looking for the public server...", UiStyle.ACCENT],
		"waking": ["Waking the server up...", UiStyle.ACCENT],
		"awake": ["The public server is ready", UiStyle.GOOD],
		"down": ["The server did not answer. You can still try to join.", UiStyle.ENEMY],
	}
	_status.text = texts[state][0]
	_dot.color = texts[state][1]


func _status_line() -> Control:
	var style := UiStyle.margins(UiStyle.box(Color(1, 1, 1, 0.05)), 14, 10)
	var panel := UiStyle.panel(style)
	var row := UiStyle.row(12)
	panel.add_child(row)
	_dot = ColorRect.new()
	_dot.custom_minimum_size = Vector2(12.0, 12.0)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_dot)
	_status = MenuKit.note("", UiStyle.TEXT, UiStyle.SIZE_M)
	row.add_child(_status)
	_retry = MenuKit.icon_button("RETRY", "rotate")
	_retry.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_retry.custom_minimum_size.y = UiScreen.tap(36.0)
	_retry.pressed.connect(_ask_again)
	row.add_child(_retry)
	return panel


## 돌아가며 나오는 맵의 사진.
func _map_strip(room: float, tall: float) -> Control:
	var grid := GridContainer.new()
	var names := Catalog.names()
	var titles := Catalog.titles()
	grid.columns = names.size() if room >= 540.0 else 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for index in names.size():
		var path := THUMBS % names[index]
		var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
		var picture := MenuKit.picture(texture, Vector2(0.0, tall), true)
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ink := UiStyle.box(Color(0.02, 0.025, 0.03, 0.8), Color(), 0, 0)
		var band := UiStyle.panel(UiStyle.margins(ink, 9, 3))
		band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		band.grow_vertical = Control.GROW_DIRECTION_BEGIN
		band.add_child(UiStyle.label(titles[index].to_upper(), UiStyle.SIZE_S, Color.WHITE,
			UiStyle.display_font()))
		picture.add_child(band)
		grid.add_child(picture)
	return grid


func _address_row() -> Control:
	var row := UiStyle.row(8)
	address_edit = LineEdit.new()
	var saved := str(Settings.read(Settings.SERVER_ADDRESS, DEFAULT_ADDRESS))
	address_edit.text = "" if saved in [OLD_DEFAULT_ADDRESS, DEFAULT_ADDRESS] else saved
	address_edit.placeholder_text = "host:port or wss://address"
	address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address_edit.custom_minimum_size = Vector2(120.0, UiScreen.row_height())
	address_edit.text_submitted.connect(func(_text: String) -> void: _join_typed())
	row.add_child(address_edit)
	var connect_button := MenuKit.button("CONNECT")
	connect_button.pressed.connect(_join_typed)
	row.add_child(connect_button)
	return row


func _join_typed() -> void:
	_join(address_edit.text.strip_edges())


func _join(address: String) -> void:
	if address.is_empty():
		return
	Settings.write(Settings.SERVER_ADDRESS, address)
	start_requested.emit({"address": address})


func _copy_invite() -> void:
	var page := str(JavaScriptBridge.eval("location.origin + location.pathname", true))
	DisplayServer.clipboard_set("%s?connect=%s" % [page, DEFAULT_ADDRESS])
	_status.text = "Link copied. Whoever opens it joins the same server."
	_dot.color = UiStyle.GOOD
