extends VBoxContainer
## 설정 화면. 시작 화면과 일시 정지 화면이 같은 것을 쓴다: 위에 탭, 왼쪽에 설정 줄(길면 스크롤),
## 넓은 화면에서는 오른쪽에 고른 설정의 설명과 미리보기(조준선, 팀 색). 좁으면 설명이 줄마다 붙는다.
## 탭마다 끝에서 그 탭만 처음 값으로 되돌릴 수 있다(settings_reset.gd).
## 값은 바로 저장하고 changed로 알린다. 경기 중이면 일시 정지 화면이 그 신호로 내 플레이어에 적용한다.

## 바뀐 설정의 저장 키나 이름(options.gd의 이름, "keys", "touch_layout" 포함).
signal changed(key: String)
## 터치 단추 자리 바꾸기 화면을 열어 달라는 요청.
signal touch_editor_requested

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const OptionRows := preload("res://game/ui/menu/option_rows.gd")
const KeyEditor := preload("res://game/ui/menu/key_editor.gd")
const Preview := preload("res://game/ui/menu/settings_preview.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const CreditsPage := preload("res://game/ui/menu/credits_page.gd")
const Hints := preload("res://game/ui/hud/hint_rules.gd")
const DrillRules := preload("res://game/ui/hud/drill_rules.gd")
const SettingsReset := preload("res://game/ui/menu/settings_reset.gd")
## 음량 네 개의 저장 키(0~1). 값을 실제 소리에 옮기는 것은 game/audio/mixer.gd의 apply()다.
const VOLUMES := [
	["audio/master", "Master volume", "Everything you hear."],
	["audio/effects", "Effects", "Guns, steps, explosions and hit sounds."],
	["audio/voice", "Announcer", "Match calls and killstreak voices."],
	["audio/music", "Music", "Menu theme and the end of match stinger."],
]
const Mixer := preload("res://game/audio/mixer.gd")
const HELP_WIDTH := 250.0

## 설정 줄이 이보다 넓은 화면에서만 오른쪽 설명 칸을 만든다.
var _wide := true
var _room := 0.0
var _short := false
var _tabs := {}
var _tab_group := ButtonGroup.new()
var _pages := {}
var _strip: HBoxContainer
var _scroll: ScrollContainer
var _rows := OptionRows.new()
var _help_title: Label
var _help_text: Label
var _preview: Preview
var _editor: KeyEditor


## canvas는 화면 크기, room은 이 판이 쓸 수 있는 너비(캔버스 단위).
func _init(canvas: Vector2, room: float) -> void:
	_short = UiScreen.is_short(canvas)
	_wide = room >= 760.0
	_room = room
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 8 if _short else 12)
	# 네 칸짜리 선택 단추도 손가락으로 누를 만큼 넓어야 한다.
	_rows.control_width = clampf(room * (0.42 if _wide else 0.6), UiScreen.tap(48.0) * 4.0 + 6.0,
		330.0)
	_rows.on_change = func(key: String) -> void: _notify(key)
	_rows.explains = not _wide
	_strip = UiStyle.row(2)
	add_child(_strip)
	var body := UiStyle.row(20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(body)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	body.add_child(_scroll)
	if _wide:
		body.add_child(_help_panel())
		_rows.on_describe = describe
	for tab: Array in _tab_list():
		_add_tab(tab[0], tab[1])
	show_tab(_tab_list()[0][0])


## 탭을 연다(controls, keys, touch, video, audio, hud).
func show_tab(tab: String) -> void:
	if not _tabs.has(tab):
		return
	for key: String in _pages:
		(_pages[key] as Control).visible = key == tab
	if not _pages.has(tab):
		var page: Control = call("_page_" + tab)
		page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_inset(page, tab))
	(_tabs[tab] as Button).button_pressed = true
	_scroll.scroll_vertical = 0
	if _help_title != null:
		_preview.show_topic(tab)
		describe(str((_tabs[tab] as Button).text), _intro(tab))


