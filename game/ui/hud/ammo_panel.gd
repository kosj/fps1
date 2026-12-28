extends PanelContainer
## 무기와 탄약: 무기 옆모습, 탄창 남은 수(크게)와 탄창 크기, 무기 이름, 던질 것 둘의 그림과 수, 누를 키.
## 탄이 적으면 적 색으로, 재장전 중이면 이름 자리에 호박색 RELOADING.
## 터치에서는 그림과 탄약만 한 줄로 보인다(수류탄 수는 단추에 붙는다).

const UiStyle := preload("res://game/ui/ui_style.gd")
const GearIcon := preload("res://game/ui/gear_icon.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const Settings := preload("res://game/core/settings.gd")
const Armory := preload("res://game/weapons/armory.gd")

var _plate: StyleBoxFlat
var _icon: TextureRect
var _name: Label
var _title := ""
var _ammo: Label
var _magazine: Label
var _bottom: HBoxContainer
## 동작 -> [키, 아이콘, 수].
var _throwables := {}
var _revision := -1
var _low := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate = UiStyle.cut_box(UiStyle.HUD_PANEL, 10)
	add_theme_stylebox_override("panel", UiStyle.margins(_plate, 14, 5))
	var column := UiStyle.column(0)
	add_child(column)
	var top := UiStyle.row(12)
	top.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(top)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(112.0, 46.0)
	# 어두운 판 위에서도 윤곽이 보이게 밝힌다.
	_icon.self_modulate = Color(1.5, 1.52, 1.56)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_icon)
	var count := UiStyle.row(3)
	count.alignment = BoxContainer.ALIGNMENT_END
	top.add_child(count)
	_ammo = UiStyle.label("30", UiStyle.SIZE_XXL, UiStyle.TEXT, UiStyle.FONT_DISPLAY)
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.custom_minimum_size.x = 46.0
	count.add_child(_ammo)
	_magazine = UiStyle.label("/30", UiStyle.SIZE_L, UiStyle.TEXT_DIM, UiStyle.FONT_BOLD)
	_magazine.size_flags_vertical = Control.SIZE_SHRINK_END
	count.add_child(_magazine)
	_bottom = UiStyle.row(5)
	_bottom.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(_bottom)
	_name = UiStyle.caption("", UiStyle.TEXT_DIM, UiStyle.SIZE_XS)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom.add_child(_name)
	for item: Array in [["grenade", "frag"], ["tactical", "flash"]]:
		var cap := KeyCap.of_action(item[0])
		var icon := GearIcon.new(item[1], 20.0, UiStyle.TEXT)
		var number := UiStyle.label("0", UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD)
		number.custom_minimum_size.x = 14.0
		for node: Control in [cap, icon, number]:
			_bottom.add_child(node)
		_throwables[item[0]] = [cap, icon, number]


## 터치의 작은 배치.
func set_compact(compact: bool) -> void:
	UiStyle.margins(_plate, 12 if compact else 14, 0 if compact else 5)
	custom_minimum_size.y = 38.0 if compact else 0.0
	_icon.custom_minimum_size = Vector2(60.0, 24.0) if compact else Vector2(112.0, 46.0)
	_ammo.add_theme_font_size_override("font_size", 22 if compact else UiStyle.SIZE_XXL)
	_ammo.custom_minimum_size.x = 30.0 if compact else 46.0
	_magazine.add_theme_font_size_override("font_size",
		UiStyle.SIZE_S if compact else UiStyle.SIZE_L)
	_bottom.visible = not compact


func set_weapon(weapon_id: int, slot: int) -> void:
	_icon.texture = Armory.ICONS[weapon_id] if weapon_id < Armory.ICONS.size() else null
	_title = "%d  %s" % [slot + 1, Armory.title(weapon_id).to_upper()]
	_name.text = _title
	if _revision != Settings.revision:
		_revision = Settings.revision
		for action: String in _throwables:
			(_throwables[action][0] as KeyCap).refresh()


func set_ammo(ammo: int, magazine_size: int) -> void:
	_ammo.text = str(ammo)
	_magazine.text = "/%d" % magazine_size
	_low = ammo <= magazine_size / 5
	_ammo.add_theme_color_override("font_color", UiStyle.enemy() if _low else UiStyle.TEXT)


func set_reloading(reloading: bool) -> void:
	_name.text = "RELOADING" if reloading else _title
	_name.add_theme_color_override("font_color", UiStyle.ACCENT if reloading else UiStyle.TEXT_DIM)
	if reloading:
		_ammo.add_theme_color_override("font_color", UiStyle.ACCENT)
	else:
		_ammo.add_theme_color_override("font_color", UiStyle.enemy() if _low else UiStyle.TEXT)


## 고른 살상 장비와 전술 장비의 이름(game/match/field_kit.gd).
func set_kit(lethal: String, tactical: String) -> void:
	(_throwables["grenade"][1] as GearIcon).kind = lethal
	(_throwables["tactical"][1] as GearIcon).kind = tactical


func set_grenades(frags: int, flashes: int) -> void:
	for pair: Array in [["grenade", frags], ["tactical", flashes]]:
		var parts: Array = _throwables[pair[0]]
		(parts[2] as Label).text = str(pair[1])
		for node: Control in parts:
			node.modulate.a = 1.0 if int(pair[1]) != 0 else 0.4
