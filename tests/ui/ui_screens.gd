extends RefCounted
## ui_check가 띄우는 화면의 목록과 상태. 진짜 화면 스크립트를 그대로 쓰고 경기 상태만 꾸며 넣는다.
## 화면을 새로 만들면 여기에 이름을 더한다.

const Settings := preload("res://game/core/settings.gd")
const MainMenu := preload("res://game/ui/main_menu.gd")
const LoadoutPanel := preload("res://game/ui/loadout_panel.gd")
const TouchEditor := preload("res://game/ui/menu/touch_editor.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const Progression := preload("res://game/core/progression.gd")
## 검사가 바꾸는 설정(끝나면 되돌린다).
const TOUCHED := [
	"input/touch", "ui/scale", "video/low", "progress/xp", "custom/last", "hud/hints_seen",
]
const MENU := [
	"menu_play", "menu_online", "menu_custom", "menu_custom_players", "menu_loadout",
	"menu_loadout_locked", "menu_career", "menu_notice",
]
const SETTINGS_TABS := ["controls", "keys", "video", "audio", "hud"]

var _port: SubViewport
var _touch := false
var _node: Node


func _init(port: SubViewport, touch: bool) -> void:
	_port = port
	_touch = touch


static func names(touch: bool) -> Array:
	var list: Array = MENU.duplicate()
	for tab: String in SETTINGS_TABS:
		if tab != "keys" or not touch:
			list.append("settings_" + tab)
	if touch:
		list.append_array(["settings_touch", "touch_editor"])
	list.append("loadout_panel")
	return list


func show(screen: String) -> void:
	Settings.write(Progression.XP_KEY, 0 if screen.ends_with("_locked") else 2700)
	if screen.begins_with("menu_") or screen.begins_with("settings_"):
		_show_menu(screen)
	elif screen == "loadout_panel":
		_node = LoadoutPanel.new()
		_port.add_child(_node)
	elif screen == "touch_editor":
		_node = TouchEditor.new()
		_port.add_child(_node)


## 배치가 자리 잡은 뒤 한 번 더 바꿀 것.
func settle(_screen: String) -> void:
	pass


## 컨트롤 트리에 없는 것(직접 그리는 터치 단추)의 겹침.
func extra_problems(_canvas: Vector2) -> PackedStringArray:
	return PackedStringArray()


func _show_menu(screen: String) -> void:
	if screen == "menu_notice":
		MainMenu.notice = "The server is full. Try again in a few minutes."
	var menu := MainMenu.new()
	_port.add_child(menu)
	_node = menu
	if screen.begins_with("settings_"):
		menu.show_section("settings")
		menu.section("settings").show_tab(screen.trim_prefix("settings_"))
		return
	match screen:
		"menu_online", "menu_career", "menu_loadout":
			menu.show_section(screen.trim_prefix("menu_"))
		"menu_custom":
			menu.custom.load_rules(CustomPresets.rules(3))
			menu.show_section("custom")
		"menu_custom_players":
			menu.custom.load_rules(CustomPresets.rules(9))
			menu.custom.rules.step("heal", 1)
			menu.custom.refresh()
			menu.custom.call("_show_tab", 1)
			menu.show_section("custom")
		"menu_loadout_locked":
			menu.open_loadout().pick(3)