func tabs() -> Array:
	return _tabs.keys()


## 오른쪽 설명 칸의 글을 바꾼다.
func describe(title: String, text: String) -> void:
	if _help_title != null:
		_help_title.text = title.to_upper()
		_help_text.text = text


## 새 키를 기다리는 중이면 Esc가 이 화면을 닫지 않아야 한다.
func is_busy() -> bool:
	return _editor != null and _editor.is_waiting()


func _tab_list() -> Array:
	var touch := Settings.touch_enabled()
	var list := [["controls", "Controls"], ["keys", "Keys"], ["touch", "Touch"], ["video", "Video"],
		["audio", "Audio"], ["hud", "HUD"], ["credits", "Credits"]]
	if touch:
		list = [list[2], list[0], list[3], list[4], list[5], list[6]]
		if not Input.get_connected_joypads().is_empty():
			list.insert(5, ["keys", "Keys"])
	elif not DisplayServer.is_touchscreen_available():
		list.remove_at(2)
	return list


func _add_tab(key: String, title: String) -> void:
	var button := Button.new()
	button.theme_type_variation = "TabButton"
	button.toggle_mode = true
	button.button_group = _tab_group
	button.text = title.to_upper()
	button.custom_minimum_size.y = UiScreen.row_height()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _room < 560.0:
		MenuKit.tighten(button)
	button.pressed.connect(show_tab.bind(key))
	_strip.add_child(button)
	_tabs[key] = button


## 스크롤 막대가 줄의 값에 겹치지 않게 오른쪽을 비운다.
func _inset(page: Control, tab: String) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_right", 14)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(page)
	_pages[tab] = margin
	return margin


func _help_panel() -> Control:
	var panel := UiStyle.panel(
		UiStyle.margins(UiStyle.cut_box(Color(0, 0, 0, 0.35), 14, UiStyle.LINE, 1), 16, 14))
	panel.custom_minimum_size.x = HELP_WIDTH
	var column := UiStyle.column(10)
	panel.add_child(column)
	_preview = Preview.new()
	column.add_child(_preview)
	_help_title = UiStyle.label("", UiStyle.SIZE_M, Color.WHITE, UiStyle.display_font())
	_help_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_help_title)
	_help_text = UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT_DIM)
	_help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_help_text)
	return panel


func _intro(tab: String) -> String:
	match tab:
		"keys":
			return "Select a slot, then press the new key. Taking a key that is in use swaps the two."
		"touch":
			return "Changes show on the buttons right away in a match."
		"hud":
			return "The crosshair above updates as you change it."
		"audio":
			return "Turn the announcer or the music down on their own."
		"credits":
			return "The people and tools behind the art, sound and technology in this game."
	return "%s a setting to see what it does. Everything is saved as you change it." % (
		"Tap" if Settings.touch_enabled() else "Point at")


func _page() -> VBoxContainer:
	var page := UiStyle.column(3)
	page.mouse_filter = Control.MOUSE_FILTER_PASS
	return page


func _notify(key: String) -> void:
	if _preview != null:
		_preview.queue_redraw()
	changed.emit(key)


## settings.gd에 있는 값 하나를 저장하고 알린다.
func _save(value: Variant, key: String) -> void:
	Settings.write(key, value)
	_notify(key)


