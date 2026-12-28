extends Control
## 경험치 알림: 조준선 아래 가운데에 "+100 KILL" 같은 줄(메달은 메달 표시와 큰 이름)이
## 톡 튀어나왔다가 사라진다. 가로로 든 휴대폰에서는 단추와 점수판을 피해 조준선 옆에 뜬다.
## 레벨이 오르면 점수판 아래 알림 자리(notice_stack.gd)에 새로 풀린 것과 함께 알린다.

const Mixer := preload("res://game/audio/mixer.gd")
const MedalSound := preload("res://game/audio/medal_sound.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const HudLayout := preload("res://game/ui/hud/hud_layout.gd")
const AWARD_TIME := 1.7
const POP_TIME := 0.16
const MAX_AWARDS := 3
const MAX_AWARDS_SHORT := 2
const SHORT_HEIGHT := 600.0
## 조준선에서 떨어진 거리: 아래(낮은 화면은 가까이), 위, 옆.
const BELOW := 84.0
const BELOW_LOW := 56.0
const ABOVE := 52.0
const ASIDE := 64.0
## 메달과 레벨 업 소리(VARCO Sound).
const MEDAL_SOUND := preload("res://game/audio/sfx/medal.ogg")
const LEVEL_SOUND := preload("res://game/audio/sfx/level_up.ogg")

## 뜨는 곳(hud.gd가 정한다): "below", "above", "left", "right".
var spot := "below":
	set(value):
		spot = value
		if _awards != null:
			_place()

var _awards: VBoxContainer
var _medal_sound: AudioStreamPlayer
var _level_sound: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# hud가 점수판·사망·결과 화면을 띄우는 동안 이 알림을 숨긴다.
	add_to_group(&"hud_popups")
	_medal_sound = _sound(MEDAL_SOUND, -11.0)
	_level_sound = _sound(LEVEL_SOUND, -6.0)
	_awards = UiStyle.column(0)
	add_child(_awards)
	_place()


func _place() -> void:
	var at := Vector2(0.0, BELOW_LOW if get_viewport_rect().size.y < 420.0 else BELOW)
	var side := 0
	if spot == "above":
		at.y = -ABOVE
	elif spot != "below":
		side = -1 if spot == "left" else 1
		at = Vector2(ASIDE * side, 12.0)
	HudLayout.place(_awards, Control.PRESET_CENTER, at, side)
	_awards.grow_vertical = Control.GROW_DIRECTION_BEGIN if spot == "above" \
		else Control.GROW_DIRECTION_END


## text는 "+100  KILL" 모양(점수와 이유를 두 칸 띄어 쓴다). medal이면 메달 표시를 붙이고
## 이름을 크게 쓴다(DOUBLE KILL 같은 것).
func show_award(text: String, medal := false) -> void:
	var parts := text.split("  ", false, 1)
	var row := UiStyle.row(8)
	row.alignment = {"left": BoxContainer.ALIGNMENT_END, "right": BoxContainer.ALIGNMENT_BEGIN}.get(
		spot, BoxContainer.ALIGNMENT_CENTER)
	if medal:
		row.add_child(_medal_badge())
		MedalSound.play(_medal_sound, parts[-1].strip_edges())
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
	var limit := MAX_AWARDS_SHORT if _short() or spot == "above" else MAX_AWARDS
	while _awards.get_child_count() > limit:
		var oldest := _awards.get_child(0)
		_awards.remove_child(oldest)
		oldest.queue_free()


func has_awards() -> bool:
	return _awards.get_child_count() > 0


## names는 이 레벨에서 풀린 것들의 이름.
func show_level_up(level: int, names: Array) -> void:
	Mixer.play(_level_sound)
	var text := "Level up"
	if not names.is_empty():
		text = "%s unlocked" % ", ".join(PackedStringArray(names))
	get_parent().call("show_notice", text, "Level %d" % level)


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


## 메달 표시: 호박색 테두리 상자 안의 메달 아이콘.
static func _medal_badge() -> Control:
	var style := UiStyle.box(Color(0.03, 0.035, 0.045, 0.7), UiStyle.ACCENT, 2)
	var badge := UiStyle.panel(UiStyle.margins(style, 5, 1))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var icon := UiStyle.icon("medal", UiStyle.SIZE_M, UiStyle.ACCENT)
	badge.add_child(icon)
	return badge


static func _outline(label: Label) -> Label:
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", 6)
	return label


func _sound(stream: AudioStream, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.max_polyphony = 2
	player.bus = &"UI"
	add_child(player)
	return player
