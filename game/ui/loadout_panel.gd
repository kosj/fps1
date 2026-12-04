extends CanvasLayer
## 로드아웃 선택 화면. 주무기 네 가지를 카드(옆모습, 이름, 부착물, 능력치 막대)로 보여 주고,
## 카드를 누르면 그 총을 고르고 닫힌다. 권총은 늘 함께 든다.
## GUNSMITH를 누르면 총마다 부착물(조준경, 총구, 탄창)을 고르는 화면으로 바뀐다
## (game/weapons/attachments.gd). 고른 부착물은 바로 저장되고, 들고 있는 총의 부착물이 바뀌었으면
## 닫을 때 chosen을 한 번 더 보내 바로 반영되게 한다. 시작 화면과 일시 정지 화면이 함께 쓴다.

## 주무기를 골랐을 때(game/weapons/armory.gd의 번호). 그다음 closed가 온다.
signal chosen(id: int)
signal closed

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const Progression := preload("res://game/core/progression.gd")
const STAT_NAMES := ["DAMAGE", "FIRE RATE", "RANGE", "HANDLING"]
## 화면 폭이 이보다 좁으면(세로로 든 휴대폰) 카드를 두 줄로 놓는다.
const WIDE_WIDTH := 1000.0
const SHORT_HEIGHT := 600.0

## 지금 고른 주무기. 화면을 열기 전에 넣어 두면 그 카드가 강조된다.
var selected := Armory.DEFAULT_PRIMARY
var back_button: Button
var gunsmith_button: Button

var _cards := {}
var _done := false
var _level := 1
var _hint: Label
var _heading: Label
var _short := false
var _wide := true
var _weapons_page: Control
var _smith_page: Control
## 건스미스에서 고치는 총. -1이면 무기 카드 화면이다.
var _smith_id := -1
## 열 때의 부착물(닫을 때 바뀌었는지 본다).
var _builds_at_open := {}
var _sent := false


func _ready() -> void:
	layer = 40
	_level = Progression.saved_level()
	for id: int in Armory.PRIMARIES:
		_builds_at_open[id] = Attachments.saved_build(id)
	var view := get_viewport().get_visible_rect().size
	_short = view.y < SHORT_HEIGHT
	_wide = view.x >= WIDE_WIDTH or _short
	var column := MenuKit.centered_panel(self, Color(0.01, 0.015, 0.02, 0.86), 0.0)
	var title := UiStyle.row(14)
	column.add_child(title)
	back_button = Button.new()
	back_button.theme_type_variation = "GhostButton"
	back_button.text = "BACK"
	back_button.pressed.connect(_back)
	gunsmith_button = MenuKit.icon_button("GUNSMITH", "sliders")
	gunsmith_button.custom_minimum_size = Vector2(170.0, 40.0)
	gunsmith_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gunsmith_button.pressed.connect(func() -> void: open_gunsmith(selected))
	var heading := UiStyle.column(0)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(heading)
	_heading = UiStyle.label("LOADOUT", UiStyle.SIZE_XL if _short else UiStyle.SIZE_XXL,
		Color.WHITE, UiStyle.display_font())
	heading.add_child(_heading)
	_hint = UiStyle.caption("Choose your primary weapon  ·  level %d" % _level, UiStyle.TEXT_DIM, 12)
	heading.add_child(_hint)
	title.add_child(gunsmith_button)
	title.add_child(back_button)
	_weapons_page = UiStyle.column(10)
	column.add_child(_weapons_page)
	_smith_page = UiStyle.column(10 if not _short else 6)
	_smith_page.visible = false
	column.add_child(_smith_page)
	_fill_weapons_page()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


## 주무기를 고르고 화면을 닫는다.
func pick(id: int) -> void:
	if _done:
		return
	if not Progression.is_unlocked(id, _level):
		var needed := Progression.unlock_level(id)
		_hint.text = "%s unlocks at level %d" % [Armory.title(id).to_upper(), needed]
		_hint.add_theme_color_override("font_color", UiStyle.ACCENT)
		_highlight()
		return
	selected = Armory.valid_primary(id)
	_highlight()
	_sent = true
	chosen.emit(selected)
	_close()


## 건스미스 화면을 연다(id는 고칠 총). 잠긴 총은 열지 않는다.
func open_gunsmith(id: int) -> void:
	if not Progression.is_unlocked(id, _level):
		id = Armory.DEFAULT_PRIMARY
	_smith_id = id
	_weapons_page.visible = false
	_smith_page.visible = true
	gunsmith_button.visible = false
	_heading.text = "GUNSMITH"
	_hint.text = "Attachments save as you pick  ·  every attachment slows aiming a little"
	_hint.remove_theme_color_override("font_color")
	_fill_smith_page()


