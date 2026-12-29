extends VBoxContainer
## 조작법 표. 지금 쓰는 기기(키보드·마우스, 게임패드, 터치)에 맞는 것을 보이고, 키는 바꿔 둔 것을 따른다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const KeyBindings := preload("res://game/core/key_bindings.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
const TOUCH := [
	["LEFT THUMB", "Move. Push all the way to sprint"], ["RIGHT THUMB", "Drag to look"],
	["FIRE", "Hold to shoot, drag while firing to aim"], ["AIM", "Look down the sights"],
	["CROUCH", "Tap to crouch or stand, slides while sprinting"], ["JUMP", "Jump, or climb a ledge"],
	["SWAP", "Primary or sidearm"],
	["PING", "Tap to mark what you look at, hold for quick phrases"],
	["FRAG, FLASH", "Tap to throw, or hold to cook and drag to aim it"],
	["TOP RIGHT", "Killstreaks light up when ready. Hold an airstrike to aim it"],
]
const PAD_STICKS := [["LS", "Move"], ["RS", "Look"]]
const STREAKS := "Pick your killstreaks and grenades in LOADOUT, under EQUIPMENT."


var _canvas := Vector2.ZERO
var _room := 0.0
var _touch := false


func _init(canvas: Vector2, room: float, touch: bool) -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_canvas = canvas
	_room = room
	_touch = touch
	_build()


## 키보드와 패드를 바꿔 쥐면 그 장치의 단추 이름으로 다시 짠다.
func _ready() -> void:
	InputSetup.follow_device(self, _build)


func _build() -> void:
	MenuKit.clear(self)
	var canvas := _canvas
	var room := _room
	var touch := _touch
	var parts := MenuKit.scroll_column(8 if UiScreen.is_short(canvas) else 12)
	add_child(parts[0])
	var page: VBoxContainer = parts[1]
	if touch:
		page.add_child(_table([["", TOUCH]], room, 132.0))
		page.add_child(MenuKit.note(STREAKS))
		return
	var pad := InputSetup.device == InputSetup.PAD
	var groups: Array = []
	for group: Array in KeyBindings.GROUPS:
		var rows: Array = []
		if pad and groups.is_empty():
			rows.append_array(PAD_STICKS)
		for action: Array in group[1]:
			var key := KeyCap.key_of(action[0])
			if not key in ["", "-"]:
				rows.append([key, action[1]])
		groups.append([group[0], rows])
	page.add_child(_table(groups, room, 78.0))
	page.add_child(MenuKit.note(STREAKS))


func _table(groups: Array, room: float, key_width: float) -> Control:
	var grid := GridContainer.new()
	grid.columns = clampi(int(room / 250.0), 1, maxi(groups.size(), 1))
	grid.mouse_filter = Control.MOUSE_FILTER_PASS
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 14)
	for group: Array in groups:
		var column := UiStyle.column(7)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(column)
		if not str(group[0]).is_empty():
			column.add_child(UiStyle.caption(group[0], UiStyle.ACCENT))
		for row: Array in group[1]:
			var line := UiStyle.row(10)
			column.add_child(line)
			var cap := KeyCap.new(row[0], UiStyle.SIZE_XS)
			cap.custom_minimum_size.x = key_width
			line.add_child(cap)
			line.add_child(MenuKit.note(row[1], UiStyle.TEXT, UiStyle.SIZE_S))
	return grid
