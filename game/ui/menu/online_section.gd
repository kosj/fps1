extends VBoxContainer
## 시작 화면의 ONLINE 판: 공용 서버에서 지금 무엇을 하는지 보이는 카드(server_card.gd)와 바로 들어가는 큰 단추,
## 친구에게 보낼 링크. 공용 서버(Render 무료 요금제)는 아무도 없으면 잠든다. 이 판을 열면 미리 깨운다
## (net/server_probe.gd). 깨어나는 동안에는 봇과 놀며 기다릴 수 있다.
## 주소를 직접 적어 다른 서버에 들어가는 칸은 "Other server" 아래에 접어 둔다.

signal start_requested(options: Dictionary)
## 서버가 깨어나는 동안 봇과 한 판 하겠다고 했다.
signal bots_requested

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const ServerProbe := preload("res://game/net/server_probe.gd")
const ServerCard := preload("res://game/ui/menu/server_card.gd")
const FriendsDialog := preload("res://game/ui/menu/friends_dialog.gd")
const Invite := preload("res://game/ui/invite.gd")
## 예전 기본값(내 PC). 저장돼 있으면 공용 서버로 바꿔 보여 준다.
const OLD_DEFAULT_ADDRESS := "127.0.0.1:7777"
const FACTS := [
	["users", "Bots fill the empty seats and make room when people join."],
	["shuffle", "Vote for the next map and mode, or propose your own rules."],
	["shield-halved", "The server decides every hit, so nobody can fake one."],
]

## 자동 검사에서는 서버를 두드리지 않는다.
static var probe := true

var join_button: Button
var address_edit: LineEdit
var card: ServerCard

var _probe: ServerProbe
var _advanced: Control
var _sent: Label


func _init(canvas: Vector2, room: float) -> void:
	var short := UiScreen.is_short(canvas)
	var stacked := room < 560.0
	add_theme_constant_override("separation", 10 if short else 16)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var parts := MenuKit.scroll_column(8 if short else 14)
	add_child(parts[0])
	var top: VBoxContainer = parts[1]
	card = ServerCard.new(room, short)
	card.custom_minimum_size.y = 118.0 if short else 150.0
	card.retry_requested.connect(func() -> void:
		if _probe != null:
			_probe.ask_again())
	card.bots_requested.connect(_wait_with_bots)
	top.add_child(card)
	for fact: Array in FACTS.slice(0, 1 if short else (2 if stacked else 3)):
		var row := UiStyle.row(14)
		var icon := UiStyle.icon(fact[0], UiStyle.SIZE_M, UiStyle.ACCENT)
		icon.custom_minimum_size.x = 26.0
		row.add_child(icon)
		row.add_child(MenuKit.note(fact[1], UiStyle.TEXT, UiStyle.SIZE_S if short else UiStyle.SIZE_M))
		top.add_child(row)
	_advanced = _address_row()
	_advanced.visible = false
	top.add_child(_rooms_row(stacked))
	top.add_child(_advanced)
	_sent = MenuKit.note("", UiStyle.GOOD, UiStyle.SIZE_S)
	_sent.visible = false
	add_child(_sent)
	add_child(_footer(short, stacked))
	visibility_changed.connect(_on_shown)


func _footer(short: bool, stacked: bool) -> Control:
	var footer: BoxContainer = UiStyle.column(8) if stacked else UiStyle.row(10)
	join_button = MenuKit.icon_button("PLAY ONLINE", "wifi", "PrimaryButton")
	join_button.custom_minimum_size.y = UiScreen.tap(50.0 if short else 58.0)
	join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_button.pressed.connect(_join.bind(Protocol.PUBLIC_SERVER))
	footer.add_child(join_button)
	if Invite.possible():
		var invite := MenuKit.icon_button("INVITE FRIENDS", "link")
		invite.custom_minimum_size.y = join_button.custom_minimum_size.y
		invite.pressed.connect(func() -> void:
			_sent.text = Invite.send()
			_sent.visible = true)
		footer.add_child(invite)
	return footer


func _process(_delta: float) -> void:
	if _probe != null and is_visible_in_tree():
		card.show_state(_probe.state, _probe.facts, _probe.ping, _probe.waited, _probe.age)


func _exit_tree() -> void:
	if is_instance_valid(_probe):
		_probe.watched = false


## 판이 보이면 서버를 깨운다. 아무 주소나 두드리지 않고 공용 서버만 확인한다.
func _on_shown() -> void:
	var seen := is_visible_in_tree()
	if _probe != null:
		_probe.watched = seen
	if not seen or not probe or _probe != null:
		return
	_probe = ServerProbe.find(get_tree())
	if _probe == null:
		_probe = ServerProbe.new()
		get_tree().root.add_child.call_deferred(_probe)
	_probe.watched = true
	_probe.promised = false


## 봇과 놀며 기다린다. 준비되면 경기 화면(pause_menu.gd)이 알린다.
func _wait_with_bots() -> void:
	if _probe != null:
		_probe.promised = true
		if _probe.state == ServerProbe.DOWN:
			_probe.ask_again()
	bots_requested.emit()


## 비밀 방을 찾는 사람에게: 여기서는 열 수 없다고 말하고, 되는 길을 여는 단추를 준다. 그 옆은 다른 서버의 주소 칸을
## 펴는 단추.
func _rooms_row(stacked: bool) -> Control:
	var row := UiStyle.row(14)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	var icon := UiStyle.icon("lock", UiStyle.SIZE_M, UiStyle.ACCENT)
	icon.custom_minimum_size.x = 26.0
	row.add_child(icon)
	var text := MenuKit.note("No private rooms here: one free server runs one match for everyone.",
		UiStyle.TEXT, UiStyle.SIZE_S)
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(text)
	var buttons := UiStyle.row(4)
	buttons.mouse_filter = Control.MOUSE_FILTER_PASS
	buttons.add_child(FriendsDialog.opener())
	var more := Button.new()
	more.theme_type_variation = "GhostButton"
	more.text = "OTHER SERVER"
	more.toggle_mode = true
	more.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	more.custom_minimum_size.y = UiScreen.tap(34.0)
	more.toggled.connect(func(on: bool) -> void: _advanced.visible = on)
	buttons.add_child(more)
	if not stacked:
		row.add_child(buttons)
		return row
	var column := UiStyle.column(2)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(row)
	column.add_child(buttons)
	return column


func _address_row() -> Control:
	var row := UiStyle.row(8)
	address_edit = LineEdit.new()
	var saved := str(Settings.read(Settings.SERVER_ADDRESS, Protocol.PUBLIC_SERVER))
	address_edit.text = "" if saved in [OLD_DEFAULT_ADDRESS, Protocol.PUBLIC_SERVER] else saved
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
	if is_instance_valid(_probe):
		_probe.stop()
		_probe = null
	Settings.write(Settings.SERVER_ADDRESS, address)
	start_requested.emit({"address": address})
