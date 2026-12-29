extends RefCounted
## 서버가 어느 적을 알려 주는지(game/net/sight.gd). 가운데에 긴 벽이 있는 빈 물리 세계에서 본다.

const Sight := preload("res://game/net/sight.gd")
const Participant := preload("res://game/net/participant.gd")
const PeerLink := preload("res://game/net/peer_link.gd")
const People := preload("res://tests/people.gd")


class Gun extends RefCounted:
	var data := {"suppressed": false}
	var state = null


class Body extends RefCounted:
	var global_position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var alive := true
	var weapon := Gun.new()
	var low := false

	func is_low() -> bool:
		return low


var _space_rid: RID
var _wall: RID
var _shape: RID


func test_a_wall_hides_a_quiet_enemy() -> String:
	var peers := _two(Vector3(-20.0, 0.0, -2.0), Vector3(-20.0, 0.0, 2.0))
	var sight := _watch(peers, 12)
	if not _seen(sight, peers, 12).is_empty():
		return "an enemy standing behind a wall was sent"
	# 벽이 없는 곳에서는 바로 보낸다.
	peers[2].player.global_position = Vector3(-20.0, 0.0, -9.0)
	_run(sight, peers, 13, 24)
	return "" if _seen(sight, peers, 24) == [1] else "an enemy in the open was not sent"


func test_steps_are_heard_through_the_wall_but_crouching_is_not() -> String:
	var peers := _two(Vector3(-20.0, 0.0, -2.0), Vector3(-20.0, 0.0, 2.0))
	peers[2].player.velocity = Vector3(-5.0, 0.0, 0.0)
	var sight := _watch(peers, 12)
	if _seen(sight, peers, 12) != [1]:
		return "running steps at 4 m were not sent"
	peers[2].player.global_position = Vector3(-20.0, 0.0, 45.0)
	if not _seen(sight, peers, 12).is_empty():
		return "steps were heard at 47 m"
	peers[2].player.global_position = Vector3(-20.0, 0.0, 2.0)
	peers[2].player.velocity = Vector3(-2.5, 0.0, 0.0)
	peers[2].player.low = true
	sight = _watch(peers, 12)
	return "" if _seen(sight, peers, 12).is_empty() else "crouched steps gave the enemy away"


func test_a_loud_shot_shows_the_shooter_to_everyone() -> String:
	var peers := _two(Vector3(-20.0, 0.0, -2.0), Vector3(-20.0, 0.0, 60.0))
	peers[2].fired = true
	var sight := _watch(peers, 1)
	peers[2].fired = false
	if _seen(sight, peers, 1) != [1]:
		return "an unsuppressed shot was not sent"
	_run(sight, peers, 2, Sight.LOUD + 8)
	if not _seen(sight, peers, Sight.LOUD + 8).is_empty():
		return "the shooter is still sent long after the shot"
	peers[2].player.weapon.data["suppressed"] = true
	peers[2].fired = true
	sight = _watch(peers, 1)
	return "" if _seen(sight, peers, 1).is_empty() else "a suppressed shot was heard at 62 m"


func test_an_enemy_about_to_step_out_is_sent_early() -> String:
	# 벽의 끝(x = 0)에서 2.6 m 안쪽, 소리는 들리지 않는 46 m 밖: 서 있으면 숨고, 바깥으로 뛰면 나오기 전에 보낸다.
	var peers := _two(Vector3(4.0, 0.0, -45.0), Vector3(-2.6, 0.0, 1.0))
	var sight := _watch(peers, 12)
	if not _seen(sight, peers, 12).is_empty():
		return "a hidden enemy was sent before moving"
	peers[2].player.velocity = Vector3(8.0, 0.0, 0.0)
	_run(sight, peers, 13, 24)
	return "" if _seen(sight, peers, 24) == [1] else "an enemy running out of cover came late"


func test_uav_and_friends_are_always_sent() -> String:
	var peers := _two(Vector3(-20.0, 0.0, -2.0), Vector3(-20.0, 0.0, 40.0))
	peers[3] = _entry(0, Vector3(-20.0, 0.0, 50.0), true)
	var sight := _watch(peers, 12)
	if _seen(sight, peers, 12) != [2]:
		return "a friend behind a wall was not sent"
	return "" if _seen(sight, peers, 12, 0) == [1, 2] else "the UAV does not show the enemy"


func test_the_dead_see_their_killer_and_what_friends_see() -> String:
	var peers := _two(Vector3(-20.0, 0.0, -2.0), Vector3(-20.0, 0.0, 2.0))
	peers[3] = _entry(1, Vector3(-30.0, 0.0, 6.0), true)
	peers[1].player.alive = false
	peers[1].death = [3, "gun"]
	var sight := _watch(peers, 12)
	if _seen(sight, peers, 12) != [2]:
		return "the death cam got %s" % [_seen(sight, peers, 12)]
	# 우리 편이 벽 너머를 보고 있으면 그 적도 보낸다.
	peers[4] = _entry(0, Vector3(-20.0, 0.0, 8.0), true)
	sight = _watch(peers, 12)
	return "" if _seen(sight, peers, 12) == [1, 2, 3] else "a friend's view was not shared"


func _two(mine: Vector3, enemy: Vector3) -> Dictionary[int, Participant]:
	return People.crowd({1: _entry(0, mine, false), 2: _entry(1, enemy, true)})


func _entry(team: int, at: Vector3, bot: bool) -> Participant:
	var body := Body.new()
	body.global_position = at
	return People.make({
		"team": team, "player": body, "fired": false, "link": null if bot else PeerLink.new(),
	})


func _watch(peers: Dictionary[int, Participant], ticks: int) -> Sight:
	var sight := Sight.new()
	_run(sight, peers, 0, ticks)
	return sight


func _run(sight: Sight, peers: Dictionary[int, Participant], from: int, to: int) -> void:
	for tick in range(from, to + 1):
		sight.tick(peers, tick, _world())


func _seen(sight: Sight, peers: Dictionary[int, Participant], now: int, uav_team := -1) -> Array:
	sight.look(peers, now)
	return Array(sight.shown_to(1, peers, func(team: int) -> bool: return team == uav_team))


## x가 0보다 작은 쪽을 가로막는 높은 벽(z = 0)만 있는 세계.
func _world() -> PhysicsDirectSpaceState3D:
	if not _space_rid.is_valid():
		_space_rid = PhysicsServer3D.space_create()
		_shape = PhysicsServer3D.box_shape_create()
		PhysicsServer3D.shape_set_data(_shape, Vector3(50.0, 5.0, 0.2))
		_wall = PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(_wall, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(_wall, _shape)
		PhysicsServer3D.body_set_state(_wall, PhysicsServer3D.BODY_STATE_TRANSFORM,
			Transform3D(Basis.IDENTITY, Vector3(-50.0, 0.0, 0.0)))
		PhysicsServer3D.body_set_space(_wall, _space_rid)
	return PhysicsServer3D.space_get_direct_state(_space_rid)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _space_rid.is_valid():
		for rid: RID in [_wall, _shape, _space_rid]:
			PhysicsServer3D.free_rid(rid)
