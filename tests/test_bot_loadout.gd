extends RefCounted
## 봇의 총 나누기: 두 팀이 같은 총을 받는지, 주무기 여섯이 두세 판 안에 모두 나오는지, 판마다 바뀌는지,
## 거듭 쓰러지면 다른 총을 드는지, 규칙이 무기를 정하는 방식에서는 건드리지 않는지.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const BotLoadout := preload("res://game/bots/bot_loadout.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Participant := preload("res://game/net/participant.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const People := preload("res://tests/people.gd")
const SHOTGUN := 2


class FakePlayer:
	var alive := true

	func set_primary(_code: int) -> void:
		pass


## 두 팀에 봇을 size명씩. solo면 저마다 다른 팀.
static func _peers(size: int, solo := false) -> Dictionary[int, Participant]:
	var peers := People.crowd({1: _entry(0, null)})
	for index in size * 2:
		peers[1000 + index] = _entry(index + 1 if solo else index % 2, CombatBot.new(index))
	return peers


static func _entry(team: int, bot: CombatBot) -> Participant:
	return People.make({
		"team": team, "bot": bot, "player": FakePlayer.new(), "swap_left": 0.0, "kills": 0,
		"deaths": 0,
	})


static func _rules(mode := "tdm") -> MatchRules:
	var rules := MatchRules.new()
	rules.setup(mode, null)
	return rules


## 팀 -> 봇들이 든 총(차례대로).
static func _guns(peers: Dictionary[int, Participant]) -> Dictionary:
	var found := {}
	for id: int in peers:
		if peers[id].bot != null:
			var team := peers[id].team
			found[team] = found.get(team, []) + [Attachments.primary_of(peers[id].primary)]
	return found


func test_every_primary_shows_up_within_two_matches() -> String:
	for number in 20:
		for wide: bool in [false, true]:
			var kit := BotLoadout.new(str(number))
			var peers := _peers(3)
			var seen := {}
			for game in 2:
				kit.deal(peers, _rules(), wide, true)
				var guns := _guns(peers)
				if guns[0] != guns[1]:
					return "the teams carry different guns: %s" % guns
				for id: int in guns[0]:
					seen[id] = true
			if seen.size() != Armory.PRIMARIES.size():
				return "seed %d: two matches of 3 v 3 showed only %s" % [number, seen.keys()]
			if not peers[1].kit.is_empty():
				return "a person was handed a bot's gun"
	return ""


func test_guns_change_between_matches_and_shotguns_are_rarer_on_wide_maps() -> String:
	var kit := BotLoadout.new("7")
	var peers := _peers(6)
	var first: Array = []
	var changed := false
	var shotguns := {false: 0, true: 0}
	for wide: bool in [false, true]:
		for game in 12:
			kit.deal(peers, _rules(), wide, true)
			var guns: Array = _guns(peers)[0]
			changed = changed or not first.is_empty() and guns != first
			first = guns
			shotguns[wide] += guns.count(SHOTGUN)
			if not wide and guns.count(SHOTGUN) != 1:
				return "6 v 6 should carry each primary once: %s" % [guns]
	if not changed:
		return "the same bots carried the same guns in every match"
	if shotguns[true] < 4 or shotguns[true] > 9:
		return "12 wide matches gave %d shotguns, about half of 12 expected" % shotguns[true]
	return ""


func test_two_dry_lives_switch_to_the_second_gun() -> String:
	var kit := BotLoadout.new("3")
	var peers := _peers(1)
	kit.deal(peers, _rules(), false, true)
	var entry: Participant = peers[1000]
	entry.kit = [0, 7]
	entry.primary = 0
	var before := entry.primary
	entry.deaths = 1
	kit.reconsider(entry, _rules())
	if entry.primary != before:
		return "one death should not change the gun"
	entry.kills = 1
	entry.deaths = 2
	kit.reconsider(entry, _rules())
	entry.deaths = 3
	kit.reconsider(entry, _rules())
	if entry.primary != before:
		return "a kill should earn the gun two more lives"
	entry.deaths = 4
	kit.reconsider(entry, _rules("gun"))
	if entry.primary != before:
		return "gun game decides the weapon itself"
	kit.reconsider(entry, _rules())
	if Attachments.primary_of(entry.primary) == Attachments.primary_of(before):
		return "two lives without a kill should bring the other gun"
	entry.kit = [SHOTGUN, 0]
	entry.primary = SHOTGUN
	entry.deaths = 5
	kit.reconsider(entry, _rules())
	return "" if entry.primary == 0 else "one dry life is enough to put a shotgun away"


func test_a_bot_that_joins_late_leaves_the_others_alone() -> String:
	var kit := BotLoadout.new("5")
	var peers := _peers(4, true)
	var rules := _rules("ffa")
	kit.deal(peers, rules, false, true)
	var before := _guns(peers)
	peers[2000] = _entry(30, CombatBot.new(1))
	kit.deal(peers, rules, false, false)
	var after := _guns(peers)
	if not after.has(30):
		return "the new bot has no gun"
	after.erase(30)
	return "" if after == before else "the others were given new guns in the middle of a match"
