extends CanvasLayer
## 시작 화면. 메뉴(PLAY, ONLINE, CUSTOM, LOADOUT, CAREER, SETTINGS)와 고른 메뉴의 판, 내 카드(레벨, 이름).
## - 데스크톱: 왼쪽에 큰 메뉴, 위 오른쪽에 내 카드. 가로 휴대폰과 좁은 창: 위쪽 한 줄에 메뉴.
##   세로 휴대폰: 아래에 아이콘 메뉴. 창 모양이 달라지면 화면을 다시 만든다(ui_screen.gd의 shape).
## - 판은 처음 열 때 만든다. 뒤에는 실제 맵을 천천히 도는 카메라(저사양 설정에서는 같은 맵의 사진)를 깐다.
## 웹 빌드의 글꼴에 한글이 없어 문구는 영문이다.

signal start_requested(kind: String, options: Dictionary)

const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const PlaySection := preload("res://game/ui/menu/play_section.gd")
const CustomSection := preload("res://game/ui/menu/custom_section.gd")
const OnlineSection := preload("res://game/ui/menu/online_section.gd")
const FriendsDialog := preload("res://game/ui/menu/friends_dialog.gd")
const Wordmark := preload("res://game/ui/wordmark.gd")
const CareerData := preload("res://game/ui/menu/career_data.gd")
const CareerSection := preload("res://game/ui/menu/career_section.gd")
const SettingsSection := preload("res://game/ui/menu/settings_section.gd")
const LoadoutView := preload("res://game/ui/menu/loadout_view.gd")
const TouchEditor := preload("res://game/ui/menu/touch_editor.gd")
const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Progression := preload("res://game/core/progression.gd")
const MenuMusic := preload("res://game/audio/menu_music.gd")
const BACKDROP_MAP := "res://maps/depot/depot.tscn"
const BACKDROP_PICTURE := "res://game/ui/maps/backdrop.jpg"
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const AssetPack := preload("res://game/core/asset_pack.gd")
const Catalog := preload("res://maps/catalog.gd")
const QuickMatch := preload("res://game/match/quick_match.gd")
## 배경 카메라가 맵 가운데를 도는 반지름, 높이, 한 바퀴 시간(초).
const ORBIT_RADIUS := 17.0
const ORBIT_HEIGHT := 5.5
const ORBIT_PERIOD := 90.0
## 메뉴: [이름, 글자, 아이콘, 판 제목, 한 줄 설명].
const SECTIONS := [
	["play", "PLAY", "play", "QUICK MATCH", "Against bots, starts at once"],
	["online", "ONLINE", "wifi", "PLAY ONLINE", "Other people on the public server"],
	["custom", "CUSTOM", "dice", "CUSTOM GAME", "Your rules against bots"],
	["loadout", "LOADOUT", "gun", "LOADOUT", "Pick a gun and its attachments. Saved at once"],
	["career", "CAREER", "ranking-star", "CAREER", "Rewards, challenges and your record"],
	["settings", "SETTINGS", "gear", "SETTINGS", "Saved as you change them"],
]

## 시작 화면에 한 번 보여 줄 알림(접속 실패 이유 등). 화면을 다시 불러와도 남도록 static이다.
static var notice := ""

var play_button: Button
var custom: CustomSection
var bot_count: Control

var _camera: Camera3D
## 처음에 갠트리 전체와 간판이 보이는 자리에서 돌기 시작한다(라디안. 0.6에서는 벽이 화면을 가렸다).
var _orbit := 1.5
var _root: Control
var _canvas := Vector2(1280.0, 720.0)
var _shape := Vector3i(-1, -1, -1)
var _short := false
## 메뉴가 왼쪽 세로줄인지(아니면 위나 아래의 가로줄).
var _side_nav := true
var _tall := false
## 판 안쪽의 너비.
var _room := 0.0
var _content: VBoxContainer
var _section := "play"
var _sections := {}
var _nav := {}
var _nav_group: ButtonGroup
var _music: MenuMusic
var _notice := ""


func _ready() -> void:
	layer = 20
	_notice = notice
	notice = ""
	_build_backdrop()
	_music = MenuMusic.new()
	add_child(_music)
	_build()
	get_viewport().size_changed.connect(_on_resized)


