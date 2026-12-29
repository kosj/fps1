extends RefCounted
## 맵의 짝 만들기(돌리기와 비추기), 비스듬히 놓은 상자, 땅을 판 바닥, 구역 이름 표시, 앞쪽 스폰의 몫과
## 목표에 맞춘 리스폰.

const ArenaBase := preload("res://maps/arena_base.gd")
const Pits := preload("res://maps/arena_pits.gd")
const Turned := preload("res://maps/turned.gd")
const Props := preload("res://game/world/props.gd")
const Sculpt := preload("res://game/world/sculpt.gd")
const AreaLabel := preload("res://game/ui/hud/area_label.gd")
const HillView := preload("res://game/match/hill_view.gd")
const SpawnPicker := preload("res://game/match/spawn_picker.gd")
const Hardpoint := preload("res://game/match/hardpoint.gd")
const Domination := preload("res://game/match/domination.gd")
const People := preload("res://tests/people.gd")


class Body:
	extends RefCounted
	var alive := true
	var global_position := Vector3.ZERO


class Rules:
	extends RefCounted
	var domination = null
	var hardpoint = null
	var behind := -1


## 뒤쪽 스폰 둘(x -10과 10)과 앞쪽 옆길의 스폰 하나씩을 가진 작은 맵.
static func _arena(reflect: bool) -> Node3D:
	var arena := ArenaBase.new()
	arena.reflect = reflect
	arena.home_zone = Vector3(-8.0, 0.0, 12.0)
	arena.half_spawns = [
		[Vector3(-10.0, 0.0, 34.0), 0.0], [Vector3(10.0, 0.0, 34.0), 0.0],
		[Vector3(24.0, 0.0, 20.0), 30.0, true],
	]
	arena.half_areas = [["S YARD", "N YARD", Vector3(-8.0, 1.5, 12.0), Vector3(10.0, 7.0, 10.0)]]
	return arena


func test_reflected_maps_keep_both_teams_on_the_same_side_lane() -> String:
	var turned := _arena(false)
	var flat := _arena(true)
	var from_turned: Transform3D = turned.spawn_point(5)
	var from_flat: Transform3D = flat.spawn_point(5)
	var message := ""
	if from_turned.origin.x != -24.0 or from_flat.origin.x != 24.0 or from_flat.origin.z != -20.0:
		message = "the second team's front spawn is at %s and %s" % [
			from_turned.origin, from_flat.origin]
	# 비춘 짝도 가운데를 향해 같은 만큼 비스듬히 선다.
	elif not (-from_flat.basis.z).is_equal_approx(flat.mirror(-flat.spawn_point(2).basis.z)):
		message = "the reflected spawn faces the wrong way: %s" % -from_flat.basis.z
	elif not flat.spawn_is_front(5) or flat.spawn_is_front(4):
		message = "front spawns are not told apart"
	elif flat.callout_at(Vector3(-8.0, 0.0, -12.0)) != "N YARD":
		message = "the reflected area has no name"
	turned.free()
	flat.free()
	return message


func test_reflected_props_and_shapes_are_not_inside_out() -> String:
	var pair := Props.mirrored([["drum", Vector3(2.0, 1.0, 5.0), 30.0]], true)
	if pair[1][1] != Vector3(2.0, 1.0, -5.0) or pair[1][2] != 150.0:
		return "expected the reflected twin, got %s" % [pair[1]]
	var arena := _arena(true)
	var work := Sculpt.new()
	for place: Transform3D in arena.twin_places():
		work.at(place)
		work.box(Vector3(3.0, 1.0, 6.0), Vector3(1.0, 2.0, 3.0), Color.WHITE)
	arena.free()
	# 고도는 시계 방향이 앞면이다: 세 점이 도는 방향이 법선과 반대여야 한다.
	for start in range(0, work._indices.size(), 3):
		var a: Vector3 = work._vertices[work._indices[start]]
		var b: Vector3 = work._vertices[work._indices[start + 1]]
		var c: Vector3 = work._vertices[work._indices[start + 2]]
		if (b - a).cross(c - a).dot(work._normals[work._indices[start]]) >= 0.0:
			return "triangle %d of the reflected box faces inwards" % (start / 3)
	return ""


