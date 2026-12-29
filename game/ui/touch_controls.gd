extends Control
## 터치 화면 조작. 휴대폰과 태블릿에서 키보드와 마우스를 대신한다.
##
## - 화면 왼쪽을 누른 자리에 가상 스틱이 생긴다. 끝까지 앞으로 밀면 달린다.
## - 화면 오른쪽을 끌면 시선이 돈다. 발사 버튼을 누른 채 끌어도 시선이 돈다.
## - 버튼: 발사, 정조준과 앉기(설정에 따라 누를 때마다 켜고 끄거나 누르는 동안), 점프, 재장전, 무기 교체,
##   수류탄과 섬광탄(누르고 있으면 신관을 태우고 떼면 던진다. 누른 채 끌어 던질 곳을 겨눈다), 근접 공격,
##   일시 정지, 점수판(누르는 동안 보인다. 키보드의 Tab과 같은 "scoreboard" 동작을 누른다), 킬스트릭 세 칸
##   (모으는 중에는 진행 막대, 준비되면 호박색. 공습은 누르고 있는 동안 떨어질 자리를 보여 준다).
## - 팀 신호(확성기): 누르면 핑, 누르고 있거나 밀면 말 네 가지(call_input.gd). 우리 편이 없는 방식에서는 없다.
## - 켜 둔 앉기는 다시 누르거나, 뛰어오르거나, 스틱을 끝까지 밀어 달리면 풀린다. 달리는 중에 누르면 미끄러진다.
## - 자동 발사(설정, 처음에는 꺼짐): 조준선이 보이는 적의 몸 위에 있으면 발사 단추를 대신 누른다.
## - 자리와 크기는 touch_layout.gd가 정한다(왼손잡이, 크기, 플레이어가 옮긴 자리, 노치를 피한 안전 영역).
## - 죽었거나 점수판·결과가 떠 있으면(covered) 전투 버튼을 아예 그리지 않고 새로 눌리지도 않는다.
##
## 입력 해석은 handle_touch와 handle_drag에 모아 화면 없이도 테스트할 수 있게 했다.

signal look(relative: Vector2)
signal pause_pressed

