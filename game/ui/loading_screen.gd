extends CanvasLayer
## 기다리는 동안 덮는 화면: 맵 사진 위에 맵 이름, 경기 방식, 도움말 한 줄, 진행 막대.
## 맵을 바꿀 때 뜬다. 웹에서는 맵 파일을 받는 정도를, 그 밖에는 짓는 동안의 멈춤을 가린다.
## 서버를 기다리는 화면(connect_screen.gd)도 이것을 이어받는다.

## BACK을 눌렀다(offer_back으로 단추를 놓았을 때만).
signal cancelled

const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const Wordmark := preload("res://game/ui/wordmark.gd")
const HudLayout := preload("res://game/ui/hud/hud_layout.gd")
const Settings := preload("res://game/core/settings.gd")
const Catalog := preload("res://maps/catalog.gd")
const PICTURE := "res://game/ui/maps/%s.jpg"
const FADE := 0.25
const TIPS := [
	"Sprint, then crouch to slide. You can shoot while sliding.",
	"Jump at a ledge to climb it.",
	"Reload behind cover. Switching to your sidearm is faster than reloading.",
	"Unsuppressed shots show you on the enemy minimap.",
	"Three kills without dying calls in a UAV.",
	"Aim down sights before the fight, not during it.",
	"Flash grenades do little to an enemy who looks away.",
	"Hold the zone that opens a new angle, not only the nearest one.",
	"A headshot does more damage with every gun.",
]
## 조작 장치마다 다른 도움말.
const TIPS_TOUCH := [
	"Push the stick all the way up to sprint.",
	"Drag while you hold FIRE to keep aiming.",
	"Move and resize the buttons in Settings, Touch.",
]
const TIPS_KEYS := [
	"Every key can be changed in Settings, Keys.",
	"A gamepad works too. Plug it in and press any button.",
]

## 0보다 작으면 받을 것이 없다는 뜻이라 막대를 보이지 않는다.
var progress := -1.0:
	set(value):
		progress = value
		if _bar != null:
			_bar.visible = value >= 0.0 and value < 1.0
			_percent.visible = _bar.visible
			_bar.value = value
			_percent.text = "%d %%" % int(value * 100.0)

var _root: Control
var _title: Label
var _heading: Label
var _tip: Label
var _bar: ProgressBar
var _percent: Label
var _back: Button


## heading은 맵 이름 위에 보이는 줄(경기 방식). 비워도 된다.
func setup(map_name: String, heading: String) -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var back := ColorRect.new()
	back.color = UiStyle.INK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	if ResourceLoader.exists(PICTURE % map_name):
		var picture := MenuKit.picture(load(PICTURE % map_name), Vector2.ZERO, true)
		picture.modulate = Color(0.78, 0.78, 0.78)
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.add_child(picture)
	_root.add_child(_shadow())
	var short := UiScreen.is_short(UiScreen.view(self))
	var narrow := UiScreen.is_narrow(UiScreen.view(self))
	var margin := MenuKit.page_margin(_root, self, Vector2(22, 18) if short or narrow
		else Vector2(64, 48))
	var column := UiStyle.column(4 if short else 8)
	column.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(column)
	_heading = UiStyle.caption(heading, UiStyle.ACCENT, UiStyle.SIZE_S if short else UiStyle.SIZE_L)
	column.add_child(_heading)
	# 맵을 아직 모르면(접속하기 전, 사격장) 이름 대신 알린다.
	var title := Catalog.title_of(map_name).to_upper() if map_name != "" else "GEARING UP"
	_title = UiStyle.label(title, 48 if short or narrow else 84,
		Color.WHITE, UiStyle.display_font())
	column.add_child(_title)
	_tip = MenuKit.note(_pick_tip(), UiStyle.TEXT, UiStyle.SIZE_S if short else UiStyle.SIZE_M)
	column.add_child(_tip)
	column.add_child(UiStyle.spacer(0.0, 4.0 if short else 14.0))
	var line := UiStyle.row(12)
	line.custom_minimum_size.y = 20.0
	column.add_child(line)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 6.0
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_bar)
	_percent = UiStyle.label("", UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD)
	line.add_child(_percent)
	var brand := Wordmark.new(28 if short or narrow else 40)
	var inset := UiScreen.insets(self)
	HudLayout.place(brand, Control.PRESET_TOP_RIGHT, Vector2(
		-maxf(inset.z, 22.0 if short or narrow else 48.0),
		maxf(inset.y, 18.0 if short or narrow else 40.0)))
	_root.add_child(brand)
	progress = progress


## 기다리는 동안 그만두고 나갈 수 있게 왼쪽 위에 BACK을 놓는다. Esc와 패드의 B도 같다.
func offer_back() -> void:
	_back = MenuKit.icon_button("BACK", "chevron-left")
	var inset := UiScreen.insets(self)
	_back.position = Vector2(maxf(inset.x, 16.0) + 4.0, maxf(inset.y, 12.0) + 4.0)
	_back.pressed.connect(cancelled.emit)
	MenuKit.first_focus(_back)
	_root.add_child(_back)


func _unhandled_input(event: InputEvent) -> void:
	if _back != null and _back.visible and visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()


func close() -> void:
	if _back != null:
		_back.hide()
	var tween := create_tween()
	tween.tween_property(_root, "modulate:a", 0.0, FADE)
	tween.tween_callback(queue_free)


static func _pick_tip() -> String:
	var tips: Array = TIPS + (TIPS_TOUCH if Settings.touch_enabled() else TIPS_KEYS)
	return tips[randi() % tips.size()]


## 글자가 놓이는 아래쪽을 어둡게 하는 그늘.
static func _shadow() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.58, 1.0])
	gradient.colors = PackedColorArray([Color(0.02, 0.025, 0.03, 0.35),
		Color(0.02, 0.025, 0.03, 0.3), Color(0.02, 0.025, 0.03, 0.8),
		Color(0.02, 0.025, 0.03, 0.96)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 4
	texture.height = 128
	var shadow := MenuKit.picture(texture, Vector2.ZERO)
	shadow.stretch_mode = TextureRect.STRETCH_SCALE
	shadow.set_anchors_preset(Control.PRESET_FULL_RECT)
	return shadow
