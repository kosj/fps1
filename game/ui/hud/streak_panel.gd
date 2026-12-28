extends Control
## 킬스트릭 표시(데스크톱은 오른쪽 아래 탄약 위). 칸마다 아이콘과 상태:
## - 모으는 중: 어두운 칸과 진행 막대, 아래에 앞으로 필요한 킬 수
## - 준비됨: 호박색 칸, 아래에 READY
## 칸마다 누를 키를 늘 붙여 둔다(바꾼 키를 따른다).
## - 우리 팀 효과가 도는 중: 위쪽에 남은 시간 막대와 초
## 터치 조작에서는 숨기고 같은 상태를 터치 버튼(touch_controls.gd)에 넘겨 거기서 그린다.
## 킬스트릭을 얻거나 효과가 켜질 때의 짧은 효과음도 여기서 낸다.

signal changed(states: Dictionary)

const UiStyle := preload("res://game/ui/ui_style.gd")
## 킬스트릭 알림 소리(VARCO Sound, game/audio/sfx/README.md): 이름 → [소리, 음량 dB].
const CUES := {
	"ready": [preload("res://game/audio/sfx/streak_ready.ogg"), -6.0],
	"uav": [preload("res://game/audio/sfx/uav.ogg"), -8.0],
	"jam": [preload("res://game/audio/sfx/jam.ogg"), -10.0],
	"alarm": [preload("res://game/audio/sfx/alarm.ogg"), -10.0],
	"tag": [preload("res://game/audio/sfx/tag.ogg"), -7.0],
}
const Killstreaks := preload("res://game/match/killstreaks.gd")
const KeyCap := preload("res://game/ui/key_cap.gd")
const InputSetup := preload("res://game/core/input_setup.gd")
const ShapeBatch := preload("res://game/ui/shape_batch.gd")
const TILE := 50.0
const TILE_SMALL := 40.0
const GAP := 14.0
const PAD := Vector2(12.0, 6.0)
const CAPTION := 26.0
const LABEL := 20.0
const Mixer := preload("res://game/audio/mixer.gd")

## 터치 조작이면 키 안내 대신 "TAP"이라고 쓴다.
var touch_mode := false
## 작은 화면이면 제목 줄 없이 작은 칸으로 보인다.
var compact := false:
	set(value):
		compact = value
		_tile = TILE_SMALL if compact else TILE
		_top = PAD.y + (4.0 if compact else CAPTION)
		var count := Killstreaks.KINDS.size()
		custom_minimum_size = Vector2(PAD.x * 2.0 + _tile * count + GAP * (count - 1),
			_top + _tile + LABEL + PAD.y)
		queue_redraw()
var _tile := TILE
var _top := PAD.y + CAPTION
var _status: Array = [0, 0, 0.0, 0.0, 0.0, 0.0]
var _cues := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	compact = false
	for cue: String in CUES:
		var player := AudioStreamPlayer.new()
		player.stream = CUES[cue][0]
		player.volume_db = CUES[cue][1]
		player.max_polyphony = 2
		player.bus = &"UI"
		add_child(player)
		_cues[cue] = player


## 키 이름이 지금 쥔 장치(키보드, 패드)를 따르게 한다.
func _ready() -> void:
	InputSetup.follow_device(self, queue_redraw)


## Killstreaks.status_for의 결과를 보인다.
func set_status(status: Array) -> void:
	if status.size() < 6 or status == _status:
		return
	_status = status.duplicate()
	queue_redraw()
	var states := {}
	for index in Killstreaks.KINDS.size():
		states["streak_%d" % (index + 1)] = state_of(index)
	changed.emit(states)


## 칸 하나의 상태: [종류, 진행(0~1), 준비됐는지, 효과 남은 비율, 효과 남은 초].
func state_of(index: int) -> Array:
	var kind: String = Killstreaks.KINDS[index]
	var ready := (int(_status[1]) & (1 << index)) != 0
	# 이번 바퀴(6킬)에서 이미 지나친 킬스트릭은 진행 막대를 비운다.
	var cost := float(Killstreaks.COST[kind])
	var lap := float(Killstreaks.lap_kills(int(_status[0])))
	var progress := lap / cost if lap < cost else 0.0
	# UAV는 우리 UAV, 카운터 UAV는 상대 미니맵 방해가 도는 시간. 공습은 효과 시간이 없다.
	var left := 0.0
	if kind == "uav":
		left = float(_status[2])
	elif kind == "counter_uav":
		left = float(_status[5])
	return [kind, 1.0 if ready else progress, ready, left / Killstreaks.DURATION, left]


## 준비됐다는 알림 문구. 예: "UAV READY  ·  PRESS 3".
func ready_text(index: int) -> String:
	var kind: String = Killstreaks.KINDS[index]
	var how := "TAP" if touch_mode else "PRESS %s" % KeyCap.key_of("streak_%d" % (index + 1))
	return "%s READY  ·  %s" % [Killstreaks.TITLES[kind], how]


func cue(cue_name: String) -> void:
	if _cues.has(cue_name):
		Mixer.play(_cues[cue_name])