const InputCmd := preload("res://game/player/input_cmd.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const GearIcon := preload("res://game/ui/gear_icon.gd")
const StreakPanel := preload("res://game/ui/hud/streak_panel.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
const AimAssist := preload("res://game/player/aim_assist.gd")
const CallInput := preload("res://game/player/call_input.gd")
const ShapeBatch := preload("res://game/ui/shape_batch.gd")
## 버튼마다 그리는 아이콘(Font Awesome 이름). 발사 버튼은 총알을 직접 그린다.
const ICONS := {
	"fire": "", "aim": "location-crosshairs", "jump": "angles-up", "crouch": "angles-down",
	"reload": "rotate", "weapon": "right-left",
	"melee": "hand-fist", "pause": "pause", "score": "table-list", "ping": "bullhorn",
}
## 첫 경기에서 버튼 아래에 붙는 이름표.
const NAMES := {
	"fire": "FIRE", "aim": "AIM", "jump": "JUMP", "crouch": "CROUCH", "reload": "RELOAD",
	"weapon": "SWAP", "melee": "MELEE", "score": "SCORES", "ping": "PING",
	"frag": "FRAG", "sticky": "STICKY", "flash": "FLASH", "smoke": "SMOKE",
}
const STICK_RADIUS := 80.0
## 가려진 동안에도 남는 버튼.
const ALWAYS := ["pause", "score"]
const SPRINT_THRESHOLD := 0.92
const TAP_HOLD_TIME := 0.12
## 짧게 눌러도 한 틱 넘게 이어지고, 누르고 있으면 그대로 눌린 채인 버튼과 그 비트. 킬스트릭도 여기 든다:
## 공습은 누르고 있는 동안 자리를 보여 주고, 나머지는 누른 순간만 본다(player.gd). 장전은 폭탄을 놓고 해체하는
## 일이기도 해서 몇 초씩 누른다(bomb_rules.gd).
const HOLDS := {
	"jump": InputCmd.JUMP, "crouch": InputCmd.CROUCH, "grenade": InputCmd.GRENADE,
	"tactical": InputCmd.TACTICAL, "streak_1": InputCmd.STREAK_1,
	"streak_2": InputCmd.STREAK_2, "streak_3": InputCmd.STREAK_3, "reload": InputCmd.RELOAD,
}
## 누른 순간만 뜻이 있는 버튼.
const TAPS := {"melee": InputCmd.MELEE}
## 누른 채 끌어도 시선이 돌지 않는 것. 나머지 단추는 엄지가 DRAG_START만큼 움직이면 시선도 돌린다
## (뛰면서 도는 데 손가락이 하나 더 들지 않고, 단추가 덮은 자리가 죽지 않는다).
const NO_LOOK := ["", "stick", "pause", "score", "ping"]
## 끌면서 겨누는 것이라 조금만 움직여도 바로 도는 버튼.
const DRAG_LOOKS := ["look", "fire", "grenade", "tactical", "streak_1", "streak_2", "streak_3"]
const DRAG_START := 8.0
## 자동 발사가 적을 알아보고 쏘기까지의 틱 수(약 0.1초).
const AUTO_WAIT := 6

## 가상 스틱의 값. x: 좌우, y: 전후(전진이 -1).
var move := Vector2.ZERO
## 화면에 붙기 전(테스트)에 쓰는 화면 크기.
var layout_size := Vector2(1280.0, 720.0)
## 던지는 버튼에 든 것과 킬스트릭 칸 셋(game/match/field_kit.gd). set_kit이 바꾼다.
var gear := {"grenade": "frag", "tactical": "flash"}
var streak_kinds: Array = Killstreaks.DEFAULT
## 버튼 귀퉁이에 보이는 남은 수(수류탄, 섬광탄). HUD가 넣어 준다.
var badges := {}
## 킬스트릭 칸의 상태("streak_1" -> StreakPanel.state_of 결과). HUD가 넣어 준다.
var streaks := {}
## 죽음, 점수판, 결과 화면. 전투 버튼을 숨긴다. HUD가 매 프레임 넣어 준다.
var covered := false
## 쓰러져 있는 동안. 나를 쓰러뜨린 적의 자리를 알릴 수 있게 신호 단추는 남긴다.
var fallen := false
## 팀 신호 단추의 상태(player.gd가 넣는다). 없으면 단추도 없다.
var calls: CallInput
## 폭탄전에서 지금 할 수 있는 일("PLANT", "DEFUSE", 없으면 빈 글자). 그동안 재장전 단추가 그 일의 단추가 된다.
var job := ""
## 결과 화면이 떠 있는 동안: 그리지도 받지도 않는다.
var asleep := false:
	set(value):
		if value and not asleep:
			release_all()
		asleep = value
## 버튼 아래에 이름표를 붙인다(처음 하는 경기).
var labels := false
## 자리 바꾸기 화면의 견본. 입력을 받지 않는다.
var preview := false

var _places := {}
var _places_for := Vector3.ZERO
var _left_handed := false
var _hold_aim := false
var _hold_crouch := false
var _auto_fire := false
## 조준선이 적 위에 머문 틱 수.
var _on_target := 0
var _stick_index := -1
var _stick_origin := Vector2.ZERO
## 터치 번호 -> 역할("stick", "look", 또는 버튼 이름).
var _roles := {}
## 터치 번호 -> 누른 뒤 끌린 거리(NO_LOOK이 아닌 단추).
var _pulled := {}
var _held := {}
var _aim_on := false
var _crouch_on := false
var _tap_left := {}
var _weapon_steps := 0
## 원과 상자는 뒤에 깔린 한 층에 모아 그리고, 글자는 아이콘 다음에 몰아 그린다(드로우 콜을 줄인다).
var _shapes := ShapeBatch.new()
var _texts: Array = []
## 마지막으로 그린 모습. 달라졌을 때만 다시 그린다.
var _drawn := 0


func _init() -> void:
	_shapes.show_behind_parent = true
	add_child(_shapes)


func _ready() -> void:
	# 트리에 들어온 뒤에는 set_anchors_preset이 현재 크기(0)를 유지하도록 오프셋을 잡아,
	# 버튼 위치의 기준인 size가 (0, 0)이 되고 버튼이 모두 화면 밖에 그려졌다. 오프셋까지 함께 맞춘다.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_avoid_notch)
	_avoid_notch()


## 노치와 둥근 모서리를 피해 놓는다.
func _avoid_notch() -> void:
	var inset := UiScreen.insets(self)
	offset_left = inset.x
	offset_top = inset.y
	offset_right = -inset.z
	offset_bottom = -inset.w


func _input(event: InputEvent) -> void:
	if preview or asleep or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		handle_touch(touch.index, touch.position - global_position, touch.pressed)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		handle_drag(drag.index, drag.position - global_position, drag.relative)


func _process(delta: float) -> void:
	for key: String in _tap_left.keys():
		_tap_left[key] = float(_tap_left[key]) - delta
		if float(_tap_left[key]) <= 0.0:
			_tap_left.erase(key)
	var look_now := hash([size, asleep, covered, labels, badges, streaks, job, _held, _is_aiming(),
		_crouch_on, _stick_index, _stick_origin, move, _places_for, Settings.revision,
		fallen, calls != null and calls.enabled])
	if look_now != _drawn:
		_drawn = look_now
		queue_redraw()


## 지금 눌린 버튼을 InputCmd 비트로 돌려준다.
func buttons() -> int:
	var bits := 0
	if _held.has("fire"):
		bits |= InputCmd.FIRE
	if _is_aiming():
		bits |= InputCmd.AIM
	if _crouch_on:
		bits |= InputCmd.CROUCH
	for button: String in HOLDS:
		if _held.has(button) or _tap_left.has(button):
			bits |= int(HOLDS[button])
	for button: String in TAPS:
		if _tap_left.has(button):
			bits |= int(TAPS[button])
	if _is_sprinting():
		bits |= InputCmd.SPRINT
	return bits


## 자동 발사가 이번 틱에 발사 단추를 누를지. 켜 두지 않았으면 언제나 false다.
## targets는 지금 보이는 적들의 가슴 위치(Player.assist_targets), weapon은 weapon_controller.gd.
## 한 발씩 나가는 총은 한 틱 걸러 떼었다 눌러야 다음 발이 나간다.
func auto_shot(eye: Vector3, yaw: float, pitch: float, targets: Array, weapon: Object) -> bool:
	if not _auto_fire or bool(weapon.data.blade) or _held.has("grenade") or _held.has("tactical"):
		_on_target = 0
		return false
	var reach := AimAssist.AIM_REACH if _is_aiming() else AimAssist.HIP_REACH
	if not AimAssist.on_body(eye, yaw, pitch, targets, reach):
		_on_target = 0
		return false
	_on_target += 1
	return _on_target > AUTO_WAIT and (bool(weapon.data.automatic) or _on_target % 2 == 0)


## 무기 교체 버튼이 눌린 횟수를 돌려주고 0으로 되돌린다.
func take_weapon_steps() -> int:
	var steps := _weapon_steps
	_weapon_steps = 0
	return steps


## 모든 터치를 놓은 상태로 되돌린다(일시 정지, 사망).
func release_all() -> void:
	if _held.has("score"):
		Input.action_release("scoreboard")
	_roles.clear()
	_pulled.clear()
	_held.clear()
	_tap_left.clear()
	_aim_on = false
	_crouch_on = false
	_on_target = 0
	_stick_index = -1
	move = Vector2.ZERO


func handle_touch(index: int, at: Vector2, pressed: bool) -> void:
	if not pressed:
		var role: String = _roles.get(index, "")
		_roles.erase(index)
		_pulled.erase(index)
		_held.erase(role)
		if role == "score":
			Input.action_release("scoreboard")
		elif role == "ping":
			calls.release()
		if index == _stick_index:
			_stick_index = -1
			move = Vector2.ZERO
		return
	var button := _button_at(at)
	if button != "":
		_roles[index] = button
		_press(button)
	elif TouchLayout.is_stick_side(at, _area(), _left_handed) and _stick_index < 0:
		_roles[index] = "stick"
		_stick_index = index
		_stick_origin = at
		move = Vector2.ZERO
	else:
		_roles[index] = "look"


func handle_drag(index: int, at: Vector2, relative: Vector2) -> void:
	var role: String = _roles.get(index, "")
	if role == "stick":
		var ran := _is_sprinting()
		move = ((at - _stick_origin) / STICK_RADIUS).limit_length(1.0)
		if _is_sprinting() and not ran:
			_crouch_on = false
	elif role in DRAG_LOOKS or (role == "aim" and _hold_aim):
		look.emit(relative)
	elif role == "ping":
		calls.drag(relative)
	elif role not in NO_LOOK:
		var pulled: float = _pulled.get(index, 0.0) + relative.length()
		_pulled[index] = pulled
		if pulled > DRAG_START:
			look.emit(relative)


## 고른 장비와 킬스트릭. HUD가 넣어 준다.
func set_kit(lethal: String, tactical: String, picks: Array) -> void:
	gear = {"grenade": lethal, "tactical": tactical}
	streak_kinds = picks
	queue_redraw()


func _press(button: String) -> void:
	match button:
		"aim":
			_aim_on = not _aim_on and not _hold_aim
			_held[button] = true
		"weapon":
			_weapon_steps += 1
		"pause":
			pause_pressed.emit()
		"score":
			_held[button] = true
			Input.action_press("scoreboard")
		"ping":
			_held[button] = true
			calls.press()
		"melee":
			_tap_left[button] = TAP_HOLD_TIME
		"jump", "grenade", "tactical", "reload", "streak_1", "streak_2", "streak_3":
			# 짧게 눌러도 한 틱 이상 입력으로 잡히게 잠시 유지한다. 장전은 누르고 있으면 폭탄을 놓는다.
			_tap_left[button] = TAP_HOLD_TIME
			_held[button] = true
			if button == "jump":
				_crouch_on = false
		"crouch":
			_press_crouch()
		_:
			_held[button] = true


## 앉기: 달리는 중이면 미끄러지기만 하고, 아니면 앉은 채로 두거나 일으켜 세운다.
func _press_crouch() -> void:
	if _hold_crouch or _is_sprinting():
		_tap_left["crouch"] = TAP_HOLD_TIME
		_held["crouch"] = true
		return
	_crouch_on = not _crouch_on


## 스틱을 끝까지 앞으로 밀었는지.
func _is_sprinting() -> bool:
	return move.y < -SPRINT_THRESHOLD


func _area() -> Vector2:
	return size if is_inside_tree() and size.x > 0.0 else layout_size


## 지금 배치(이름 -> [중심, 반지름]). 자리 바꾸기 화면과 배치 검사가 쓴다.
func places() -> Dictionary:
	return _layout()


func _is_aiming() -> bool:
	return _held.has("aim") if _hold_aim else _aim_on


## 버튼 배치. 이름 -> [중심, 반지름]. 화면 크기나 설정이 바뀌었을 때만 다시 계산한다.
func _layout() -> Dictionary:
	var area := _area()
	var wanted := Vector3(area.x, area.y, float(Settings.revision))
	if _places.is_empty() or wanted != _places_for:
		_places_for = wanted
		_places = TouchLayout.current(area)
		_left_handed = Options.on("touch_left")
		_hold_aim = str(Options.value("touch_aim")) == "hold"
		_hold_crouch = str(Options.value("touch_crouch")) == "hold"
		_auto_fire = Options.on("touch_autofire")
		self_modulate.a = Settings.touch_opacity()
		_shapes.self_modulate = self_modulate
	return _places


## 손가락이 닿은 단추. 누르는 범위는 보이는 것보다 조금 넓어서, 둘에 걸치면 가까운 쪽을 고른다.
func _button_at(at: Vector2) -> String:
	var layout := _layout()
	var best := ""
	var closest := 1.15
	for button: String in layout:
		if _is_away(button):
			continue
		var spec: Array = layout[button]
		var center: Vector2 = spec[0]
		var reach := at.distance_to(center) / float(spec[1])
		if reach <= closest:
			closest = reach
			best = button
	return best


## 지금은 그리지도 받지도 않는 단추인지. 자리 바꾸기 화면에서는 모두 보인다.
func _is_away(button: String) -> bool:
	if button == "ping" and not preview:
		return calls == null or not calls.enabled or covered and not fallen
	return covered and not button in ALWAYS


func _draw() -> void:
	_shapes.begin()
	_texts.clear()
	if not asleep:
		_draw_all()
	_shapes.flush()
	for text: Array in _texts:
		draw_string(UiStyle.FONT_BOLD, text[0], text[1], HORIZONTAL_ALIGNMENT_LEFT, -1, text[2], text[3])


func _draw_all() -> void:
	var layout := _layout()
	for button: String in layout:
		if _is_away(button):
			continue
		var spec: Array = layout[button]
		var active := _held.has(button)
		if button == "aim":
			active = _is_aiming()
		elif button == "crouch":
			active = active or _crouch_on
		_draw_button(button, spec[0], spec[1], active)
	if covered:
		return
	if _stick_index >= 0:
		_draw_stick(_stick_origin, move, 1.0)
	else:
		# 처음 하는 사람도 왼쪽 아래를 밀면 움직인다는 것을 알 수 있게, 기본 자리에 흐린 스틱을 그린다.
		var home := TouchLayout.stick_home(_area(), _left_handed)
		_draw_stick(home, Vector2.ZERO, 0.4)
		if labels:
			_draw_name("MOVE", home, TouchLayout.shrink_for(_area()) * STICK_RADIUS)


func _draw_button(button: String, center: Vector2, radius: float, active: bool) -> void:
	var working := button == "reload" and not job.is_empty()
	var fill := Color(UiStyle.ACCENT, 0.88) if active else Color(0.02, 0.025, 0.03, 0.5)
	var ring := UiStyle.ACCENT if active or working else Color(1.0, 1.0, 1.0, 0.6)
	var ink := UiStyle.ACCENT_DARK if active else Color(1.0, 1.0, 1.0, 0.94)
	if working and not active:
		ink = UiStyle.ACCENT
	if button.begins_with("streak_"):
		var index := int(button.trim_prefix("streak_")) - 1
		var idle := [streak_kinds[index], 0.0, false, 0.0, 0.0]
		var tile := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		StreakPanel.draw_tile(self, tile, streaks.get(button, idle), "", _shapes)
		return
	if button == "pause" or button == "score":
		var rect := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		_shapes.box(rect, fill, ring, 2.0, 6.0)
	else:
		_shapes.disc(center, radius, fill)
		_shapes.ring(center, radius, 2.0, ring)
	if button == "fire":
		_shapes.ring(center, radius - 9.0, 1.5, Color(ring, ring.a * 0.5))
		_draw_bullet(center, radius * 0.5, ink)
	elif gear.has(button):
		GearIcon.draw(self, gear[button], center, radius * 0.78, ink)
	else:
		_draw_icon("bomb" if working else str(ICONS[button]), center, int(radius * 0.78), ink)
	if badges.has(button):
		var count := int(badges[button])
		var at := center + Vector2(radius * 0.72, -radius * 0.72)
		_shapes.disc(at, 12.0, UiStyle.ACCENT if count > 0 else Color(0.3, 0.32, 0.35))
		var ink_color := UiStyle.ACCENT_DARK if count > 0 else UiStyle.TEXT_DIM
		_draw_text(str(count), at + Vector2(0.0, 5.5), 15, ink_color)
	var titled: String = gear.get(button, button)
	if working:
		_draw_name(job, center, radius)
	elif labels and NAMES.has(titled):
		_draw_name(NAMES[titled], center, radius)


## 버튼 아래쪽에 걸치는 이름표(처음 하는 경기에서만).
func _draw_name(text: String, center: Vector2, radius: float) -> void:
	var wide := UiStyle.FONT_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_XS).x
	var at := center + Vector2(0.0, radius * 0.86)
	_shapes.box(Rect2(at + Vector2(-wide * 0.5 - 5.0, -9.0), Vector2(wide + 10.0, 18.0)),
		Color(0.02, 0.025, 0.03, 0.85))
	_draw_text(text, at + Vector2(0.0, 5.0), UiStyle.SIZE_XS, Color.WHITE)


## at을 가운데로 하는 글자 한 줄(at.y는 밑줄 높이).
func _draw_text(text: String, at: Vector2, font_size: int, color: Color) -> void:
	var font := UiStyle.FONT_BOLD
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_texts.append([at - Vector2(wide * 0.5, 0.0), text, font_size, color])


func _draw_icon(icon_name: String, center: Vector2, font_size: int, color: Color) -> void:
	var font := UiStyle.FONT_ICONS
	var glyph := UiStyle.glyph(icon_name)
	var glyph_size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent := font.get_ascent(font_size)
	var baseline := center + Vector2(-glyph_size.x * 0.5, ascent - glyph_size.y * 0.5)
	draw_string(font, baseline, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 발사 버튼의 총알 그림: 탄두(둥근 끝)와 탄피.
func _draw_bullet(center: Vector2, height: float, color: Color) -> void:
	var half := height * 0.2
	var shoulder := center.y - height * 0.15
	var points := PackedVector2Array()
	for step in 9:
		var angle := PI + PI * step / 8.0
		points.append(Vector2(center.x + cos(angle) * half, shoulder + sin(angle) * height * 0.42))
	points.append(Vector2(center.x + half, center.y + height * 0.55))
	points.append(Vector2(center.x - half, center.y + height * 0.55))
	draw_colored_polygon(points, color)
	var rim := Rect2(center.x - half * 1.25, center.y + height * 0.55, half * 2.5, height * 0.12)
	draw_rect(rim, color)
	draw_line(Vector2(center.x - half, shoulder + 2.0), Vector2(center.x + half, shoulder + 2.0),
		Color(0, 0, 0, 0.35), 2.0)


func _draw_stick(origin: Vector2, offset: Vector2, strength: float) -> void:
	_shapes.disc(origin, STICK_RADIUS, Color(0.0, 0.0, 0.0, 0.22 * strength))
	_shapes.ring(origin, STICK_RADIUS, 2.0, Color(1.0, 1.0, 1.0, 0.45 * strength))
	var sprinting := offset.y < -SPRINT_THRESHOLD
	var knob := origin + offset * STICK_RADIUS
	var knob_color := Color(UiStyle.ACCENT, 0.9) if sprinting else Color(1, 1, 1, 0.38 * strength)
	_shapes.disc(knob, 32.0, knob_color)
	if sprinting:
		_draw_icon("person-running", knob, 26, UiStyle.ACCENT_DARK)
