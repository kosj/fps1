extends RefCounted
## 사망 정보와 데스캠: 서버가 만드는 사정, 카드 글, 점수판 미루기, 카메라 계산.

const Authority := preload("res://game/net/authority.gd")
const MatchView := preload("res://game/net/match_view.gd")
const DeathCard := preload("res://game/ui/hud/death_card.gd")
const DeathCam := preload("res://game/player/death_cam.gd")
const Armory := preload("res://game/weapons/armory.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakeWeapon:
	extends RefCounted
	var id := 0
	var resets := 0
	var spread_seed := 0

	func weapon_id() -> int:
		return id

	func reset() -> void:
		resets += 1


class FakeBody:
	extends RefCounted
	var global_position := Vector3.ZERO
	var health := 100.0
	var max_health := 100.0
	var frags_per_life := 2
	var flashes_per_life := 1
	var alive := true
	var move_state := 0
	var crouching := false
	var grenades := 0
	var flashes := 0
	var melee_cooldown := 0.0
	var weapon := FakeWeapon.new()

	func set_primary(_id: int) -> void:
		pass


## 진짜 HUD 대신 마지막으로 받은 사망 카드와 점수판 표시만 기억한다.
## 뒤쪽 인자는 기본값을 둬서 HUD에 인자가 늘어도 그대로 돈다.
class FakeHud:
	extends Node
	var death: Array = []
	var board := false

	func set_match_score(
		_mine: int, _theirs: int, _time: int, _limit: int, _mode: String, _extra = null
	) -> void:
		pass

	func set_result(_outcome: String, _mine: int, _theirs: int, _podium: Array = []) -> void:
		pass

	func set_rule(_rule: String, _on: bool) -> void:
		pass

	func set_death(
		dead: bool, killer: String, info: Array = [], color := Color.WHITE, _badge := 0
	) -> void:
		death = [dead, killer, info, color]

	func set_scoreboard(shown: bool, _lines: Array, _own_team: int, _objective := "") -> void:
		board = shown


static func _peers() -> Dictionary[int, Participant]:
	var me := FakeBody.new()
	var them := FakeBody.new()
	them.global_position = Vector3(3.0, 0.0, 4.0)
	them.health = 63.2
	them.weapon.id = 3
	return People.crowd({
		1: {"team": 0, "player": me, "primary": 0, "history": []},
		1001: {"team": 1, "player": them, "primary": 3, "history": []},
	})


func test_death_info_names_the_killer_weapon_health_and_distance() -> String:
	var info := Authority.death_info(_peers(), 1001, 1, "", true)
	if info != [1001, "gun", 3, 64, 5, true, 1]:
		return "unexpected info %s" % [info]
	var frag := Authority.death_info(_peers(), 1001, 1, "frag", false)
	if frag[1] != "frag" or frag[5] != false:
		return "a frag kill should keep its cause: %s" % [frag]
	return ""


func test_suicides_and_unknown_shooters_have_no_death_info() -> String:
	if not Authority.death_info(_peers(), 1, 1, "frag", false).is_empty():
		return "a suicide should have no killer to show"
	if not Authority.death_info(_peers(), 77, 1, "", false).is_empty():
		return "a shooter who already left should have no info"
	return ""


func test_falling_out_of_the_map_counts_but_jumping_does_not() -> String:
	if Authority.fell_out(Vector3(0.0, -0.4, 0.0)) or Authority.fell_out(Vector3(5.0, 3.2, 0.0)):
		return "a player on the map should stay alive"
	return "" if Authority.fell_out(Vector3(40.0, -3.5, 0.0)) else "falling below the map should kill"


func test_respawn_clears_the_death_info() -> String:
	var entry: Participant = _peers()[1]
	entry.death = [1001, "gun", 3, 64, 5, true, 1]
	Authority.reset_for_spawn(entry, 2.0)
	return "" if entry.death.is_empty() else "respawning kept the old death info"


func test_card_text_for_each_cause() -> String:
	var rifle := [1001, "gun", 0, 64, 23, false, 1]
	if DeathCard.cause_title(rifle) != Armory.title(0).to_upper():
		return "a gun kill should show the weapon name, got %s" % DeathCard.cause_title(rifle)
	if DeathCard.cause_glyph(rifle) != "":
		return "a gun kill should use the weapon picture, not a glyph"
	var expected := {"frag": ["FRAG", "bomb"], "airstrike": ["AIRSTRIKE", "jet-fighter-up"],
		"melee": ["MELEE", "hand-fist"]}
	for cause: String in expected:
		var info := [1001, cause, 0, 64, 2, false, 1]
		var got := [DeathCard.cause_title(info), DeathCard.cause_glyph(info)]
		if got != expected[cause]:
			return "%s showed %s" % [cause, got]
		if not UiStyle.ICONS.has(got[1]):
			return "%s uses a missing icon %s" % [cause, got[1]]
	if DeathCard.cause_title([1001, "gun", 99, 64, 2, false, 1]) != "GUN":
		return "an unknown weapon number should not crash the card"
	return ""


func test_card_health_and_distance_text() -> String:
	if DeathCard.health_text([1001, "gun", 0, 64, 23, false, 1]) != "64 HP":
		return "health text was %s" % DeathCard.health_text([1001, "gun", 0, 64, 23, false, 1])
	if DeathCard.health_text([1001, "frag", 0, 0, 23, false, 1]) != "KILLER DOWN":
		return "a killer who is already dead should read KILLER DOWN"
	if DeathCard.distance_text([1001, "gun", 0, 64, 23, false, 1]) != "23 M":
		return "distance text was %s" % DeathCard.distance_text([1001, "gun", 0, 64, 23, false, 1])
	if DeathCard.health_text([]) != "" or DeathCard.distance_text([1001]) != "":
		return "missing facts should give empty text"
	return ""


func test_the_card_gets_the_killer_in_team_colour() -> String:
	var view := MatchView.new()
	var hud := FakeHud.new()
	view.own_team = 0
	view.names[1001] = "Viper"
	view.death_info = [1001, "melee", 0, 80, 1, false, 1]
	view.show_match(hud, [0, 10, 12, 200.0, false, 3, 2, false])
	if hud.death != [true, "Viper", view.death_info, UiStyle.ENEMY]:
		hud.free()
		return "dead card got %s" % [hud.death]
	view.death_info = []
	view.show_match(hud, [0, 10, 12, 199.0, false, 3, 2, true])
	var hidden: bool = hud.death[0] == false
	hud.free()
	return "" if hidden else "the card should hide after respawning"


func test_the_scoreboard_stays_down_while_the_death_cam_shows_the_killer() -> String:
	var view := MatchView.new()
	var hud := FakeHud.new()
	view.death_info = [1001, "gun", 0, 64, 23, false, 1]
	view.show_match(hud, [0, 10, 12, 200.0, false, 3, 2, false])
	view.show_scores(hud, [], 1, true)
	var message := ""
	if hud.board:
		message = "the scoreboard covered the death cam"
	# 다시 살아나면 사정이 지워지고, 판이 끝나면 점수판이 뜬다.
	view.death_info = []
	view.show_match(hud, [0, 10, 12, 199.0, true, 3, 2, false])
	view.show_scores(hud, [], 1, true)
	if message.is_empty() and not hud.board:
		message = "the scoreboard should come up when the match ends"
	# 자폭이나 옛 서버(사정 없음)면 예전처럼 바로 뜬다.
	var plain := MatchView.new()
	plain.show_match(hud, [0, 10, 12, 200.0, false, 3, 2, false])
	plain.show_scores(hud, [], 1, true)
	if message.is_empty() and not hud.board:
		message = "without a killer to show the scoreboard should come up at once"
	hud.free()
	return message


func test_look_rotation_points_at_the_target() -> String:
	var from := Vector3(1.0, 1.6, 2.0)
	for to: Vector3 in [Vector3(10.0, 1.2, -5.0), Vector3(1.0, 9.0, 2.0), Vector3(1.0, -3.0, 2.0)]:
		var forward := DeathCam.look_rotation(from, to, 0.3) * Vector3.FORWARD
		if not forward.is_finite() or forward.dot((to - from).normalized()) < 0.999:
			return "looking at %s gave %s" % [to, forward]
	var rolled := DeathCam.look_rotation(from, Vector3(1.0, 1.6, -8.0), deg_to_rad(9.0))
	var up := rolled * Vector3.UP
	if absf(rad_to_deg(up.angle_to(Vector3.UP)) - 9.0) > 0.1:
		return "roll tilted the view by %.2f degrees" % rad_to_deg(up.angle_to(Vector3.UP))
	if not (DeathCam.look_rotation(from, from) * Vector3.FORWARD).is_finite():
		return "looking at your own eye should not break"
	return ""


func test_zoom_frames_far_killers_and_leaves_close_ones() -> String:
	if not is_equal_approx(DeathCam.zoom_fov(3.0, 70.0), 70.0):
		return "a close killer should not be zoomed: %.1f" % DeathCam.zoom_fov(3.0, 70.0)
	if not is_equal_approx(DeathCam.zoom_fov(500.0, 70.0), DeathCam.MIN_FOV):
		return "a far killer should stop at the narrowest view"
	var last := 180.0
	for distance in [5.0, 10.0, 20.0, 40.0]:
		var fov := DeathCam.zoom_fov(distance, 70.0)
		if fov > last:
			return "zoom should only narrow with distance (%.1f at %.0f m)" % [fov, distance]
		last = fov
	return ""


## 앞을 지나는 병사의 다리가 화면을 채우면 그 병사를 지나쳐 앞으로, 앞이 막혔으면 옆으로 비켜선다.
func test_the_death_cam_steps_past_a_soldier_in_front_of_it() -> String:
	var eye := Vector3(0.0, 0.55, 0.0)
	var killer := Vector3(0.0, 1.2, -14.0)
	var open := func(_offset: Vector3) -> bool: return true
	var walker: Array[Vector3] = [Vector3(-0.4, 0.0, -1.5)]
	var moved := DeathCam.step_clear(eye, killer, walker, open)
	if moved.z > -1.5 or absf(moved.x) > 0.01:
		return "the camera should pass the soldier, but moved %s" % moved
	if DeathCam.blocked_at(eye + moved, killer, walker) >= 0.0:
		return "the soldier still fills the frame after moving %s" % moved
	var walled := func(offset: Vector3) -> bool: return offset.z > -1.0
	moved = DeathCam.step_clear(eye, killer, walker, walled)
	if absf(moved.x) < 1.0 or DeathCam.blocked_at(eye + moved, killer, walker) >= 0.0:
		return "with a wall ahead the camera should step aside, but moved %s" % moved
	# 멀거나 옆이나 뒤에 있는 병사, 바로 앞의 죽인 사람 때문에는 움직이지 않는다.
	var harmless: Array[Vector3] = [Vector3(0.0, 0.0, -6.0), Vector3(3.0, 0.0, -1.5),
		Vector3(0.0, 0.0, 2.0), Vector3(0.0, 4.0, -1.5)]
	if DeathCam.step_clear(eye, killer, harmless, open) != Vector3.ZERO:
		return "the camera moved although nobody blocks the view"
	return ""


func test_ramps_rise_from_zero_to_one() -> String:
	if DeathCam.ramp(0.0, 0.1, 0.5) != 0.0 or DeathCam.ramp(0.6, 0.1, 0.5) != 1.0:
		return "a ramp should go from 0 to 1"
	var middle := DeathCam.ramp(0.35, 0.1, 0.5)
	if middle <= 0.0 or middle >= 1.0:
		return "a ramp should be partway in the middle"
	return ""


func test_the_eye_drops_to_the_floor() -> String:
	var eye := Vector3(2.0, 1.6, 3.0)
	var feet := Vector3(2.0, 0.0, 3.0)
	if not DeathCam.drop_position(eye, feet, 1.0).is_equal_approx(Vector3(2.0, 0.55, 3.0)):
		return "the camera should end up near the floor"
	if not DeathCam.drop_position(eye, feet, 0.0).is_equal_approx(eye):
		return "the camera should start at the eye"
	var crouched := Vector3(2.0, 0.4, 3.0)
	if DeathCam.drop_position(crouched, feet, 1.0).y > 0.4 + 0.0001:
		return "a low eye should not be lifted"
	if DeathCam.aim_point(feet, true).y >= DeathCam.aim_point(feet, false).y:
		return "a crouched killer should be aimed lower"
	return ""


func test_the_camera_turns_to_follow_the_killer() -> String:
	# 장면 트리 없이 돌린다: 카메라는 부모가 없어 transform이 곧 전역 변환이다.
	var killer := FakeBody.new()
	killer.global_position = Vector3(0.0, 0.0, -12.0)
	var cam := DeathCam.new()
	# 죽을 때는 옆(+X)을 보고 있었다.
	var eye := Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(0.0, 1.6, 0.0))
	cam.start(eye, Vector3.ZERO, 70.0, killer, "Viper", UiStyle.ENEMY)
	var message := ""
	if (-cam.transform.basis.z).dot(Vector3.RIGHT) < 0.99:
		message = "the camera should start where the player looked"
	for step in 30:
		cam._process(0.1)
	killer.global_position = Vector3(6.0, 0.0, -12.0)
	for step in 20:
		cam._process(0.1)
	var aim := DeathCam.aim_point(killer.global_position, false)
	var to_killer := (aim - cam.transform.origin).normalized()
	if message.is_empty() and (-cam.transform.basis.z).dot(to_killer) < 0.995:
		message = "the camera did not follow the killer"
	if message.is_empty() and cam.transform.origin.y > DeathCam.DROP_EYE + 0.01:
		message = "the camera should have dropped to the floor"
	if message.is_empty() and cam.fov >= 70.0:
		message = "a killer 13 m away should be zoomed in"
	cam.free()
	return message
