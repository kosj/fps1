extends VBoxContainer
## 장비 화면의 위장 줄. 총마다 따로 고르고, 무기 레벨이 모자란 것은 자물쇠와 풀리는 레벨이 적혀 있다.
## 고르는 대로 저장하며(game/core/weapon_mastery.gd), 다음에 총을 들 때부터 입혀진다.

signal picked(camo: String)

const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const Career := preload("res://game/match/career.gd")
const GunLook := preload("res://game/weapons/gun_look.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const SWATCH := preload("res://game/ui/menu/camo_swatch.gdshader")
const CHIP_WIDTH := 48.0


func _init(weapon: int) -> void:
	add_theme_constant_override("separation", 3)
	mouse_filter = Control.MOUSE_FILTER_PASS
	var career := Career.saved()
	var level: int = career.weapon_level(weapon)
	var worn := WeaponMastery.camo_of(weapon, level)
	var head := UiStyle.row(10)
	add_child(head)
	head.add_child(UiStyle.caption("CAMO", UiStyle.ACCENT))
	head.add_child(MenuKit.trimmed(UiStyle.label(_note(career, weapon, worn), UiStyle.SIZE_XS,
		UiStyle.TEXT_DIM)))
	var line := HFlowContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_theme_constant_override("h_separation", 4)
	line.add_theme_constant_override("v_separation", 4)
	add_child(line)
	for camo: String in [WeaponMastery.PLAIN] + WeaponMastery.CAMOS.keys():
		line.add_child(_chip(camo, level, camo == worn))


## 줄 옆의 설명: 지금 입힌 것, 그리고 다음에 풀릴 것.
func _note(career: RefCounted, weapon: int, worn: String) -> String:
	var name := "Plain finish" if worn == WeaponMastery.PLAIN \
		else str(WeaponMastery.CAMOS[worn][0]).capitalize()
	var row: Array = career.weapons.get(weapon, [0, 0, 0, 0])
	var next := WeaponMastery.next_camo(int(row[3]))
	if next.is_empty():
		return name
	return "%s  ·  next: %s at weapon level %d" % [
		name, str(next["title"]).capitalize(), int(next["level"])]


func _chip(camo: String, level: int, on: bool) -> Button:
	var chip := Button.new()
	chip.theme_type_variation = "SegmentButton"
	chip.toggle_mode = true
	chip.button_pressed = on
	chip.custom_minimum_size = Vector2(UiScreen.tap(CHIP_WIDTH), UiScreen.cell_height())
	var needed := 0 if camo == WeaponMastery.PLAIN else int(WeaponMastery.CAMOS[camo][1])
	chip.tooltip_text = "Plain" if needed == 0 else str(WeaponMastery.CAMOS[camo][0]).capitalize()
	if camo == WeaponMastery.PLAIN:
		chip.text = "NONE"
		chip.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
	else:
		chip.add_child(_swatch(camo, level >= needed))
	if level < needed:
		chip.disabled = true
		chip.tooltip_text += ": weapon level %d" % needed
		var lock := UiStyle.label("LV %d" % needed, UiStyle.SIZE_XS, Color.WHITE)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lock.set_anchors_preset(Control.PRESET_FULL_RECT)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(lock)
	chip.pressed.connect(func() -> void: picked.emit(camo), CONNECT_DEFERRED)
	return chip


## 총에 입히는 것과 같은 무늬를 단추 안에 그린다.
func _swatch(camo: String, open: bool) -> ColorRect:
	var patch := ColorRect.new()
	patch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var made := ShaderMaterial.new()
	made.shader = SWATCH
	GunLook.paint(made, camo)
	made.set_shader_parameter("shade", 1.0 if open else 0.3)
	# 무늬는 셰이더가 그리므로 위의 글자(LV)가 놓이는 가장 밝은 바탕을 알려 준다(tests/ui).
	patch.set_meta("backs", Color.WHITE if open else Color(0.3, 0.3, 0.3))
	patch.material = made
	return patch
