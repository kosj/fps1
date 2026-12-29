extends RefCounted
## 다음 판 고르기: 투표의 후보와 세기, 사람이 낸 규칙 제안(rules_proposal.gd)과 그것을 막는 규칙,
## 제안으로 한 판이 끝나면 원래의 돌아가는 목록으로 돌아가는지.

const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const NextMatch := preload("res://game/net/next_match.gd")
const NextVote := preload("res://game/match/next_vote.gd")
const Playlist := preload("res://game/match/playlist.gd")
const RulesProposal := preload("res://game/match/rules_proposal.gd")
const ScriptBot := preload("res://game/bots/script_bot.gd")
const ServerDoor := preload("res://game/net/server_door.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")
const LONG_AGO := 1000.0


static func _people(count: int, bots := 2) -> Dictionary[int, Participant]:
	var peers := People.crowd()
	for id in count:
		peers[id + 1] = People.make({"kind": "peer", "name": "P%d" % (id + 1), "joined": 0.0})
	for id in bots:
		peers[1000 + id] = People.make({"kind": "bot", "name": "B%d" % id})
	return peers


static func _server(mode := "rotate") -> NextMatch:
	var rules := MatchRules.new()
	rules.setup(mode, null)
	return NextMatch.new(rules)


func test_the_choices_differ_and_start_with_the_default() -> String:
	var rng := RandomNumberGenerator.new()
	for round_index in 40:
		rng.seed = round_index
		var made := Playlist.choices(["harbor", "ffa"], ["depot", "hp"],
			["depot", "compound", "outpost", "harbor", "refinery"], Playlist.MODES, rng)
		if made.size() != 3 or made[0] != ["harbor", "ffa"]:
			return "the first choice should be the default: %s" % [made]
		for index in range(1, 3):
			for other in index:
				if made[index][0] == made[other][0] or made[index][1] == made[other][1]:
					return "choices should differ in map and mode: %s" % [made]
			if made[index][0] == "depot" or made[index][1] == "hp":
				return "the match just played should not come up again: %s" % [made]
	return ""


func test_the_most_votes_win_and_nobody_voting_keeps_the_rotation() -> String:
	var peers := _people(3)
	var vote := NextVote.new()
	vote.open([["a", "tdm"], ["b", "dom"], ["c", "kc"]], peers)
	if vote.leading(peers) != 0:
		return "no votes should keep the default"
	if vote.cast(peers[1], 3) or vote.cast(peers[1], -1) or vote.cast(peers[1], NextVote.PROPOSAL):
		return "an unknown choice was counted"
	vote.cast(peers[1], 2)
	vote.cast(peers[2], 1)
	vote.cast(peers[2], 2)
	vote.cast(peers[3], 1)
	if vote.leading(peers) != 2 or NextVote.count(peers, 1) != 1:
		return "changing a vote should move it, leading %d" % vote.leading(peers)
	peers.erase(1)
	if vote.leading(peers) != 1:
		return "a tie should go to the earlier choice, and leaving takes the vote away"
	vote.close()
	return "" if not vote.cast(peers[2], 1) else "votes after the end were counted"


func test_alone_the_pick_decides() -> String:
	var next := _server("tdm")
	next.alone = true
	var peers := People.crowd({1: {"kind": "local", "name": "ME"}, 1000: {"kind": "bot", "name": "B"}})
	next.open("depot", peers)
	if next.vote.options.size() != 3 or next.vote.options[0] != ["compound", "tdm"]:
		return "options are %s" % [next.vote.options]
	next.vote.cast(peers[1], 2)
	var wanted: Array = next.vote.options[2]
	var plan := next.take("depot", peers)
	if [plan["map"], plan["mode"]] != wanted or plan["rules"].custom:
		return "picked %s, got %s" % [wanted, plan]
	return ""


