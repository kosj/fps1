extends CanvasLayer
## "WITH FRIENDS?": 친구와 하는 법을 말해 주는 대화 상자. ONLINE과 CUSTOM에서 연다.
## 이 메뉴에서는 비밀 방을 열 수 없다. 무료 서버 하나가 경기 하나를 돌리기 때문이다. 그래서 되는 것 둘을 적는다:
## 공용 서버의 초대 링크와, 서버를 하나 더 띄우는 법(docs/server.md의 "A private room for friends").

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Invite := preload("res://game/ui/invite.gd")
const GUIDE := "https://github.com/kosj/fps1/blob/main/docs/server.md#a-private-room-for-friends"


## 이 대화 상자를 여는 단추.
static func opener() -> Button:
	var button := MenuKit.icon_button("WITH FRIENDS?", "users", "GhostButton")
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.y = UiScreen.tap(34.0)
	button.pressed.connect(func() -> void:
		button.get_canvas_layer_node().add_child(new()))
	return button


func _ready() -> void:
	layer = 40
	var short := UiScreen.is_short(UiScreen.view(self))
	var column := MenuKit.dialog(self, Color(0.02, 0.025, 0.03, 0.82), 620.0)
	column.add_theme_constant_override("separation", 7 if short else 12)
	column.add_child(UiStyle.label("PLAY WITH FRIENDS", UiStyle.SIZE_XL, Color.WHITE,
		UiStyle.display_font()))
	column.add_child(UiStyle.caption("On the public server", UiStyle.ACCENT, UiStyle.SIZE_S))
	column.add_child(MenuKit.note("Whoever opens your invite link lands in the same match as you. "
		+ "To play your own rules there, pause and press PROPOSE.", UiStyle.TEXT))
	if Invite.possible():
		var said := MenuKit.note("", UiStyle.GOOD)
		said.visible = false
		var invite := MenuKit.icon_button("INVITE FRIENDS", "link")
		invite.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		invite.pressed.connect(func() -> void:
			said.text = Invite.send()
			said.visible = true)
		column.add_child(invite)
		column.add_child(said)
	column.add_child(UiStyle.caption("In a private room", UiStyle.ACCENT, UiStyle.SIZE_S))
	column.add_child(MenuKit.note("This menu cannot open one: the free server runs one match for "
		+ "everybody. You can run a second server for your group, also free, in about ten minutes. "
		+ "Only people with its link get in, and the first one picks the rules.", UiStyle.TEXT))
	var buttons := UiStyle.row(10)
	column.add_child(buttons)
	var guide := MenuKit.icon_button("OPEN THE GUIDE", "server")
	guide.pressed.connect(func() -> void: OS.shell_open(GUIDE))
	buttons.add_child(guide)
	var back := MenuKit.icon_button("BACK", "chevron-left")
	back.pressed.connect(queue_free)
	MenuKit.first_focus(back)
	buttons.add_child(back)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()
