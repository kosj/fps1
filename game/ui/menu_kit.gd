extends RefCounted
## 메뉴 화면을 코드로 만들 때 쓰는 공통 부품. 모양은 전역 테마(ui_theme.gd)와 ui_style.gd를 따른다.
## 설정 줄은 menu/option_rows.gd에 있다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")


static func button(text: String, variation := "") -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(0.0, UiScreen.tap(42.0))
	node.theme_type_variation = variation
	return node


## 아이콘이 붙은 버튼. 아이콘은 Font Awesome 글자라 버튼 글꼴과 섞을 수 없어 따로 붙인다.
## 너비는 글자에 맞춘다.
static func icon_button(text: String, icon_name: String, variation := "") -> Button:
	var node := button("", variation)
	var row := UiStyle.row(10)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var primary := variation == "PrimaryButton"
	var color := UiStyle.ACCENT_DARK if primary else UiStyle.TEXT
	row.add_child(UiStyle.icon(icon_name, UiStyle.SIZE_M, color))
	var font: Font = UiStyle.display_font() if primary else UiStyle.FONT_BOLD
	var font_size := UiStyle.SIZE_L + 2 if primary else UiStyle.SIZE_M
	row.add_child(UiStyle.label(text, font_size, color, font))
	node.add_child(row)
	# 화면에 붙기 전에는 글자 칸의 크기를 알 수 없으므로 글꼴로 잰다.
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	# 글자를 따로 붙이므로 소리(game/audio/ui_sound.gd)가 뒤로 가는 단추를 알아보게 적어 둔다.
	if text.get_slice(" ", 0) in ["BACK", "LEAVE", "MENU", "CANCEL"]:
		node.set_meta(&"sound", "back")
	node.custom_minimum_size.x = ceilf(wide) + UiStyle.SIZE_M * 1.3 + 10.0 + 34.0
	return node


## icon_button의 글자를 바꾼다. 단추 자신의 text를 쓰면 붙여 둔 글자 위에 겹쳐 그려진다.
static func rename(node: Button, text: String) -> void:
	(node.get_child(0).get_child(1) as Label).text = text


## 버튼 안에 레이아웃을 채운다(버튼 글자 대신 여러 줄과 그림을 넣는다).
## Button은 자식 크기를 최소 크기에 넣지 않으므로, 내용이 넘치지 않게 높이를 맞춘다.
static func fill(node: Button, content: Control, horizontal := 10, vertical := 8) -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side,
			horizontal if side in ["left", "right"] else vertical)
	margin.add_child(content)
	node.add_child(margin)
	var base := node.custom_minimum_size.y
	var fit := func() -> void:
		node.custom_minimum_size.y = maxf(base, margin.get_combined_minimum_size().y)
	margin.minimum_size_changed.connect(fit)
	fit.call_deferred()


## 세로로 스크롤되는 칸. 내용은 돌려받은 상자에 넣는다. 스크롤 막대가 내용을 가리지 않게 오른쪽을 비운다.
static func scroll_column(separation := 8) -> Array:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	# 초점 테두리가 스크롤 칸에 잘리지 않게 둘레도 조금 띄운다.
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.add_theme_constant_override("margin_right", 12)
	scroll.add_child(margin)
	var column := UiStyle.column(separation)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(column)
	return [scroll, column]


## 화면 전체를 덮는 어두운 막. 뒤의 화면이 눌리지 않게 막는다.
static func shade(layer: CanvasLayer, color: Color) -> ColorRect:
	var node := ColorRect.new()
	node.color = color
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(node)
	return node


## 안전 영역(노치)과 가장자리 여백을 뺀 칸. parent를 가득 채운다.
static func page_margin(parent: Control, view: Node, edge: Vector2) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	var inset := UiScreen.insets(view)
	margin.add_theme_constant_override("margin_left", int(maxf(edge.x, inset.x + 6.0)))
	margin.add_theme_constant_override("margin_right", int(maxf(edge.x, inset.z + 6.0)))
	margin.add_theme_constant_override("margin_top", int(maxf(edge.y, inset.y + 4.0)))
	margin.add_theme_constant_override("margin_bottom", int(maxf(edge.y, inset.w + 4.0)))
	parent.add_child(margin)
	return margin


## 가운데에 뜨는 대화 상자. 내용을 넣을 상자를 돌려준다. 화면보다 길어지면 스크롤된다.
static func dialog(layer: CanvasLayer, background: Color, width: float) -> VBoxContainer:
	var cover := shade(layer, background)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cover.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(center)
	var style := UiStyle.cut_box(UiStyle.PANEL, 16, UiStyle.LINE_STRONG, 1)
	var panel := UiStyle.panel(UiStyle.margins(style, 26, 20))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.custom_minimum_size.x = minf(width, UiScreen.view(layer).x - 24.0)
	center.add_child(panel)
	var column := UiStyle.column(12)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(column)
	return column


## 여러 줄로 접히는 설명 글.
static func note(text: String, color := UiStyle.TEXT_DIM, size := UiStyle.SIZE_S) -> Label:
	var node := UiStyle.label(text, size, color)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


## 칸이 모자라면 끝을 ...으로 줄이는 한 줄. free면 줄어도 되는 글(이름, 긴 목록)이라는 표시를 남긴다
## (tests/ui/layout_audit.gd는 표시가 없는 글이 줄어들면 실패로 센다).
static func trimmed(node: Label, free := false) -> Label:
	if free:
		node.set_meta("may_trim", true)
	node.clip_text = true
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


## 비율을 지키는 그림 칸.
static func picture(texture: Texture2D, size: Vector2, cover := false) -> TextureRect:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = (TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover
		else TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	node.custom_minimum_size = size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## 켜고 끄는 단추를 카드 모양으로(묶음에서 하나만 켜진다).
static func card_toggle(group: ButtonGroup, value: Variant, on: bool) -> Button:
	var node := Button.new()
	node.theme_type_variation = "CardButton"
	node.toggle_mode = true
	node.button_group = group
	node.button_pressed = on
	node.set_meta("value", value)
	return node


## 탭 단추의 글자와 좌우 여백을 줄인다(좁은 화면에서 탭이 한 줄에 들어가게).
static func tighten(tab: Button) -> void:
	var theme := ThemeDB.get_default_theme()
	tab.add_theme_font_size_override("font_size", UiStyle.SIZE_XS)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		if theme.has_stylebox(state, "TabButton"):
			var style := theme.get_stylebox(state, "TabButton").duplicate()
			tab.add_theme_stylebox_override(state, UiStyle.margins(style, 3, 6))


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


## 한 줄로 두되 room보다 길면 그 너비에서 줄을 바꾼다(글이 바뀔 때마다 부른다).
static func wrap(node: Label, room: float) -> void:
	var wide := node.get_theme_font("font").get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, node.get_theme_font_size("font_size")).x
	var long := wide > room
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	node.custom_minimum_size.x = maxf(room, 60.0) if long else 0.0


## 이 단추를 화면의 첫 초점으로 삼는다(키보드나 패드로 방향을 누르면 여기서 시작한다).
static func first_focus(node: Control) -> void:
	node.add_to_group(&"menu_focus")
