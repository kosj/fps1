extends VBoxContainer
## 로드아웃의 EQUIPMENT 화면: 살상 하나, 전술 하나, 킬스트릭 다섯 가운데 셋(game/match/field_kit.gd).
## 킬스트릭은 늘 셋이 차 있다: 고른 것을 누르면 뺄 것으로 표시되고, 다음에 누른 것이 그 자리에 들어온다.
## 표시 없이 다른 것을 누르면 필요한 킬 수가 가장 가까운 것과 바꾼다. 레벨과 관계없이 처음부터 모두 쓴다.

## 선택이 바뀌었을 때(field_kit.gd의 번호).
signal picked(kit: int)

const FieldKit := preload("res://game/match/field_kit.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const GearIcon := preload("res://game/ui/gear_icon.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const SLOTS := [["LETHAL", FieldKit.LETHALS], ["TACTICAL", FieldKit.TACTICALS]]
const HOW := "Pick three. Press one to swap it out, then its replacement."

var kit := 0

var _narrow := false
## 뺄 것으로 표시한 킬스트릭(없으면 빈 문자열).
var _leaving := ""
## 살상과 전술: 칸마다 [설명, 단추들]. 킬스트릭: 종류 → [단추, 그림, 상태].
var _items: Array = []
var _streaks := {}
var _streak_note: Label


func _init(p_kit: int, narrow: bool) -> void:
	kit = FieldKit.valid(p_kit)
	_narrow = narrow
	add_theme_constant_override("separation", 10)
	mouse_filter = Control.MOUSE_FILTER_PASS
	for slot in SLOTS.size():
		add_child(_item_row(slot))
	var box := UiStyle.column(4)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(box)
	var head := UiStyle.row(10)
	box.add_child(head)
	head.add_child(UiStyle.caption("KILLSTREAKS", UiStyle.ACCENT))
	_streak_note = MenuKit.trimmed(UiStyle.label(HOW, UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	head.add_child(_streak_note)
	var kinds: Array = Killstreaks.KINDS.duplicate()
	kinds.sort_custom(func(a: String, b: String) -> bool:
		return Killstreaks.COST[a] < Killstreaks.COST[b])
	for kind: String in kinds:
		box.add_child(_streak_card(kind))
	_show()


## 살상(0)이나 전술(1)을 고른다.
func choose(slot: int, choice: int) -> void:
	_set_kit(FieldKit.with_item(kit, slot, choice))


## 킬스트릭 하나를 눌렀다: 고른 것이면 뺄 것으로 표시하고, 아니면 그 자리(없으면 비슷한 것)에 넣는다.
func press_streak(kind: String) -> void:
	var chosen := FieldKit.streaks_of(kit)
	if chosen.has(kind):
		_leaving = "" if _leaving == kind else kind
		_show()
		return
	var slot := chosen.find(_leaving)
	if slot < 0:
		slot = _closest(chosen, kind)
	_leaving = ""
	_set_kit(FieldKit.with_streak(kit, slot, kind))


## 필요한 킬 수가 kind와 가장 비슷한 칸.
static func _closest(chosen: Array, kind: String) -> int:
	var best := 0
	for slot in chosen.size():
		var gap := absi(Killstreaks.COST[chosen[slot]] - Killstreaks.COST[kind])
		if gap < absi(Killstreaks.COST[chosen[best]] - Killstreaks.COST[kind]):
			best = slot
	return best


func _set_kit(wanted: int) -> void:
	if wanted != kit:
		kit = wanted
		picked.emit(kit)
	_show()


## 살상이나 전술 한 줄: 이름, 고른 것의 장단점, 두 장의 카드.
func _item_row(slot: int) -> Control:
	var box := UiStyle.column(4)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var head := UiStyle.row(10)
	box.add_child(head)
	head.add_child(UiStyle.caption(SLOTS[slot][0], UiStyle.ACCENT))
	var note := MenuKit.trimmed(UiStyle.label("", UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	head.add_child(note)
	var line := UiStyle.row(6)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(line)
	var group := ButtonGroup.new()
	var cards: Array = []
	for choice: int in SLOTS[slot][1].size():
		var kind: String = SLOTS[slot][1][choice]
		var card := MenuKit.card_toggle(group, kind, false)
		card.custom_minimum_size.y = UiScreen.tap(46.0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.pressed.connect(choose.bind(slot, choice))
		var row := UiStyle.row(10)
		MenuKit.fill(card, row, 10, 5)
		row.add_child(GearIcon.new(kind, 26.0))
		row.add_child(MenuKit.trimmed(UiStyle.label(FieldKit.TITLES[kind],
			UiStyle.SIZE_S if _narrow else UiStyle.SIZE_M, Color.WHITE, UiStyle.display_font())))
		line.add_child(card)
		cards.append(card)
	_items.append([note, cards])
	return box


## 킬스트릭 한 장: 그림, 이름과 하는 일, 필요한 킬 수와 지금 상태.
func _streak_card(kind: String) -> Control:
	var card := MenuKit.card_toggle(null, kind, false)
	card.custom_minimum_size.y = UiScreen.tap(48.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(press_streak.bind(kind))
	var row := UiStyle.row(12)
	MenuKit.fill(card, row, 10, 4)
	var icon := GearIcon.new(kind, 28.0)
	row.add_child(icon)
	var text := UiStyle.column(0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	text.add_child(MenuKit.trimmed(UiStyle.label(Killstreaks.TITLES[kind],
		UiStyle.SIZE_S if _narrow else UiStyle.SIZE_M, Color.WHITE, UiStyle.display_font())))
	text.add_child(MenuKit.trimmed(UiStyle.label(Killstreaks.NOTES[kind], UiStyle.SIZE_XS,
		UiStyle.TEXT_DIM)))
	var side := UiStyle.column(0)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(side)
	var cost := UiStyle.label("%d KILLS" % Killstreaks.COST[kind], UiStyle.SIZE_S)
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(cost)
	var state := UiStyle.label("", UiStyle.SIZE_XS, UiStyle.ACCENT)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	side.add_child(state)
	_streaks[kind] = [card, icon, state]
	return card


## 고른 것에 맞춰 카드와 설명을 고친다. 카드를 새로 만들지 않아 키보드나 패드의 초점이 남는다.
func _show() -> void:
	for slot in _items.size():
		var held: String = FieldKit.lethal_of(kit) if slot == 0 else FieldKit.tactical_of(kit)
		(_items[slot][0] as Label).text = FieldKit.NOTES[held]
		for card: Button in _items[slot][1]:
			card.set_pressed_no_signal(card.get_meta("value") == held)
	var chosen := FieldKit.streaks_of(kit)
	for kind: String in _streaks:
		var on := chosen.has(kind)
		(_streaks[kind][0] as Button).set_pressed_no_signal(on)
		(_streaks[kind][1] as GearIcon).color = Color.WHITE if on else UiStyle.TEXT_DIM
		(_streaks[kind][2] as Label).text = \
			"SWAP OUT" if kind == _leaving else ("PICKED" if on else "")
	_streak_note.text = HOW if _leaving.is_empty() \
		else "Now press what takes the place of the %s." % Killstreaks.TITLES[_leaving]
