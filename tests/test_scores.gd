extends RefCounted
## 점수판 점수와 목표 칸, 점령 기록, 판마다 초기화, 메달, 결과 화면 상위 3명.

const CallingCard := preload("res://game/core/calling_card.gd")
const DeathCard := preload("res://game/ui/hud/death_card.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const Medals := preload("res://game/match/medals.gd")
const Assists := preload("res://game/match/assists.gd")
const GoalXp := preload("res://game/match/goal_xp.gd")
const XpTracker := preload("res://game/match/xp_tracker.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const Authority := preload("res://game/net/authority.gd")
const Progression := preload("res://game/core/progression.gd")
const Scoreboard := preload("res://game/ui/hud/scoreboard.gd")
const ResultBanner := preload("res://game/ui/hud/result_banner.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")


class FakeMap:
	extends Node
	func capture_zones() -> Array:
		return [["A", Vector3(20.0, 0.0, 0.0)], ["B", Vector3.ZERO], ["C", Vector3(-20.0, 0.0, 0.0)]]


class FakeBody:
	extends RefCounted
	var alive := true
	var global_position := Vector3.ZERO


static func _entry(team: int, at: Vector3, entry_name: String) -> Participant:
	var body := FakeBody.new()
	body.global_position = at
	return People.make({
		"team": team, "player": body, "kills": 0, "deaths": 0, "kind": "bot", "name": entry_name,
	})


func test_score_counts_kills_and_objectives() -> String:
	var entry := People.make({"kills": 3, "deaths": 2, "captures": 1, "confirms": 2, "denies": 1,
		"hill_time": 10.6})
	var expected := (3 * Progression.KILL_XP + Progression.CAPTURE_XP + 2 * Progression.CONFIRM_XP
		+ Progression.DENY_XP + 53)
	if MatchScore.score_of(entry) != expected:
		return "score %d, expected %d" % [MatchScore.score_of(entry), expected]
	if MatchScore.objective_of(entry) != 1 + 2 + 1 + 10:
		return "objective %d" % MatchScore.objective_of(entry)
	MatchScore.reset(entry)
	if MatchScore.score_of(entry) != 0 or entry.kills != 0 or entry.deaths != 0:
		return "a new match should start every count at zero: %s" % [entry]
	if MatchScore.objective_title("dom") != "CAPS" or MatchScore.objective_title("tdm") != "":
		return "objective titles are wrong"
	return ""


func test_score_rows_sort_by_score_not_kills() -> String:
	var fragger := _entry(0, Vector3.ZERO, "FRAGGER")
	fragger.kills = 4
	var holder := _entry(1, Vector3.ZERO, "HOLDER")
	holder.kills = 2
	holder.captures = 2
	var rows := Authority.score_rows(People.crowd({1: fragger, 2: holder}))
	if int(rows[0][0]) != 2 or rows[0].size() != MatchScore.ROW_BADGE + 1:
		return "the objective player (600) should lead the kill player (400): %s" % [rows]
	if MatchScore.row_score(rows[0]) != 600 or MatchScore.row_objective(rows[0]) != 2:
		return "row score or objective is wrong: %s" % [rows[0]]
	# 예전 서버의 6칸 줄은 킬로 점수를 셈한다.
	if MatchScore.row_score([1, 0, 3, 1, false, "OLD"]) != 300:
		return "old rows should fall back to kills"
	return ""


func test_capturing_a_zone_credits_the_players_inside() -> String:
	var map := FakeMap.new()
	var rules := MatchRules.new()
	rules.setup("dom", map)
	var inside := _entry(0, Vector3(0.5, 0.0, 0.5), "INSIDE")
	var outside := _entry(0, Vector3(10.0, 0.0, 0.0), "OUTSIDE")
	var dead := _entry(0, Vector3.ZERO, "DEAD")
	(dead.player as FakeBody).alive = false
	var enemy := _entry(1, Vector3(-20.0, 0.0, 0.0), "ENEMY")
	var peers := People.crowd({1: inside, 2: outside, 3: dead, 4: enemy})
	var scores := [0, 0]
	var stats := {}
	for step in 80:
		rules.update(0.1, peers, scores, stats)
	map.free()
	if inside.captures != 1:
		return "the player on B should have one capture: %s" % [inside.captures]
	if outside.captures != 0 or dead.captures != 0:
		return "only living players inside the zone capture it"
	if enemy.captures != 1:
		return "the enemy alone on C should capture it once: %s" % [enemy.captures]
	return ""


func test_multi_kills_chain_inside_the_window() -> String:
	var medals := Medals.new()
	medals.reset()
	var got: Array = []
	got.append(medals.on_kill(1, 10, 0, 1, 0, -1, 1.0))
	got.append(medals.on_kill(1, 11, 0, 1, 0, -1, 2.5))
	got.append(medals.on_kill(1, 12, 0, 1, 0, -1, 5.0))
	got.append(medals.on_kill(1, 13, 0, 1, 0, -1, 20.0))
	if not got[0].has("FIRST BLOOD"):
		return "the first kill of a match is first blood: %s" % [got]
	if not got[1].has("DOUBLE KILL") or not got[2].has("TRIPLE KILL"):
		return "kills within the window should chain: %s" % [got]
	if not got[2].has("BERSERKER"):
		return "three kills without dying is berserker: %s" % [got]
	if got[3].has("DOUBLE KILL") or got[3].has("FIRST BLOOD"):
		return "a late kill should not chain: %s" % [got]
	return ""


func test_revenge_avenger_comeback_and_kingslayer() -> String:
	var medals := Medals.new()
	# 판 중간에 들어왔으니(reset 없음) 첫 킬 메달은 없다.
	medals.on_kill(20, 2, 1, 1, 0, -1, 0.0)
	for death in 3:
		medals.on_kill(20, 1, 1, 1, 0, -1, 1.0 + death)
	var revenge := medals.on_kill(1, 20, 0, 1, 0, 20, 10.0)
	if revenge.has("FIRST BLOOD"):
		return "joining mid-match should not give first blood"
	for medal: String in ["REVENGE", "COMEBACK", "KINGSLAYER"]:
		if not revenge.has(medal):
			return "missing %s in %s" % [medal, revenge]
	medals.on_kill(21, 3, 1, 1, 0, -1, 30.0)
	var avenge := medals.on_kill(1, 21, 0, 1, 0, -1, 32.0)
	if not avenge.has("AVENGER") or avenge.has("REVENGE"):
		return "killing a teammate's killer soon after is avenger: %s" % [avenge]
	medals.on_kill(22, 4, 1, 1, 0, -1, 40.0)
	if medals.on_kill(1, 22, 0, 1, 0, -1, 50.0).has("AVENGER"):
		return "avenger has a time limit"
	if Medals.xp_for("DOUBLE KILL") <= 0 or Medals.xp_for("NOT A MEDAL") != 0:
		return "medal xp lookup is wrong"
	return ""


func test_longshot_needs_a_far_gun_kill() -> String:
	var medals := Medals.new()
	if medals.on_kill_detail("gun", Medals.LONGSHOT_DISTANCE) != ["LONGSHOT"]:
		return "a gun kill at the longshot distance is a longshot"
	if not medals.on_kill_detail("gun", 12).is_empty():
		return "a close kill is not a longshot"
	if not medals.on_kill_detail("airstrike", 50).is_empty():
		return "only gun kills count as longshots"
	if medals.earned != 1:
		return "earned count is %d" % medals.earned
	return ""


func test_scoreboard_shows_score_and_objective_columns() -> String:
	var board := Scoreboard.new()
	var lines := [
		[0, "ME", 2, 1, true, false, 400, 1], [0, "MATE", 3, 0, false, true, 700, 2],
		[1, "THEM", 1, 2, false, true, 100, 0],
	]
	board.set_lines(lines, 0, "CAPS")
	var mine: VBoxContainer = board._columns[0]
	# 머리글, 칸 이름, 두 줄.
	if mine.get_child_count() != 4:
		board.free()
		return "own column should have header, headings and two rows"
	var first_row: Control = mine.get_child(2)
	var texts := _texts(first_row)
	board.free()
	if texts != ["MATE", "700", "3", "0", "0", "2"]:
		return "the higher score should be first with score and objective: %s" % [texts]
	return ""


## 사람의 줄에는 레벨과 칭호가 붙고 봇의 줄에는 붙지 않는다.
func test_levels_and_titles_show_next_to_people() -> String:
	var badge := CallingCard.pack(41, "IRONCLAD", "")
	var board := Scoreboard.new()
	board.set_lines([[0, "ME", 2, 1, true, false, 400, 1, 0, -1, badge],
		[0, "MATE", 3, 0, false, true, 700, 2, 0, -1, 0]], 0)
	var mine: VBoxContainer = board._columns[0]
	var rows := [_texts(mine.get_child(2)), _texts(mine.get_child(3))]
	board.free()
	if rows[0].has("41") or not rows[1].has("41") or not rows[1].has("IRONCLAD"):
		return "the rows show %s" % [rows]
	var rowed := [1, 0, 5, 1, false, "ACE", 900, 2, 0, 0, -1, badge]
	var banner := ResultBanner.new()
	banner.show_result("victory", 30, 20, MatchScore.podium([rowed], {}, 2))
	var plate := " ".join(PackedStringArray(_texts(banner._podium.get_child(0))))
	banner.free()
	if not plate.contains("LEVEL 41") or not plate.contains("IRONCLAD"):
		return "the MVP plate shows %s" % plate
	var card := DeathCard.new()
	card.show_killer("ACE", [1, "gun", 0, 50, 10, false, 1], Color.RED, badge)
	var killed := card._caption.text
	card.show_killer("BOT", [1, "gun", 0, 50, 10, false, 1])
	var by_bot := card._caption.text
	card.free()
	if not killed.contains("LEVEL 41  IRONCLAD") or by_bot != "KILLED BY":
		return "the kill cards show '%s' and '%s'" % [killed, by_bot]
	return ""


func test_result_banner_shows_the_podium() -> String:
	var rows := [
		[1, 0, 5, 1, false, "ACE", 900, 2], [2, 1, 3, 2, true, "BOT", 300, 0],
		[3, 0, 0, 4, true, "ZERO", 0, 0], [4, 1, 4, 0, true, "SECOND", 400, 0],
	]
	var podium := MatchScore.podium(rows, {1: "ACE"}, 1)
	if podium.size() != 3 or str(podium[0][0]) != "ACE" or not bool(podium[0][5]):
		return "podium should be the top three by score: %s" % [podium]
	if str(podium[1][0]) != "SECOND":
		return "second place is by score: %s" % [podium]
	var banner := ResultBanner.new()
	banner.show_result("victory", 30, 20, podium)
	var cards: HBoxContainer = banner._podium
	var count := cards.get_child_count()
	var first := _texts(cards.get_child(0))
	banner.free()
	if count != 3 or not first.has("MVP") or not first.has("ACE"):
		return "the banner should show three cards with the MVP first: %s" % [first]
	return ""


static func _texts(node: Node) -> Array:
	var found: Array = []
	for child in node.get_children():
		if child is Label:
			var text := (child as Label).text
			if text.length() > 1 or text.is_valid_int():
				found.append(text)
		found.append_array(_texts(child))
	return found


func test_assists_go_to_those_who_hurt_the_enemy_first() -> String:
	var victim := _entry(1, Vector3.ZERO, "VICTIM")
	var peers := People.crowd({
		1: _entry(0, Vector3.ZERO, "KILLER"), 2: _entry(0, Vector3.ZERO, "HELPER"),
		3: _entry(0, Vector3.ZERO, "SCRATCH"), 4: _entry(0, Vector3.ZERO, "LATE"),
		5: _entry(1, Vector3.ZERO, "MATE"), 6: victim,
	})
	Assists.note(victim, 4, 60.0, 0.0)
	Assists.note(victim, 2, 40.0, 14.0)
	Assists.note(victim, 2, 35.0, 15.0)
	Assists.note(victim, 3, 5.0, 15.0)
	Assists.note(victim, 5, 50.0, 15.0)
	Assists.note(victim, 1, 25.0, 16.0)
	Assists.settle(peers, 1, victim, 100.0, 16.0)
	for id: int in [1, 3, 4, 5]:
		if peers[id].assists != 0:
			return "%s should not get an assist" % peers[id].name
	if peers[2].assists != 1 or peers[2].assist_xp != 65:
		return "75 damage should be worth 65 points: %s" % [peers[2]]
	if MatchScore.score_of(peers[2]) != 65 or Assists.xp_for(0.0) != 25 or Assists.xp_for(2.0) != 75:
		return "assist points should count and stay between 25 and 75"
	# 같은 피해가 다음 목숨에 또 세지면 안 된다.
	Assists.settle(peers, 1, victim, 100.0, 17.0)
	return "" if peers[2].assists == 1 else "an old wound gave a second assist"


func test_goals_of_the_other_modes_pay() -> String:
	var resting := {"round": [2, 30, 0, true]}
	var fighting := {"round": [2, 31, 1, false]}
	if GoalXp.earned(fighting, resting, 0) != [[GoalXp.ROUND, "ROUND WON"]]:
		return "winning a round should pay"
	if not GoalXp.earned(fighting, resting, 1).is_empty() \
			or not GoalXp.earned(resting, resting, 0).is_empty():
		return "a round pays its winners once"
	if GoalXp.earned({"tier": 3}, {"tier": 4}, 0).size() != 1 \
			or not GoalXp.earned({"tier": 4}, {"tier": 3}, 0).is_empty() \
			or not GoalXp.earned({}, {"tier": 9}, 0).is_empty():
		return "only climbing a tier pays, and joining late does not"
	return "" if GoalXp.held_steps(9, 31) == 3 else "surviving pays every ten seconds"


func test_waves_and_assists_reach_the_tracker() -> String:
	var tracker := XpTracker.new(null, false)
	var rules := CustomPresets.rules(2)
	for number: int in [1, 2, 3]:
		tracker.follow(false, "defeat", 0, "surv", {"wave": [number, 0.0, 3, false, "X"]}, rules)
	var waves := tracker.earned_this_match
	tracker.on_assist(2, 100)
	var sources: Array = tracker.report()["sources"].map(func(row: Array) -> String: return row[0])
	if waves <= 0 or not sources.has("WAVE CLEARED") or not sources.has("ASSIST"):
		return "waves paid %d, sources %s" % [waves, sources]
	return ""
