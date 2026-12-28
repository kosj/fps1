extends Control
## 판이 끝난 뒤의 화면: 결과와 점수, 상위 3명, 내 성적과 경험치, 점수판, 다음 판까지 남은 시간,
## 할 일(계속하기, 로드아웃 바꾸기, 규칙 복사, 나가기).
## 싸우던 손이 단추를 잘못 누르지 않게 단추는 READY_TIME 뒤에 켜지고, 그때 마우스도 풀어 준다.
## 다음 판이 시작되면 마우스를 다시 잡는다(브라우저는 스크립트가 푼 마우스를 다시 잡게 해 준다).

## what은 "continue", "loadout", "rules", "leave".
signal requested(what: String)
## 다음 판의 후보를 골랐다(vote_panel.gd).
signal voted(choice: int)

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Scoreboard := preload("res://game/ui/hud/scoreboard.gd")
const ResultBanner := preload("res://game/ui/hud/result_banner.gd")
const PerformanceCard := preload("res://game/ui/hud/performance.gd")
const VotePanel := preload("res://game/ui/hud/vote_panel.gd")
const READY_TIME := 1.4
## 이보다 낮은 화면에서는 머리 부분을 줄인다(1280x720 창).
const LOW_HEIGHT := 800.0
## 단추 글: [넉넉할 때, 좁을 때].
const TEXTS := {
	"leave": ["LEAVE MATCH", "LEAVE"], "sure": ["SURE? LEAVE", "SURE?"],
	"rules": ["COPY RULES", "RULES"], "loadout": ["LOADOUT", "LOADOUT"],
	"continue": ["CONTINUE", "CONTINUE"],
}

## 기다리지 않고 다음 판으로 갈 수 있는지. 온라인에서는 사람이 모두 눌러야 넘어간다.
var can_skip := false
## 다른 사람과 함께 하는지(다음 판 후보에 표가 보인다).
var online := false
## 마우스를 잡고 조작하는 중이었는지(아니면 마우스를 건드리지 않는다).
var frees_mouse := false
var board: Scoreboard
var buttons := {}

var _banner: ResultBanner
var _performance: PerformanceCard
var _countdown: Label
var _next_map: Label
var _vote: VotePanel
var _actions: Container
var _age := 0.0
var _released := false
var _next := -1.0
var _shape := Vector3i(-1, -1, -1)
var _rules := false
## 단추 글을 줄였는지(좁은 화면).
var _brief := false
var _short := false
var _tiny := false
var _last_result: Array = []
var _last_info := {}
var _last_lines: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## 결과를 보인다. 처음 뜰 때 화면을 짠다. rows는 result_banner.gd의 podium.
func show_result(outcome: String, own: int, other: int, podium: Array) -> void:
	_last_result = [outcome, own, other, podium]
	if not visible:
		_age = 0.0
		_released = false
		visible = true
		_shape = Vector3i(-1, -1, -1)
	_fit()
	_banner.show_result(outcome, own, other, podium)
	board.totals = [own, other]


## 매 상태마다: 내 성적과 남은 시간. info는 hud.gd의 follow가 받은 것.
func follow(info: Dictionary) -> void:
	_last_info = info
	if _performance == null or not visible:
		return
	var custom := bool(info.get("custom", false))
	if custom != _rules:
		_rules = custom
		_build()
	_performance.show_info(info)
	_next = float((info.get("extra", {}) as Dictionary).get("next", -1.0))
	var next: Dictionary = info.get("next", {})
	_next_map.text = VotePanel.summary(next, online, _short)
	_next_map.visible = not _next_map.text.is_empty() and not _brief
	_vote.show_next(next)


func set_lines(lines: Array, own_team: int, objective: String, solo: bool) -> void:
	_last_lines = [lines, own_team, objective, solo]
	if board != null:
		board.solo = solo
		board.set_lines(lines, own_team, objective)


## 다음 판이 시작됐다(또는 경기를 떠난다).
func close() -> void:
	if not visible:
		return
	visible = false
	if _released:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_released = false


func is_ready() -> bool:
	return _age >= READY_TIME


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _banner == null:
		return
	var was_ready := is_ready()
	_age += delta
	if is_ready() and not was_ready:
		_enable()
	if _next > 0.0:
		_next = maxf(_next - delta, 0.0)
	_countdown.text = (("NEXT IN %d" if _brief else "NEXT MATCH IN %d") % ceili(_next)
		if _next > 0.0 else ("NEXT" if _brief else "NEXT MATCH"))
	_fit()


func _enable() -> void:
	for button: Button in buttons.values():
		button.disabled = false
	_vote.enabled = true
	if frees_mouse and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_released = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## 화면 모양이 달라졌으면 다시 짠다.
func _fit() -> void:
	var shape := UiScreen.shape(UiScreen.view(self))
	if shape != _shape:
		_shape = shape
		_build()


