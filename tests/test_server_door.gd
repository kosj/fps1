extends RefCounted
## 서버의 문지기(game/net/server_door.gd): 접속 확인, 내보내기, 요청 간격, 다음 판을 기다리기.

const Door := preload("res://game/net/server_door.gd")
const PeerLink := preload("res://game/net/peer_link.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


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
	# 돌려보낸 사람은 끊길 때까지 문 앞에 다시 서지 못하고, 끊긴 뒤에는 새로 온 사람이다.
	if not door.is_leaving(7) or door.is_leaving(99):
		return "the door does not know who was turned away"
	door.leave(7)
	return "" if not door.is_leaving(7) else "someone who left is still being turned away"


func test_a_newer_client_waits_for_the_server() -> String:
	# 페이지가 더 새것이면 새로 고쳐도 소용없다.
	var door := Door.new()
	door.arrive(5)
	return "" if door.hello(5, 3, 2, 0) == Door.OLD_SERVER else "told a newer client to reload"


func test_a_weak_server_opens_fewer_seats() -> String:
	var door := Door.new()
	door.seats = 6
	door.arrive(5)
	if not door.hello(5, 2, 2, 5).is_empty():
		return "the sixth player was turned away from a server for six"
	door.arrive(6)
	var answer := door.hello(6, 2, 2, 6)
	return "" if answer.contains("6 players") else "a server for six told the seventh '%s'" % answer


func test_other_content_is_told_to_reload() -> String:
	# 형식의 번호는 같아도 맵이나 총이 다른 빌드다(content_print.gd).
	var door := Door.new()
	door.arrive(5)
	return "" if door.hello(5, 2, 2, 0, false) == Door.OLD_CLIENT else "different content got in"


func test_silent_sockets_cannot_crowd_the_door() -> String:
	var door := Door.new()
	for id in Door.MAX_WAITING:
		if not door.arrive(id + 1):
			return "socket %d was turned away" % id
	if door.arrive(900):
		return "too many sockets may wait without a word"
	# 인사한 사람은 더 기다리지 않으므로 자리가 난다.
	door.hello(1, 2, 2, 0)
	return "" if door.arrive(901) else "the door stays shut after a hello"


func test_sockets_turned_away_count_until_they_leave() -> String:
	var door := Door.new()
	for id in range(1, Door.MAX_WAITING + 1):
		door.arrive(id)
		door.hello(id, 1, 2, 0)
	if door.arrive(900):
		return "refused sockets can pile up"
	door.leave(1)
	return "" if door.arrive(901) else "the door stays shut after one left"


func test_silent_connections_are_dropped_once() -> String:
	# 쫓겨나는 사람은 이유를 듣고 스스로 끊을 때까지 접속해 있다. 그동안 다시 쫓아내면 안 된다.
	var door := Door.new()
	door.arrive(5)
	var gone := _wait(door, People.crowd(), Door.HELLO_TIME + 3.0)
	if gone != [5]:
		return "no hello: expected peer 5 to go once, got %s" % [gone]
	gone = _wait(door, People.crowd({8: {"link": PeerLink.new()}}), PeerLink.SILENT_TIME + 3.0)
	return "" if gone == [8] else "no input: expected peer 8 to go once, got %s" % [gone]


func test_idle_players_are_dropped_but_players_who_move_stay() -> String:
	var door := Door.new()
	var idle := PeerLink.new()
	var active := PeerLink.new()
	var peers := People.crowd({8: {"link": idle}, 9: {"link": active}})
	var gone: Array = []
	for second in int(PeerLink.IDLE_TIME) + 5:
		idle.receive(_input(second + 1, 0.0), second)
		active.receive(_input(second + 1, second * 0.01), second)
		idle.take()
		active.take()
		for row: Array in door.tick(peers, 1.0):
			gone.append(row[0])
	return "" if gone == [8] else "expected only the idle player to go, got %s" % [gone]


func test_bots_are_never_dropped() -> String:
	var gone := _wait(Door.new(), People.crowd({1000: {"kind": "bot", "link": null}}), 200.0)
	return "" if gone.is_empty() else "a bot was dropped"


func test_requests_are_spaced_out() -> String:
	var entry := People.make()
	var taken := 0
	for index in 100:
		if Door.may_ask(entry, "loadout", index * 0.01):
			taken += 1
	return "" if taken <= 3 else "%d requests in one second" % taken


func test_the_next_match_waits_until_every_person_is_ready() -> String:
	var ready := InputCmd.new()
	ready.buttons = InputCmd.READY
	var received: InputCmd = InputCmd.from_array(ready.to_array())
	if received == null or not received.has(InputCmd.READY):
		return "the ready button should survive the trip to the server"
	var peers := People.crowd({1000: {"kind": "bot"}})
	if Door.everyone_ready(peers):
		return "a server with bots only should wait for the timer"
	peers[1] = People.make({"link": PeerLink.new()})
	peers[2] = People.make({"link": PeerLink.new()})
	peers[1].link.ready = true
	if Door.everyone_ready(peers):
		return "one of two people has not pressed continue yet"
	peers[2].link.ready = true
	return "" if Door.everyone_ready(peers) else "bots should not hold up two ready people"


func _input(seq: int, yaw: float) -> InputCmd:
	var cmd := InputCmd.new()
	cmd.seq = seq
	cmd.yaw = yaw
	return cmd


func _wait(door: Door, peers: Dictionary[int, Participant], seconds: float) -> Array:
	var gone: Array = []
	for tick in int(seconds * 10.0) + 1:
		for row: Array in door.tick(peers, 0.1):
			gone.append(row[0])
	return gone
