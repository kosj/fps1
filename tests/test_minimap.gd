extends RefCounted
## 미니맵: 좌표 변환(앞쪽이 위), 적은 쏠 때만 보이기, 지도 이미지 굽기.

const Minimap := preload("res://game/ui/hud/minimap.gd")
const HALF := Vector2(80.0, 80.0)


func test_what_is_ahead_is_drawn_above_the_center() -> String:
	# yaw 0이면 -Z를 본다. 앞 10 m는 위, 오른쪽(+X)은 오른쪽.
	var ahead := Minimap.to_screen(Vector2(0.0, -10.0), Vector2.ZERO, 0.0, 3.0, HALF)
	var right := Minimap.to_screen(Vector2(10.0, 0.0), Vector2.ZERO, 0.0, 3.0, HALF)
	if not ahead.is_equal_approx(Vector2(80.0, 50.0)):
		return "ahead landed at %s" % ahead
	if not right.is_equal_approx(Vector2(110.0, 80.0)):
		return "right landed at %s" % right
	return ""


func test_the_map_turns_with_the_player() -> String:
	# 왼쪽으로 90도 돌면(yaw = PI/2) -X가 앞이다. 서 있는 자리도 가운데로 옮긴다.
	var center := Vector2(5.0, 5.0)
	var ahead := Minimap.to_screen(Vector2(-5.0, 5.0), center, PI / 2.0, 3.0, HALF)
	var behind := Minimap.to_screen(Vector2(15.0, 5.0), center, PI / 2.0, 3.0, HALF)
	if not ahead.is_equal_approx(Vector2(80.0, 50.0)):
		return "ahead landed at %s" % ahead
	if not behind.is_equal_approx(Vector2(80.0, 110.0)):
		return "behind landed at %s" % behind
	return ""


func test_enemies_show_only_when_they_fire() -> String:
	var minimap := Minimap.new()
	var message := ""
	var enemy := [7, Vector3(3.0, 0.0, 4.0), 0.0, false, true, 0]
	var ally := [8, Vector3(1.0, 0.0, 1.0), 0.0, true, true, 500]
	minimap.set_others([enemy, ally])
	var pings: Dictionary = minimap.get("_pings")
	if not pings.is_empty():
		message = "an enemy showed up before firing"
	enemy[5] = 900
	ally[5] = 900
	minimap.set_others([enemy, ally])
	pings = minimap.get("_pings")
	if message.is_empty() and (pings.size() != 1 or not pings.has(7)):
		message = "firing did not reveal the enemy: %s" % [pings]
	ally[4] = false
	minimap.set_others([enemy, ally])
	if message.is_empty() and (minimap.get("_deaths") as Array).size() != 1:
		message = "a fallen ally left no marker"
	minimap.free()
	return message


func test_layout_image_draws_walls_over_the_ground() -> String:
	var arena := Vector2(20.0, 30.0)
	var wall := [Vector3(2.0, 1.5, -4.0), Vector3(2.0, 3.0, 2.0), "concrete"]
	var crate := [Vector3(-5.0, 0.5, 6.0), Vector3(2.0, 1.0, 2.0), "crate"]
	var roof := [Vector3(-5.0, 3.2, 6.0), Vector3(6.0, 0.3, 6.0), "roof"]
	var image := Minimap.layout_image(arena, [wall, roof, crate])
	var origin := Minimap.image_origin(arena)
	var expected := Vector2i((arena + Vector2.ONE * Minimap.IMAGE_MARGIN * 2.0) * Minimap.IMAGE_PPM)
	if image.get_size() != expected:
		return "image is %s, expected %s" % [image.get_size(), expected]
	var probes := [
		[Vector2(2.0, -4.0), Minimap.WALL, "wall"],
		[Vector2(-5.0, 6.0), Minimap.COVER, "crate under the roof"],
		[Vector2(-7.5, 8.5), Minimap.ROOF, "roof"],
		[Vector2(7.0, 11.0), Minimap.GROUND, "ground"],
		[Vector2(8.0, 11.0), Minimap.GRID, "grid line"],
	]
	for probe: Array in probes:
		var pixel := Vector2i(((probe[0] as Vector2) - origin) * Minimap.IMAGE_PPM)
		var color := image.get_pixelv(pixel)
		var want: Color = probe[1]
		var off := Vector4(color.r - want.r, color.g - want.g, color.b - want.b, color.a - want.a)
		if off.abs()[off.abs().max_axis_index()] > 0.01:
			return "%s pixel is %s" % [probe[2], color]
	if image.get_pixel(0, 0).a > 0.0:
		return "outside the arena should be clear"
	return ""


