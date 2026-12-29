extends RefCounted
## ONLINE 판이 접속하기 전에 아는 것: 서버의 답(server_facts.gd), 물을 수 있는 횟수(status_desk.gd), 초대 링크.
## 실제로 묻고 답하는 것은 tests/net/run_net_test.sh status가 본다.

const Facts := preload("res://game/net/server_facts.gd")
const StatusDesk := preload("res://game/net/status_desk.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Invite := preload("res://game/ui/invite.gd")
const People := preload("res://tests/people.gd")
const PAGE := "https://kosj.github.io/fps1/"


func test_the_answer_says_who_plays_what() -> String:
	var facts := Facts.read(_answer())
	if Facts.line(facts, 48) != "2 people and 5 bots, Domination on Harbor, 48 ms":
		return "it reads: %s" % Facts.line(facts, 48)
	if Facts.clock(facts, 10.0) != "3:31 left":
		return "ten seconds later the clock says %s" % Facts.clock(facts, 10.0)
	facts["people"] = 0
	if Facts.clock(facts, 10.0) != "3:41 left":
		return "an empty server keeps the match paused, but the clock ran: %s" % Facts.clock(facts, 10.0)
	facts["over"] = true
	return "" if Facts.clock(facts) == "next match soon" else "a finished match still has time left"


func test_a_strange_answer_is_not_shown() -> String:
	for change: Dictionary in [{"map": "res://x.tscn"}, {"mode": "what"}, {"people": "many"},
			{"left": null}, {"bots": []}]:
		if not Facts.read(_answer().merged(change, true)).is_empty():
			return "believed %s" % change
	var facts := Facts.read(_answer().merged({"people": 99999, "left": -5}, true))
	if facts["people"] > Facts.MOST or facts["left"] != 0:
		return "numbers were not limited: %s" % facts
	# 옛 서버: 아무 말도 없다.
	return "" if Facts.read({}).is_empty() and Facts.refusal({}).is_empty() else "invented an answer"


func test_it_says_why_you_cannot_join() -> String:
	var facts := Facts.read(_answer())
	if not Facts.refusal(facts).is_empty():
		return "an open server was refused: %s" % Facts.refusal(facts)
	if not Facts.refusal(facts.merged({"people": 6}, true)).contains("full"):
		return "a full server did not say so"
	if not Facts.refusal(facts.merged({"version": Protocol.VERSION + 1}, true)).contains("Reload"):
		return "a newer server did not ask to reload"
	var older := Facts.refusal(facts.merged({"version": Protocol.VERSION - 1}, true))
	return "" if older.contains("being updated") else "an older server said: %s" % older


func test_one_visitor_cannot_ask_forever() -> String:
	var desk := StatusDesk.new()
	var answered := range(50).filter(func(_index: int) -> bool: return desk.may_ask(7)).size()
	var other := desk.may_ask(8)
	desk.forget(7)
	var back := desk.may_ask(7)
	desk.free()
	if answered != StatusDesk.MOST_ASKS:
		return "one connection got %d answers" % answered
	return "" if other and back else "someone else was refused"


func test_the_invite_link_is_short_and_works() -> String:
	var short := Invite.link(PAGE, Protocol.PUBLIC_SERVER)
	if short != PAGE + "?join":
		return "the public link is %s" % short
	for address: String in [Protocol.PUBLIC_SERVER, "wss://my-room.onrender.com", "10.0.0.2:7777"]:
		var query := Invite.link(PAGE, address).trim_prefix(PAGE)
		var opened := str(LaunchArgs.from_address(query).get("connect", ""))
		if opened != address:
			return "the link to %s opens %s" % [address, opened]
	return ""


func _answer() -> Dictionary:
	var peers := People.crowd({
		5: {"kind": "peer"}, 6: {"kind": "peer"}, 1000: {"kind": "bot"}, 1001: {"kind": "bot"},
		1002: {"kind": "bot"}, 1003: {"kind": "bot"}, 1004: {"kind": "bot"},
	})
	return Facts.build(peers, 6, "dom", "harbor", 220.4, {})