func _page_controls() -> Control:
	var page := _page()
	var touch := Settings.touch_enabled()
	# 휴대폰에서 화면을 끄는 감도는 TOUCH 탭에 있다.
	if not touch:
		page.add_child(_rows.heading("Mouse"))
		page.add_child(_rows.slider("Look sensitivity",
			"How far the view turns. Type a number, or press - and = in a match.",
			Vector3(Settings.MIN_SENSITIVITY, Settings.MAX_SENSITIVITY, 0.01),
			Settings.sensitivity(), func(value: float) -> String: return "%.2f" % value,
			_save.bind(Settings.SENSITIVITY), false, true))
	page.add_child(_rows.slider("Sensitivity while aiming",
		"Multiplies the look sensitivity while you aim down sights. Lower is steadier.",
		Vector3(Settings.MIN_ADS_SENSITIVITY, Settings.MAX_ADS_SENSITIVITY, 0.05),
		Settings.ads_sensitivity(), OptionRows.times, _save.bind(Settings.ADS_SENSITIVITY)))
	page.add_child(_rows.option("scope_speed", "Sensitivity in a scope",
		"Multiplies it once more while you look through the scope of a sniper rifle."))
	page.add_child(_rows.option("invert_y", "Invert up and down", "Pull down to look up."))
	if not touch:
		page.add_child(_rows.heading("Buttons"))
		page.add_child(_rows.option("aim", "Aim down sights",
			"Hold the button to aim, or press once to aim and again to stop.", ["Hold", "Toggle"]))
		page.add_child(_rows.option("crouch", "Crouch",
			"Toggle stays down until you press again, jump or sprint.", ["Hold", "Toggle"]))
		page.add_child(_rows.option("sprint", "Sprint",
			"Always runs whenever you move forward and are not aiming or firing.",
			["Hold", "Toggle", "Always"]))
	page.add_child(_rows.heading("Gamepad"))
	page.add_child(_rows.option("pad_speed", "Stick look speed",
		"How fast the right stick turns the view."))
	page.add_child(_rows.option("pad_deadzone", "Stick dead zone",
		"How far a stick moves before it counts. Raise it if the view drifts."))
	page.add_child(_rows.option("pad_assist", "Aim assist",
		"Slows the view a little near an enemy, as on touch screens. Never used with a mouse."))
	page.add_child(_rows.option("vibration", "Vibration",
		"Shake the gamepad or phone when you are hit."))
	page.add_child(_reset_row("controls"))
	return page


## 이 탭의 설정(tab이 비어 있으면 모든 탭)을 처음 값으로. 한 번 더 눌러야 한다.
func _reset_row(tab := "") -> Control:
	var text := "RESET TAB" if not tab.is_empty() else "RESET ALL"
	var button := MenuKit.button(text)
	button.pressed.connect(func() -> void:
		if button.text == text:
			button.text = "SURE? RESET"
			return
		_reset(tab))
	button.focus_exited.connect(func() -> void: button.text = text)
	if tab.is_empty():
		return _rows.line("Every tab",
			"Put every setting on every tab back to the start. Your name, loadout and career stay.",
			button)
	return _rows.line("This tab", "Put the settings on this tab back to the start.", button)


func _reset(tab: String) -> void:
	var names := SettingsReset.reset(tab)
	# 열어 둔 판의 값들을 다시 읽게 새로 만든다.
	var open := str(_pages.keys().filter(func(key: String) -> bool:
		return (_pages[key] as Control).visible)[0])
	_pages.clear()
	_editor = null
	for child in _scroll.get_children(true):
		if child is MarginContainer:
			_scroll.remove_child(child)
			child.queue_free()
	show_tab(open)
	for key: String in names:
		_notify(key)


func _page_keys() -> Control:
	_editor = KeyEditor.new(_wide)
	_editor.told.connect(func(message: String) -> void: describe("Keys", message))
	_editor.changed.connect(_notify.bind("keys"))
	return _editor


