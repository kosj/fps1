extends CanvasLayer
## 경기 중(일시 정지, 결과 화면)에 여는 로드아웃 화면. 내용은 menu/loadout_view.gd.
## 닫을 때 총이나 든 총의 부착물, 장비와 킬스트릭이 바뀌었으면 chosen을 한 번 보낸다(누를 때마다 서버에 묻지 않게).

## 닫을 때 든 주무기(game/weapons/armory.gd의 번호). 그다음 closed가 온다.
signal chosen(id: int)
signal closed

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const FieldKit := preload("res://game/match/field_kit.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const LoadoutView := preload("res://game/ui/menu/loadout_view.gd")

## 지금 든 주무기. 화면을 열기 전에 넣어 둔다.
var selected := Armory.DEFAULT_PRIMARY
var view: LoadoutView
var back_button: Button

var _done := false
var _first := 0
## 열 때의 부착물과 장비(닫을 때 바뀌었는지 본다).
var _builds := {}
var _kit := 0


func _ready() -> void:
	layer = 40
	_first = selected
	_kit = FieldKit.saved()
	for id: int in Armory.PRIMARIES:
		_builds[id] = Attachments.saved_build(id)
	var canvas := UiScreen.view(self)
	var short := UiScreen.is_short(canvas)
	var cover := MenuKit.shade(self, Color(0.02, 0.025, 0.03, 0.94))
	var edge := Vector2(18.0, 10.0) if short else Vector2(48.0, 30.0)
	var margin := MenuKit.page_margin(cover, self, edge)
	var page := UiStyle.column(8 if short else 18)
	page.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(page)
	var head := UiStyle.row(14)
	page.add_child(head)
	head.add_child(MenuKit.trimmed(UiStyle.label("LOADOUT",
		UiStyle.SIZE_XL if short else UiStyle.SIZE_XXL, Color.WHITE, UiStyle.display_font())))
	back_button = MenuKit.icon_button("DONE", "check", "PrimaryButton")
	back_button.pressed.connect(close)
	MenuKit.first_focus(back_button)
	head.add_child(back_button)
	view = LoadoutView.new(canvas, canvas.x - edge.x * 2.0, selected)
	view.chosen.connect(func(id: int) -> void: selected = id)
	page.add_child(view)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if _done:
		return
	_done = true
	var refitted := Attachments.saved_build(selected) != int(_builds.get(selected, 0))
	if selected != _first or refitted or FieldKit.saved() != _kit:
		chosen.emit(selected)
	closed.emit()
	queue_free()
