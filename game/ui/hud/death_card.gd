extends PanelContainer
## 죽었을 때 화면 아래 가운데에 뜨는 카드.
##   왼쪽: KILLED BY(사람이면 레벨과 칭호까지) / 죽인 사람(팀 색) / [무기 그림] 무기 · 남은 체력 · 거리 · HEADSHOT
##   뒤에는 죽인 사람이 고른 명함(card_art.gd)이 깔린다.
##   오른쪽: 다시 나올 때까지 남은 초(크게). 목숨이 없으면 OUT.
## 사정(Authority.death_info)을 모르면(자폭, 옛 서버) 이름 또는 남은 초만 보인다.
## TF2의 데스캠 화면처럼 죽인 사람의 이름, 남은 체력, 무기를 보여 준다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const CardArt := preload("res://game/ui/card_art.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const Armory := preload("res://game/weapons/armory.gd")
## 총이 아닌 원인의 이름과 아이콘(ui_style.gd의 ICONS).
## 이보다 좁으면 작은 그림을 뺀다.
const TIGHT := 380.0
const CAUSES := {
	"frag": ["FRAG", "bomb"],
	"sticky": ["STICKY BOMB", "burst"],
	"airstrike": ["AIRSTRIKE", "jet-fighter-up"],
	"melee": ["MELEE", "hand-fist"],
}

## 작은 화면(휴대폰)에서는 글자와 무기 그림을 줄인다.
var compact := false:
	set(value):
		compact = value
		_apply_size()

## 목숨을 다 써서 다시 나오지 않는지.
var out := false
## 다시 나올 때까지 남은 시간(초). 모르면 음수.
var wait := -1.0
## 남은 초만 보인다(낮은 화면에서 점수판을 함께 볼 때).
var brief := false
## 쓸 수 있는 너비(hud_layout.gd가 정한다). 좁으면 그림을 빼고 긴 이름을 줄인다.
var room := 700.0

var _killer: VBoxContainer
var _card := ""
var _divider: ColorRect
var _style: StyleBoxFlat
var _caption: Label
var _name: Label
var _facts: HBoxContainer
var _weapon: TextureRect
var _cause_icon: Label
var _cause: Label
var _health: Label
var _distance: Label
var _tight := false
var _small_icons: Array = []
var _headshot: Label
var _respawn: Label
var _number: Label


## 원인의 이름: 총이면 무기 이름, 그 밖에는 FRAG, STICKY BOMB, AIRSTRIKE, MELEE. info는 Authority.death_info.
static func cause_title(info: Array) -> String:
	if info.size() < 3:
		return ""
	var cause := str(info[1])
	if CAUSES.has(cause):
		return str(CAUSES[cause][0])
	var weapon := int(info[2])
	if cause != "gun" or weapon < 0 or weapon >= Armory.WEAPONS.size():
		return cause.to_upper()
	return Armory.title(weapon).to_upper()


## 원인의 아이콘 이름(ui_style.gd). 총이면 빈 문자열(무기 그림을 쓴다).
static func cause_glyph(info: Array) -> String:
	if info.size() < 2 or not CAUSES.has(str(info[1])):
		return ""
	return str(CAUSES[str(info[1])][1])


## 남은 체력 글: "64 HP". 죽인 사람도 이미 쓰러졌으면 KILLER DOWN.
static func health_text(info: Array) -> String:
	if info.size() < 4:
		return ""
	var health := int(info[3])
	return "%d HP" % health if health > 0 else "KILLER DOWN"


## 거리 글: "23 M".
static func distance_text(info: Array) -> String:
	return "%d M" % int(info[4]) if info.size() >= 5 else ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 위쪽 띠는 죽인 사람의 팀 색이다.
	_style = UiStyle.box(Color(0.03, 0.035, 0.045, 0.88))
	_style.border_width_top = 3
	add_theme_stylebox_override("panel", UiStyle.margins(_style, 20, 8))
	var sides := UiStyle.row(20)
	sides.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(sides)
	var column := UiStyle.column(1)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	sides.add_child(column)
	_killer = column
	_caption = UiStyle.caption("KILLED BY", UiStyle.TEXT_DIM, UiStyle.SIZE_XS)
	_name = UiStyle.label("", UiStyle.SIZE_XL, UiStyle.enemy(), UiStyle.display_font())
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name.set_meta("may_trim", true)
	for label: Label in [_caption, _name]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	_facts = UiStyle.row(10)
	_facts.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_facts)
	_weapon = TextureRect.new()
	_weapon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_weapon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_weapon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cause_icon = UiStyle.icon("bomb", UiStyle.SIZE_M, UiStyle.TEXT)
	_cause = UiStyle.caption("", UiStyle.TEXT, UiStyle.SIZE_S)
	_health = UiStyle.caption("", UiStyle.TEXT_DIM, UiStyle.SIZE_S)
	_distance = UiStyle.caption("", UiStyle.TEXT_DIM, UiStyle.SIZE_S)
	_headshot = UiStyle.caption("HEADSHOT", UiStyle.ACCENT, UiStyle.SIZE_S)
	_small_icons = [
		UiStyle.icon("heart-pulse", UiStyle.SIZE_S, UiStyle.TEXT_DIM),
		UiStyle.icon("location-crosshairs", UiStyle.SIZE_S, UiStyle.TEXT_DIM),
	]
	for node: Control in [
		_weapon, _cause_icon, _cause, UiStyle.spacer(4.0), _small_icons[0], _health,
		UiStyle.spacer(4.0), _small_icons[1], _distance, _headshot,
	]:
		_facts.add_child(node)
	_divider = ColorRect.new()
	_divider.color = UiStyle.LINE_STRONG
	_divider.custom_minimum_size.x = 1.0
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sides.add_child(_divider)
	var right := UiStyle.column(-4)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.custom_minimum_size.x = 84.0
	sides.add_child(right)
	_respawn = UiStyle.caption("RESPAWN IN", UiStyle.TEXT, UiStyle.SIZE_XS)
	_number = UiStyle.label("", UiStyle.SIZE_XXL, UiStyle.ACCENT, UiStyle.display_font())
	for label: Label in [_respawn, _number]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		right.add_child(label)
	_apply_size()


