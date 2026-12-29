extends RefCounted
## 관전: 누구를 볼 수 있고 어떤 차례로 넘기는지, 카메라가 등 뒤에 서는지, 이름표가 벽을 뚫는 시간.
## 카메라가 실제로 옮겨 가는 것은 smoke/watch_smoke.tscn이 본다.

const DeathCam := preload("res://game/player/death_cam.gd")
const DeathView := preload("res://game/net/death_view.gd")
const SpectateCam := preload("res://game/player/spectate_cam.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakeBody:
	extends RefCounted
	var global_position := Vector3.ZERO
	var alive := true


static func _peer(team: int, alive := true) -> Participant:
	var body := FakeBody.new()
	body.alive = alive
	return People.make({"player": body, "team": team, "avatar": null})


func test_only_living_teammates_can_be_watched() -> String:
	var others := People.crowd({
		1: _peer(0, false), 1000: _peer(0), 1001: _peer(0, false), 1002: _peer(1), 1003: _peer(0),
	})
	var local = others[1].player
	var team := DeathView.watchable(local, others, false, 0, false)
	if team != [1000, 1003]:
		return "teammates to watch: %s" % [team]
	var solo := DeathView.watchable(local, others, false, 0, true)
	return "" if solo == [1000, 1002, 1003] else "without teams: %s" % [solo]


func test_next_and_previous_go_round() -> String:
	var ids := [1003, 1000, 1001]
	for row: Array in [[1000, 1, 1001], [1003, 1, 1000], [1000, -1, 1003], [1001, -1, 1000]]:
		if SpectateCam.next_id(ids, row[0], row[1]) != row[2]:
			return "%d by %d gave %d" % [row[0], row[1], SpectateCam.next_id(ids, row[0], row[1])]
	# 보던 사람이 쓰러져 목록에 없으면 그다음 사람, 아무도 없으면 0.
	if SpectateCam.next_id(ids, 1002, 1) != 1003 or SpectateCam.next_id(ids, 1009, 1) != 1000:
		return "a fallen teammate should give the one after them"
	return "" if SpectateCam.next_id([], 1000, 1) == 0 else "nobody left should give 0"


func test_the_camera_stands_behind_the_teammate() -> String:
	var head := Vector3(4.0, 1.55, -3.0)
	for yaw in [0.0, 1.2, -2.5]:
		var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
		var back := SpectateCam.behind(head, yaw) - head
		if back.normalized().dot(forward) > -0.9 or back.length() < 2.0:
			return "at yaw %.1f the camera is at %s" % [yaw, back]
		if not SpectateCam.behind(head, yaw, 0.0).is_equal_approx(head):
			return "against a wall the camera should close in on the head"
	return ""


func test_the_killer_is_marked_only_for_the_first_seconds() -> String:
	var killer := FakeBody.new()
	killer.global_position = Vector3(0.0, 0.0, -12.0)
	var cam := DeathCam.new()
	cam.start(Transform3D(Basis(), Vector3(0.0, 1.6, 0.0)), Vector3.ZERO, 70.0, killer, "Viper",
		Color.RED)
	var shown: Array = []
	for step in 40:
		cam._process(0.1)
		if step == 20 or step == 35:
			shown.append(cam._mark.visible)
	cam.free()
	return "" if shown == [true, false] else "mark at 2.1 s and 3.6 s: %s" % [shown]
