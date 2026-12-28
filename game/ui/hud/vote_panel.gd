extends VBoxContainer
## 결과 화면에서 다음 판을 고르는 줄(규칙은 game/match/next_vote.gd): 맵과 방식 후보 셋, 그리고 누가
## 규칙을 제안했으면 그것. 온라인에서는 후보마다 표가 보이고, 제안은 몇 명이 준비했는지가 보인다.
## 혼자 하면 고른 것이 바로 다음 판이 된다. next는 상태의 NEXT 칸(next_match.gd의 status_for).
## 위에 무엇을 고르는지 적고, 고른 카드에는 내가 고른 것이라고 적는다(mark_of).

signal voted(choice: int)

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Catalog := preload("res://maps/catalog.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const NextVote := preload("res://game/match/next_vote.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const THUMBS := "res://game/ui/maps/%s.jpg"

## 단추를 누를 수 있는지(결과 화면이 READY_TIME 뒤에 켠다).
var enabled := false:
	set(value):
		enabled = value
		for card: Button in _cards.values():
			card.disabled = not value

var _short := false
var _room := 600.0
var _online := false
## 후보 번호 -> 카드, 오른쪽 숫자, 내가 고른 것이라는 말.
var _cards := {}
var _counts := {}
var _marks := {}
var _built := 0


func _init(room: float, short: bool, online: bool) -> void:
	_room = room
	_short = short
	_online = online
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 아래 줄에 쓸 한 줄: 지금 하게 될 판과, 고를 수 있으면 위에서 고르라는 말.
static func summary(next: Dictionary, online: bool, brief: bool) -> String:
	if not next.has("map"):
		return ""
	var line := "%s  ·  %s" % [Catalog.title_of(next["map"]).to_upper(), ModeLine.title(next["mode"])]
	if brief or not online or (next.get("options", []) as Array).is_empty():
		return line
	return "LEADING  ·  %s" % line


## 후보 카드에 적을 말. mine은 내가 고른 번호(없으면 음수), lead는 지금 하게 될 것.
static func mark_of(choice: int, mine: int, lead: int, online: bool) -> String:
	if choice == mine:
		if not online:
			return "YOUR PICK"
		return "YOU ARE READY" if choice == NextVote.PROPOSAL else "YOUR VOTE"
	return "UP NEXT" if not online and mine < 0 and choice == lead else ""


## 매 상태마다. 고를 것이 없으면(후보도 제안도 없으면) 자리를 차지하지 않는다.
func show_next(next: Dictionary) -> void:
	var options: Array = next.get("options", [])
	var proposal: Array = next.get("proposal", []) if next.has("options") else []
	visible = not options.is_empty() or not proposal.is_empty()
	if not visible:
		return
	var key := [options, proposal.slice(0, 2)].hash()
	if key != _built:
		_built = key
		_build(options, proposal)
	var mine := int(next.get("mine", NextVote.NONE))
	# 혼자서 아직 고르지 않았으면 그대로 두면 하게 될 것을 켜 보인다.
	var shown := int(next.get("lead", 0)) if mine < 0 and not _online else mine
	for choice: int in _cards:
		(_cards[choice] as Button).set_pressed_no_signal(choice == shown)
		var mark: Label = _marks[choice]
		mark.text = mark_of(choice, mine, int(next.get("lead", 0)), _online)
		mark.visible = not mark.text.is_empty()
	var votes: Array = next.get("votes", [])
	for index in votes.size():
		_set_count(index, str(int(votes[index])) if int(votes[index]) > 0 else "",
			index == int(next.get("lead", 0)))
	if not proposal.is_empty():
		_set_count(NextVote.PROPOSAL, "%d / %d" % [proposal[2], proposal[3]],
			int(proposal[2]) >= int(proposal[3]))


func _build(options: Array, proposal: Array) -> void:
	MenuKit.clear(self)
	_cards.clear()
	_counts.clear()
	_marks.clear()
	add_child(UiStyle.caption("Vote for the next match" if _online else "Pick the next match",
		UiStyle.ACCENT, UiStyle.SIZE_XS))
	var grid := GridContainer.new()
	var total := options.size() + (0 if proposal.is_empty() else 1)
	grid.columns = total if _room >= 170.0 * total else 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grid)
	for index in options.size():
		var option: Array = options[index]
		grid.add_child(_card(index, Catalog.title_of(option[0]).to_upper(),
			ModeLine.title(option[1]), str(option[0])))
	if not proposal.is_empty():
		var rules = CustomCode.decode(proposal[0])
		if rules != null:
			grid.add_child(_card(NextVote.PROPOSAL, CustomPresets.title_of(rules),
				"Ready up for %s's rules" % proposal[1], str(rules.value("map"))))
	enabled = enabled


func _card(choice: int, title: String, about: String, map_name: String) -> Button:
	var card := Button.new()
	card.theme_type_variation = "CardButton"
	card.toggle_mode = true
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = UiScreen.tap(36.0 if _short else 50.0)
	card.pressed.connect(func() -> void:
		card.set_pressed_no_signal(true)
		voted.emit(choice))
	var row := UiStyle.row(8)
	MenuKit.fill(card, row, 8, 3 if _short else 5)
	if _room >= 760.0:
		var path := THUMBS % map_name
		row.add_child(MenuKit.picture(load(path) if ResourceLoader.exists(path) else null,
			Vector2(48.0, 28.0) if _short else Vector2(74.0, 40.0), true))
	var text := UiStyle.column(-3)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	# 내가 고른 것이라는 말은 이름과 같은 줄에 둔다. 카드 옆에 두면 좁은 화면에서 방식 이름이 잘린다.
	var top := UiStyle.row(6)
	text.add_child(top)
	top.add_child(MenuKit.trimmed(UiStyle.label(title, UiStyle.SIZE_XS if _short
		else UiStyle.SIZE_M, Color.WHITE, UiStyle.display_font()), true))
	var mark := UiStyle.caption("", UiStyle.ACCENT, UiStyle.SIZE_XS)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(mark)
	_marks[choice] = mark
	text.add_child(MenuKit.trimmed(UiStyle.label(about, UiStyle.SIZE_XS,
		UiStyle.ACCENT if choice == NextVote.PROPOSAL else UiStyle.TEXT_DIM.lightened(0.2)),
		true))
	var count := UiStyle.label("", UiStyle.SIZE_M if _short else UiStyle.SIZE_L, Color.WHITE,
		UiStyle.FONT_BOLD)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	_cards[choice] = card
	_counts[choice] = count
	return card


func _set_count(choice: int, text: String, leading: bool) -> void:
	if not _counts.has(choice):
		return
	var label: Label = _counts[choice]
	label.visible = _online and not text.is_empty()
	label.text = text
	label.add_theme_color_override("font_color", UiStyle.ACCENT if leading else UiStyle.TEXT)
