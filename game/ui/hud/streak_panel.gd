extends Control
## 킬스트릭 표시(데스크톱은 오른쪽 아래 탄약 위). 칸마다 아이콘과 상태:
## - 모으는 중: 어두운 칸, 아래에 연속 킬 진행 막대
## - 준비됨: 호박색 칸과 누를 키(3, 4)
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
const Mixer := preload("res://game/audio/mixer.gd")
const TILE := 46.0
const GAP := 8.0
const CAPTION := 18.0
const LABEL := 15.0
const KEYS := ["3", "4", "5"]
const SHORT_TITLES := {"uav": "UAV", "counter_uav": "C-UAV", "airstrike": "STRIKE"}

## 터치 조작이면 키 안내 대신 "TAP"이라고 쓴다.
var touch_mode := false
var _status: Array = [0, 0, 0.0, 0.0, 0.0, 0.0]
var _cues := {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var count := Killstreaks.KINDS.size()
	custom_minimum_size = Vector2(TILE * count + GAP * (count - 1), CAPTION + TILE + LABEL)
	for cue: String in CUES:
		var player := AudioStreamPlayer.new()
		player.stream = CUES[cue][0]
		player.volume_db = CUES[cue][1]
		player.max_polyphony = 2
		player.bus = &"UI"
		add_child(player)
		_cues[cue] = player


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
	var how := "TAP" if touch_mode else "PRESS %s" % KEYS[index]
	return "%s READY  ·  %s" % [Killstreaks.TITLES[kind], how]


func cue(cue_name: String) -> void:
	if _cues.has(cue_name):
		Mixer.play(_cues[cue_name])


func _draw() -> void:
	draw_style_box(UiStyle.box(Color(0.0, 0.0, 0.0, 0.42), Color(0, 0, 0, 0), 0, 6),
		Rect2(Vector2(-8.0, -4.0), size + Vector2(16.0, 8.0)))
	var font := UiStyle.FONT_BOLD
	var caption := "KILLSTREAK"
	var streak := str(int(_status[0]))
	var width := size.x
	var streak_width := UiStyle.FONT_DISPLAY.get_string_size(
		streak, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(UiStyle.FONT_DISPLAY, Vector2(width - streak_width, 14.0), streak,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiStyle.ACCENT)
	var caption_width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, Vector2(width - streak_width - caption_width - 6.0, 13.0), caption,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiStyle.TEXT_DIM)
	for index in Killstreaks.KINDS.size():
		var rect := Rect2(index * (TILE + GAP), CAPTION, TILE, TILE)
		var state := state_of(index)
		draw_tile(self, rect, state, "" if touch_mode else KEYS[index])
		var title: String = SHORT_TITLES[state[0]]
		var cost := "%d  %s" % [int(Killstreaks.COST[state[0]]), title]
		var cost_width := font.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, Vector2(rect.get_center().x - cost_width / 2.0, rect.end.y + 12.0), cost,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiStyle.TEXT if state[2] else UiStyle.TEXT_DIM)


## 칸 하나를 그린다(HUD 칸과 터치 버튼이 함께 쓴다). key가 비어 있지 않으면 준비됐을 때 키를 보인다.
static func draw_tile(canvas: CanvasItem, rect: Rect2, state: Array, key: String) -> void:
	var ready: bool = state[2]
	var fill := Color(UiStyle.ACCENT, 0.92) if ready else Color(0.02, 0.025, 0.03, 0.6)
	var ring := UiStyle.ACCENT if ready else Color(1.0, 1.0, 1.0, 0.3)
	canvas.draw_style_box(UiStyle.box(fill, ring, 2, 6), rect)
	var ink := UiStyle.ACCENT_DARK if ready else Color(1.0, 1.0, 1.0, 0.55)
	draw_icon(canvas, state[0], rect.get_center(), rect.size.y * 0.5, ink)
	if not ready and float(state[1]) > 0.0:
		var bar := Rect2(rect.position + Vector2(5.0, rect.size.y - 8.0),
			Vector2((rect.size.x - 10.0) * float(state[1]), 3.0))
		canvas.draw_rect(bar, UiStyle.ACCENT)
	if ready and not key.is_empty():
		var chip := Rect2(rect.position + Vector2(-5.0, -5.0), Vector2(15.0, 15.0))
		canvas.draw_style_box(UiStyle.box(UiStyle.INK, UiStyle.ACCENT, 1, 3), chip)
		canvas.draw_string(UiStyle.FONT_BOLD, chip.position + Vector2(4.0, 12.0), key,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiStyle.ACCENT)
	var active := float(state[3])
	if active > 0.0:
		var top := Rect2(rect.position + Vector2(3.0, 3.0), Vector2((rect.size.x - 6.0) * active, 3.0))
		canvas.draw_rect(top, UiStyle.ALLY)
		var seconds := str(ceili(float(state[4])))
		canvas.draw_string_outline(UiStyle.FONT_BOLD, rect.end - Vector2(17.0, 4.0), seconds,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.0, 0.0, 0.0, 0.8))
		canvas.draw_string(UiStyle.FONT_BOLD, rect.end - Vector2(17.0, 4.0), seconds,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiStyle.ALLY)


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
