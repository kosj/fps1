extends RefCounted
## 화면 쪽의 순수 규칙: 터치 단추 배치, 첫 판 안내, 알림, 목표 표시, 무작위 커스텀 규칙, 입력 장치 전환.
## 실제 화면의 겹침과 넘침은 tests/ui/ui_check.tscn이 본다.

const TouchLayout := preload("res://game/ui/touch_layout.gd")
const Hints := preload("res://game/ui/hud/hint_rules.gd")
const MatchEvents := preload("res://game/ui/hud/match_events.gd")
const NoticeStack := preload("res://game/ui/hud/notice_stack.gd")
const WorldLabels := preload("res://game/ui/hud/world_labels.gd")
const LoadoutView := preload("res://game/ui/menu/loadout_view.gd")
const Armory := preload("res://game/weapons/armory.gd")
const ObjectiveMarkers := preload("res://game/ui/hud/objective_markers.gd")
const StreakPanel := preload("res://game/ui/hud/streak_panel.gd")
const CustomRandom := preload("res://game/ui/menu/custom_random.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CareerPages := preload("res://game/ui/menu/career_pages.gd")
const CareerData := preload("res://game/ui/menu/career_data.gd")
const Progression := preload("res://game/core/progression.gd")
const InputReader := preload("res://game/player/input_reader.gd")
const Wordmark := preload("res://game/ui/wordmark.gd")
const Options := preload("res://game/core/options.gd")
## 휴대폰 캔버스 크기: 가로(보통, SE, 큰 것, UI 100 %와 200 %)와 세로.
const AREAS := [Vector2(1039, 480), Vector2(854, 480), Vector2(1041, 480), Vector2(1558, 720),
	Vector2(780, 360), Vector2(520, 1125), Vector2(480, 1039)]


func test_touch_buttons_never_overlap() -> String:
	for area: Vector2 in AREAS:
		for size: float in [0.8, 1.0, 1.3]:
			for left: bool in [false, true]:
				var layout := TouchLayout.compute(area, size, left)
				for button: String in layout:
					var center: Vector2 = layout[button][0]
					var other := TouchLayout.overlapping(layout, button, center)
					if not other.is_empty():
						return "%s covers %s at %s, size %.1f" % [button, other, area, size]
					var radius := float(layout[button][1])
					var room := Rect2(Vector2.ZERO, area).grow(1.0)
					if not room.encloses(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)):
						return "%s leaves the screen at %s, size %.1f" % [button, area, size]
	return ""


func test_moved_touch_button_survives_mirroring() -> String:
	var area := Vector2(1039, 480)
	var center := Vector2(700, 200)
	var reach := TouchLayout.reach_of(center, area, false)
	var layout := TouchLayout.compute(area, 1.0, false, {"reload": reach})
	if (layout["reload"][0] as Vector2).distance_to(center) > 1.0:
		return "a moved button came back at %s" % layout["reload"][0]
	var mirrored := TouchLayout.compute(area, 1.0, true, {"reload": reach})
	if absf((mirrored["reload"][0] as Vector2).x - (area.x - center.x)) > 1.0:
		return "left-handed layout put it at %s" % mirrored["reload"][0]
	return ""


func test_free_span_stops_at_buttons() -> String:
	var places := {"fire": [Vector2(800, 400), 50.0], "jump": [Vector2(100, 400), 40.0],
		"aim": [Vector2(600, 100), 50.0]}
	var span := TouchLayout.free_span(places, 380.0, 420.0, 400.0, Vector2(10, 990))
	if absf(span.x - 144.0) > 1.0 or absf(span.y - 746.0) > 1.0:
		return "span was %s" % span
	return ""


func test_hints_come_in_order_and_once() -> String:
	var state := {"moved": 0.0, "fired": false, "seconds": 3.0, "ammo": 1.0, "streak": -1}
	if Hints.pick(state, {}) != "move":
		return "first hint was '%s'" % Hints.pick(state, {})
	if Hints.pick(state, {"move": true}) != "shoot":
		return "second hint was '%s'" % Hints.pick(state, {"move": true})
	state.merge({"moved": 50.0, "fired": true, "ammo": 0.2}, true)
	if Hints.pick(state, {}) != "reload":
		return "an empty magazine gave '%s'" % Hints.pick(state, {})
	if Hints.is_done("reload", state, 0.5) or not Hints.is_done("reload", state, 20.0):
		return "a hint must stay long enough to read and then leave"
	state["dead"] = true
	if Hints.is_needed("move", state):
		return "no movement hint while dead"
	return ""


