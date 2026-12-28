extends VBoxContainer
## 로드아웃: 왼쪽(좁으면 위)에 주무기 목록, 오른쪽에 고른 총의 모습, 능력치와 부착물.
## 총을 누르면 바로 그 총을 들고(저장), 부착물, 위장, 장식도 누르는 대로 저장된다. 잠긴 총은 살펴볼 수만 있고,
## 잠긴 부착물은 풀리는 레벨이 적혀 있다. 목록의 맨 위 EQUIPMENT는 모든 총에 함께 쓰는 장비와 킬스트릭의
## 화면이다(kit_page.gd).
## 시작 화면의 LOADOUT 판과 경기 중의 로드아웃 화면(loadout_panel.gd)이 함께 쓴다.

## 주무기를 골랐을 때(game/weapons/armory.gd의 번호).
signal chosen(id: int)
## 부착물을 바꿨을 때(그 총의 번호). 장비나 킬스트릭을 바꿔도 지금 든 총의 번호로 온다.
signal fitted(id: int)

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const FieldKit := preload("res://game/match/field_kit.gd")
const GearIcon := preload("res://game/ui/gear_icon.gd")
const KitPage := preload("res://game/ui/menu/kit_page.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const MoveMath := preload("res://game/movement/move_math.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const StatBar := preload("res://game/ui/menu/stat_bar.gd")
const Progression := preload("res://game/core/progression.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const CamoRow := preload("res://game/ui/menu/camo_row.gd")
const Charm := preload("res://game/weapons/charm.gd")
const CharmRow := preload("res://game/ui/menu/charm_row.gd")
## Armory.stats()가 돌려주는 차례.
const STAT_NAMES := ["DAMAGE", "FIRE RATE", "RANGE", "AIM SPEED", "CONTROL", "MOVEMENT"]
## 칸을 보이는 차례(두 칸씩 놓으면 조준경과 탄창, 총구와 보조 무기가 한 줄에 오고 개머리판은 혼자다).
const SLOT_ORDER := [0, 2, 1, 3, Attachments.STOCK_SLOT]

## 지금 든 주무기.
var selected := Armory.DEFAULT_PRIMARY

## 지금 살펴보는 총(잠겨 있어 들 수 없는 총일 수도 있다).
var _shown := Armory.DEFAULT_PRIMARY
## 총 대신 장비 화면을 보고 있는지.
var _on_kit := false
var _level := 1
var _wide := true
var _roomy := false
## 두 칸을 한 줄에 놓되 단추가 좁아 작은 글자를 쓰는 너비인지(일시 정지 화면).
var _tight := false
var _short := false
var _cards := {}
var _kit_card: Button
var _kit_icons: Array = []
var _group := ButtonGroup.new()
var _detail: VBoxContainer


func _init(canvas: Vector2, room: float, primary: int) -> void:
	_short = UiScreen.is_short(canvas)
	_wide = room >= 640.0
	_roomy = room >= 840.0
	_tight = _roomy and room < 900.0
	_level = Progression.saved_level()
	selected = Armory.valid_primary(primary)
	_shown = selected
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var body: BoxContainer = UiStyle.row(18) if _wide else UiStyle.column(10)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	body.add_child(_weapon_list(room))
	var parts := MenuKit.scroll_column(8)
	_detail = parts[1]
	body.add_child(parts[0])
	_refresh()


## 주무기를 든다. 잠겨 있으면 살펴보기만 한다.
func pick(id: int) -> void:
	_on_kit = false
	_shown = Armory.valid_primary(id)
	if Progression.is_unlocked(_shown, _level):
		selected = _shown
		chosen.emit(selected)
	_refresh()


## 살펴보는 총의 부착물 하나를 고른다. 바로 저장한다.
func fit(slot: int, choice: int) -> void:
	var data: Resource = Armory.WEAPONS[_shown]
	if _level < Progression.part_level(slot, choice):
		return
	var build := Attachments.with_part(Attachments.saved_build(_shown), slot, choice)
	Attachments.save_build(_shown, Attachments.allowed(data, build))
	fitted.emit(_shown)
	_refresh()


## 장비와 킬스트릭을 고르는 화면을 연다.
func open_kit() -> KitPage:
	_on_kit = true
	_refresh()
	return _detail.get_child(0)


## 장비와 킬스트릭의 선택(field_kit.gd의 번호). 바로 저장한다.
func pack_kit(kit: int) -> void:
	FieldKit.save(kit)
	fitted.emit(selected)
	_show_kit()


## 살펴보는 총의 위장을 고른다. 바로 저장하고, 들고 있던 총이면 그 자리에서 갈아입힌다.
func wear(camo: String) -> void:
	WeaponMastery.choose_camo(_shown, camo)
	get_tree().call_group(&"own_gun", &"repaint")
	_refresh()


## 총에 매달 장식을 고른다(모든 총에 함께 쓴다). 위장과 같이 바로 저장하고 바로 단다.
func hang(charm: String) -> void:
	Charm.choose(charm)
	get_tree().call_group(&"own_gun", &"repaint")
	_refresh()


## 목록 차례: 먼저 풀리는 총부터.
static func in_unlock_order() -> Array:
	var ids: Array = Armory.PRIMARIES.duplicate()
	ids.sort_custom(func(a: int, b: int) -> bool:
		return Progression.unlock_level(a) < Progression.unlock_level(b))
	return ids


func _weapon_list(room: float) -> Control:
	var scroll := ScrollContainer.new()
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.follow_focus = true
	var list: Container
	if _wide:
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size.x = 250.0 if room >= 840.0 else 222.0
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list = UiStyle.column(6)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.custom_minimum_size.y = 52.0 if _short else 104.0
		list = UiStyle.row(6)
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(list)
	list.add_child(_equipment_card())
	for id: int in in_unlock_order():
		list.add_child(_weapon_card(id))
	return scroll


## 목록의 첫 장: 고른 장비 둘과 킬스트릭 셋의 그림.
func _equipment_card() -> Control:
	_kit_card = MenuKit.card_toggle(_group, "kit", false)
	var tall := 52.0 if _short or _wide else 104.0
	_kit_card.custom_minimum_size = Vector2(0.0 if _wide else 136.0, tall)
	_kit_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kit_card.pressed.connect(open_kit)
	var box := UiStyle.column(3)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	MenuKit.fill(_kit_card, box, 10, 4)
	box.add_child(MenuKit.trimmed(UiStyle.label("EQUIPMENT", UiStyle.SIZE_M, Color.WHITE,
		UiStyle.display_font())))
	var line := UiStyle.row(6)
	box.add_child(line)
	for index in FieldKit.PICKS + 2:
		var icon := GearIcon.new("", 17.0)
		line.add_child(icon)
		_kit_icons.append(icon)
	_show_kit()
	return _kit_card


func _show_kit() -> void:
	var kit := FieldKit.saved()
	var kinds := [FieldKit.lethal_of(kit), FieldKit.tactical_of(kit)] + FieldKit.streaks_of(kit)
	for index in _kit_icons.size():
		(_kit_icons[index] as GearIcon).kind = kinds[index]


## 목록의 총 한 장: 옆모습, 이름과 종류, 잠겼으면 풀리는 레벨, 들고 있으면 표시.
func _weapon_card(id: int) -> Control:
	var card := MenuKit.card_toggle(_group, id, id == _shown)
	# 좁은 화면의 가로 목록에서는 그림을 글자 위에 얹는다(낮으면 글자만).
	var tall := 60.0 if _short else 65.0
	if not _wide:
		tall = 52.0 if _short else 104.0
	card.custom_minimum_size = Vector2(0.0 if _wide else 136.0, tall)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(pick.bind(id))
	var row: BoxContainer = UiStyle.row(10) if _wide else UiStyle.column(2)
	MenuKit.fill(card, row, 10, 5)
	var text := UiStyle.column(0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	text.add_child(MenuKit.trimmed(UiStyle.label(Armory.title(id).to_upper(), UiStyle.SIZE_M,
		Color.WHITE, UiStyle.display_font())))
	var state := MenuKit.trimmed(UiStyle.label("", UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	text.add_child(state)
	var picture := MenuKit.picture(Armory.ICONS[id], Vector2(74.0 if _short else 96.0, 40.0))
	row.add_child(picture)
	if not _wide:
		row.move_child(picture, 0)
		picture.visible = not _short
	if not Progression.is_unlocked(id, _level):
		picture.modulate = Color(1.0, 1.0, 1.0, 0.3)
	_cards[id] = [card, state]
	return card


func _refresh() -> void:
	for id: int in _cards:
		(_cards[id][0] as Button).set_pressed_no_signal(id == _shown and not _on_kit)
		var state: Label = _cards[id][1]
		if not Progression.is_unlocked(id, _level):
			state.text = "Unlocks at level %d" % Progression.unlock_level(id)
			state.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
		elif id == selected:
			state.text = "EQUIPPED"
			state.add_theme_color_override("font_color", UiStyle.ACCENT)
		else:
			state.text = Armory.ROLES[id]
			state.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_kit_card.set_pressed_no_signal(_on_kit)
	MenuKit.clear(_detail)
	if _on_kit:
		var page := KitPage.new(FieldKit.saved(), not _wide or _tight)
		page.picked.connect(pack_kit)
		_detail.add_child(page)
		return
	var build := Progression.allowed_build(
		Attachments.allowed(Armory.WEAPONS[_shown], Attachments.saved_build(_shown)), _level)
	_detail.add_child(_weapon_head(build))
	if Progression.is_unlocked(_shown, _level):
		var chosen_parts := Attachments.parts(build)
		var line: BoxContainer
		for slot: int in SLOT_ORDER:
			var row := _slot_row(slot, int(chosen_parts[slot]))
			# 넓은 화면은 두 칸씩 한 줄에 놓는다. 그래야 위장까지 한눈에 보인다.
			if not _roomy:
				_detail.add_child(row)
				continue
			if line == null or line.get_child_count() == 2:
				line = UiStyle.row(14)
				line.mouse_filter = Control.MOUSE_FILTER_PASS
				_detail.add_child(line)
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.size_flags_stretch_ratio = Attachments.choices(Armory.WEAPONS[_shown], slot)
			line.add_child(row)
		var camos := CamoRow.new(_shown)
		camos.picked.connect(wear)
		_detail.add_child(camos)
		var charms := CharmRow.new(_level)
		charms.picked.connect(hang)
		_detail.add_child(charms)
	else:
		_detail.add_child(_locked_note())


## 총의 모습과 이름, 능력치.
func _weapon_head(build: int) -> Control:
	var box: BoxContainer = UiStyle.row(20) if _wide else UiStyle.column(8)
	var look := UiStyle.column(2)
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.size_flags_stretch_ratio = 0.9
	box.add_child(look)
	look.add_child(MenuKit.picture(Armory.ICONS[_shown], Vector2(150.0, 62.0)))
	look.add_child(MenuKit.trimmed(UiStyle.label(Armory.title(_shown).to_upper(),
		UiStyle.SIZE_L if _short else UiStyle.SIZE_XL, Color.WHITE, UiStyle.display_font())))
	look.add_child(MenuKit.trimmed(UiStyle.caption(Armory.ROLES[_shown], UiStyle.TEXT_DIM)))
	var data: Resource = Attachments.apply(Armory.WEAPONS[_shown], build)
	look.add_child(MenuKit.trimmed(UiStyle.label("%d rounds  ·  %.1f s reload" % [
		int(data.get("magazine_size")), float(data.get("reload_time"))],
		UiStyle.SIZE_XS, UiStyle.TEXT_DIM)))
	var stats := UiStyle.column(2 if _short else 4)
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(stats)
	var now := Armory.stats(_shown, build)
	var plain := Armory.stats(_shown)
	var texts := _facts(build)
	for index in STAT_NAMES.size():
		stats.add_child(StatBar.new(STAT_NAMES[index], float(now[index]), float(plain[index]),
			texts[index]))
	return box


## 막대 옆에 쓰는 실제 수치: 한 발의 피해, 분당 발수, 피해가 줄기 시작하는 거리, 정조준 시간, 반동 점수,
## 걷는 빠르기와 겨눈 채 걷는 빠르기(m/s).
func _facts(build: int) -> Array:
	var data: Resource = Attachments.apply(Armory.WEAPONS[_shown], build)
	var pellets := int(data.get("pellets"))
	var damage := "%d" % roundi(float(data.get("damage")))
	var pace: float = MoveMath.WALK_SPEED * float(data.get("move_scale"))
	return [
		damage if pellets <= 1 else "%s x %d" % [damage, pellets],
		"%d RPM" % roundi(60.0 / float(data.get("fire_interval"))),
		"%d M" % roundi(float(data.get("falloff_start"))),
		"%d MS" % roundi(float(data.get("ads_time")) * 1000.0),
		"%d" % roundi(float(Armory.stats(_shown, build)[4]) * 100.0),
		"%.1f / %.1f" % [pace, pace * float(data.get("ads_move_scale"))],
	]


## 부착물 한 칸: 이름, 고를 것들, 지금 고른 것의 장단점.
func _slot_row(slot: int, current: int) -> Control:
	var data: Resource = Armory.WEAPONS[_shown]
	var count := Attachments.choices(data, slot)
	var box := UiStyle.column(3)
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	var head := UiStyle.row(10)
	box.add_child(head)
	head.add_child(UiStyle.caption(Attachments.SLOT_NAMES[slot], UiStyle.ACCENT))
	var note := "Built-in scope" if count == 1 else Attachments.note(slot, current)
	head.add_child(MenuKit.trimmed(UiStyle.label(note, UiStyle.SIZE_XS, UiStyle.TEXT_DIM)))
	if count == 1:
		return box
	var line := UiStyle.row(3)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(line)
	for choice in count:
		var chip := Button.new()
		chip.theme_type_variation = "SegmentButton"
		chip.toggle_mode = true
		var part := Attachments.choice_name(slot, choice)
		var needed := Progression.part_level(slot, choice)
		chip.text = part
		if _level < needed:
			chip.text = "%s\nLEVEL %d" % [Attachments.SHORT.get(part, part), needed]
			chip.add_theme_constant_override("line_spacing", -2)
			chip.tooltip_text = "Unlocks at level %d" % needed
			chip.disabled = true
		chip.button_pressed = choice == current
		chip.clip_text = true
		if not _wide or _tight or chip.disabled:
			chip.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
		chip.custom_minimum_size.y = UiScreen.cell_height()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.pressed.connect(fit.bind(slot, choice), CONNECT_DEFERRED)
		line.add_child(chip)
	return box


## 잠긴 총: 언제 풀리는지와 거기까지 남은 경험치 막대.
func _locked_note() -> Control:
	var needed := Progression.unlock_level(_shown)
	var goal := Progression.level_start(needed)
	var xp := Progression.saved_xp()
	var box := UiStyle.column(6)
	var head := UiStyle.row(8)
	box.add_child(head)
	head.add_child(UiStyle.icon("lock", UiStyle.SIZE_M, UiStyle.ACCENT))
	head.add_child(UiStyle.label("Unlocks at level %d" % needed, UiStyle.SIZE_M))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 6.0
	bar.max_value = goal
	bar.value = xp
	box.add_child(bar)
	box.add_child(UiStyle.label("%d XP to go. Kills, medals and finished matches earn XP."
		% maxi(goal - xp, 0), UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	return box
