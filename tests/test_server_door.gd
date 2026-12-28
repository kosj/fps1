extends RefCounted
## 서버의 문지기(game/net/server_door.gd): 접속 확인, 입력 시간 예산, 시점 제한, 요청 간격, 자리 비움.

const Door := preload("res://game/net/server_door.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const TICK := 1.0 / 60.0


func test_doubling_inputs_does_not_double_the_speed() -> String:
	# 1초에 60개가 아니라 120개를 보내는 사람: 처음 몰아 둔 몫을 빼면 서버 시간만큼만 처리된다.
	var honest := _run(1, 600)
	var cheat := _run(2, 600)
	if honest != 600:
		return "an honest player got %d of 600 steps" % honest
	if cheat > 600 * Door.BUDGET_RATE + Door.BUDGET_CAP + 1:
		return "sending twice the input gave %d steps in 600 ticks" % cheat
	return ""


func test_late_inputs_still_catch_up() -> String:
	# 200ms 멈췄다가 밀린 입력 12개가 한꺼번에 오면 한 틱에 두 개씩 따라잡는다.
	var entry := _entry()
	var peers := {5: entry}
	var door := Door.new()
	for index in 12:
		door.tick(peers, TICK)
	for index in 12:
		entry["queue"].append(InputCmd.new())
	var ticks := 0
	while not (entry["queue"] as Array).is_empty() and ticks < 60:
		door.tick(peers, TICK)
		entry["queue"].append(InputCmd.new())
		_drain(entry)
		ticks += 1
		if (entry["queue"] as Array).size() <= 2:
			break
	return "" if ticks <= 14 else "it took %d ticks to catch up" % ticks


func test_only_the_right_version_gets_in() -> String:
	var door := Door.new()
	door.arrive(5)
	if door.hello(5, 1, 2, 0) != Door.OLD_CLIENT:
		return "an old client was let in"
	door.arrive(6)
	if not door.hello(6, 2, 2, 0).is_empty():
		return "the right version was turned away"
	# 인사는 한 번뿐이다. 두 번 보내 두 명이 되지 못한다.
	if door.hello(6, 2, 2, 1).is_empty():
		return "a second hello was accepted"
	door.arrive(7)
	if not door.hello(7, 2, 2, Door.MAX_HUMANS).contains("full"):
		return "a full server let someone in"
	return ""


func test_silent_connections_are_dropped() -> String:
	var door := Door.new()
	door.arrive(5)
	var gone := _wait(door, {}, Door.HELLO_TIME + 0.1)
	if gone != [5]:
		return "no hello: expected peer 5 to go, got %s" % [gone]
	var entry := _entry()
	gone = _wait(door, {8: entry}, Door.SILENT_TIME + 0.1)
	return "" if gone == [8] else "no input: expected peer 8 to go, got %s" % [gone]


func test_idle_players_are_dropped_but_players_who_move_stay() -> String:
	var door := Door.new()
	var idle := _entry()
	var active := _entry()
	var peers := {8: idle, 9: active}
	var gone: Array = []
	for second in int(Door.IDLE_TIME) + 2:
		Door.note_input(idle, InputCmd.new())
		var cmd := InputCmd.new()
		cmd.yaw = second * 0.01
		Door.note_input(active, cmd)
		for row: Array in door.tick(peers, 1.0):
			if not gone.has(row[0]):
				gone.append(row[0])
	return "" if gone == [8] else "expected only the idle player to go, got %s" % [gone]


func test_bots_are_never_dropped() -> String:
	var entry := _entry()
	entry["kind"] = "bot"
	var gone := _wait(Door.new(), {1000: entry}, 200.0)
	return "" if gone.is_empty() else "a bot was dropped"


func test_view_tick_cannot_jump_into_the_past() -> String:
	# 평소 8틱 늦게 보던 사람이 갑자기 18틱 전을 봤다고 우겨도 조금만 인정한다.
	var entry := _entry()
	for tick in range(100, 200):
		Door.fair_view_tick(entry, tick - 8.0, float(tick))
	var seen := Door.fair_view_tick(entry, 200.0 - 18.0, 200.0)
	if seen < 200.0 - 8.0 - Door.VIEW_SLACK - 0.1:
		return "jumped back to tick %.1f" % seen
	if Door.fair_view_tick(_entry(), 0.0, 5000.0) < 5000.0 - Protocol.MAX_REWIND_TICKS:
		return "the first shot looked further back than the rewind limit"
	# 지연이 정말로 늘었으면 곧 따라간다.
	for tick in range(200, 260):
		seen = float(tick) - Door.fair_view_tick(entry, tick - 16.0, float(tick))
	return "" if absf(seen - 16.0) < 0.5 else "a real delay of 16 is taken as %.1f" % seen


func test_requests_are_spaced_out() -> String:
	var entry := _entry()
	var taken := 0
	for index in 100:
		if Door.may_ask(entry, "loadout", index * 0.01):
			taken += 1
	return "" if taken <= 3 else "%d requests in one second" % taken


## per_tick개씩 입력을 보내는 사람을 ticks만큼 돌리고, 처리된 입력 수를 돌려준다.
func _run(per_tick: int, ticks: int) -> int:
	var entry := _entry()
	var peers := {5: entry}
	var door := Door.new()
	var done := 0
	for tick in ticks:
		for index in per_tick:
			if (entry["queue"] as Array).size() < Protocol.MAX_QUEUE:
				entry["queue"].append(InputCmd.new())
		door.tick(peers, TICK)
		done += _drain(entry)
	return done


func _drain(entry: Dictionary) -> int:
	var steps := Door.take_steps(entry)
	for step in steps:
		(entry["queue"] as Array).pop_front()
	return steps


func _wait(door: Door, peers: Dictionary, seconds: float) -> Array:
	var gone: Array = []
	for tick in int(seconds * 10.0) + 1:
		for row: Array in door.tick(peers, 0.1):
			if not gone.has(row[0]):
				gone.append(row[0])
	return gone


func _entry() -> Dictionary:
	return {"kind": "peer", "queue": []}


func test_the_next_match_waits_until_every_person_is_ready() -> String:
	var ready := InputCmd.new()
	ready.buttons = InputCmd.READY
	var received: InputCmd = InputCmd.from_array(ready.to_array())
	if received == null or not received.has(InputCmd.READY):
		return "the ready button should survive the trip to the server"
	var peers := {1000: {"kind": "bot"}}
	if Door.everyone_ready(peers):
		return "a server with bots only should wait for the timer"
	peers[1] = {"kind": "peer", "ready": true}
	peers[2] = {"kind": "peer"}
	if Door.everyone_ready(peers):
		return "one of two people has not pressed continue yet"
	peers[2]["ready"] = true
	return "" if Door.everyone_ready(peers) else "bots should not hold up two ready people"
