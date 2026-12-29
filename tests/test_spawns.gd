extends RefCounted
## 리스폰 자리: 뒤쪽 스폰의 서쪽과 동쪽 몫, 같은 자리의 되풀이.
## 앞쪽 스폰과 목표에 맞춘 리스폰은 test_layout.gd가 본다.

const ArenaBase := preload("res://maps/arena_base.gd")
const People := preload("res://tests/people.gd")
const SpawnPicker := preload("res://game/match/spawn_picker.gd")
const Participant := preload("res://game/net/participant.gd")
const SOUTH := 0
const NORTH := 1


class Body:
	extends RefCounted
	var alive := true
	var global_position := Vector3.ZERO


## 뒤쪽 스폰이 서쪽에 셋, 동쪽에 셋 있는 맵(60 x 80 m).
static func _arena() -> Node3D:
	var arena := ArenaBase.new()
	for x: float in [-26.0, -18.0, -10.0, 10.0, 18.0, 26.0]:
		arena.half_spawns.append([Vector3(x, 0.0, 36.0), 0.0])
	return arena


static func _person(team: int, at: Vector3) -> Participant:
	var body := Body.new()
	body.global_position = at
	return People.make({"team": team, "player": body})


## 1번(남쪽 팀)이 4초마다 turns번 다시 태어난 자리들. enemies는 그동안 서 있는 북쪽 팀이다.
static func _births(arena: Node3D, enemies: Array, turns: int) -> Array:
	var peers := People.crowd()
	peers[1] = _person(SOUTH, Vector3(0.0, 0.0, 300.0))
	for at: Vector3 in enemies:
		peers[peers.size() + 1] = _person(NORTH, at)
	var picker := SpawnPicker.new()
	picker.tick(60.0)
	var births: Array = []
	for turn in turns:
		picker.tick(4.0)
		births.append(picker.choose(arena, peers, 1, SOUTH, false).origin)
	return births


func test_a_team_does_not_come_back_in_one_corner() -> String:
	var arena := _arena()
	# 동쪽에 가까운 적 하나 때문에 늘 서쪽이 조금 낫다.
	var births := _births(arena, [Vector3(14.0, 0.0, 6.0)], 60)
	arena.free()
	for start in range(5, births.size() - 10):
		var window := births.slice(start, start + 10)
		var west := window.filter(func(at: Vector3) -> bool: return at.x < 0.0).size()
		if west > 8:
			return "%d of 10 respawns came from the west half" % west
		for spot: Vector3 in window:
			if window.count(spot) > 5:
				return "%s gave %d of 10 respawns" % [spot, window.count(spot)]
	return ""


func test_a_half_under_attack_stays_closed_whatever_its_share() -> String:
	var arena := _arena()
	var births := _births(arena, [Vector3(16.0, 0.0, 26.0), Vector3(24.0, 0.0, 24.0)], 40)
	arena.free()
	var east := births.filter(func(at: Vector3) -> bool: return at.x > 0.0).size()
	return "" if east == 0 else "%d of 40 respawns landed next to the enemy" % east
