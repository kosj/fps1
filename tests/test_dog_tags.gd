extends RefCounted
## 킬 컨펌드: 군번줄 떨어뜨리기, 줍기(확인·거부), 사라지기, 봇 목표, 경기 규칙.

const DogTags := preload("res://game/match/dog_tags.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const MatchView := preload("res://game/net/match_view.gd")


class FakeMap:
	extends Node
	func capture_zones() -> Array:
		return [["A", Vector3(1.0, 0.0, 2.0)], ["B", Vector3.ZERO], ["C", Vector3(-1.0, 0.0, -2.0)]]


class FakeBody:
	extends RefCounted
	var alive := true
	var global_position := Vector3.ZERO


static func _entry(team: int, at: Vector3) -> Dictionary:
	var body := FakeBody.new()
	body.global_position = at
	return {"team": team, "player": body}


func test_enemy_tags_score_and_friendly_tags_deny() -> String:
	var tags := DogTags.new()
	var scores := [0, 0]
	var blue := _entry(0, Vector3(10.0, 0.0, 0.0))
	var red := _entry(1, Vector3(-10.0, 0.0, 0.0))
	var peers := {1: blue, 2: red}
	tags.drop(Vector3(10.5, 0.2, 0.0), 1)
	tags.drop(Vector3(-10.0, 0.2, 0.5), 1)
	tags.tick(peers, 0.1, scores)
	if scores != [1, 0]:
		return "blue picking up a red tag should score for blue, scores %s" % [scores]
	if int(blue.get("confirms", 0)) != 1 or int(red.get("denies", 0)) != 1:
		return "confirm and deny counts are wrong: %s %s" % [blue, red]
	if not tags.tags.is_empty() or tags.confirmed != 1 or tags.denied != 1:
		return "both tags should be gone"
	return ""


func test_the_dead_cannot_pick_up_and_tags_expire() -> String:
	var tags := DogTags.new()
	var scores := [0, 0]
	var blue := _entry(0, Vector3.ZERO)
	(blue["player"] as FakeBody).alive = false
	tags.drop(Vector3.ZERO, 1)
	tags.tick({1: blue}, 1.0, scores)
	if tags.tags.size() != 1 or scores != [0, 0]:
		return "a dead player picked up a tag"
	tags.tick({1: blue}, DogTags.LIFETIME, scores)
	if not tags.tags.is_empty():
		return "an old tag should disappear"
	return ""


func test_tags_out_of_reach_stay_and_bots_chase_near_ones() -> String:
	var tags := DogTags.new()
	tags.drop(Vector3(0.0, 0.0, 12.0), 0)
	tags.drop(Vector3(0.0, 0.0, 30.0), 0)
	var far := _entry(1, Vector3(0.0, 0.0, 2.0))
	tags.tick({1: far}, 0.1, [0, 0])
	if tags.tags.size() != 2:
		return "tags 10 m away were picked up"
	var goals := tags.objectives_for(1, Vector3.ZERO)
	if goals != [Vector3(0.0, 0.0, 12.0)]:
		return "a bot should head for the nearest tag in reach, got %s" % [goals]
	if not tags.objectives_for(1, Vector3(0.0, 0.0, -40.0)).is_empty():
		return "tags beyond reach should not pull bots"
	return ""


func test_rules_score_kills_by_mode() -> String:
	var killer := {"team": 1}
	var victim := {"team": 0}
	var tdm := MatchRules.new()
	tdm.setup("tdm", null)
	var scores := [0, 0]
	tdm.on_kill(scores, killer, victim, Vector3.ZERO)
	if scores != [0, 1]:
		return "team deathmatch should score the kill: %s" % [scores]
	var kc := MatchRules.new()
	kc.setup("kc", null)
	scores = [0, 0]
	kc.on_kill(scores, killer, victim, Vector3(1.0, 0.0, 2.0))
	if scores != [0, 0] or kc.tags.tags.size() != 1 or kc.score_limit() != 25:
		return "kill confirmed should drop a tag instead of scoring"
	var status := kc.tag_status({"confirms": 2})
	if (status[0] as Array).size() != 1 or int(status[1]) != 2:
		return "tag status is wrong: %s" % [status]
	var dom := MatchRules.new()
	dom.setup("dom", null)
	if dom.mode != "tdm" or dom.objective() != null or not dom.zone_state().is_empty():
		return "domination without zones should fall back to team deathmatch"
	return ""


func test_public_server_rotates_modes_against_maps() -> String:
	# 맵이나 방식 수가 바뀌어도 처음 세 판은 팀 데스매치, 점령전, 킬 컨펌드다.
	var order: Array = []
	for index in 3:
		order.append(MatchRules.rotation_mode(index))
	if order != ["tdm", "dom", "kc"]:
		return "rotation starts with %s" % [order]
	# 맵 수와 방식 수가 어떻든 맵마다 모든 방식을 한 번씩 하고, 같은 방식이 연달아 나오지 않는다.
	for counts: Array in [[3, 3], [4, 3], [3, 4], [4, 4], [5, 4], [6, 4], [5, 5]]:
		var problem := _rotation_problem(counts[0], counts[1])
		if not problem.is_empty():
			return problem
	return ""


static func _rotation_problem(maps: int, modes: int) -> String:
	var seen := {}
	var last := -1
	for index in maps * modes:
		var slot := MatchRules.rotation_slot(index, maps, modes)
		if slot == last:
			return "%d maps x %d modes repeats a mode at match %d" % [maps, modes, index]
		last = slot
		seen["%d:%d" % [index % maps, slot]] = true
	if seen.size() != maps * modes:
		return "%d maps x %d modes misses some pairs: %s" % [maps, modes, seen.keys()]
	return ""


func test_rotation_advances_only_when_asked() -> String:
	var rules := MatchRules.new()
	rules.setup("rotate", null)
	if not rules.rotating or rules.mode != "tdm":
		return "rotation should start with team deathmatch"
	rules.next_match(null)
	rules.next_match(null)
	if rules.mode != "kc" or rules.tags == null or rules.match_index != 2:
		return "the third match should be kill confirmed, got %s" % rules.mode
	var fixed := MatchRules.new()
	fixed.setup("kc", null)
	fixed.next_match(null)
	if fixed.mode != "kc":
		return "a chosen mode must not rotate"
	return ""


func test_the_view_follows_the_mode_when_it_changes() -> String:
	var view := MatchView.new()
	var parent := Node.new()
	var map := FakeMap.new()
	var message := ""
	view.show_zones(parent, null, map, [[0, 0.0, -1], [-1, 0.0, -1], [1, 0.0, -1]])
	view.show_tags(parent, null, [[[3, Vector3.ZERO, 1]], 0, 0])
	if parent.get_child_count() != 4:
		message = "expected three zone markers and a tag, got %d" % parent.get_child_count()
	view.show_zones(parent, null, map, [])
	view.show_tags(parent, null, [])
	if message.is_empty() and (view.get("_domination") or view.get("_kill_confirmed")):
		message = "the view kept the old mode after the server switched"
	var queued := 0
	for child in parent.get_children():
		if child.is_queued_for_deletion():
			queued += 1
	if message.is_empty() and queued != 4:
		message = "old zone and tag markers should be removed, %d of 4 were" % queued
	parent.free()
	map.free()
	return message