func test_every_mode_and_device_has_a_hint_text() -> String:
	for mode: String in CustomRules.field("mode")[4]:
		if not Hints.OBJECTIVES.has(mode):
			return "no objective text for %s" % mode
	for row: Array in Hints.ORDER:
		for device: String in ["keys", "pad", "touch"]:
			if str(Hints.text(row[0], device)[1]).is_empty():
				return "no text for %s on %s" % [row[0], device]
	return ""


func test_match_events_tell_what_changed() -> String:
	var events := MatchEvents.new()
	events.read(70.0, true, [[-1], [0], [1]], 0)
	var lines := events.read(59.0, true, [[0], [1], [1]], 0)
	if lines != PackedStringArray(["One minute left", "A captured", "Enemy took B"]):
		return "lines were %s" % lines
	if not events.read(58.0, true, [[0], [1], [1]], 0).is_empty():
		return "nothing changed, nothing to say"
	if not events.read(300.0, true, [[-1], [-1], [-1]], 0).is_empty():
		return "a new match is not a lost zone"
	return ""


func test_notices_wait_their_turn_and_do_not_repeat() -> String:
	var stack := NoticeStack.new()
	stack.push("Uav ready")
	stack.push("Uav ready")
	stack.push("One minute left")
	var first := stack.current()
	for step in 40:
		stack._process(0.1)
		if stack.current() != first:
			break
	var second := stack.current()
	stack.free()
	if first != "UAV READY" or second != "ONE MINUTE LEFT":
		return "showed '%s' then '%s'" % [first, second]
	return ""


func test_objective_markers_leave_the_sights_clear() -> String:
	if ObjectiveMarkers.strength(0.0, 1.0) > 0.0 or ObjectiveMarkers.strength(30.0, 1.0) > 0.15:
		return "while aiming, nothing may cover the sight"
	if ObjectiveMarkers.strength(0.0, 0.0) > 0.2 or ObjectiveMarkers.strength(200.0, 1.0) < 0.85:
		return "a marker should be faint on the crosshair and clear away from it"
	return ""


func test_objective_markers_stay_on_screen() -> String:
	var area := Vector2(1280, 720)
	var oval := Vector2(0.8, 0.7)
	if ObjectiveMarkers.pin(Vector2(700, 300), false, area, oval) != [Vector2(700, 300), false]:
		return "a visible marker must not move"
	for seen: Vector2 in [Vector2(5000, 300), Vector2(-900, -900), Vector2(640, 360)]:
		for behind: bool in [false, true]:
			var spot := ObjectiveMarkers.pin(seen, behind, area, oval)
			if not Rect2(Vector2.ZERO, area).has_point(spot[0]):
				return "%s (behind %s) went to %s" % [seen, behind, spot[0]]
	return ""


## 카메라 바로 옆(깊이 0)의 점에는 화면 좌표가 없어, 구하려 하면 엔진이 오류를 낸다.
func test_a_marker_exactly_beside_the_camera_has_a_place() -> String:
	var eye := Transform3D(Basis(Vector3.UP, 0.7), Vector3(4.0, 1.6, -2.0))
	for depth: float in [-0.04, -0.02, 0.0, 0.02, 0.04]:
		var beside := eye * Vector3(20.0, 1.0, -depth)
		var moved := eye.affine_inverse() * ObjectiveMarkers.off_plane(eye, 0.05, beside)
		if -moved.z <= 0.05 or -moved.z > 0.2 or not is_equal_approx(moved.x, 20.0):
			return "a point %.2f m ahead went to %s" % [depth, moved]
	for depth: float in [-3.0, 3.0]:
		var clear := eye * Vector3(20.0, 1.0, -depth)
		if ObjectiveMarkers.off_plane(eye, 0.05, clear) != clear:
			return "a point %.0f m ahead must stay where it is" % depth
	return ""


func test_objective_markers_do_not_cover_each_other() -> String:
	var area := Vector2(1280, 720)
	var taken: Array = []
	for at: Vector2 in [Vector2(1100, 330), Vector2(1104, 340), Vector2(1100, 350)]:
		var placed := ObjectiveMarkers.clear_of(at, taken, area)
		for other: Vector2 in taken:
			if absf(placed.y - other.y) < 40.0:
				return "%s is too close to %s" % [placed, other]
		taken.append(placed)
	return ""