## 그 킬스트릭까지 남은 킬 수(연속 킬은 6킬마다 한 바퀴를 돈다).
static func kills_left(kills: int, cost: int) -> int:
	var lap := Killstreaks.lap_kills(kills)
	return cost - lap if lap < cost else int(Killstreaks.COST["airstrike"]) - lap + cost


func _draw() -> void:
	draw_style_box(UiStyle.cut_box(UiStyle.HUD_PANEL, 10), Rect2(Vector2.ZERO, size))
	var streak := str(int(_status[0]))
	var font := UiStyle.FONT_BOLD
	if not compact:
		draw_string(UiStyle.caps_font(), PAD + Vector2(0.0, 15.0), "KILLSTREAK",
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS, UiStyle.TEXT_DIM)
		draw_string(UiStyle.FONT_DISPLAY, PAD + Vector2(0.0, 17.0), streak,
			HORIZONTAL_ALIGNMENT_RIGHT, size.x - PAD.x * 2.0, UiStyle.SIZE_M, UiStyle.ACCENT)
	for index in Killstreaks.KINDS.size():
		var rect := Rect2(PAD.x + index * (_tile + GAP), _top, _tile, _tile)
		var state := state_of(index)
		draw_tile(self, rect, state, KeyCap.key_of("streak_%d" % (index + 1)))
		var ready: bool = state[2]
		var left := kills_left(int(_status[0]), int(Killstreaks.COST[state[0]]))
		var text := "READY" if ready else ("ACTIVE" if float(state[4]) > 0.0 else "%d TO GO" % left)
		draw_string(font, Vector2(rect.position.x - GAP * 0.5, rect.end.y + 17.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, _tile + GAP, UiStyle.SIZE_XS,
			UiStyle.ACCENT if ready else UiStyle.TEXT)


## 칸 하나를 그린다(HUD 칸과 터치 버튼이 함께 쓴다). key가 비어 있지 않으면 왼쪽 위에 키를 보인다. shapes를 주면
## 상자는 거기에 모은다.
static func draw_tile(canvas: CanvasItem, rect: Rect2, state: Array, key: String,
		shapes: ShapeBatch = null) -> void:
	var ready: bool = state[2]
	var fill := Color(UiStyle.ACCENT, 0.95) if ready else Color(0.02, 0.025, 0.03, 0.72)
	var ring := UiStyle.ACCENT if ready else Color(1.0, 1.0, 1.0, 0.3)
	if shapes != null:
		shapes.box(rect, fill, ring, 2.0, 6.0)
	else:
		canvas.draw_style_box(UiStyle.box(fill, ring, 2, 6), rect)
	var ink := UiStyle.ACCENT_DARK if ready else Color(1.0, 1.0, 1.0, 0.72)
	draw_icon(canvas, state[0], rect.get_center(), rect.size.y * 0.5, ink)
	if not ready and float(state[1]) > 0.0:
		var bar := Rect2(rect.position + Vector2(5.0, rect.size.y - 8.0),
			Vector2((rect.size.x - 10.0) * float(state[1]), 3.0))
		if shapes != null:
			shapes.box(bar, UiStyle.ACCENT)
		else:
			canvas.draw_rect(bar, UiStyle.ACCENT)
	if not key.is_empty():
		var wide := UiStyle.FONT_BOLD.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_XS).x
		var chip := Rect2(rect.position + Vector2(-6.0, -6.0), Vector2(maxf(wide + 9.0, 18.0), 19.0))
		canvas.draw_style_box(UiStyle.box(Color(0.93, 0.95, 0.97), UiStyle.INK, 1, 3), chip)
		canvas.draw_string(UiStyle.FONT_BOLD, chip.position + Vector2(0.0, 15.0), key,
			HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, UiStyle.SIZE_XS, UiStyle.INK)
	var active := float(state[3])
	if active > 0.0:
		var top := Rect2(rect.position + Vector2(3.0, 3.0), Vector2((rect.size.x - 6.0) * active, 3.0))
		canvas.draw_rect(top, UiStyle.ally())
		var seconds := str(ceili(float(state[4])))
		var at := rect.end - Vector2(20.0, 5.0)
		canvas.draw_string_outline(UiStyle.FONT_BOLD, at, seconds, HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_XS, 4, Color(0.0, 0.0, 0.0, 0.85))
		canvas.draw_string(UiStyle.FONT_BOLD, at, seconds, HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiStyle.SIZE_XS, Color.WHITE)


## 킬스트릭 아이콘: UAV는 전파, 카운터 UAV는 전파에 빗금, 공습은 제트기.
static func draw_icon(canvas: CanvasItem, kind: String, center: Vector2, extent: float,
		color: Color) -> void:
	var font := UiStyle.FONT_ICONS
	var glyph := UiStyle.glyph("jet-fighter-up" if kind == "airstrike" else "wifi")
	var font_size := int(extent)
	var glyph_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := center + Vector2(-glyph_size.x * 0.5,
		font.get_ascent(font_size) - glyph_size.y * 0.5)
	canvas.draw_string(font, baseline, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	if kind == "counter_uav":
		var reach := extent * 0.55
		var from := center + Vector2(-reach, reach)
		var to := center + Vector2(reach, -reach)
		canvas.draw_line(from, to, Color(0.0, 0.0, 0.0, 0.55), 5.0, true)
		canvas.draw_line(from, to, color, 2.5, true)