func _page_touch() -> Control:
	var page := _page()
	page.add_child(_rows.toggle("Touch controls", "Show buttons and a stick on the screen.",
		Settings.touch_enabled(),
		func(on: bool) -> void: _save("on" if on else "off", Settings.TOUCH_MODE)))
	page.add_child(_rows.option("touch_speed", "Look speed",
		"How far the view turns when you drag the screen."))
	page.add_child(_rows.option("touch_assist", "Aim assist",
		"Slows the view near an enemy you can see and pulls gently towards them.",
		["Off", "Low", "Normal"]))
	page.add_child(_rows.option("touch_aim", "Aim button",
		"Tap to aim and tap to stop, or aim only while you hold it.", ["Tap", "Hold"]))
	page.add_child(_rows.option("touch_crouch", "Crouch button",
		"Tap to crouch and tap to stand, or crouch only while you hold it.", ["Tap", "Hold"]))
	page.add_child(_rows.option("touch_autofire", "Automatic fire",
		"Fires for you while the crosshair is on an enemy you can see."))
	page.add_child(_rows.option("touch_left", "Left-handed", "Swap the stick and the buttons."))
	page.add_child(_rows.option("touch_size", "Button size", "Bigger buttons are easier to hit."))
	page.add_child(_rows.slider("Button opacity", "Lower it to see more of the map.",
		Vector3(Settings.MIN_TOUCH_OPACITY, 1.0, 0.05), Settings.touch_opacity(),
		OptionRows.percent, _save.bind(Settings.TOUCH_OPACITY)))
	page.add_child(_rows.option("vibration", "Vibration", "A short buzz when you are hit."))
	page.add_child(_rows.heading("Buttons"))
	var move := MenuKit.button("MOVE BUTTONS")
	move.pressed.connect(func() -> void: touch_editor_requested.emit())
	page.add_child(_rows.line("Button layout", "Drag every button where your thumbs want it.", move))
	var reset := MenuKit.button("RESET LAYOUT")
	reset.pressed.connect(func() -> void:
		TouchLayout.reset()
		Options.reset(["touch_left", "touch_size"])
		_notify("touch_layout"))
	page.add_child(_rows.line("Default layout", "Put every button back, at normal size.", reset))
	page.add_child(_reset_row("touch"))
	return page


func _page_video() -> Control:
	var page := _page()
	page.add_child(_rows.slider("Field of view",
		"How wide you see. Wider shows more, but enemies look smaller.",
		Vector3(Settings.MIN_FOV, Settings.MAX_FOV, 1.0), roundf(Settings.fov()),
		func(value: float) -> String: return "%d°" % roundi(value), _save.bind(Settings.FOV)))
	page.add_child(_rows.toggle("Low graphics",
		"Turns off shadows and smooth edges. Try it first if the game stutters. "
		+ "Shadows change from the next match.", Settings.low_graphics(),
		_save.bind(Settings.LOW_GRAPHICS)))
	page.add_child(_rows.slider("3D resolution",
		"Draws the world smaller and stretches it. Text stays sharp.",
		Vector3(Settings.MIN_RENDER_SCALE, 1.0, 0.05), Settings.render_scale(),
		OptionRows.percent, _save.bind(Settings.RENDER_SCALE)))
	page.add_child(_rows.option("adaptive", "Adaptive resolution",
		"Lowers the 3D resolution while the game runs slowly, and raises it again."))
	page.add_child(_rows.slider("Interface size", "Size of all text and buttons.",
		Vector3(Settings.MIN_UI_SCALE, Settings.MAX_UI_SCALE, 0.05), Settings.ui_scale(),
		OptionRows.percent, _save.bind(Settings.UI_SCALE), true))
	if OS.has_feature("web"):
		var full := Button.new()
		full.text = "SWITCH"
		full.pressed.connect(toggle_fullscreen)
		page.add_child(_rows.line("Full screen", "Uses the whole screen, without browser bars.", full))
	if Settings.is_mobile():
		page.add_child(_rows.option("auto_full", "Full screen in matches",
			"Hides the browser bars and keeps the phone sideways when a match starts. "
			+ "iPhones do not allow it."))
	page.add_child(_rows.option("fps_cap", "Frame rate limit",
		"Fewer frames keep a phone cool and save battery. Off gives the smoothest aim.",
		["Off", "30", "60", "120"]))
	if not OS.has_feature("web"):
		page.add_child(_rows.option("vsync", "V-Sync",
			"Stops the picture from tearing. Turn it off for the fastest response."))
	page.add_child(_rows.toggle("Show frame rate", "Frames per second in the top left corner.",
		Settings.show_fps(), _save.bind(Settings.SHOW_FPS)))
	page.add_child(_reset_row("video"))
	return page


