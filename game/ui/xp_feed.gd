extends Control
## 경험치 알림: 조준선 아래 가운데에 "+100 KILL" 같은 줄(메달은 메달 표시와 큰 이름)이
## 톡 튀어나왔다가 사라지고, 레벨이 오르면 화면 아래 가운데에 LEVEL UP 카드(새로 풀린 무기 포함)를
## 띄운다.

const Mixer := preload("res://game/audio/mixer.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const AWARD_TIME := 1.7
const BANNER_TIME := 3.5
const POP_TIME := 0.16
const MAX_AWARDS := 4
## 이보다 낮은 화면(휴대폰 가로)에서는 알림을 3줄까지만 두고 레벨 업 카드를 한 줄로 줄인다
## (둘이 겹치지 않게. hud.gd와 같은 값).
const SHORT_HEIGHT := 600.0
const MAX_AWARDS_SHORT := 3
## 메달과 레벨 업 소리(VARCO Sound).
const MEDAL_SOUND := preload("res://game/audio/sfx/medal.ogg")
const LEVEL_SOUND := preload("res://game/audio/sfx/level_up.ogg")

var _awards: VBoxContainer
var _banner: PanelContainer
var _banner_column: VBoxContainer
var _banner_left := 0.0
var _medal_sound: AudioStreamPlayer
var _level_sound: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# hud가 점수판·사망·결과 화면을 띄우는 동안 이 알림을 숨긴다.
	add_to_group(&"hud_popups")
	_medal_sound = _sound(MEDAL_SOUND, -11.0)
	_level_sound = _sound(LEVEL_SOUND, -6.0)
	# 조준선 바로 아래 가운데. 오른쪽은 휴대폰의 터치 버튼이 차지한다.
	_awards = UiStyle.column(0)
	_awards.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_awards.anchor_top = 0.5
	_awards.anchor_bottom = 0.5
	_awards.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_awards.offset_top = 44.0
	_awards.offset_bottom = 44.0
	_awards.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(_awards)
	var style := UiStyle.stripe_box(Color(0.03, 0.035, 0.045, 0.82), UiStyle.ACCENT, 4)
	_banner = UiStyle.panel(UiStyle.margins(style, 22, 10))
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# 아래 가운데 끝: 조준선 아래의 경험치 알림과 위쪽 알림(UAV ONLINE 같은 것)을 가리지 않는다
	# (휴대폰처럼 낮은 화면에서도 둘 사이가 붙지 않게 바닥 가까이 둔다).
	_banner.offset_top = -22.0
	_banner.offset_bottom = -22.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	_banner_column = UiStyle.column(0)
	_banner.add_child(_banner_column)


## text는 "+100  KILL" 모양(점수와 이유를 두 칸 띄어 쓴다). medal이면 메달 표시를 붙이고
## 이름을 크게 쓴다(DOUBLE KILL 같은 것).
func show_award(text: String, medal := false) -> void:
	var parts := text.split("  ", false, 1)
	var row := UiStyle.row(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	if medal:
		row.add_child(_medal_badge())
		Mixer.play(_medal_sound)
	var amount := UiStyle.label(parts[0], UiStyle.SIZE_L + 2, UiStyle.ACCENT, UiStyle.FONT_DISPLAY)
	row.add_child(_outline(amount))
	if parts.size() > 1:
		var reason := UiStyle.label(parts[1].strip_edges(), UiStyle.SIZE_S, UiStyle.TEXT,
			UiStyle.caps_font())
		if medal:
			reason = UiStyle.label(parts[1].strip_edges(), UiStyle.SIZE_L, Color.WHITE,
				UiStyle.display_font())
		reason.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(_outline(reason))
	row.set_meta("left", AWARD_TIME)
	_awards.add_child(row)
	row.pivot_offset = Vector2(row.get_combined_minimum_size().x * 0.5, 14.0)
	row.scale = Vector2(1.35, 1.35)
	var limit := MAX_AWARDS_SHORT if _short() else MAX_AWARDS
	while _awards.get_child_count() > limit:
		var oldest := _awards.get_child(0)
		_awards.remove_child(oldest)
		oldest.queue_free()


## names는 이 레벨에서 풀린 무기 이름들. 휴대폰처럼 낮은 화면에서는 한 줄짜리로 띄워
## 조준선 아래의 경험치·메달 알림(최대 MAX_AWARDS줄)과 겹치지 않게 한다.
func show_level_up(level: int, names: Array) -> void:
	Mixer.play(_level_sound)
	for child in _banner_column.get_children():
		child.queue_free()
	var short := _short()
	var holder: BoxContainer = _banner_column
	UiStyle.margins(_banner.get_theme_stylebox("panel"), 22.0, 4.0 if short else 10.0)
	_banner.offset_top = -8.0 if short else -22.0
	_banner.offset_bottom = _banner.offset_top
	if short:
		holder = UiStyle.row(14)
		_banner_column.add_child(holder)
	var caption := UiStyle.caption("LEVEL UP", UiStyle.ACCENT, UiStyle.SIZE_S)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.add_child(caption)
	var title := UiStyle.label("LEVEL %d" % level, UiStyle.SIZE_XL if short else UiStyle.SIZE_XXL,
		Color.WHITE, UiStyle.display_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(title)
	for weapon_name: String in names:
		var text := ("NEW  %s" if short else "NEW WEAPON  %s  ·  LOADOUT") % weapon_name
		var unlocked := UiStyle.caption(text, UiStyle.TEXT, 13)
		unlocked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		unlocked.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		holder.add_child(unlocked)
	_banner_left = BANNER_TIME


func _short() -> bool:
	return get_viewport_rect().size.y < SHORT_HEIGHT


func _process(delta: float) -> void:
	for child: Control in _awards.get_children():
		var left: float = float(child.get_meta("left")) - delta
		child.set_meta("left", left)
		child.modulate.a = clampf(left / 0.4, 0.0, 1.0)
		var grown := clampf((AWARD_TIME - left) / POP_TIME, 0.0, 1.0)
		child.scale = Vector2.ONE * lerpf(1.35, 1.0, grown)
		if left <= 0.0:
			child.queue_free()
	_banner_left = maxf(_banner_left - delta, 0.0)
	_banner.modulate.a = clampf(_banner_left / 0.5, 0.0, 1.0)


## 메달 표시: 호박색 테두리 상자 안의 메달 아이콘.
static func _medal_badge() -> Control:
	var style := UiStyle.box(Color(0.03, 0.035, 0.045, 0.7), UiStyle.ACCENT, 2)
	var badge := UiStyle.panel(UiStyle.margins(style, 5, 1))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var icon := UiStyle.icon("medal", UiStyle.SIZE_M, UiStyle.ACCENT)
	badge.add_child(icon)
	return badge


static func _outline(label: Label) -> Label:
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.7))
	label.add_theme_constant_override("outline_size", 5)
	return label


func _sound(stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = 2
	player.bus = &"UI"
	add_child(player)
	return player
