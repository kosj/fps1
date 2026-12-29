extends VBoxContainer
## 일시 정지 화면의 첫 판(MATCH): 이기는 법, 지금의 점수판, 접속한 판이면 우리 편의 신호 끄기.
## 멈춘 동안에도 경기는 이어지므로 점수판은 REFRESH초마다 다시 읽는다(바뀐 것이 없으면 그대로 둔다).

const UiStyle := preload("res://game/ui/ui_style.gd")
const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Scoreboard := preload("res://game/ui/hud/scoreboard.gd")
const REFRESH := 0.5

## 신호를 끄거나 다시 듣는 함수(번호, 끌지). 접속한 판에서만 있다.
var mute := Callable()
## 신호를 끈 사람: 번호 -> true. 일시 정지 화면이 들고 있어 다시 열어도 남는다.
var muted := {}

var _board: Scoreboard
var _voices: HFlowContainer
var _shown_voices := -1
var _read: Callable
var _left := 0.0


## info는 hud.gd의 match_info, read는 점수판의 내용을 돌려주는 함수(match_view.gd의 standings).
func _init(canvas: Vector2, room: float, info: Dictionary, read: Callable) -> void:
	_read = read
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var short := UiScreen.is_short(canvas)
	var parts := MenuKit.scroll_column(8 if short else 14)
	add_child(parts[0])
	var column: VBoxContainer = parts[1]
	var goal := UiStyle.label(ModeLine.goal(str(info.get("mode", "")), int(info.get("limit", 0))),
		UiStyle.SIZE_M if short else UiStyle.SIZE_L, Color.WHITE, UiStyle.FONT_BOLD)
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(goal)
	_board = Scoreboard.new()
	_board.compact = short
	_board.room = room - 16.0
	# 세워 든 휴대폰에서는 핑까지 넣으면 이름 칸이 좁아 칭호가 잘린다.
	_board.titled = room > 500.0
	column.add_child(_board)
	_voices = HFlowContainer.new()
	_voices.add_theme_constant_override("h_separation", 8)
	_voices.add_theme_constant_override("v_separation", 8)
	_voices.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(_voices)


func _ready() -> void:
	_refresh()


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0 and is_visible_in_tree():
		_refresh()


func _refresh() -> void:
	_left = REFRESH
	var now: Dictionary = _read.call() if _read.is_valid() else {}
	_board.visible = not now.is_empty()
	if now.is_empty():
		return
	_board.solo = now["solo"]
	_board.totals = now.get("totals", [])
	_board.set_lines(now["lines"], now["team"], now["objective"])
	_show_voices(now["friends"] if mute.is_valid() else [])


## 접속한 우리 편마다 단추 하나. friends는 [번호, 이름]의 목록이다.
func _show_voices(friends: Array) -> void:
	if friends.hash() == _shown_voices:
		return
	_shown_voices = friends.hash()
	MenuKit.clear(_voices)
	for friend: Array in friends:
		var id := int(friend[0])
		var button := MenuKit.icon_button("UNMUTE " + str(friend[1]), "volume-high")
		_name(button, id, friend[1])
		button.pressed.connect(func() -> void:
			if not muted.erase(id):
				muted[id] = true
			mute.call(id, muted.has(id))
			_name(button, id, friend[1]))
		_voices.add_child(button)


func _name(button: Button, id: int, player_name: String) -> void:
	var off := muted.has(id)
	MenuKit.rename(button, ("UNMUTE %s" if off else "MUTE %s") % player_name)
	(button.get_child(0).get_child(0) as Label).text = UiStyle.glyph(
		"volume-xmark" if off else "bullhorn")
	button.tooltip_text = "Pings and quick phrases of this teammate"