## 창 모양이 다른 배치를 써야 할 만큼 바뀌었으면 다시 만든다(회전, 창 줄이기, UI 크기).
func _on_resized() -> void:
	var canvas := UiScreen.view(self)
	if UiScreen.shape(canvas) != _shape or absf(canvas.x - _canvas.x) > 60.0:
		_build.call_deferred()


func _build() -> void:
	if not is_inside_tree():
		return
	if _root != null:
		remove_child(_root)
		_root.queue_free()
	_canvas = UiScreen.view(self)
	_shape = UiScreen.shape(_canvas)
	_short = UiScreen.is_short(_canvas)
	_tall = _canvas.y > _canvas.x
	_side_nav = not _short and not UiScreen.is_narrow(_canvas)
	_sections.clear()
	_nav.clear()
	_nav_group = ButtonGroup.new()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_root.add_child(_shade())
	var edge := Vector2(36.0, 24.0) if _side_nav else Vector2(14.0, 10.0)
	var margin := MenuKit.page_margin(_root, self, edge)
	var page := UiStyle.column(16 if _side_nav else 8)
	page.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(page)
	page.add_child(_top_bar())
	if not _side_nav and not _notice.is_empty():
		page.add_child(_notice_panel())
	var side := 214.0
	var gap := 34.0
	var body := UiStyle.row(int(gap))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	page.add_child(body)
	var inside := _canvas.x - float(margin.get_theme_constant("margin_left")
		+ margin.get_theme_constant("margin_right"))
	if _side_nav:
		body.add_child(_side_menu(side))
		inside -= side + gap
	_content = UiStyle.column(0)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(_content)
	_room = inside - (48.0 if _side_nav else 24.0)
	if _tall:
		page.add_child(_bottom_menu())
	custom = _make("custom")
	var play: PlaySection = _make("play")
	play_button = play.play_button
	bot_count = play.bot_count
	show_section(_section)


## 판을 바꾼다(SECTIONS의 이름). 처음 여는 판은 그때 만든다.
func show_section(section: String) -> void:
	_section = section
	_make(section)
	for key: String in _sections:
		(_sections[key][0] as Control).visible = key == section
	if _nav.has(section):
		(_nav[section] as Button).button_pressed = true


## 판의 내용(처음이면 만든다).
func section(key: String) -> Control:
	return _make(key)


## 로드아웃 판을 열고 그 내용을 돌려준다. 고른 주무기는 저장해 두고 다음 경기부터 쓴다.
func open_loadout() -> LoadoutView:
	if _sections.has("loadout"):
		# 레벨이 올랐을 수 있으니 새로 만든다.
		(_sections["loadout"][0] as Control).queue_free()
		_sections.erase("loadout")
	show_section("loadout")
	return _sections["loadout"][1]


func _process(delta: float) -> void:
	if _camera == null:
		return
	_orbit += delta * TAU / ORBIT_PERIOD
	_camera.position = Vector3(cos(_orbit) * ORBIT_RADIUS, ORBIT_HEIGHT, sin(_orbit) * ORBIT_RADIUS)
	_camera.look_at(Vector3(0.0, 1.2, 0.0))


## 위쪽 줄: 게임 이름, (좁은 가로 화면이면) 메뉴, 알림, 내 카드.
func _top_bar() -> Control:
	var bar := UiStyle.row(14 if _side_nav else 8)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	var brand := UiStyle.column(6)
	brand.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_child(brand)
	# 가로로 든 휴대폰은 같은 줄에 메뉴 여섯 칸이 있어 이름을 작게 쓴다.
	brand.add_child(Wordmark.new(55 if _side_nav else (34 if _tall else 28)))
	if _side_nav:
		brand.add_child(UiStyle.caption("Arena shooter", UiStyle.TEXT_DIM))
	if not _side_nav and not _tall:
		bar.add_child(_tab_menu())
	else:
		bar.add_child(UiStyle.spacer(0.0, 0.0, true))
	if _side_nav and not _notice.is_empty():
		bar.add_child(_notice_panel())
	bar.add_child(_player_card())
	return bar