func test_a_proposal_needs_more_than_half() -> String:
	var next := _server()
	var peers := _people(4)
	next.propose(peers, 1, CustomCode.encode(CustomPresets.rules(7)), LONG_AGO)
	if not peers[1].told.is_empty():
		return "a good proposal was refused: %s" % peers[1].told
	next.open("depot", peers)
	if NextVote.count(peers, NextVote.PROPOSAL) != 1:
		return "the one who proposed should count as ready"
	next.vote.cast(peers[2], NextVote.PROPOSAL, true)
	if next.plan("depot", peers)["rules"].custom:
		return "two of four is not more than half"
	next.vote.cast(peers[3], NextVote.PROPOSAL, true)
	var plan := next.take("depot", peers)
	if not next.special or str(plan["mode"]) != "kc" or not plan["rules"].custom:
		return "three of four should start the proposed match: %s" % [plan]
	return ""


func test_a_proposed_match_is_followed_by_the_rotation() -> String:
	var next := _server()
	var peers := _people(1)
	next.propose(peers, 1, CustomCode.encode(CustomPresets.rules(7)), LONG_AGO)
	next.open("depot", peers)
	var plan := next.take("depot", peers)
	next._rules.custom = plan["rules"]
	next._rules.next_match(null, plan["mode"])
	# 그 판에서는 새 제안을 받지 않고, 끝나면 돌아가는 목록의 다음 방식이 온다.
	peers[2] = People.make({"kind": "peer", "name": "P2", "joined": 0.0})
	next.propose(peers, 2, CustomCode.encode(CustomPresets.rules(4)), LONG_AGO * 2.0)
	if peers[2].told != RulesProposal.NOT_NOW:
		return "a proposed match took another proposal"
	next.open("compound", peers)
	plan = next.take("compound", peers)
	if next.special or plan["rules"].custom or plan["mode"] != MatchRules.rotation_mode(2):
		return "the usual rotation should come back: %s" % [plan]
	return ""


func test_a_server_of_one_mode_goes_back_to_it() -> String:
	var next := _server("dom")
	next._rules.mode = "dom"
	var peers := _people(1)
	next.propose(peers, 1, CustomCode.encode(CustomPresets.rules(8)), LONG_AGO)
	next.open("depot", peers)
	var plan := next.take("depot", peers)
	next._rules.custom = plan["rules"]
	next._rules.next_match(null, plan["mode"])
	next.open("depot", peers)
	for option: Array in next.vote.options:
		if option[1] != "dom":
			return "this server only plays domination: %s" % [next.vote.options]
	return "" if next.take("depot", peers)["mode"] == "dom" else "the server's own mode was lost"


func test_in_a_room_the_first_to_join_sets_the_rules() -> String:
	var next := _server()
	next.hosted = true
	var peers := _people(2)
	var wanted := CustomPresets.build({"mode": "dom", "friendly": true, "rotate": false})
	next.propose(peers, 2, CustomCode.encode(wanted), 0.0)
	if peers[2].told != NextMatch.NOT_HOST or next.proposal.rules != null:
		return "only the host may set the rules"
	# 주인은 들어오자마자, 표 없이 정한다. 친구끼리라 아군 사격도 그대로다.
	next.propose(peers, 1, CustomCode.encode(wanted), 0.0)
	next.open("depot", peers)
	var plan := next.take("depot", peers)
	if plan["mode"] != "dom" or not plan["rules"].value("friendly"):
		return "the host's rules should be next without a vote: %s" % [plan]
	next._rules.custom = plan["rules"]
	next._rules.next_match(null, plan["mode"])
	next.open("depot", peers)
	if not NextMatch.same(next.take("depot", peers)["rules"], plan["rules"]):
		return "the host's rules should stay"
	# 주인이 나가면 다음 사람이 잇는다.
	peers.erase(1)
	next.propose(peers, 2, CustomCode.encode(CustomPresets.rules(4)), 1.0)
	return "" if next.proposal.rules != null and next.status_for(peers[2], "depot", peers)["host"][1] \
		else "the next in line should become the host"


func test_proposals_cannot_be_abused() -> String:
	var proposal := RulesProposal.new()
	var good := CustomCode.encode(CustomPresets.rules(3))
	var me := People.make({"joined": 100.0})
	# [시각, 코드, 있어야 할 답]
	var steps := [
		[110.0, good, RulesProposal.TOO_NEW], [140.0, "A9ZZ", RulesProposal.BAD_CODE],
		[141.0, good.repeat(50), RulesProposal.BAD_CODE], [142.0, good, ""],
		[143.0, good, RulesProposal.TAKEN],
	]
	for step: Array in steps:
		var told := proposal.submit(me, 7, step[1], step[0], 5)
		if told != step[2]:
			return "at %s the answer was '%s', not '%s'" % [step[0], told, step[2]]
	var entry := People.make()
	if not ServerDoor.may_ask(entry, "propose", 1.0) or ServerDoor.may_ask(entry, "propose", 1.1):
		return "requests should be rate limited"
	return ""


