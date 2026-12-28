extends VBoxContainer
## 장비 화면의 장식 줄. 하나를 고르면 어느 총을 들든 총 옆에 매달린다(game/weapons/charm.gd).
## 레벨이 모자란 것은 풀리는 레벨이 적혀 있다. 레벨 30 뒤에 풀리는 장식은 30이 되면 보인다. 고르는 대로 저장하고, 들고 있던 총에도 바로 단다.

signal picked(charm: String)

const CareerPages := preload("res://game/ui/menu/career_pages.gd")
const Charm := preload("res://game/weapons/charm.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Progression := preload("res://game/core/progression.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
## 칸의 너비: 레벨이 다 오르기 전과, 장식이 더 늘어난 뒤(한 줄에 다 들어가게).
const CHIP_WIDTH := 48.0
const CHIP_NARROW := 40.0


func _init(level: int) -> void:
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_PASS
	var worn := Charm.chosen(level)
	var head := UiStyle.row(10)
	add_child(head)
	head.add_child(UiStyle.caption("CHARM", UiStyle.ACCENT))
	head.add_child(MenuKit.trimmed(UiStyle.label(_note(worn, level), UiStyle.SIZE_XS,
		UiStyle.TEXT_DIM)))
	var line := HFlowContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_theme_constant_override("h_separation", 4)
	line.add_theme_constant_override("v_separation", 4)
	add_child(line)
	line.add_child(_chip(Charm.NONE, 0, level, worn == Charm.NONE))
	for reward: Array in Progression.REWARDS:
		if reward[1] == "charm" and _shown(int(reward[0]), level):
			line.add_child(_chip(reward[2], int(reward[0]), level, reward[2] == worn))


static func _shown(needed: int, level: int) -> bool:
	return needed <= Progression.CORE_LEVEL or level >= Progression.CORE_LEVEL


## 줄 옆의 설명: 단 것, 그리고 다음에 풀릴 것.
static func _note(worn: String, level: int) -> String:
	var text := "No charm" if worn == Charm.NONE \
		else "%s, on every gun you carry" % str(Progression.CHARMS[worn][0]).capitalize()
	for reward: Array in Progression.REWARDS:
		if reward[1] == "charm" and int(reward[0]) > level:
			return "%s  ·  next: %s at level %d" % [
				text, str(Progression.CHARMS[reward[2]][0]).capitalize(), int(reward[0])]
	return text


func _chip(charm: String, needed: int, level: int, on: bool) -> Button:
	var chip := Button.new()
	chip.theme_type_variation = "SegmentButton"
	chip.toggle_mode = true
	chip.button_pressed = on
	var width := CHIP_WIDTH if level < Progression.CORE_LEVEL else CHIP_NARROW
	chip.custom_minimum_size = Vector2(UiScreen.tap(width), UiScreen.cell_height())
	chip.pressed.connect(func() -> void: picked.emit(charm), CONNECT_DEFERRED)
	if charm == Charm.NONE:
		chip.text = "NONE"
		chip.tooltip_text = "No charm"
		chip.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
		return chip
	chip.tooltip_text = str(Progression.CHARMS[charm][0]).capitalize()
	var open := level >= needed
	var ink := (Progression.CHARMS[charm][1] as Color).lightened(0.15)
	var face: Label = UiStyle.icon(CareerPages.CHARM_ICONS[charm], UiStyle.SIZE_L, ink)
	if not open:
		chip.disabled = true
		chip.tooltip_text += ": level %d" % needed
		face = UiStyle.label("LV %d" % needed, UiStyle.SIZE_XS, UiStyle.TEXT_DIM)
	face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(face)
	return chip
