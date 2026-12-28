extends VBoxContainer
## 판의 흐름을 알리는 화면 가운데 위쪽의 큰 글씨.
## - 시작 카운트다운: 방식, 이기는 방법, 남은 초(1초마다 짧은 소리), 시작하는 순간 "GO".
## - 연장전에 들어가는 순간 "OVERTIME".
## 상태는 서버가 보내는 Roster.extra_status(start, overtime)다. match_view.gd가 매 틱 show_state를 부른다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const TICK_SOUND := preload("res://game/audio/sfx/count_tick.ogg")
const GO_SOUND := preload("res://game/audio/sfx/count_go.ogg")
const Mixer := preload("res://game/audio/mixer.gd")
const GO_TIME := 0.9
const OVERTIME_TIME := 3.0
const NUMBER_SIZE := 104
const NUMBER_SIZE_SHORT := 68
const SHORT_HEIGHT := 600.0

var _title: Label
var _goal: Label
var _number: Label
var _tick: AudioStreamPlayer
var _count := 0
var _overtime := false
var _flash_left := 0.0
var _pop := 0.0


func _init() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 0)
	_title = _line(UiStyle.SIZE_XXL, Color.WHITE, UiStyle.display_font())
	_goal = _line(UiStyle.SIZE_M, UiStyle.TEXT, UiStyle.caps_font())
	_number = _line(NUMBER_SIZE, UiStyle.ACCENT, UiStyle.display_font())
	_tick = AudioStreamPlayer.new()
	_tick.stream = TICK_SOUND
	_tick.volume_db = -8.0
	_tick.bus = &"UI"
	add_child(_tick)
	visible = false


func _line(size: int, color: Color, font: Font) -> Label:
	var label := UiStyle.label("", size, color, font)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	add_child(label)
	return label


## 시작 카운트다운이 떠 있는지.
func is_counting() -> bool:
	return _count > 0


## extra의 start(남은 초)와 overtime을 보고 띄우거나 거둔다.
func show_state(mode: String, limit: int, extra: Dictionary) -> void:
	var count := ceili(float(extra.get("start", 0.0)))
	if count > 0:
		if count != _count:
			_pop = 1.0
			_tick.stream = TICK_SOUND
			Mixer.play(_tick)
		_show(ModeLine.title(mode), ModeLine.goal(mode, limit), str(count))
	elif _count > 0:
		_flash_left = GO_TIME
		_pop = 1.0
		_tick.stream = GO_SOUND
		Mixer.play(_tick)
		_show("", "", "GO")
	_count = count
	var overtime := bool(extra.get("overtime", false))
	if overtime and not _overtime:
		_flash_left = OVERTIME_TIME
		_show("OVERTIME", "NEXT POINT WINS", "")
	_overtime = overtime


func _show(title: String, goal: String, number: String) -> void:
	var short := get_viewport_rect().size.y < SHORT_HEIGHT
	_title.add_theme_font_size_override("font_size", 34 if short else UiStyle.SIZE_XXL)
	_number.add_theme_font_size_override("font_size", NUMBER_SIZE_SHORT if short else NUMBER_SIZE)
	_title.text = title
	_goal.text = goal
	_number.text = number
	_title.visible = not title.is_empty()
	_goal.visible = not goal.is_empty()
	_number.visible = not number.is_empty()
	modulate.a = 1.0
	visible = true


func _process(delta: float) -> void:
	_pop = maxf(_pop - delta * 5.0, 0.0)
	_number.pivot_offset = _number.size * 0.5
	_number.scale = Vector2.ONE * (1.0 + 0.35 * _pop)
	if _count > 0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	modulate.a = clampf(_flash_left * 3.0, 0.0, 1.0)
	visible = _flash_left > 0.0