func _notice_panel() -> Control:
	var panel := UiStyle.panel(UiStyle.margins(
		UiStyle.stripe_box(Color(0.16, 0.05, 0.04, 0.95), UiStyle.ENEMY, 4), 14, 8))
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := UiStyle.row(10)
	panel.add_child(row)
	row.add_child(UiStyle.icon("triangle-exclamation", UiStyle.SIZE_M, Color(1.0, 0.75, 0.68)))
	var text := MenuKit.note(_notice, Color(1.0, 0.85, 0.8))
	text.custom_minimum_size.x = 300.0 if _side_nav else 200.0
	row.add_child(text)
	return panel


## 내 카드: 레벨, 이름 칸(온라인에서 다른 사람에게 보이는 이름), 경험치. 좁으면 레벨만 있고 CAREER로 간다.
func _player_card() -> Control:
	if not _side_nav:
		var open := Button.new()
		open.theme_type_variation = "GhostButton"
		open.custom_minimum_size = Vector2.ONE * UiScreen.tap(48.0)
		open.tooltip_text = "Career"
		var small := CareerSection.level_badge(UiScreen.tap(48.0) - 4.0)
		small.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
		open.add_child(small)
		open.pressed.connect(show_section.bind("career"))
		return open
	var style := UiStyle.cut_box(UiStyle.PANEL_SOFT, 12, UiStyle.LINE, 1)
	var card := UiStyle.panel(UiStyle.margins(style, 10, 9))
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := UiStyle.row(14)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(row)
	row.add_child(CareerSection.level_badge(56.0))
	var info := UiStyle.column(5)
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.custom_minimum_size.x = 210.0
	row.add_child(info)
	var field := CareerSection.name_field()
	field.add_theme_stylebox_override("normal",
		UiStyle.margins(UiStyle.box(Color(0, 0, 0, 0.3)), 8, 3))
	info.add_child(field)
	info.add_child(CareerSection.xp_bar(5.0))
	var foot := UiStyle.row(8)
	info.add_child(foot)
	var title := CareerData.title()
	if not title.is_empty():
		foot.add_child(UiStyle.caption(title, UiStyle.ACCENT, UiStyle.SIZE_XS))
	var text := CareerSection.xp_text()
	if title.is_empty():
		text += _next_unlock()
	foot.add_child(UiStyle.label(text, UiStyle.SIZE_XS, UiStyle.TEXT_DIM))
	return card


func _next_unlock() -> String:
	var next := CareerData.next_unlock(Progression.saved_xp())
	return "" if next.is_empty() else "  ·  next: %s" % next["title"]


func _side_menu(width: float) -> Control:
	var nav := UiStyle.column(2)
	nav.custom_minimum_size.x = width
	nav.mouse_filter = Control.MOUSE_FILTER_PASS
	for item: Array in SECTIONS:
		nav.add_child(_nav_button(item, "NavButton", item[1]))
	var filler := UiStyle.spacer()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav.add_child(filler)
	if not OS.has_feature("web"):
		var quit_button := Button.new()
		quit_button.text = "QUIT"
		quit_button.theme_type_variation = "GhostButton"
		quit_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# 아래의 빌드 번호와 왼쪽 끝을 맞춘다.
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			quit_button.add_theme_stylebox_override(state,
				UiStyle.margins(StyleBoxEmpty.new(), 0.0, 6.0))
		quit_button.custom_minimum_size.y = UiScreen.tap(32.0)
		quit_button.pressed.connect(func() -> void: get_tree().quit())
		nav.add_child(quit_button)
	var build := Settings.build_version()
	nav.add_child(UiStyle.label("Build %s" % (build if build != "" else "dev"), UiStyle.SIZE_XS,
		UiStyle.TEXT_FAINT))
	return nav


## 가로 휴대폰과 좁은 창: 게임 이름 옆 한 줄. 뒤의 사진이 밝아도 읽히게 짙은 판을 깐다.
func _tab_menu() -> Control:
	var plate := _nav_plate()
	var row := UiStyle.row(0)
	plate.add_child(row)
	for item: Array in SECTIONS:
		var button := _nav_button(item, "TabButton", item[1])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = UiScreen.tap(44.0)
		if _canvas.x < 900.0:
			MenuKit.tighten(button)
		row.add_child(button)
	return plate


