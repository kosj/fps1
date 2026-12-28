extends RefCounted
## 공개 서버의 봇 채우기: 사람이 오가도 정한 인원과 고른 팀을 지키는지.

const Staffing := preload("res://game/match/staffing.gd")


class FakePlayer:
	extends RefCounted
	var alive := true


static func _join(peers: Dictionary, id: int, kind: String, team: int, kills := 0) -> void:
	peers[id] = {"team": team, "kind": kind, "player": FakePlayer.new(), "kills": kills}


## 할 일이 없을 때까지 한다. 한 일의 수를 돌려준다.
static func _settle(peers: Dictionary, target: int, between := false) -> int:
	for step in 40:
		var change := Staffing.next_change(peers, target, between)
		if change.is_empty():
			return step
		match str(change[0]):
			"add":
				_join(peers, Staffing.free_bot_id(peers), "bot", change[1])
			"remove":
				peers.erase(change[1])
			"move":
				peers[change[1]]["team"] = change[2]
	return 99


static func _sizes(peers: Dictionary) -> Array:
	var counts := [0, 0, 0]
	for id: int in peers:
		counts[int(peers[id]["team"])] += 1
		counts[2] += 1 if peers[id]["kind"] == "bot" else 0
	return counts


func test_bots_make_room_and_come_back() -> String:
	var peers := {}
	if _settle(peers, 10) != 10 or _sizes(peers) != [5, 5, 10]:
		return "an empty server should fill to 5 v 5: %s" % [_sizes(peers)]
	for person in 4:
		_join(peers, 5 + person, "peer", person % 2)
		if _settle(peers, 10) > 2 or peers.size() != 10:
			return "one bot should leave per person, now %s" % [_sizes(peers)]
	if _sizes(peers) != [5, 5, 6]:
		return "four people and six bots expected: %s" % [_sizes(peers)]
	peers.erase(5)
	peers.erase(7)
	_settle(peers, 10)
	return "" if _sizes(peers) == [5, 5, 8] else "bots should return: %s" % [_sizes(peers)]


func test_the_weakest_bot_leaves_first() -> String:
	var peers := {}
	_join(peers, 1000, "bot", 0, 9)
	_join(peers, 1001, "bot", 0, 2)
	_join(peers, 1002, "bot", 1, 0)
	_join(peers, 5, "peer", 0)
	var change := Staffing.next_change(peers, 3)
	return "" if change == [Staffing.REMOVE, 1001] else "got %s" % [change]


func test_teams_are_evened_when_people_leave() -> String:
	var peers := {}
	for id in range(1, 7):
		_join(peers, id, "peer", 0 if id <= 4 else 1)
	if not Staffing.next_change(peers, 6).is_empty():
		return "people should not be moved while they fight"
	if _settle(peers, 6, true) != 1 or _sizes(peers) != [3, 3, 0] or peers[4]["team"] != 1:
		return "between matches the last to join should switch: %s" % [_sizes(peers)]
	return ""


func test_a_full_server_of_people_needs_no_bots() -> String:
	var peers := {}
	for id in range(1, 13):
		_join(peers, id, "peer", id % 2)
	return "" if Staffing.next_change(peers, 10).is_empty() else "nothing should change"


func test_free_for_all_ignores_teams() -> String:
	var peers := {}
	for index in 4:
		_join(peers, 1000 + index, "bot", index)
	if Staffing.next_change(peers, 4, false, true) != []:
		return "teams do not matter in free-for-all"
	return "" if Staffing.next_change(peers, 3, false, true)[0] == Staffing.REMOVE else "one too many"
