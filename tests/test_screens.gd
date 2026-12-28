extends RefCounted
## 화면 부품의 순수 규칙: 거점 표시의 고리, 피격 방향의 고리, 투표 카드의 말, 접속 경고, 점수판의 핑,
## 탭마다 되돌리기, 세로와 가로의 단추 자리, 터치 조준 보조와 감도.

const MarkerRing := preload("res://game/ui/hud/marker_ring.gd")
const DangerRing := preload("res://game/ui/hud/danger_ring.gd")
const VotePanel := preload("res://game/ui/hud/vote_panel.gd")
const LinkWarning := preload("res://game/ui/hud/link_warning.gd")
const Scoreboard := preload("res://game/ui/hud/scoreboard.gd")
const TouchLayout := preload("res://game/ui/touch_layout.gd")
const SettingsReset := preload("res://game/ui/menu/settings_reset.gd")
const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const AimAssist := preload("res://game/player/aim_assist.gd")
const PLAIN := [Vector2(1040, 480), Vector2(520, 1125)]
const ALL := [
	Vector2(1040, 480), Vector2(520, 1125), Vector2(640, 360), Vector2(780, 360), Vector2(1280, 591),
	Vector2(390, 844), Vector2(480, 1039),
]


func test_objective_markers_keep_away_from_the_crosshair() -> String:
	for area: Vector2 in ALL:
		for size: float in [0.8, 1.0, 1.3]:
			for left_handed: bool in [false, true]:
				var radii := MarkerRing.around(TouchLayout.compute(area, size, left_handed), area)
				for radius in radii:
					if radius < MarkerRing.LEAST - 0.01:
						return "%s at button size %.1f: %d px from the crosshair" % [area, size, radius]
	return ""


func test_objective_markers_keep_off_the_buttons() -> String:
	# 처음 설정의 휴대폰에서는 어느 쪽을 가리켜도 단추 밑에 깔리지 않는다.
	for area: Vector2 in PLAIN:
		for left_handed: bool in [false, true]:
			var buttons := TouchLayout.compute(area, 1.0, left_handed)
			var radii := MarkerRing.around(buttons, area)
			for index in radii.size():
				var way := Vector2.RIGHT.rotated(TAU * index / radii.size())
				if MarkerRing.is_blocked(buttons, area * 0.5 + way * radii[index]):
					return "%s: the marker at %d degrees is under a button" % [
						area, roundi(rad_to_deg(way.angle()))]
	return ""


func test_marker_ring_reads_between_its_rays() -> String:
	var radii := PackedFloat32Array([100.0, 200.0, 100.0, 200.0])
	for pair: Array in [[0.0, 100.0], [45.0, 150.0], [90.0, 200.0], [-45.0, 150.0]]:
		var found := MarkerRing.radius_at(radii, Vector2.RIGHT.rotated(deg_to_rad(pair[0])))
		if absf(found - pair[1]) > 0.1:
			return "at %d degrees the ring is %.1f, not %.1f" % [pair[0], found, pair[1]]
	return ""


func test_the_damage_arc_ends_below_the_score() -> String:
	# [화면 높이의 절반, 점수판의 아래 끝]: 데스크톱, 휴대폰 가로, 휴대폰 세로, UI 크기 200 %.
	for pair: Array in [[360.0, 90.0], [240.0, 124.0], [562.0, 130.0], [180.0, 124.0]]:
		var radii := DangerRing.radii(pair[0], pair[1])
		if pair[0] - radii.x - DangerRing.ARC_REACH < pair[1]:
			return "half %d: the arc of %d px goes under the score" % [pair[0], radii.x]
		if radii.x < 40.0 or radii.y < 40.0:
			return "half %d: the arc is on the crosshair (%s)" % [pair[0], radii]
	if DangerRing.radii(360.0, 90.0).x != DangerRing.DAMAGE_RADIUS:
		return "a desktop has room for the whole ring"
	return ""


func test_a_vote_card_says_whose_choice_it_is() -> String:
	if VotePanel.mark_of(1, 1, 0, true) != "YOUR VOTE":
		return "my vote says '%s'" % VotePanel.mark_of(1, 1, 0, true)
	if not VotePanel.mark_of(2, 1, 0, true).is_empty():
		return "a card nobody chose says '%s'" % VotePanel.mark_of(2, 1, 0, true)
	if VotePanel.mark_of(1, 1, 1, false).contains("VOTE"):
		return "there is no vote when playing alone"
	return ""