func _build() -> void:
	MenuKit.clear(self)
	buttons.clear()
	var canvas := UiScreen.view(self)
	var short := UiScreen.is_short(canvas)
	var narrow := UiScreen.is_narrow(canvas)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.02, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var margin := MenuKit.page_margin(self, self, Vector2(14, 8) if short or narrow
		else Vector2(48, 28))
	var page := UiStyle.column(6 if short else 14)
	margin.add_child(page)
	var room := canvas.x - float(margin.get_theme_constant("margin_left")
		+ margin.get_theme_constant("margin_right"))
	_banner = ResultBanner.new()
	_banner.compact = short or room < 620.0
	_banner.low = canvas.y < LOW_HEIGHT
	_banner.podium_room = room
	page.add_child(_banner)
	var parts := MenuKit.scroll_column(0)
	page.add_child(parts[0])
	_performance = PerformanceCard.new()
	_performance.strip = short or narrow
	_performance.room = room
	board = Scoreboard.new()
	board.compact = short
	var body: BoxContainer = UiStyle.column(8) if short or narrow else UiStyle.row(16)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	(parts[1] as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	parts[1].add_child(body)
	body.add_child(_performance)
	body.add_child(board)
	board.room = room - 20.0 - (0.0 if short or narrow else PerformanceCard.CARD_WIDTH + 16.0)
	if not (short or narrow):
		board.size_flags_vertical = Control.SIZE_FILL
	_vote = VotePanel.new(room, short or narrow, online)
	_vote.voted.connect(func(choice: int) -> void: voted.emit(choice))
	page.add_child(_vote)
	page.add_child(_bar(room, short))
	_refill()


## 다시 짠 뒤 마지막에 받은 것을 채운다.
func _refill() -> void:
	if not _last_result.is_empty():
		_banner.show_result(_last_result[0], _last_result[1], _last_result[2], _last_result[3])
		board.totals = [_last_result[1], _last_result[2]]
	if not _last_lines.is_empty():
		set_lines(_last_lines[0], _last_lines[1], _last_lines[2], _last_lines[3])
	if not _last_info.is_empty():
		_performance.show_info(_last_info)
		_vote.show_next(_last_info.get("next", {}))
	if is_ready():
		_enable()


## 아래 줄: 왼쪽에 다음 판, 오른쪽에 단추들.
func _bar(room: float, short: bool) -> Control:
	var stacked := room < 600.0
	_brief = room < 860.0 and not stacked
	_tiny = room < 700.0
	_short = short or stacked
	var bar: BoxContainer = UiStyle.column(6) if stacked else UiStyle.row(10)
	var info: BoxContainer = UiStyle.row(10) if stacked or short else UiStyle.column(-2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = (BoxContainer.ALIGNMENT_BEGIN if short and not stacked
		else BoxContainer.ALIGNMENT_CENTER)
	bar.add_child(info)
	_countdown = UiStyle.label("NEXT MATCH", UiStyle.SIZE_L if not short else UiStyle.SIZE_S,
		Color.WHITE, UiStyle.display_font())
	_next_map = UiStyle.caption("", UiStyle.TEXT_DIM, UiStyle.SIZE_XS)
	for label: Label in [_countdown, _next_map]:
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		info.add_child(label)
	var grid := GridContainer.new()
	grid.columns = 2 if stacked else 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(grid)
	_actions = grid
	_action("leave", "right-from-bracket", stacked)
	if _rules:
		_action("rules", "copy", stacked)
	_action("loadout", "gun", stacked)
	if can_skip:
		var go := _action("continue", "forward", stacked, "PrimaryButton")
		MenuKit.first_focus(go)
		if stacked and grid.get_child_count() % 2 == 1:
			# 두 칸씩 놓다가 혼자 남으면 한 줄을 다 쓴다.
			grid.remove_child(go)
			bar.add_child(go)
	return bar


func _action(what: String, icon: String, stretch: bool, look := "") -> Button:
	var text := _text(what)
	var button := MenuKit.icon_button(_text("sure") if what == "leave" else text, icon, look)
	if what == "rules":
		button = MenuKit.icon_button(text if not _brief else "COPIED", icon, look)
	button.custom_minimum_size.y = UiScreen.tap(46.0)
	button.disabled = true
	if stretch:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var labels := button.find_children("*", "Label", true, false)
	# 아주 좁으면 그림을 빼고 글만 둔다.
	if _brief and _tiny:
		button.custom_minimum_size.x -= (labels[0] as Control).get_combined_minimum_size().x + 6.0
		(labels[0] as Control).visible = false
	var label: Label = labels[1]
	label.text = text
	button.pressed.connect(_on_pressed.bind(what, label))
	button.focus_exited.connect(func() -> void:
		if what == "leave":
			label.text = text
			label.add_theme_color_override("font_color", UiStyle.TEXT))
	_actions.add_child(button)
	buttons[what] = button
	return button


func _text(what: String) -> String:
	return TEXTS[what][1 if _brief else 0]


func _on_pressed(what: String, label: Label) -> void:
	match what:
		"leave":
			if label.text != _text("sure"):
				label.text = _text("sure")
				label.add_theme_color_override("font_color", UiStyle.enemy())
				return
		"continue":
			label.text = "READY"
			(buttons[what] as Button).disabled = true
		"rules":
			label.text = "COPIED"
	requested.emit(what)
