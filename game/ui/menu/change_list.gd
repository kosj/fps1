extends Control
## CUSTOM 요약의 "기본 규칙과 다른 점" 표. 줄을 반쪽만 보이는 일이 없게, 들어가는 만큼만 온전히 쓰고 나머지는
## 마지막 줄에 "+4 more"로 센다(마우스를 올리면 다 보인다). 칸의 높이가 바뀌면 다시 센다.

const MenuKit := preload("res://game/ui/menu_kit.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const GAP := 2.0

var _rows: Array = []
var _column: VBoxContainer
var _lines := -1


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size.y = 3.0 * _line_height()
	_column = UiStyle.column(int(GAP))
	_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_column)
	resized.connect(_fill)


## rows는 [이름, 값] 목록.
func show_rows(rows: Array) -> void:
	_rows = rows
	_lines = -1
	_fill()


## lines줄이 들어가는 칸에 count줄을 쓸 때 온전히 보일 줄 수. 다 안 들어가면 한 줄은 "+N more"의 자리다.
static func whole(count: int, lines: int) -> int:
	return count if count <= lines else maxi(lines - 1, 0)


static func _line_height() -> float:
	return UiStyle.FONT_BOLD.get_height(UiStyle.SIZE_S) + GAP


func _fill() -> void:
	var lines := maxi(int((size.y + GAP) / _line_height()), 1)
	if lines == _lines:
		return
	_lines = lines
	MenuKit.clear(_column)
	tooltip_text = ""
	if _rows.is_empty():
		_column.add_child(MenuKit.note("Standard rules. Change any value in the middle."))
		return
	var shown := whole(_rows.size(), lines)
	for row: Array in _rows.slice(0, shown):
		var line := UiStyle.row(8)
		line.add_child(MenuKit.trimmed(UiStyle.label(str(row[0]), UiStyle.SIZE_S, UiStyle.TEXT_DIM)))
		line.add_child(UiStyle.label(str(row[1]), UiStyle.SIZE_S, UiStyle.ACCENT, UiStyle.FONT_BOLD))
		_column.add_child(line)
	if shown < _rows.size():
		_column.add_child(UiStyle.label("+%d more" % (_rows.size() - shown), UiStyle.SIZE_S,
			UiStyle.TEXT))
		tooltip_text = "\n".join(PackedStringArray(_rows.slice(shown).map(
			func(row: Array) -> String: return "%s: %s" % row)))
