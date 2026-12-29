extends RefCounted
## 잠깐 끊긴 사람의 자리(game/net/seats.gd): 표, 맡아 두는 시간, 돌려주는 기록.

const Seats := preload("res://game/net/seats.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class Body extends RefCounted:
	var alive := true


func test_a_dropped_player_gets_the_same_match_back() -> String:
	var seats := Seats.new()
	var token := seats.issue(7)
	var before := _entry({"kills": 5, "deaths": 2, "assist_xp": 75, "streaks": ["uav"], "lives": 3})
	if not seats.hold(7, before, 4, 12, 100.0):
		return "the seat was not kept"
	# 맡긴 뒤에 옛 기록이 바뀌어도 영향이 없다.
	before.streaks.clear()
	var after := _entry({"kills": 0, "deaths": 0})
	var kept := seats.claim(token, 130.0)
	if not Seats.give_back(after, kept, 4):
		return "the match was not given back"
	if after.kills != 5 or after.deaths != 2 or after.assist_xp != 75 \
			or after.streaks != ["uav"] or after.lives != 3:
		return "came back as %s" % People.text(after)
	if int(kept["team"]) != 1 or int(kept["score"]) != 12:
		return "team and score came back as %s" % kept
	return "" if seats.claim(token, 131.0).is_empty() else "one ticket opened two seats"


## 목록의 이름이 틀리면 get()과 set()은 조용히 지나간다.
func test_the_kept_fields_exist() -> String:
	var entry := Participant.new()
	for key: String in Seats.MatchScore.MATCH_STATS + Seats.SAME_MATCH + Seats.ALWAYS:
		if entry.get(key) == null:
			return "a participant has no field called %s" % key
	return ""


func test_a_ticket_runs_out() -> String:
	var seats := Seats.new()
	var token := seats.issue(7)
	seats.hold(7, _entry({"kills": 5}), 0, 0, 10.0)
	if seats.count(10.0 + Seats.KEEP - 1.0) != 1:
		return "the seat was given away early"
	if seats.count(10.0 + Seats.KEEP + 1.0) != 0:
		return "the seat is kept for ever"
	return "" if seats.claim(token, 11.0 + Seats.KEEP).is_empty() else "a late ticket still worked"


func test_a_new_match_starts_from_zero() -> String:
	var seats := Seats.new()
	var token := seats.issue(7)
	seats.hold(7, _entry({"kills": 5, "proposed": 3}), 1, 0, 0.0)
	var after := _entry({"kills": 0})
	if Seats.give_back(after, seats.claim(token, 5.0), 2):
		return "an old score was put into a new match"
	# 규칙을 제안한 지 얼마 안 됐다는 기록은 끊었다 들어와도 지워지지 않는다.
	return "" if after.kills == 0 and after.proposed == 3 else "came back as %s" % People.text(after)


func test_reconnecting_does_not_revive() -> String:
	var seats := Seats.new()
	var token := seats.issue(7)
	var dead := _entry({"respawn": 2.5})
	dead.player.alive = false
	seats.hold(7, dead, 0, 0, 0.0)
	var after := _entry({})
	Seats.give_back(after, seats.claim(token, 1.0), 0)
	return "" if not after.player.alive and after.respawn == 2.5 else "came back alive"


func test_only_the_owner_of_a_ticket_gets_the_seat() -> String:
	var seats := Seats.new()
	var token := seats.issue(7)
	if seats.issue(8) == token or token.length() < 32:
		return "tickets can be guessed"
	if seats.holder(token) != 7 or seats.holder("") != 0 or seats.holder("nobody") != 0:
		return "the holder of a ticket is wrong"
	if not seats.claim("nobody", 0.0).is_empty():
		return "an unknown ticket opened a seat"
	# 스스로 나갔거나 내보낸 사람의 자리는 맡지 않는다.
	seats.forget(7)
	if seats.hold(7, _entry({}), 0, 0, 0.0) or seats.count(0.0) != 0:
		return "the seat of someone who left for good was kept"
	return ""


func _entry(more: Dictionary) -> Participant:
	var fields := {"player": Body.new(), "team": 1, "respawn": 0.0}
	fields.merge(more, true)
	return People.make(fields)
