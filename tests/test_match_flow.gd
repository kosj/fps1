extends RefCounted
## 판의 흐름: 카운트다운, 제한 시간, 연장, 결과 화면, 다음 판. 그리고 스폰 자리 고르기.

const MatchClock := preload("res://game/match/match_clock.gd")
const SpawnPicker := preload("res://game/match/spawn_picker.gd")
const Roster := preload("res://game/match/roster.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakePlayer:
	extends RefCounted
	var alive := true
	var global_position := Vector3.ZERO


## 스폰 자리가 양쪽에 셋씩 있는 맵(광선은 쏘지 않는다: 트리에 없다).
class FakeMap:
	extends Node3D

	func spawn_count() -> int:
		return 6

	func spawn_point(index: int) -> Transform3D:
		var side := -20.0 if index < 3 else 20.0
		return Transform3D(Basis.IDENTITY, Vector3(side, 0.0, (index % 3) * 6.0))

	func spawn_indices_for(team: int) -> Array:
		return [0, 1, 2] if team == 0 else [3, 4, 5]


static func _run(clock: MatchClock, seconds: float, decided := false, tied := false) -> Array:
	var events: Array = []
	for step in roundi(seconds * 10.0):
		var event := clock.tick(0.1, decided, tied)
		if event != MatchClock.NOTHING:
			events.append(event)
	return events


func test_countdown_freezes_then_starts_the_clock() -> String:
	var clock := MatchClock.new()
	clock.start(60.0)
	var early := _run(clock, 4.5)
	if not early.is_empty() or not clock.frozen() or clock.time_left != 60.0 or clock.scoring():
		return "the countdown should hold the match: %s, %f left" % [early, clock.time_left]
	if _run(clock, 1.0) != [MatchClock.GO] or clock.frozen():
		return "the match should start after the countdown"
	clock.start(60.0, 0.0)
	return "" if clock.scoring() else "no countdown should start at once"


func test_time_up_finishes_and_moves_to_the_next_match() -> String:
	var clock := MatchClock.new()
	clock.start(2.0, 0.0)
	if _run(clock, 2.2) != [MatchClock.FINISHED] or not clock.is_over():
		return "time up with a leader should finish the match"
	if _run(clock, MatchClock.INTERMISSION + 0.2).find(MatchClock.NEXT) != 0:
		return "the next match should follow the result screen"
	clock.start(60.0, 0.0)
	if _run(clock, 0.1, true) != [MatchClock.FINISHED]:
		return "reaching the limit should finish the match"
	clock.skip()
	return "" if clock.tick(0.1, false, false) == MatchClock.NEXT else "skip should end the wait"


func test_a_tie_goes_to_overtime_and_the_next_point_wins() -> String:
	var clock := MatchClock.new()
	clock.start(1.0, 0.0)
	if _run(clock, 1.2, false, true) != [MatchClock.WENT_OVERTIME] or not clock.scoring():
		return "a tie should go to overtime"
	if clock.tick(0.1, false, false) != MatchClock.FINISHED:
		return "the first point in overtime should win"
	clock.start(1.0, 0.0)
	var events := _run(clock, 1.0 + MatchClock.OVERTIME + 0.5, false, true)
	if events != [MatchClock.WENT_OVERTIME, MatchClock.FINISHED]:
		return "overtime without a point should end in a draw: %s" % [events]
	clock.extra = 0.0
	clock.start(1.0, 0.0)
	events = _run(clock, 1.2, false, true)
	return "" if events == [MatchClock.FINISHED] else "no overtime was asked for: %s" % [events]


func test_status_tells_the_client_about_the_flow() -> String:
	var rules := MatchRules.new()
	rules.setup("tdm", null)
	var clock := MatchClock.new()
	var entry := People.make({"team": 0, "player": FakePlayer.new(), "respawn": 2.0})
	clock.start(60.0)
	var extra := Roster.extra_status(rules, entry, People.crowd({1: entry}), clock, [0, 0])
	if float(extra.get("start", 0.0)) != 5.0 or extra.has("next") or extra.has("respawn"):
		return "countdown status is wrong: %s" % [extra]
	entry.player.alive = false
	_run(clock, 5.1)
	_run(clock, 0.1, true)
	extra = Roster.extra_status(rules, entry, People.crowd({1: entry}), clock, [3, 1])
	if extra.get("winner") != 0 or not extra.has("next") or float(extra["respawn"]) != 2.0:
		return "result status is wrong: %s" % [extra]
	if not ModeLine.goal("tdm", 45).contains("45") or ModeLine.title("hp") != "HARDPOINT":
		return "the start banner has no goal"
	return ""


func test_solo_teams_follow_the_live_mode() -> String:
	# 공개 서버가 팀 데스매치에서 개인전으로 넘어갔다가 돌아온다.
	var rules := MatchRules.new()
	rules.rotating = true
	var peers := People.crowd()
	for id: int in [1000, 1001, 7, 1002, 8]:
		peers[id] = People.make({
			"kind": "peer" if id < 1000 else "bot", "team": id % 2, "primary": 0,
			"player": FakePlayer.new(),
		})
	var scores := [0, 0]
	rules.next_match(null, "ffa")
	Roster.regroup(rules, peers, 1000, false)
	for entry: Participant in peers.values():
		Roster.enlist(rules, entry, scores)
	var teams := peers.values().map(func(entry: Participant) -> int: return entry.team)
	teams.sort()
	if teams != [0, 1, 2, 3, 4] or scores != [0, 0, 0, 0, 0]:
		return "everyone should be alone: teams %s, scores %s" % [teams, scores]
	if not Roster.spawns_anywhere(rules, 3) or not Roster.even_out(rules, peers, true).is_empty():
		return "free-for-all should spawn everywhere and leave the teams alone"
	rules.next_match(null, "kc")
	Roster.regroup(rules, peers, 1000, false)
	var counts := [0, 0]
	for entry: Participant in peers.values():
		if entry.team > 1:
			return "team %d is left over from the free-for-all" % entry.team
		counts[entry.team] += 1
	return "" if absi(counts[0] - counts[1]) <= 1 and peers[7].team != peers[8].team \
		else "teams are uneven after the free-for-all: %s" % [counts]


func test_spawns_avoid_enemies_and_stacking() -> String:
	var map := FakeMap.new()
	var picker := SpawnPicker.new()
	var peers := People.crowd()
	for id in 6:
		var player := FakePlayer.new()
		player.alive = false
		peers[id] = People.make({"team": id % 2, "player": player})
	# 판을 시작할 때처럼 한꺼번에 태어나도 같은 팀이 한 자리에 겹치지 않는다.
	for id in 6:
		var at := picker.choose(map, peers, id, id % 2, false).origin
		peers[id].player.global_position = at
		peers[id].player.alive = true
		if signf(at.x) != (-1.0 if id % 2 == 0 else 1.0):
			map.free()
			return "team %d started on the wrong side" % (id % 2)
		for other in id:
			if (peers[other].player.global_position as Vector3).distance_to(at) < 1.0:
				map.free()
				return "two players started on the same spot"
	# 우리 진영에 적이 모두 들어와 있으면 반대편에서 나온다.
	for id: int in [1, 3, 5]:
		peers[id].player.global_position = Vector3(-20.0, 0.0, id * 2.0)
	peers[0].player.alive = false
	picker.reset()
	var flipped := 0
	for attempt in 20:
		picker.reset()
		if picker.choose(map, peers, 0, 0, false).origin.x > 0.0:
			flipped += 1
	map.free()
	return "" if flipped >= 18 else "spawns should flip away from a taken base, %d of 20" % flipped