## 건스미스에서 BACK이면 무기 카드로, 무기 카드에서 BACK이면 닫는다.
func _back() -> void:
	if _smith_id < 0:
		_close()
		return
	_smith_id = -1
	_smith_page.visible = false
	_weapons_page.visible = true
	gunsmith_button.visible = true
	_heading.text = "LOADOUT"
	_hint.text = "Choose your primary weapon  ·  level %d" % _level
	_fill_weapons_page()


func _close() -> void:
	if _done:
		return
	_done = true
	# 들고 있는 총의 부착물을 바꿨으면 고른 것으로 다시 알려 바로(또는 다음 리스폰에) 반영되게 한다.
	if not _sent and Attachments.saved_build(selected) != int(_builds_at_open.get(selected, 0)):
		chosen.emit(selected)
	closed.emit()
	queue_free()


func _fill_weapons_page() -> void:
	_clear(_weapons_page)
	_cards.clear()
	var grid := GridContainer.new()
	grid.columns = Armory.PRIMARIES.size() if _wide else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for id: int in Armory.PRIMARIES:
		grid.add_child(_card(id))
	_weapons_page.add_child(grid)
	_weapons_page.add_child(_sidearm_row())
	_highlight()


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _card(id: int) -> Control:
	var unlocked := Progression.is_unlocked(id, _level)
	var card := Button.new()
	card.theme_type_variation = "CardButton"
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(200.0, 208.0) if _short else Vector2(250.0, 280.0)
	card.pressed.connect(pick.bind(id))
	_cards[id] = card
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	card.add_child(margin)
	var box := UiStyle.column(3)
	margin.add_child(box)
	var head := UiStyle.row(6)
	box.add_child(head)
	var role := UiStyle.caption(Armory.ROLES[id], UiStyle.TEXT_DIM, 11)
	role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(role)
	if not unlocked:
		head.add_child(UiStyle.icon("lock", UiStyle.SIZE_S, UiStyle.ACCENT))
		head.add_child(UiStyle.caption("LEVEL %d" % Progression.unlock_level(id), UiStyle.ACCENT, 11))
	var icon := TextureRect.new()
	icon.texture = Armory.ICONS[id]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(180.0, 58.0) if _short else Vector2(228.0, 92.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(icon)
	box.add_child(UiStyle.label(Armory.title(id).to_upper(), UiStyle.SIZE_L + 2, Color.WHITE,
		UiStyle.display_font()))
	var build := Attachments.allowed(Armory.WEAPONS[id], Attachments.saved_build(id))
	var fitted := Attachments.summary(build)
	box.add_child(UiStyle.caption(fitted if fitted else "NO ATTACHMENTS",
		UiStyle.ACCENT if fitted else UiStyle.TEXT_FAINT, 10))
	var values: Array = Armory.stats(id, build)
	for index in STAT_NAMES.size():
		var row := UiStyle.row(8)
		var caption := UiStyle.caption(STAT_NAMES[index], UiStyle.TEXT_FAINT, 10)
		caption.custom_minimum_size = Vector2(66.0, 0.0)
		row.add_child(caption)
		row.add_child(_bar(float(values[index])))
		box.add_child(row)
	if not unlocked:
		# 잠긴 총은 흐리게: 고를 수는 없고, 누르면 풀리는 레벨을 알려 준다.
		icon.modulate = Color(1.0, 1.0, 1.0, 0.35)
		box.modulate = Color(1.0, 1.0, 1.0, 0.7)
	return card


## 건스미스 화면: 위에 고칠 총 고르기, 왼쪽에 총(옆모습, 능력치, 숫자), 오른쪽에 세 칸의 부착물.
func _fill_smith_page() -> void:
	_clear(_smith_page)
	var data: Resource = Armory.WEAPONS[_smith_id]
	var build := Attachments.allowed(data, Attachments.saved_build(_smith_id))
	var tabs := UiStyle.row(8)
	_smith_page.add_child(tabs)
	for id: int in Armory.PRIMARIES:
		var tab := Button.new()
		tab.theme_type_variation = "CardButton"
		tab.toggle_mode = true
		tab.text = Armory.title(id).to_upper()
		tab.button_pressed = id == _smith_id
		tab.disabled = not Progression.is_unlocked(id, _level)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(open_gunsmith.bind(id), CONNECT_DEFERRED)
		tabs.add_child(tab)
	var body := UiStyle.row(18)
	_smith_page.add_child(body)
	body.add_child(_smith_weapon(_smith_id, build))
	var slots := UiStyle.column(4 if _short else 10)
	slots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(slots)
	var chosen_parts := Attachments.parts(build)
	for slot in Attachments.SLOT_NAMES.size():
		slots.add_child(_slot_row(data, slot, int(chosen_parts[slot])))
	var footer := UiStyle.row(12)
	footer.alignment = BoxContainer.ALIGNMENT_END
	_smith_page.add_child(footer)
	var equip := MenuKit.icon_button("EQUIP " + Armory.title(_smith_id).to_upper(), "check",
		"PrimaryButton")
	equip.custom_minimum_size = Vector2(300.0, 40.0 if _short else 44.0)
	equip.pressed.connect(pick.bind(_smith_id))
	footer.add_child(equip)


## 건스미스 왼쪽: 총의 옆모습, 이름, 부착물을 단 능력치 막대와 숫자(탄창, 정조준 시간, 사거리).
func _smith_weapon(id: int, build: int) -> Control:
	var box := UiStyle.column(3)
	box.custom_minimum_size = Vector2(230.0 if _short else 280.0, 0.0)
	var icon := TextureRect.new()
	icon.texture = Armory.ICONS[id]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(200.0, 56.0) if _short else Vector2(260.0, 96.0)
	box.add_child(icon)
	box.add_child(UiStyle.label(Armory.title(id).to_upper(), UiStyle.SIZE_L + 2, Color.WHITE,
		UiStyle.display_font()))
	var values: Array = Armory.stats(id, build)
	for index in STAT_NAMES.size():
		var row := UiStyle.row(8)
		var caption := UiStyle.caption(STAT_NAMES[index], UiStyle.TEXT_FAINT, 10)
		caption.custom_minimum_size = Vector2(66.0, 0.0)
		row.add_child(caption)
		row.add_child(_bar(float(values[index])))
		box.add_child(row)
	var data: Resource = Attachments.apply(Armory.WEAPONS[id], build)
	var facts := "MAG %d  ·  AIM %.2f s  ·  RANGE %d m" % [int(data.get("magazine_size")),
		float(data.get("ads_time")), roundi(float(data.get("falloff_start")))]
	box.add_child(UiStyle.caption(facts, UiStyle.TEXT, 11))
	return box


## 부착물 한 칸: 이름, 고를 것들(누르면 바로 저장), 지금 고른 것의 장단점.
func _slot_row(data: Resource, slot: int, current: int) -> Control:
	var box := UiStyle.column(2)
	var line := UiStyle.row(6)
	box.add_child(line)
	var caption := UiStyle.caption(Attachments.SLOT_NAMES[slot], UiStyle.TEXT_FAINT, 11)
	caption.custom_minimum_size = Vector2(84.0, 0.0)
	line.add_child(caption)
	var count := Attachments.choices(data, slot)
	for choice in Attachments.SLOT_COUNTS[slot]:
		var chip := Button.new()
		chip.theme_type_variation = "CardButton"
		chip.toggle_mode = true
		chip.text = Attachments.choice_name(slot, choice)
		chip.button_pressed = choice == current
		chip.disabled = choice >= count
		chip.custom_minimum_size = Vector2(0.0, 30.0 if _short else 36.0)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", UiStyle.SIZE_S)
		chip.pressed.connect(_choose.bind(slot, choice), CONNECT_DEFERRED)
		line.add_child(chip)
	var note := Attachments.note(slot, current)
	if count == 1:
		note = "Built-in scope"
	var under := UiStyle.row(6)
	under.add_child(UiStyle.spacer(84.0))
	under.add_child(UiStyle.caption(note, UiStyle.TEXT_DIM, 11))
	box.add_child(under)
	return box


## 부착물 하나를 고른다. 바로 저장하고 화면을 다시 그린다.
func _choose(slot: int, choice: int) -> void:
	if _smith_id < 0:
		return
	var data: Resource = Armory.WEAPONS[_smith_id]
	var build := Attachments.with_part(Attachments.saved_build(_smith_id), slot, choice)
	Attachments.save_build(_smith_id, Attachments.allowed(data, build))
	_fill_smith_page()


func _sidearm_row() -> Control:
	var row := UiStyle.row(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var icon := TextureRect.new()
	icon.texture = Armory.ICONS[Armory.SIDEARM]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(64.0, 34.0)
	row.add_child(icon)
	var title := Armory.title(Armory.SIDEARM).to_upper()
	row.add_child(UiStyle.caption("Sidearm  %s  ·  always carried  ·  key 2" % title,
		UiStyle.TEXT_DIM, 12))
	return row


func _bar(value: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(110.0, 5.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("fill", UiStyle.box(UiStyle.TEXT, Color(), 0, 1))
	return bar


func _highlight() -> void:
	for id: int in _cards:
		(_cards[id] as Button).set_pressed_no_signal(id == selected)
