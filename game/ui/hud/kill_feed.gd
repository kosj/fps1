extends VBoxContainer
## 킬 로그: "누가 [무기] 누구를" 한 줄씩, 팀 색 이름. 가운데는 죽인 총의 옆모습이고, 수류탄·공습·근접은
## 그 아이콘이다. 헤드샷은 총 옆에 호박색 조준 아이콘, 나와 관련된 줄은 왼쪽에 호박색 띠.
## 팀 신호(say)도 같은 줄에 쌓인다. 5초 뒤 흐려지며 사라지고 최대 5줄.

const UiStyle := preload("res://game/ui/ui_style.gd")
const Armory := preload("res://game/weapons/armory.gd")
## 총이 아닌 원인의 아이콘(session_combat.gd의 cause).
const CAUSES := {
	"frag": "bomb", "sticky": "burst", "airstrike": "jet-fighter-up", "melee": "hand-fist",
}
const GUN_SIZE := Vector2(46.0, 17.0)
## 신호 줄의 이름은 이만큼까지만 쓴다. 세로 화면에서 긴 이름이 오른쪽 킬스트릭 단추 밑으로 들어가지 않게.
const CALLER_WIDTH := 120.0
const LIFE := 5.0
const MAX_LINES := 5

## 한 번에 보이는 줄 수. 휴대폰에서는 아래의 이동 스틱을 가리지 않게 줄인다.
var max_lines := MAX_LINES


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 3)


## how는 [원인, 무기 번호](session_combat.gd의 announce_kill). 비어 있으면 해골만 그린다.
func add(
	killer: String, killer_color: Color, victim: String, victim_color: Color,
	headshot: bool, mine: bool, how := []
) -> void:
	var style := UiStyle.box(UiStyle.HUD_PANEL)
	if mine:
		style = UiStyle.stripe_box(UiStyle.HUD_PANEL, UiStyle.ACCENT, 3)
	var line := UiStyle.panel(UiStyle.margins(style, 8, 2))
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := UiStyle.row(7)
	line.add_child(row)
	row.add_child(_name(killer, killer_color))
	row.add_child(_means(how))
	if headshot:
		row.add_child(UiStyle.icon("crosshairs", 13, UiStyle.ACCENT))
	row.add_child(_name(victim, victim_color))
	_push(line)


## 팀 신호 한 줄(call_marks.gd): "이름 [아이콘] ENEMY HERE". 킬과 같은 자리에 쌓여 새 자리를 차지하지 않는다.
func say(who: String, who_color: Color, icon: String, text: String, color: Color) -> void:
	var line := UiStyle.panel(UiStyle.margins(
		UiStyle.stripe_box(UiStyle.HUD_PANEL, color, 3), 8, 2))
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := UiStyle.row(7)
	line.add_child(row)
	var caller := _name(who, who_color)
	var wide := caller.get_theme_font("font").get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1,
		caller.get_theme_font_size("font_size")).x
	caller.custom_minimum_size.x = minf(ceilf(wide), CALLER_WIDTH)
	caller.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caller.set_meta("may_trim", true)
	row.add_child(caller)
	row.add_child(UiStyle.icon(icon, 13, color))
	row.add_child(UiStyle.label(text, UiStyle.SIZE_S, UiStyle.TEXT, UiStyle.FONT_BOLD))
	_push(line)


func _push(line: Control) -> void:
	line.set_meta("left", LIFE)
	add_child(line)
	while get_child_count() > max_lines:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()


func _process(delta: float) -> void:
	for line: Node in get_children():
		var left: float = float(line.get_meta("left")) - delta
		line.set_meta("left", left)
		(line as Control).modulate.a = clampf(left * 1.5, 0.0, 1.0)
		if left <= 0.0:
			line.queue_free()


## 죽인 수단의 그림: 총이면 옆모습, 아니면 원인 아이콘.
static func _means(how: Array) -> Control:
	var cause := str(how[0]) if not how.is_empty() else "unknown"
	if cause != "" and not (cause == "melee" and int(how[1]) == Armory.KNIFE):
		return UiStyle.icon(str(CAUSES.get(cause, "skull")), 13, UiStyle.TEXT)
	var gun := TextureRect.new()
	gun.texture = Armory.ICONS[clampi(int(how[1]), 0, Armory.ICONS.size() - 1)]
	gun.custom_minimum_size = GUN_SIZE
	gun.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gun.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gun.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 옆모습 그림은 짙은 회색이라 작은 줄에서도 보이게 밝힌다.
	gun.self_modulate = Color(1.9, 1.9, 1.9)
	gun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return gun


static func _name(text: String, color: Color) -> Label:
	var label := UiStyle.label(text, UiStyle.SIZE_S + 1, color, UiStyle.FONT_BOLD)
	return label