func test_layout_image_draws_a_turned_box_turned() -> String:
	var arena := Vector2(20.0, 30.0)
	var wall := [Vector3(0.5, 1.5, 0.5), Vector3(8.0, 3.0, 1.0), "container", 45.0]
	var image := Minimap.layout_image(arena, [wall])
	var origin := Minimap.image_origin(arena)
	# 위에서 보아 시계 반대 방향으로 돌린 것이라 +x 끝이 -z 쪽으로 간다.
	for probe: Array in [[Vector2(2.9, -1.9), true], [Vector2(-1.9, 2.9), true],
			[Vector2(2.9, 2.9), false], [Vector2(3.9, 0.6), false]]:
		var color := image.get_pixelv(Vector2i(((probe[0] as Vector2) - origin) * Minimap.IMAGE_PPM))
		if (absf(color.r - Minimap.WALL.r) + absf(color.a - Minimap.WALL.a) < 0.02) != probe[1]:
			return "the turned box is drawn wrong at %s: %s" % [probe[0], color]
	return ""


func test_zone_badges_at_the_edge_do_not_overlap() -> String:
	# B와 C가 같은 쪽 밖에 있으면 둘 다 오른쪽 가장자리로 붙는다. 가까운 B가 제자리, C는 비킨다.
	var area := Vector2(120.0, 120.0)
	var points := [Vector2(60.0, 60.0), Vector2(150.0, 60.0), Vector2(260.0, 60.0)]
	var spots := Minimap.badge_spots(points, area, 11.0, 9.0)
	if not spots[0][1] or spots[1][1] or spots[2][1]:
		return "inside flags are wrong: %s" % [spots]
	var b: Vector2 = spots[1][0]
	var c: Vector2 = spots[2][0]
	if not b.is_equal_approx(Vector2(109.0, 60.0)):
		return "B should sit on the right edge, got %s" % b
	if b.distance_to(c) < 19.0 or not is_equal_approx(c.x, 109.0):
		return "C overlaps B or left the edge: %s" % c
	return ""


func test_zone_badges_beyond_one_corner_stay_apart() -> String:
	# 셋이 같은 구석 밖에 있고 그 구석에 UAV 글자가 있어도, 저마다 다른 가장자리 자리에 놓인다.
	var area := Vector2(120.0, 120.0)
	var tag := Rect2(6.0, 6.0, 40.0, 19.0)
	for corner: Vector2 in [Vector2(-40.0, -30.0), Vector2(160.0, -30.0), Vector2(150.0, 170.0)]:
		var points := [corner, corner * 1.1, corner * 1.2]
		var spots := Minimap.badge_spots(points, area, 11.0, 9.0, tag)
		for index in 3:
			var at: Vector2 = spots[index][0]
			if tag.has_point(at):
				return "a badge covers the UAV tag: %s" % at
			for other in index:
				if at.distance_to(spots[other][0]) < 19.0:
					return "badges beyond the corner %s overlap: %s" % [corner, spots]
	return ""


func test_uav_sweep_reveals_every_enemy_and_jamming_is_reported() -> String:
	var minimap := Minimap.new()
	var message := ""
	var rows := [
		[7, Vector3(3.0, 0.0, 4.0), 0.0, false, true, 0],
		[9, Vector3(-30.0, 0.0, 10.0), 0.0, false, true, 0],
		[8, Vector3(1.0, 0.0, 1.0), 0.0, true, true, 0],
	]
	minimap.set_others(rows)
	minimap.set_radar(true, false)
	minimap.call("_process", 0.05)
	var pings: Dictionary = minimap.get("_pings")
	if pings.size() != 2 or not pings.has(7) or not pings.has(9):
		message = "a UAV sweep should show both enemies and no allies: %s" % [pings]
	minimap.set_radar(false, true)
	if message.is_empty() and not minimap.get("_jammed"):
		message = "jamming was not kept"
	minimap.free()
	return message
