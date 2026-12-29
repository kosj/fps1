extends Control
## 우리 편이 보낸 신호(game/match/team_calls.gd)를 보인다. 세 곳에 함께 나온다:
## - 화면의 그 자리에 둥근 표시(아이콘, 부른 사람, 거리). 화면 밖이면 거점 표시처럼 가장자리에 붙고, 조준선
##   가까이에서는 옅어진다(objective_markers.gd의 셈을 같이 쓴다).
## - 미니맵의 표시. - 킬 로그의 한 줄("이름 [아이콘] ENEMY HERE · CRANE YARD").
## 한 사람의 새 표시는 앞의 것을 지운다. 말 바퀴(call_wheel.gd)도 이 아래에 있다.

const AreaLabel := preload("res://game/ui/hud/area_label.gd")
const CallWheel := preload("res://game/ui/hud/call_wheel.gd")
const KillFeed := preload("res://game/ui/hud/kill_feed.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const Minimap := preload("res://game/ui/hud/minimap.gd")
const ObjectiveMarkers := preload("res://game/ui/hud/objective_markers.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const SOUND := preload("res://game/audio/sfx/count_tick.ogg")
const RADIUS := 14.0
const LIFT := 1.7
## 거점의 신호는 거점 칸 위에 겹치지 않게 화면에서 이만큼 위로 올린다.
const OVER_TILE := 44.0
## 이보다 가까우면(m) 표시를 그리지 않는다.
const NEAR := 2.0
const FADE := 0.6
const TEXT_SIZE := 15

## 말 바퀴. 단추(call_input.gd)는 team_radio.gd가 이어 준다.
var wheel := CallWheel.new()

var _minimap: Minimap
var _feed: KillFeed
var _markers: ObjectiveMarkers
## [부른 사람, 뜻, 이름, 자리, 거점의 신호인지, 남은 시간].
var _calls: Array = []
var _sound := AudioStreamPlayer.new()


func _init(
	minimap: Minimap = null, feed: KillFeed = null, markers: ObjectiveMarkers = null
) -> void:
	_minimap = minimap
	_feed = feed
	_markers = markers
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_sound.stream = SOUND
	_sound.bus = &"UI"
	_sound.volume_db = -9.0
	add_child(_sound)
	add_child(wheel)


## call은 [부른 사람의 번호, 뜻(Kind), 이름, 거점의 글자, 자리]. mine이면 내가 보낸 것.
func add(call: Array, mine: bool) -> void:
	var kind := int(call[1])
	if not TeamCalls.LOOKS.has(kind):
		return
	var look: Array = TeamCalls.LOOKS[kind]
	var at: Vector3 = call[4]
	var letter := str(call[3])
	var said := str(look[0])
	if not letter.is_empty():
		said += " " + letter
	elif float(look[2]) > 0.0 and is_inside_tree():
		var place := AreaLabel.name_at(get_tree().get_first_node_in_group(&"arena"), at)
		if not place.is_empty():
			said += " · " + place
	_feed.say("YOU" if mine else str(call[2]), UiStyle.own() if mine else UiStyle.ally(),
		str(look[1]), said, color_of(kind))
	_sound.pitch_scale = 1.3 if kind == TeamCalls.Kind.ENEMY else 1.0
	if _sound.is_inside_tree():
		Mixer.play(_sound)
	if float(look[2]) <= 0.0:
		return
	_calls = _calls.filter(func(row: Array) -> bool: return int(row[0]) != int(call[0]))
	_calls.append([int(call[0]), kind, "YOU" if mine else str(call[2]), at,
		kind in [TeamCalls.Kind.ATTACK, TeamCalls.Kind.DEFEND], float(look[2])])


static func color_of(kind: int) -> Color:
	return UiStyle.enemy() if kind == TeamCalls.Kind.ENEMY else UiStyle.ACCENT


func _process(delta: float) -> void:
	if _calls.is_empty() and not has_meta("drawn"):
		return
	for row: Array in _calls:
		row[5] = float(row[5]) - delta
	_calls = _calls.filter(func(row: Array) -> bool: return float(row[5]) > 0.0)
	_minimap.set_calls(_calls.map(func(row: Array) -> Array:
		return [row[3], color_of(row[1]), int(row[1]) == TeamCalls.Kind.ENEMY]))
	queue_redraw()


func _draw() -> void:
	set_meta("drawn", true)
	if _calls.is_empty():
		remove_meta("drawn")
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or wheel.is_shown():
		return
	var taken: Array = _markers.taken.duplicate()
	for row: Array in _calls:
		var spot: Vector3 = row[3]
		var distance := camera.global_position.distance_to(spot)
		if distance < NEAR:
			continue
		var world := ObjectiveMarkers.off_plane(camera.global_transform, camera.near,
			spot + Vector3.UP * (ObjectiveMarkers.LIFT if row[4] else LIFT))
		var placed := ObjectiveMarkers.pin(camera.unproject_position(world),
			camera.is_position_behind(world), size, ObjectiveMarkers.OVAL, _markers.ring)
		var at: Vector2 = placed[0]
		if placed[1]:
			at = ObjectiveMarkers.clear_of(at, taken, size)
		elif row[4]:
			at.y -= OVER_TILE
		taken.append(at)
		_draw_mark(at, bool(placed[1]), row, distance)


func _draw_mark(at: Vector2, edge: bool, row: Array, distance: float) -> void:
	var from_center := at - size * 0.5
	var alpha := 0.95 if edge \
		else ObjectiveMarkers.strength(from_center.length(), _markers.aim_blend)
	alpha *= clampf(float(row[5]) / FADE, 0.0, 1.0)
	if alpha <= 0.01:
		return
	var color := color_of(row[1])
	draw_circle(at, RADIUS + 2.0, Color(0.0, 0.0, 0.0, 0.6 * alpha))
	draw_circle(at, RADIUS, Color(0.06, 0.07, 0.085, alpha))
	draw_arc(at, RADIUS, 0.0, TAU, 28, Color(color, alpha), 2.5)
	var glyph := UiStyle.glyph(str(TeamCalls.LOOKS[int(row[1])][1]))
	_text(at + Vector2(0.0, 5.5), glyph, UiStyle.FONT_ICONS, 15, Color(color, alpha))
	if edge or from_center.length() > ObjectiveMarkers.METERS_RADIUS:
		_text(at + Vector2(0.0, RADIUS + 17.0), "%s  %d m" % [row[2], roundi(distance)],
			UiStyle.FONT_BOLD, TEXT_SIZE, Color(1.0, 1.0, 1.0, alpha))
	if edge:
		var way := from_center.normalized()
		var side := way.orthogonal() * 7.0
		draw_colored_polygon(PackedVector2Array([at + way * (RADIUS + 13.0),
			at + way * (RADIUS + 5.0) + side, at + way * (RADIUS + 5.0) - side]),
			Color(color, 0.9 * alpha))


## at을 가운데로 하는 한 줄(at.y는 밑줄 높이).
func _text(at: Vector2, text: String, font: Font, points: int, color: Color) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var from := (at - Vector2(wide * 0.5, 0.0)).clamp(Vector2(4.0, 0.0),
		Vector2(maxf(size.x - wide - 4.0, 4.0), size.y))
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 5,
		Color(0.0, 0.0, 0.0, 0.8 * color.a))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)