func _nav_plate() -> PanelContainer:
	# 모서리를 깎지 않는다. 고른 탭의 밑줄이 깎인 자리로 삐져나온다.
	var plate := UiStyle.panel(UiStyle.margins(UiStyle.box(UiStyle.NAV_PLATE, UiStyle.LINE, 1), 0, 0))
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return plate


## 세로 휴대폰: 엄지가 닿는 아래쪽에 아이콘과 이름.
func _bottom_menu() -> Control:
	var plate := _nav_plate()
	var row := UiStyle.row(0)
	plate.add_child(row)
	for item: Array in SECTIONS:
		var button := _nav_button(item, "TabButton", "")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MenuKit.tighten(button)
		button.custom_minimum_size = Vector2(0.0, 66.0)
		var column := UiStyle.column(2)
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		column.add_child(UiStyle.icon(item[2], UiStyle.SIZE_L, UiStyle.TEXT))
		var text := UiStyle.caption(item[1], UiStyle.TEXT, UiStyle.SIZE_XS)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		# 여섯 칸이 좁아 자간을 넓히지 않은 글꼴을 쓴다.
		text.add_theme_font_override("font", UiStyle.FONT_BOLD)
		column.add_child(text)
		button.add_child(column)
		row.add_child(button)
	return plate


func _nav_button(item: Array, variation: String, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.alignment = (HORIZONTAL_ALIGNMENT_LEFT if variation == "NavButton"
		else HORIZONTAL_ALIGNMENT_CENTER)
	button.toggle_mode = true
	button.button_group = _nav_group
	button.pressed.connect(show_section.bind(item[0]))
	_nav[item[0]] = button
	return button


## 판 하나를 만들어(이미 있으면 그대로) 내용을 돌려준다.
func _make(key: String) -> Control:
	if _sections.has(key):
		return _sections[key][1]
	var spec: Array = SECTIONS.filter(func(row: Array) -> bool: return row[0] == key)[0]
	var body := _body_of(key)
	var style := UiStyle.cut_box(UiStyle.NAV_PLATE, 20, UiStyle.LINE, 1)
	var panel := UiStyle.panel(UiStyle.margins(style, 24, 18) if _side_nav
		else UiStyle.margins(style, 12, 9))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.visible = false
	var column := UiStyle.column(12)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(column)
	# 낮은 화면에서는 위의 메뉴가 이미 제목 노릇을 하므로 제목 줄을 뺀다.
	if not _short:
		var head := UiStyle.row(14)
		head.add_child(UiStyle.label(spec[3], UiStyle.SIZE_XL, Color.WHITE, UiStyle.display_font()))
		var about := UiStyle.label(spec[4], UiStyle.SIZE_S, UiStyle.TEXT_DIM)
		about.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		head.add_child(MenuKit.trimmed(about))
		column.add_child(head)
		if key == "play" and (body as PlaySection).offer != null:
			_put_offer(head, about, (body as PlaySection).offer)
		elif key == "custom":
			if not _side_nav:
				about.visible = false
				head.add_child(UiStyle.spacer(0.0, 0.0, true))
			head.add_child(FriendsDialog.opener())
	column.add_child(body)
	_content.add_child(panel)
	_sections[key] = [panel, body]
	return body


## 처음 하는 사람에게 사격장을 권하는 말은 제목 줄의 한 줄 설명 자리에 들어간다.
func _put_offer(head: Control, about: Label, offer: Control) -> void:
	head.add_child(offer)
	about.visible = false
	offer.visibility_changed.connect(func() -> void: about.visible = not offer.visible)


func _body_of(key: String) -> Control:
	match key:
		"play":
			var play := PlaySection.new(_canvas, _room)
			play.start_requested.connect(_start)
			play.range_requested.connect(func() -> void: _start("range", {}))
			return play
		"custom":
			var made := CustomSection.new(_canvas, _room)
			made.start_requested.connect(func(rules: RefCounted) -> void:
				_start("custom", {"rules": rules}))
			return made
		"online":
			var online := OnlineSection.new(_canvas, _room)
			online.start_requested.connect(func(options: Dictionary) -> void: _start("join", options))
			online.bots_requested.connect(func() -> void:
				_start.callv(QuickMatch.request(QuickMatch.saved())))
			return online
		"loadout":
			return _loadout()
		"career":
			var career := CareerSection.new(_canvas, _room)
			career.restored.connect(func() -> void: _build.call_deferred())
			return career
	var settings := SettingsSection.new(_canvas, _room)
	settings.changed.connect(_on_setting_changed)
	settings.touch_editor_requested.connect(func() -> void: add_child(TouchEditor.new()))
	return settings


func _loadout() -> Control:
	var view := LoadoutView.new(_canvas, _room, _saved_primary())
	view.chosen.connect(func(id: int) -> void: Settings.write(Settings.PRIMARY, id))
	var footer := UiStyle.row(10)
	var note := MenuKit.note("The range has targets at 10 to 60 m and no time limit.")
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(note)
	var practice := MenuKit.icon_button("TRY IT IN THE RANGE", "bullseye")
	practice.pressed.connect(func() -> void: _start("range", {}))
	footer.add_child(practice)
	view.add_child(footer)
	return view


## 경기를 시작한다. 누른 그 순간에 마우스를 잡아야 브라우저가 허락하고, 그러면 클릭 한 번 없이 바로 시작한다.
func _start(kind: String, options: Dictionary) -> void:
	if not Settings.touch_enabled() and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# 휴대폰 브라우저는 누른 순간에만 전체 화면을 허락한다(tools/web/shell.html의 fps1Full).
	if OS.has_feature("web") and Settings.is_mobile() and Options.on("auto_full"):
		JavaScriptBridge.eval("window.fps1Full && window.fps1Full()", true)
	start_requested.emit(kind, options)


func _on_setting_changed(key: String) -> void:
	match key:
		Settings.UI_SCALE:
			Settings.apply_ui_scale(get_tree().root)
		Settings.LOW_GRAPHICS, Settings.RENDER_SCALE:
			Settings.apply_render_scale(get_viewport())
		"fps_cap", "vsync":
			Options.apply_frame_rate()
		"audio/music":
			_music.refresh()
		Settings.TOUCH_MODE:
			_build.call_deferred()


func _saved_primary() -> int:
	var saved := Armory.valid_primary(int(Settings.read(Settings.PRIMARY, Armory.DEFAULT_PRIMARY)))
	return Progression.allowed_primary(saved, Armory.DEFAULT_PRIMARY)


## 배경을 왼쪽부터 어둡게 하는 막(글씨가 맵 위에서도 읽히게).
func _shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color(0.02, 0.025, 0.03, 0.92),
		Color(0.02, 0.025, 0.03, 0.72), Color(0.02, 0.025, 0.03, 0.35)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shade


## 메뉴 뒤에 보이는 배경: 실제 맵을 천천히 도는 카메라와 서 있는 병사 몇 명.
## 저사양 설정에서는 3D 대신 맵 사진을 깐다. 메뉴가 닫히면 함께 사라진다.
func _build_backdrop() -> void:
	if Settings.low_graphics() or not AssetPack.has_map(Catalog.name_of(BACKDROP_MAP)):
		_build_picture_backdrop()
		return
	var backdrop := Node3D.new()
	add_child(backdrop)
	backdrop.add_child((load(BACKDROP_MAP) as PackedScene).instantiate())
	var poses := [
		[Vector3(-2.5, 0.0, 3.0), 2.4, Color(0.25, 0.45, 0.8), false],
		[Vector3(-4.2, 0.0, 4.4), 2.9, Color(0.25, 0.45, 0.8), true],
		[Vector3(3.0, 0.0, -3.5), -0.6, Color(0.75, 0.25, 0.2), false],
	]
	for pose: Array in poses:
		var soldier := RemoteAvatar.new()
		backdrop.add_child(soldier)
		soldier.position = pose[0]
		soldier.rotation.y = pose[1]
		soldier.set_color(pose[2])
		soldier.set_pose(pose[3], true)
	_camera = Camera3D.new()
	_camera.fov = 60.0
	backdrop.add_child(_camera)
	_camera.make_current()


func _build_picture_backdrop() -> void:
	var back := ColorRect.new()
	back.color = UiStyle.INK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	if not ResourceLoader.exists(BACKDROP_PICTURE):
		return
	var picture := TextureRect.new()
	picture.texture = load(BACKDROP_PICTURE)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