## 비스듬히 놓은 상자: 충돌, 배치 목록, 미니맵이 읽는 꼭짓점이 같은 자리를 가리키고, 짝도 맞게 돈다.
func test_a_turned_box_is_the_same_box_everywhere() -> String:
	for reflect: bool in [false, true]:
		var arena := _arena(reflect)
		arena.half_boxes = [[Vector3(5.0, 0.5, 8.0), Vector3(4.0, 1.0, 1.0), "crate", 30.0]]
		arena.build_arena(Vector2(30.0, 40.0), 3.0, "quay_wall")
		var pair: Array = arena.layout_boxes.filter(func(box: Array) -> bool: return box[2] == "crate")
		var bodies := arena.find_children("*", "StaticBody3D", false, false)
		var message := "" if pair.size() == 2 else "expected the crate and its twin: %s" % [pair]
		for box: Array in pair:
			# 이 상자의 남동쪽 꼭짓점은 짝에서도 (비추었거나 돌린) 같은 꼭짓점이어야 한다.
			var tip := Turned.place_of(pair[0]) * Vector3(1.99, 0.0, 0.49)
			var want: Vector3 = tip if box == pair[0] else arena.mirror(tip)
			var gap := Turned.gap(box, want)
			if gap[gap.max_axis_index()] > 0.0:
				message = "the turned crate at %s does not reach %s" % [box[0], want]
			if not bodies.any(func(body: Node3D) -> bool:
				return body.transform.is_equal_approx(Turned.place_of(box))):
				message = "no body stands where the turned crate at %s is drawn" % box[0]
		arena.free()
		if message != "":
			return message
	var corners := Turned.corners_of([Vector3.ZERO, Vector3(2.0, 1.0, 4.0), "crate", 90.0])
	return "" if corners[0].is_equal_approx(Vector2(-2.0, 1.0)) else "wrong corners: %s" % [corners]


## 바닥 윗면의 높이를 상자에서 되찾는다. 바닥이 없으면 -INF.
static func _ground_at(parts: Dictionary, x: float, z: float) -> float:
	var top := -INF
	for box: Array in parts["ground"] + parts["bottom"]:
		var gap: Vector3 = (Vector3(x, 0.0, z) - box[0]).abs() - (box[1] as Vector3) * 0.5
		if gap.x < 0.0 and gap.z < 0.0:
			top = maxf(top, (box[0] as Vector3).y + (box[1] as Vector3).y * 0.5)
	return top


func test_dug_floor_has_no_holes_and_its_walls_reach_the_ground() -> String:
	var pits := [
		[Vector3(0.0, 0.0, 0.0), Vector2(12.0, 4.0), 1.8],
		[Vector3(5.0, 0.0, 6.0), Vector2(4.0, 10.0), 1.8],
	]
	var parts := Pits.dig(Vector2(30.0, 40.0), pits, 4.0, 0.2)
	for x in range(-14, 15):
		for z in range(-19, 20):
			var want := -Pits.depth_at(pits, x + 0.3, z + 0.3)
			var got := _ground_at(parts, x + 0.3, z + 0.3)
			if not is_equal_approx(got, want):
				return "the ground at (%d, %d) is at %.2f, wanted %.2f" % [x, z, got, want]
	for box: Array in parts["lining"]:
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		if not is_zero_approx(center.y + size.y * 0.5) or not is_equal_approx(size.y, 1.8):
			return "a pit wall does not span from the bottom to the ground: %s" % [box]
		# 두 구덩이가 이어진 자리는 길이므로 벽이 없어야 한다.
		if absf(center.x - 5.0) < 1.5 and absf(center.z - 2.0) < 0.3:
			return "a wall closes the way between two joined pits at %s" % center
	return ""


func test_area_names_stay_through_unnamed_gaps() -> String:
	var arena := _arena(true)
	var label := AreaLabel.new()
	label.show_name(AreaLabel.name_at(arena, Vector3(-8.0, 0.0, 12.0)))
	label.show_name(AreaLabel.name_at(arena, Vector3(28.0, 0.0, 0.0)))
	var kept := label.text
	label.show_name(AreaLabel.name_at(arena, Vector3(-8.0, 0.0, -12.0)))
	var next := label.text
	var hill := HillView.place_name(arena, ["2", Vector3(-8.0, 0.0, -12.0)])
	var plain := HillView.place_name(arena, ["B", Vector3(28.0, 0.0, 0.0)])
	label.free()
	arena.free()
	if kept != "S YARD" or next != "N YARD" or AreaLabel.name_at(null, Vector3.ZERO) != "":
		return "the callout went %s, then %s" % [kept, next]
	return "" if hill == "N YARD" and plain == "B" else "hills are called %s and %s" % [hill, plain]


## attempts번 태어나게 해 보고 스폰 번호마다 몇 번 나왔는지 센다. warm이면 판이 자리를 잡은 뒤다.
static func _picks(arena: Node3D, enemies: Array, aims: Array, warm: bool) -> Array:
	var peers := People.crowd({1: {"team": 0, "player": Body.new()}})
	peers[1].player.alive = false
	for at: Vector3 in enemies:
		var enemy := Body.new()
		enemy.global_position = at
		peers[peers.size() + 1] = People.make({"team": 1, "player": enemy})
	var counts := [0, 0, 0]
	for attempt in 40:
		var picker := SpawnPicker.new()
		picker.tick(60.0 if warm else 1.0)
		var at := picker.choose(arena, peers, 1, 0, false, aims).origin
		for index in 3:
			if at.is_equal_approx(arena.half_spawns[index][0]):
				counts[index] += 1
	return counts