## killer가 비어 있으면 남은 초만 보인다. info는 Authority.death_info(비어 있으면 이름만),
## color는 죽인 사람의 팀 색, badge는 그 사람의 레벨과 칭호와 명함(calling_card.gd, 봇은 0).
func show_killer(
	killer: String, info: Array = [], color := UiStyle.enemy(), badge := 0
) -> void:
	var who := CallingCard.unpack(badge)
	_caption.text = "KILLED BY"
	if int(who["level"]) > 0:
		_caption.text += "  ·  LEVEL %d  %s" % [who["level"], who["title"]]
	if _card != who["card"]:
		_card = who["card"]
		queue_redraw()
	_killer.visible = not killer.is_empty() and not brief
	_divider.visible = _killer.visible
	_name.text = killer
	_name.add_theme_color_override("font_color", color)
	_style.border_color = color
	var inner := room - 84.0 - 82.0
	var wide := _name.get_theme_font("font").get_string_size(killer, HORIZONTAL_ALIGNMENT_LEFT, -1,
		_name.get_theme_font_size("font_size")).x
	_name.clip_text = wide > inner
	_name.custom_minimum_size.x = inner if _name.clip_text else 0.0
	_tight = inner < TIGHT
	_facts.visible = info.size() > 5
	if not _facts.visible:
		return
	var glyph := cause_glyph(info)
	_weapon.visible = glyph.is_empty() and str(info[1]) == "gun" and not _tight
	if _weapon.visible:
		_weapon.texture = Armory.ICONS[clampi(int(info[2]), 0, Armory.ICONS.size() - 1)]
	_cause_icon.visible = not glyph.is_empty()
	_cause_icon.text = UiStyle.glyph(glyph)
	_cause.text = cause_title(info)
	_health.text = health_text(info)
	_distance.text = distance_text(info)
	_headshot.visible = bool(info[5])
	for icon: Label in _small_icons:
		icon.visible = not _tight


func _draw() -> void:
	if _killer.visible:
		CardArt.paint(self, Rect2(0.0, 3.0, _divider.position.x + _divider.get_parent().position.x,
			size.y - 3.0), _card)


func _apply_size() -> void:
	if _name == null:
		return
	_name.add_theme_font_size_override("font_size", UiStyle.SIZE_L if compact else UiStyle.SIZE_XL)
	_number.add_theme_font_size_override("font_size",
		UiStyle.SIZE_XL if compact else UiStyle.SIZE_XXL)
	UiStyle.margins(_style, 14 if compact else 20, 5 if compact else 8)
	_weapon.custom_minimum_size = Vector2(56.0, 22.0) if compact else Vector2(72.0, 28.0)
	var size := UiStyle.SIZE_XS if compact else UiStyle.SIZE_S
	for label: Label in [_cause, _health, _distance, _headshot]:
		label.add_theme_font_size_override("font_size", size)
	for icon: Label in _small_icons:
		icon.add_theme_font_size_override("font_size", size)
	_cause_icon.add_theme_font_size_override("font_size", size + 2)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# 상태는 몇 틱에 한 번 오므로 그 사이는 스스로 센다.
	if wait > 0.0:
		wait = maxf(wait - delta, 0.0)
	if out:
		_respawn.text = "ELIMINATED"
		_number.text = "OUT"
	else:
		_respawn.text = "RESPAWN IN" if wait >= 0.0 else "RESPAWNING"
		_number.text = str(ceili(wait)) if wait >= 0.0 else ""
	_number.visible = not _number.text.is_empty()