static func toggle_fullscreen() -> void:
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


func _page_audio() -> Control:
	var page := _page()
	for volume: Array in VOLUMES:
		page.add_child(_rows.slider(volume[1], volume[2], Vector3(0.0, 1.0, 0.05),
			Mixer.volume(volume[0]), OptionRows.percent, _on_volume.bind(volume[0])))
	page.add_child(_rows.toggle("Small speakers / night",
		"Louder footsteps, softer guns and explosions. For phones, laptops and quiet rooms.",
		Mixer.small_speakers(), _on_small_speakers))
	page.add_child(_reset_row("audio"))
	return page


func _on_small_speakers(on: bool) -> void:
	Mixer.set_small_speakers(on)
	_notify(Mixer.SMALL_KEY)


func _on_volume(value: float, key: String) -> void:
	Mixer.set_volume(key, value)
	_notify(key)


func _page_credits() -> Control:
	return CreditsPage.new()


func _page_hud() -> Control:
	var page := _page()
	page.add_child(_rows.heading("Crosshair"))
	page.add_child(_rows.option("crosshair_shape", "Shape",
		"The mark in the middle while you are not aiming.",
		["Cross", "T", "Circle", "Dot"]))
	page.add_child(_rows.line("Colour", "Pick one that stands out on every map.", _color_row()))
	page.add_child(_rows.option("crosshair_size", "Size", "Length of the lines."))
	page.add_child(_rows.option("crosshair_width", "Thickness", "Width of the lines."))
	page.add_child(_rows.option("crosshair_dot", "Centre dot", "A small dot at the exact aim point."))
	page.add_child(_rows.option("damage_numbers", "Damage numbers",
		"Show how much damage your hits did, next to the crosshair."))
	page.add_child(_rows.heading("Easier to see"))
	page.add_child(_rows.option("palette", "Enemy colour",
		"Your team stays blue. Pick orange or yellow if blue and red look alike to you.",
		["Red", "Orange", "Yellow"]))
	page.add_child(_rows.option("calm_flashes", "Reduce flashes",
		"Flashbangs turn the screen grey instead of white. Damage and muzzle glow are softer."))
	page.add_child(_rows.option("camera_shake", "Camera shake",
		"Hits, blasts and your own shots move the view. Turn it off if it makes you uneasy."))
	page.add_child(_rows.heading("Help"))
	page.add_child(_rows.option("hints", "Tips while you play",
		"Short tips the first time something new happens."))
	var again := MenuKit.button("SHOW AGAIN")
	again.pressed.connect(func() -> void:
		Hints.forget_all()
		DrillRules.forget()
		Options.store("hints", true)
		describe("Tips", "Every tip will show once more."))
	page.add_child(_rows.line("Seen tips", "Show every tip once more, as in your first match.", again))
	page.add_child(_rows.heading("Start over"))
	page.add_child(_reset_row("hud"))
	page.add_child(_reset_row())
	return page


## 조준선 색 고르기: 색 단추 여섯 개.
func _color_row() -> Control:
	var row := GridContainer.new()
	row.columns = 6 if _rows.control_width > 370.0 or not Settings.touch_enabled() else 3
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var group := ButtonGroup.new()
	for color_name: String in Options.ALL["crosshair_color"][2]:
		var button := Button.new()
		button.theme_type_variation = "CardButton"
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = color_name.capitalize()
		button.button_pressed = color_name == str(Options.value("crosshair_color"))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(UiScreen.tap(28.0), UiScreen.cell_height())
		var swatch := ColorRect.new()
		swatch.color = Preview.CrosshairStyle.COLORS[color_name]
		swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(swatch)
		button.pressed.connect(func() -> void:
			Options.store("crosshair_color", color_name)
			_notify("crosshair_color"))
		row.add_child(button)
	return row