func test_front_spawns_open_after_the_start_and_close_under_pressure() -> String:
	var arena := _arena(false)
	var far := [Vector3(0.0, 0.0, -30.0), Vector3(-6.0, 0.0, -30.0)]
	var early := _picks(arena, far, [], false)
	var later := _picks(arena, far, [], true)
	var pushed := _picks(arena, [Vector3(20.0, 0.0, 2.0), Vector3(24.0, 0.0, -2.0)], [], true)
	# 한 명이 24 m 앞에 있으면 뒤쪽 스폰(38 m 넘게 떨어짐)이 늘 낫다.
	var lone := _picks(arena, [Vector3(24.0, 0.0, -4.0)], [], true)
	arena.free()
	if lone[2] != 0:
		return "one enemy 24 m from the side lane should close it, got %s" % [lone]
	if early[2] != 0:
		return "nobody should start the match in the side lane, %d of 40 did" % early[2]
	if later[2] < 4:
		return "a safe side lane should be used, got %s" % [later]
	return "" if pushed[2] == 0 else "enemies at the exit should close it, got %s" % [pushed]


## 한 자리에서만 나오면 상대가 그 앞을 지킨다: 앞쪽 무리마다 몫이 있어야 한다.
func test_no_side_lane_gives_most_of_the_spawns() -> String:
	var arena := _arena(false)
	arena.half_spawns.append([Vector3(-26.0, 0.0, 18.0), 0.0, 2])
	arena.half_spawns.append([Vector3(-26.0, 0.0, 21.0), 0.0, 2])
	arena.half_spawns.append([Vector3(24.0, 0.0, 23.0), 0.0, true])
	var enemy := Body.new()
	enemy.global_position = Vector3(0.0, 0.0, -38.0)
	var peers := People.crowd({
		1: {"team": 0, "player": Body.new()}, 2: {"team": 1, "player": enemy},
	})
	var picker := SpawnPicker.new()
	picker.tick(60.0)
	var births: Array = []
	# 가진 거점이 옆길 바로 앞이라 늘 그 옆길로 끌리는 판이다.
	for turn in 60:
		picker.tick(4.0)
		var at := picker.choose(
			arena, peers, 1, 0, false, [[Vector3(24.0, 0.0, 8.0), SpawnPicker.HELD_BONUS]]
		).origin
		births.append(0 if at.z > 30.0 else (1 if at.x > 0.0 else 2))
	arena.free()
	for start in births.size() - 10:
		var window := births.slice(start, start + 10)
		for group: int in [1, 2]:
			if window.count(group) > 5:
				return "side lane %d gave %d of 10 spawns: %s" % [group, window.count(group), window]
	if births.count(1) < 15 or births.count(2) == 0:
		return "both side lanes should be used, the nearer one more: %s" % [births]
	return ""


func test_spawns_lean_towards_what_the_team_plays_for() -> String:
	var arena := _arena(false)
	var rules := Rules.new()
	rules.domination = Domination.new([
		["A", Vector3(-14.0, 0.0, 14.0)], ["B", Vector3.ZERO], ["C", Vector3(14.0, 0.0, -14.0)],
	])
	var message := ""
	if not SpawnPicker.goals(rules, 0).is_empty():
		message = "a team without flags has nothing to spawn near"
	rules.domination.owners[0] = 0
	var held := _picks(arena, [Vector3(0.0, 0.0, -40.0)], SpawnPicker.goals(rules, 0), true)
	if message.is_empty() and held[0] < 22:
		message = "spawns should lean to the held flag, got %s" % [held]
	rules.domination.capturing[0] = 1
	if message.is_empty() and not SpawnPicker.goals(rules, 0).is_empty():
		message = "a flag being taken is no place to spawn near"
	var hill := Hardpoint.new([["1", Vector3.ZERO], ["2", Vector3(9.0, 0.0, 9.0)]])
	rules.domination = null
	rules.hardpoint = hill
	hill.active = 0
	hill.time_left = 30.0
	var now: Vector3 = SpawnPicker.goals(rules, 1)[0][0]
	hill.time_left = 4.0
	var soon: Vector3 = SpawnPicker.goals(rules, 1)[0][0]
	arena.free()
	if message.is_empty() and (now != hill.centers[0] or soon != hill.centers[hill.next_zone()]):
		message = "hardpoint should aim at the open hill, then at the next one: %s, %s" % [now, soon]
	return message