func test_allies_show_a_name_in_sight_and_an_arrow_behind_a_wall() -> String:
	if WorldLabels.look(true, false, 20.0) != "name":
		return "a visible ally must show the name"
	if WorldLabels.look(false, false, 20.0) != "arrow":
		return "an ally behind a wall must only show an arrow"
	if WorldLabels.look(true, false, WorldLabels.NAME_RANGE + 1.0) != "arrow":
		return "a far ally must only show an arrow"
	return "" if WorldLabels.look(false, true, 90.0) == "name" else "the killer is always named"


func test_every_attachment_slot_has_a_picture() -> String:
	for reward: Array in Progression.REWARDS:
		if reward[1] == "part" and int(reward[2][0]) >= CareerPages.PART_ICONS.size():
			return "%s has no picture on the career page" % CareerData.reward_name(reward)
	return ""


func test_loadout_lists_guns_in_the_order_they_unlock() -> String:
	var ids := LoadoutView.in_unlock_order()
	if ids.size() != Armory.PRIMARIES.size():
		return "%d guns in the list, %d exist" % [ids.size(), Armory.PRIMARIES.size()]
	for index in range(1, ids.size()):
		if Progression.unlock_level(ids[index]) < Progression.unlock_level(ids[index - 1]):
			return "%s comes too late" % Armory.title(ids[index])
	return ""


func test_kills_to_the_next_streak() -> String:
	for row: Array in [[0, 3, 3], [2, 3, 1], [4, 5, 1], [4, 3, 5]]:
		var left := StreakPanel.kills_left(row[0], row[1])
		if left != row[2]:
			return "%d kills, cost %d: %d to go, expected %d" % [row[0], row[1], left, row[2]]
	return ""


func test_random_rules_are_playable_and_shareable() -> String:
	var rng := RandomNumberGenerator.new()
	for number in 200:
		rng.seed = number
		var rules := CustomRandom.roll(rng)
		if rules.changes().size() < 2:
			return "seed %d is nearly standard" % number
		if int(rules.value("enemies")) < 1:
			return "seed %d has nobody to fight" % number
		var back = CustomCode.decode(CustomCode.encode(rules))
		if back == null or back.changes() != rules.changes():
			return "seed %d does not survive its share code" % number
	return ""


func test_next_unlock_moves_on() -> String:
	var first := CareerData.next_unlock(0)
	var later := CareerData.next_unlock(Progression.level_start(10))
	if first.is_empty() or later.is_empty() or first == later:
		return "next unlock was %s, then %s" % [first, later]
	return ""


func test_touch_controls_follow_the_last_device() -> String:
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_W
	var pad := InputEventJoypadButton.new()
	pad.pressed = true
	var nudge := InputEventMouseMotion.new()
	nudge.relative = Vector2(0.5, 0.0)
	var rows := [
		[tap, false, "auto", false, 1], [tap, false, "off", false, 0], [key, true, "auto", false, -1],
		[key, true, "on", false, 0], [key, true, "auto", true, 0], [pad, true, "auto", true, -1],
		[nudge, true, "auto", false, 0],
	]
	for row: Array in rows:
		var change := InputReader.touch_change(row[0], row[1], row[2], row[3])
		if change != row[4]:
			return "%s with touch %s, %s, phone %s gave %d" % [
				(row[0] as InputEvent).get_class(), row[1], row[2], row[3], change]
	return ""


func test_wordmark_is_the_project_name() -> String:
	var shown := Wordmark.game_title()
	if shown != str(ProjectSettings.get_setting("application/config/name")).to_upper():
		return "the logo says %s" % shown
	var beam := Wordmark.beam_points(100.0)
	for point in beam:
		if not Rect2(-0.1, -0.1, 45.2, 100.2).has_point(point):
			return "the beam leaves its box at %s" % point
	return "" if Geometry2D.triangulate_polygon(beam).size() > 0 else "the beam cannot be filled"


func test_calm_options_change_what_is_drawn() -> String:
	var shake := Options.on("camera_shake")
	var calm := Options.on("calm_flashes")
	Options.store("camera_shake", false)
	Options.store("calm_flashes", true)
	var still := Options.shake_scale()
	var dark := Options.flash_color().get_luminance()
	Options.store("camera_shake", shake)
	Options.store("calm_flashes", calm)
	if still != 0.0 or dark > 0.3:
		return "shake %.1f, flash brightness %.2f" % [still, dark]
	return ""