func test_nobody_can_hold_the_proposal_slot() -> String:
	var proposal := RulesProposal.new()
	var good := CustomCode.encode(CustomPresets.rules(3))
	var me := People.make({"joined": 100.0})
	proposal.submit(me, 7, good, 142.0, 5)
	proposal.leave(8)
	if proposal.rules == null:
		return "someone else leaving took the proposal away"
	proposal.leave(7)
	if proposal.rules != null:
		return "the proposal should go when its owner leaves"
	# 나갔다 들어와도 바로 또 낼 수 없고, 같은 사람은 몇 판 쉰다.
	if proposal.submit(People.make({"joined": 150.0}), 9, good, 190.0, 5) != RulesProposal.TOO_SOON:
		return "proposals should be spaced out"
	if proposal.submit(me, 7, good, 900.0, 6) != RulesProposal.RESTING:
		return "the same person should sit out"
	if not proposal.submit(me, 7, good, 900.0, 8).is_empty():
		return "after a few matches it should be allowed again"
	return ""


func test_proposed_rules_are_tamed() -> String:
	var values := {"mode": "surv", "allies": 5, "enemies": 3, "friendly": true,
		"frags": 99, "flashes": 99, "time": 1200, "gravity": 0.4}
	var tame := RulesProposal.tamed(CustomPresets.build(values))
	if bool(tame.value("friendly")) or int(tame.value("frags")) > 4 or int(tame.value("allies")) != 0:
		return "rules for strangers stayed wild: %s" % [tame.changes()]
	var long := RulesProposal.tamed(CustomPresets.build(values.merged({"mode": "tdm"}, true)))
	if int(long.value("time")) > 600:
		return "strangers should not get a match of %d s" % int(long.value("time"))
	if float(tame.value("gravity")) != 0.4 or not tame.custom:
		return "harmless rules should stay"
	if RulesProposal.bots_for(tame, 0) < 4 or RulesProposal.bots_for(CustomPresets.rules(0), 3) != 3:
		return "the number of bots is the server's to decide"
	return ""


## 물결 열 개는 봇 셋이 막아도 10분 가까이 걸리고, 막는 사람이 많으면 적도 많다. 서버의 시간 한도가 이기고 있는
## 팀을 지게 해서는 안 된다: 모르는 사람끼리도, 친구들의 방에서도, 누가 짧은 시간을 적어 보내도.
func test_survival_online_is_never_lost_on_the_clock() -> String:
	for time: int in [120, 600, 1200]:
		for room: bool in [false, true]:
			var wanted := CustomPresets.build({"mode": "surv", "time": time, "lives": 5})
			var tame := RulesProposal.tamed(wanted, room)
			if int(tame.value("time")) < 1200:
				return "a proposal of %d s gives survival %d s" % [time, int(tame.value("time"))]
			var sent: CustomRules = CustomCode.decode(CustomCode.encode(tame))
			if sent == null or int(sent.value("time")) != int(tame.value("time")):
				return "the clock did not reach the players"
	return ""


## 접속 시험의 봇은 상태가 온 틱에만 말한다(두 틱에 한 번). 어느 틱에 걸리든 1초에 한 번은 표를 보낸다.
func test_the_script_bot_votes_on_any_beat() -> String:
	for start: int in [1, 2]:
		var bot := ScriptBot.new("runner")
		bot.wants_vote = 1
		var votes: Array = []
		for tick in range(start, 181, 2):
			bot.speak({"options": [["depot", "tdm"], ["harbor", "dom"]], "mine": -1}, 50.0 + tick / 60.0,
				func(choice: int) -> void: votes.append(choice), Callable())
		if votes.size() < 2 or votes.size() > 4:
			return "3 s, starting at tick %d: %d votes" % [start, votes.size()]
	return ""