func test_the_link_warning_grades_and_lingers() -> String:
	for pair: Array in [[0.03, 20, ""], [0.1, 150, ""], [0.03, 240, "slow"], [0.3, 20, "late"],
			[1.2, 20, "lost"]]:
		if LinkWarning.judge(pair[0], pair[1]) != pair[2]:
			return "%.2f s late with a ping of %d is '%s'" % [
				pair[0], pair[1], LinkWarning.judge(pair[0], pair[1])]
	var plate := LinkWarning.new()
	plate.follow(0.02, 30, 0.016)
	var calm := plate.visible
	plate.follow(0.3, 30, 0.016)
	plate.follow(0.02, 30, 0.5)
	var held := plate.state
	plate.follow(0.02, 30, LinkWarning.HOLD)
	var after := plate.visible
	plate.free()
	if calm or after:
		return "the warning shows on a good connection"
	return "" if held == "late" else "the warning blinks away at once"


func test_ping_column_is_only_there_for_people() -> String:
	var board := Scoreboard.new()
	var bot := [0, "Bot", 1, 1, false, true, 100, 0, 0, -1]
	board.set_lines([bot, [1, "Me", 1, 1, true, false, 100, 0, 0, -1]], 0)
	var alone := _texts(board)
	board.set_lines([bot, [1, "Me", 1, 1, true, false, 100, 0, 0, 43]], 0)
	var online := _texts(board)
	board.free()
	if alone.has("PING"):
		return "a solo match has a PING column"
	if not online.has("PING") or not online.has("43"):
		return "the board does not show my ping: %s" % [online]
	return "" if not online.has("-1") else "the bot shows a ping"


func test_every_setting_has_a_tab_that_resets_it() -> String:
	var covered := SettingsReset.names_in("")
	for key: String in Options.ALL.keys() + Settings.TUNED:
		if not key in covered:
			return "no RESET reaches %s" % key
	return ""


func test_resetting_one_tab_leaves_the_others() -> String:
	Options.store("touch_size", 1.3)
	Options.store("crosshair_size", 2.0)
	SettingsReset.reset("touch")
	var size := float(Options.value("touch_size"))
	var crosshair := float(Options.value("crosshair_size"))
	SettingsReset.reset("hud")
	if size != 1.0:
		return "the touch tab kept its button size of %.1f" % size
	return "" if crosshair == 2.0 else "resetting the touch tab changed the crosshair"


func test_buttons_are_moved_apart_for_upright_and_sideways() -> String:
	var wide := Vector2(1040, 480)
	var tall := Vector2(520, 1125)
	TouchLayout.reset()
	var before := TouchLayout.current(wide)
	TouchLayout.store({"grenade": Vector2(300.0, 420.0)}, true)
	var moved: Vector2 = TouchLayout.current(tall)["grenade"][0]
	var sideways := TouchLayout.current(wide)
	TouchLayout.reset()
	if moved.distance_to(tall - Vector2(300.0, 420.0)) > 1.0:
		return "upright, the moved button is at %s" % moved
	return "" if sideways == before else "moving a button upright moved it sideways too"


func test_touch_assist_can_be_turned_down_and_off() -> String:
	# 처음 값의 보조 범위(CONE) 안이면서 가운데(INNER)는 아닌 곳.
	var off := (AimAssist.CONE + AimAssist.INNER) * 0.5
	var target := [Vector3(tan(off) * 10.0, 1.6, -10.0)]
	var eye := Vector3(0.0, 1.6, 0.0)
	var slow: Array = []
	var pull: Array = []
	for level: String in ["off", "low", "normal"]:
		var found := AimAssist.evaluate(eye, 0.0, 0.0, target, AimAssist.STRENGTH[level])
		slow.append(1.0 - float(found[0]))
		pull.append(absf(found[1]))
	if slow[0] != 0.0 or pull[0] != 0.0:
		return "off still helps: %s %s" % [slow, pull]
	if not (slow[1] > 0.0 and slow[2] > slow[1] and pull[1] > 0.0 and pull[2] > pull[1]):
		return "the levels do not grow: %s %s" % [slow, pull]
	return ""


func test_touch_look_speed_follows_the_mouse_until_it_is_set() -> String:
	Settings.write(Settings.SENSITIVITY, 1.7)
	var followed := float(Options.value("touch_speed"))
	Options.store("touch_speed", 0.6)
	var own := float(Options.value("touch_speed"))
	SettingsReset.reset("touch")
	SettingsReset.reset("controls")
	if not is_equal_approx(followed, 1.7):
		return "someone who had set 1.7 now looks at %.2f" % followed
	return "" if is_equal_approx(own, 0.6) else "setting 0.6 gives %.2f" % own


static func _texts(node: Node) -> Array:
	return node.find_children("*", "Label", true, false).map(
		func(label: Label) -> String: return label.text)
