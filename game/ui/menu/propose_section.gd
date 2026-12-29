extends VBoxContainer
## 일시 정지 화면의 PROPOSE 판(접속했을 때만): 다음 판의 규칙을 서버 사람들에게 제안한다.
## 미리 만든 규칙이나 내가 저장한 규칙을 누르거나 코드를 붙여 넣고 PROPOSE. 결과 화면에서 절반이 넘게
## 준비를 누르면 다음 한 판을 그 규칙으로 한다. 받아 줄지는 서버가 정하고(rules_proposal.gd), 그 답과
## 지금 올라온 제안을 위쪽 한 줄에 보인다. 친구끼리 쓰는 방(next_match.gd의 hosted)에서는 주인이 고른
## 규칙이 바로 새 판이 되고, 다른 사람에게는 누가 주인인지만 보인다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Settings := preload("res://game/core/settings.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const RulesProposal := preload("res://game/match/rules_proposal.gd")
const CustomSection := preload("res://game/ui/menu/custom_section.gd")
const HELP := "Offer rules for the next match. If more than half of the players ready up on " \
	+ "them, one match is played that way. Then the server goes back to its usual rotation."
const HOST_HELP := "This is your room. The rules you pick start a new match at once and stay " \
	+ "until you pick others."
const GUEST_HELP := "%s is the host of this room and picks the rules."

var code_edit: LineEdit
var send_button: Button

## 다음 판의 상태(NEXT 칸)를 돌려주는 함수, 코드를 보내는 함수.
var _next: Callable
var _send: Callable
var _status: Label
var _sent := false
## 지금 그려 둔 내용(바뀌었을 때만 코드를 다시 읽는다).
var _shown := 0


func _init(room: float, next: Callable, send: Callable) -> void:
	_next = next
	_send = send
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	var room_host: Array = next.call().get("host", [])
	add_child(MenuKit.note(HELP if room_host.is_empty() \
		else (HOST_HELP if room_host[1] else GUEST_HELP % room_host[0])))
	_status = MenuKit.note("", UiStyle.ACCENT)
	add_child(_status)
	var parts := MenuKit.scroll_column(6)
	add_child(parts[0])
	var grid := GridContainer.new()
	grid.columns = clampi(floori(room / 210.0), 1, 4)
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parts[1].add_child(grid)
	for index in CustomSection.SLOTS:
		var saved := str(Settings.read(CustomSection.SLOT_KEY % (index + 1), ""))
		if CustomCode.decode(saved) != null:
			grid.add_child(_choice("MY RULES %d" % (index + 1), "star", saved))
	for index in CustomPresets.PRESETS.size():
		var preset: Array = CustomPresets.PRESETS[index]
		grid.add_child(_choice(preset[0], preset[1], CustomCode.encode(CustomPresets.rules(index))))
	add_child(_bottom())
	refresh()


func _process(_delta: float) -> void:
	refresh()


## 위쪽 한 줄: 지금 올라온 제안, 내 제안에 대한 서버의 답.
func refresh() -> void:
	var next: Dictionary = _next.call()
	var key := [next, code_edit.text, _sent].hash()
	if key == _shown:
		return
	_shown = key
	var proposal: Array = next.get("proposal", [])
	var rules = CustomCode.decode(code_edit.text) if code_edit.text.length() \
		<= RulesProposal.MAX_CODE else null
	var room_host: Array = next.get("host", [])
	MenuKit.rename(send_button, "PROPOSE" if room_host.is_empty() else "START")
	send_button.disabled = rules == null or not proposal.is_empty() or next.has("special") \
		or not room_host.is_empty() and not room_host[1]
	var told := str(next.get("told", "")) if _sent else ""
	if not proposal.is_empty():
		var offered = CustomCode.decode(proposal[0])
		told = ("%s proposed %s. Ready up on it after this match" if room_host.is_empty()
			else "%s picked %s. It starts after the results") % [
			proposal[1], CustomPresets.title_of(offered) if offered != null else "rules"]
	elif next.has("special"):
		told = RulesProposal.NOT_NOW
	elif told.is_empty() and rules != null:
		told = CustomPresets.title_of(rules)
	_status.text = told if not told.is_empty() else "Pick a set of rules or paste a code"


func _choice(title: String, icon: String, code: String) -> Button:
	var button := Button.new()
	button.theme_type_variation = "CardButton"
	button.custom_minimum_size.y = UiScreen.tap(38.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(func() -> void:
		_sent = false
		code_edit.text = code
		refresh())
	var row := UiStyle.row(9)
	MenuKit.fill(button, row, 10, 4)
	var mark := UiStyle.icon(icon, UiStyle.SIZE_S, UiStyle.ACCENT)
	mark.custom_minimum_size.x = 22.0
	row.add_child(mark)
	row.add_child(MenuKit.trimmed(UiStyle.label(title, UiStyle.SIZE_S, Color.WHITE,
		UiStyle.FONT_BOLD), true))
	return button


func _bottom() -> Control:
	var row := UiStyle.row(6)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "Paste a code"
	code_edit.max_length = RulesProposal.MAX_CODE
	code_edit.custom_minimum_size = Vector2(96.0, UiScreen.tap(44.0))
	code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_edit.select_all_on_focus = true
	code_edit.add_theme_font_size_override("font_size", UiStyle.SIZE_S)
	code_edit.text_changed.connect(func(_text: String) -> void:
		_sent = false
		refresh())
	row.add_child(code_edit)
	send_button = MenuKit.icon_button("PROPOSE", "bullhorn", "PrimaryButton")
	send_button.custom_minimum_size.y = UiScreen.tap(44.0)
	send_button.pressed.connect(func() -> void:
		_sent = true
		_send.call(code_edit.text))
	row.add_child(send_button)
	return row
