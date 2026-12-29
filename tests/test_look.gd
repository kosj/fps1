extends RefCounted
## 맵의 겉모양 검사: 소품과 자국이 제자리에 있는지, 쓰는 소품이 꾸러미에 있는지, 빛 볼륨의 열쇠.
## 소품에는 충돌이 없으므로 길 한가운데에 서거나 엄폐물을 높여 보이게 하면 안 된다.

const ImpactKinds := preload("res://game/fx/impact_kinds.gd")
const Props := preload("res://game/world/props.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const ContainerMarks := preload("res://game/world/container_marks.gd")
const Sculpt := preload("res://game/world/sculpt.gd")
const Rooms := preload("res://game/world/rooms.gd")
const CompoundRooms := preload("res://maps/compound/compound_rooms.gd")
const DepotRooms := preload("res://maps/depot/depot_rooms.gd")
const Ridge := preload("res://maps/outpost/outpost_rocks.gd")
const Masonry := preload("res://game/world/masonry.gd")
const OutpostDecor := preload("res://maps/outpost/decor_outpost.gd")
const ArenaBase := preload("res://maps/arena_base.gd")
const Turned := preload("res://maps/turned.gd")
const ZoneMarker := preload("res://game/match/zone_marker.gd")
const MAPS := ["depot", "compound", "outpost", "harbor", "refinery"]
## 이보다 낮은 상자는 넘겨다보는 엄폐물이다. 위에 얹는 소품은 LOW_ITEM보다 얇아야 한다.
const COVER_TOP := 2.3
const LOW_ITEM := 0.2
## 이보다 높은 곳은 지붕 위라 아무 데나 놓아도 된다(박공지붕은 상자 목록에 없다).
const ROOFTOP := 6.0
## 벽에 붙은 소품이 길로 나올 수 있는 깊이. 군인의 반지름(0.4 m)보다 조금 깊은 데까지만.
const REACH := 0.55


func test_props_lean_on_walls_or_sit_on_boxes() -> String:
	for map_name: String in MAPS:
		var map := _map(map_name)
		var boxes := _boxes(map)
		var faults: PackedStringArray = []
		for item: Array in _items(map_name, "HALF"):
			var fault := _prop_fault(item, boxes, map.ARENA)
			if fault != "":
				faults.append("%s at %s %s" % [item[0], item[1], fault])
		map.free()
		if not faults.is_empty():
			return "%s: %s" % [map_name, "; ".join(faults)]
	return ""


func test_marks_lie_on_their_surface() -> String:
	for map_name: String in MAPS:
		var map := _map(map_name)
		var boxes := _boxes(map)
		var faults: PackedStringArray = []
		for item: Array in _items(map_name, "HALF_MARKS"):
			if not (item[0] in Props.MARKS or Props.WET.has(item[0])):
				faults.append("no mark named %s" % item[0])
			elif not _mark_shows(item, boxes, map.ARENA):
				faults.append("%s at %s is off its surface" % [item[0], item[1]])
		map.free()
		if not faults.is_empty():
			return "%s: %s" % [map_name, "; ".join(faults)]
	return ""


func test_mirrored_items_turn_half_way_round() -> String:
	var all := Props.mirrored([["drum", Vector3(2.0, 1.0, 5.0), 30.0]])
	if all.size() != 2 or all[1][1] != Vector3(-2.0, 1.0, -5.0) or all[1][2] != 210.0:
		return "expected the pair turned by 180 degrees, got %s" % [all]
	return ""


func test_layout_hash_changes_with_boxes_and_sun() -> String:
	var boxes := [[Vector3.ZERO, Vector3.ONE, "crate"]]
	var first := WorldLight.layout_hash(boxes, Vector3.UP)
	var moved := [[Vector3(0.1, 0.0, 0.0), Vector3.ONE, "crate"]]
	if first == WorldLight.layout_hash(moved, Vector3.UP):
		return "moving a box must change the hash"
	if first == WorldLight.layout_hash(boxes, Vector3.BACK):
		return "turning the sun must change the hash"
	if first == WorldLight.layout_hash([boxes[0] + [20.0]], Vector3.UP):
		return "turning a box must change the hash"
	return ""


## 스텐실 한 장에 모은 칸끼리 겹치면 회사 이름 옆에 엉뚱한 조각이 함께 찍힌다.
func test_container_stencils_do_not_overlap() -> String:
	var cells: Dictionary = ContainerMarks.CELLS.duplicate()
	for row: Array in [
		[ContainerMarks.PAIR, ContainerMarks.PAIRS, 1], [ContainerMarks.TYPE, ContainerMarks.TYPES, 1],
		[ContainerMarks.OWNER, ContainerMarks.LOGOS, 1], [ContainerMarks.NUM, 5, 2],
	]:
		var first: Rect2 = row[0]
		cells["row %s" % first] = Rect2(first.position, first.size * Vector2(row[1], row[2]))
	var names: Array = cells.keys()
	var sheet := Rect2(Vector2.ZERO, Image.load_from_file(
		ProjectSettings.globalize_path(ContainerMarks.ATLAS)).get_size())
	for index in names.size():
		var cell: Rect2 = cells[names[index]]
		if not sheet.encloses(cell):
			return "%s leaves the sheet" % names[index]
		for other in range(index + 1, names.size()):
			if cell.intersects(cells[names[other]]):
				return "%s overlaps %s" % [names[index], names[other]]
	return ""


## 나란히 놓인 컨테이너가 같은 회사, 같은 번호이면 찍어낸 것처럼 보인다.
func test_neighbouring_containers_carry_different_names() -> String:
	for title: String in ["depot", "harbor", "compound", "outpost", "refinery"]:
		var placed: Array = []
		for box: Array in _boxes(_map(title)):
			if not str(box[2]).begins_with("container"):
				continue
			var chosen := ContainerMarks.pick(box[0], placed)
			for other: Array in placed:
				var away: float = (box[0] as Vector3).distance_to(other[0])
				if other[2] == chosen[2]:
					return "%s: two containers carry the number %d" % [title, chosen[2]]
				if other[1] == chosen[1] and away < 4.0:
					return "%s: same company %.1f m apart at %s" % [title, away, box[0]]
			placed.append(chosen)
	return ""


## 깎은 상자와 등 유리의 면이 하나라도 안을 보면 그 자리가 뚫려 보인다.
func test_bevelled_boxes_and_lenses_face_out() -> String:
	var center := Vector3(3.0, 1.0, -2.0)
	var box := Sculpt.new()
	box.bevelled(center, Vector3(2.0, 0.7, 1.5), 0.08, Color.WHITE)
	var glass := Sculpt.new()
	glass.lens(center, Vector3.BACK, 0.1, Color.WHITE)
	for work: Sculpt in [box, glass]:
		var arrays := work.arrays()
		var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for index in range(0, order.size(), 3):
			var a := spots[order[index]]
			var b := spots[order[index + 1]]
			var c := spots[order[index + 2]]
			# 고도는 시계 방향이 앞면이다.
			var out := (c - a).cross(b - a)
			var middle := (a + b + c) / 3.0 - center
			if out.length() < 0.0000001:
				continue
			if out.dot(middle) <= 0.0 or out.dot(normals[order[index]]) <= 0.0:
				return "a face at %s looks inwards" % middle
	return ""


## 방 안의 덧칠은 방을 바라보는 면에만, 방 안에서만 입힌다. 바깥 면과 문틀은 원래 재질이다.
func test_room_paint_covers_only_the_inside() -> String:
	var area := AABB(Vector3(-2.0, 0.0, -3.0), Vector3(4.0, 3.0, 6.0))
	# x = 2에 선 벽. 방보다 길어 양끝이 밖으로 나간다.
	var faces := Rooms.faces(area, Vector3(2.2, 1.5, 0.0), Vector3(0.4, 3.0, 9.0))
	if faces.size() != 1:
		return "one wall of the room gave %d faces" % faces.size()
	var low: Vector3 = faces[0][1]
	var high: Vector3 = faces[0][2]
	if faces[0][0] != Vector3.LEFT or low.z != -3.0 or high.z != 3.0:
		return "the face looks %s from %s to %s" % faces[0]
	if not is_equal_approx(low.x, 2.0) or not is_equal_approx(high.x, 2.0):
		return "the paint floats off the wall at x %.2f" % low.x
	# 방 한가운데의 칸막이는 네 면이 다 보인다. 방 밖의 벽은 하나도 보이지 않는다.
	if Rooms.faces(area, Vector3(0.0, 1.5, 0.0), Vector3(0.4, 3.0, 2.0)).size() != 4:
		return "a partition shows all four sides"
	if not Rooms.faces(area, Vector3(5.0, 1.5, 0.0), Vector3(0.4, 3.0, 2.0)).is_empty():
		return "a wall outside was painted"
	return ""


## Compound의 테두리, 선반, 자루, 홈통은 맵의 벽에 붙어 있어야 한다(맵을 고치면 여기서 걸린다).
func test_compound_fittings_hang_on_walls() -> String:
	var map := _map("compound")
	var boxes := _boxes(map)
	var faults: PackedStringArray = []
	for hole: Array in CompoundRooms.HOLES:
		var place := Transform3D(Basis(Vector3.UP, deg_to_rad(hole[2])), hole[0])
		var side := (hole[1] as Vector2).x * 0.5
		if _solid(place * Vector3(0, 0, -0.2), boxes, map.ARENA):
			faults.append("hole %s is walled up" % hole[0])
		for x: float in [-side - 0.08, side + 0.08]:
			if not _solid(place * Vector3(x, 0, -0.2), boxes, map.ARENA):
				faults.append("hole %s has no wall beside it" % hole[0])
	var hung := []
	for item: Array in CompoundRooms.SHELVES + CompoundRooms.SPOUTS:
		hung.append([item[0], item[-1]])
	for row: Array in CompoundRooms.SACKS:
		hung.append([(row[0] as Vector3) + Vector3.UP * 0.2, row[1]])
	for item: Array in hung:
		var place := Transform3D(Basis(Vector3.UP, deg_to_rad(item[1])), item[0])
		var back := _solid(place * Vector3(0, -0.1, -0.1), boxes, map.ARENA)
		if not back or _solid(place * Vector3(0, -0.1, 0.12), boxes, map.ARENA):
			faults.append("%s is off its wall" % item[0])
	map.free()
	return "; ".join(faults)


## 상자의 겉모습을 대신하는 가구는 그 상자와 크기가 같고, 벽에 붙인 가구는 문과 창을 막지 않는다.
func test_furniture_stands_in_for_boxes_or_hugs_a_wall() -> String:
	var faults: PackedStringArray = []
	var cabin: Array = OutpostDecor.WALL_BUNKS.duplicate()
	cabin.append(OutpostDecor.COATS)
	for look: Array in [
		["outpost", [OutpostDecor.BUNK, OutpostDecor.STOVE, OutpostDecor.SHELF], cabin],
		["compound", CompoundRooms.FURNITURE, CompoundRooms.CUSHIONS],
	]:
		var map := _map(look[0])
		var boxes := _boxes(map)
		for item: Array in look[1]:
			var middle: Vector3 = item[0] + Vector3.UP * (item[1] as Vector3).y * 0.5
			var twin: bool = map.half_boxes.any(func(box: Array) -> bool:
				return middle.is_equal_approx(box[0]) and (item[1] as Vector3).is_equal_approx(box[1]))
			if not twin:
				faults.append("%s: no box under the furniture at %s" % [look[0], item[0]])
		for row: Array in look[2]:
			var place := Transform3D(Basis(Vector3.UP, deg_to_rad(row[1])), row[0])
			var side: float = {2: 0.64, 3: 0.96, 4: 1.28}[row[2]]
			for x: float in [-side, 0.0, side]:
				for y: float in [0.3, 1.0]:
					if not _solid(place * Vector3(x, y, -0.1), boxes, map.ARENA):
						faults.append("%s: a gap behind the furniture at %s" % [look[0], row[0]])
				if _solid(place * Vector3(x, 0.3, 0.2), boxes, map.ARENA):
					faults.append("%s: furniture stuck in a box at %s" % [look[0], row[0]])
		map.free()
	return "; ".join(faults)


func test_depot_shelves_are_found_in_the_layout() -> String:
	var map := _map("depot")
	var boxes: Array = map.half_boxes.duplicate()
	map.free()
	var racks := DepotRooms.racks(boxes)
	if racks.is_empty():
		return "no shelf in the warehouse or the office"
	for rack: Array in racks:
		if (rack[1] as Vector3).y > 3.0:
			return "a wall was taken for a shelf: %s" % [rack]
	return ""


## 깎은 바위와 눈은 충돌 상자에 맞아야 한다: 밟는 턱과 비탈에서는 발밑과 같고, 막사 안에는 눈이 없다.
## 배치를 고치고 모델을 다시 깎지 않으면 여기서 걸린다.
func test_carved_ridge_fits_the_layout() -> String:
	var map := _map("outpost")
	var model := (load(Ridge.MODEL) as PackedScene).instantiate()
	var snow := _points(model, "Snow")
	var rock := _points(model, "Rock")
	var fault := ""
	for box: Array in map.half_boxes:
		if box[2] != "rock_unseen":
			continue
		var top: float = box[0].y + box[1].y * 0.5
		var area := AABB(box[0] - box[1] * 0.5, box[1]).grow(-0.3)
		if not _near_level(rock, area.grow(0.4), box[0].y, box[1].y * 0.6):
			fault = "no rock around the box at %s" % box[0]
		elif top < 2.7 and not _near_level(snow, area.grow(0.2), top, 0.07):
			fault = "no snow on the ledge at %s" % box[0]
	for ramp: Array in map.half_ramps:
		if ramp[4] == "slope":
			var off := _off_slope(snow, ramp)
			if off > 0.08:
				fault = "the snow on the slope at %s is %.2f m off" % [ramp[0], off]
	for at in snow:
		if AABB(Vector3(-23.6, 0.1, 6.4), Vector3(10.2, 2.0, 11.2)).has_point(at):
			fault = "it snowed inside the cabin at %s" % at
	model.free()
	map.free()
	return fault


## 깎은 벽은 상자를 넘지 않고, 이가 빠져도 정해진 깊이까지만 들어간다. 서로 맞붙은 면은 만들지 않는다.
func test_chipped_walls_stay_within_their_boxes() -> String:
	var work := Masonry.new()
	var size := Vector3(4.0, 3.0, 0.5)
	var boxes := [
		[Vector3(0.0, 1.5, 0.0), size, "plaster"], [Vector3(4.0, 1.5, 0.0), size, "plaster"],
	]
	work.surround(boxes)
	for box: Array in boxes:
		work.add(Transform3D(Basis.IDENTITY, box[0]), box[1], 0.02, 0.06)
	var arrays := work.commit().surface_get_arrays(0)
	var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var whole := AABB(Vector3(-2.0, 0.0, -0.25), Vector3(8.0, 3.0, 0.5))
	for index in spots.size():
		var at := spots[index]
		if not whole.grow(0.001).has_point(at):
			return "a corner leaves the wall at %s" % at
		var gap := minf(0.25 - absf(at.z), minf(3.0 - at.y, minf(at.x + 2.0, 6.0 - at.x)))
		if gap > Masonry.MOST + 0.001 and absf(at.x) > 0.01 and absf(at.x - 4.0) > 0.01:
			return "the wall is eaten %.2f m deep at %s" % [gap, at]
		if absf(at.x - 2.0) < 0.001 and absf(normals[index].x) > 0.9:
			return "a face was built between two walls"
	return ""


static func _points(model: Node, title: String) -> PackedVector3Array:
	var mesh := (model.find_child(title) as MeshInstance3D).mesh
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## area의 발자국 안에 높이 level에서 slack 안쪽인 점이 있는지.
static func _near_level(
	points: PackedVector3Array, area: AABB, level: float, slack: float
) -> bool:
	for at in points:
		if absf(at.y - level) < slack and area.has_point(Vector3(at.x, area.get_center().y, at.z)):
			return true
	return false


## 비탈의 가운데 줄에서 눈이 걷는 면과 벌어진 가장 큰 높이.
static func _off_slope(points: PackedVector3Array, ramp: Array) -> float:
	var low: Vector3 = ramp[0]
	var run: Vector3 = ramp[1] - low
	var long := Vector2(run.x, run.z).length()
	var way := Vector2(run.x, run.z) / long
	var worst := 0.0
	var found := 0
	for at in points:
		var flat := Vector2(at.x - low.x, at.z - low.z)
		var along := flat.dot(way)
		if along < 0.6 or along > long - 0.3 or absf(flat.cross(way)) > float(ramp[2]) * 0.3:
			continue
		var gap := at.y - (low.y + run.y * along / long)
		# 눈 밑에 묻힌 아랫면은 보지 않는다.
		if gap > -0.10:
			found += 1
			worst = maxf(worst, absf(gap))
	return worst if found > 2 else 1.0


static func _map(map_name: String) -> Node3D:
	return (load("res://maps/%s/%s.gd" % [map_name, map_name]) as Script).new()


## 맵의 상자(짝 포함)를 [중심, 크기, 각도]로.
static func _boxes(map: Node3D) -> Array:
	var all: Array = []
	for box: Array in map.half_boxes:
		var at: Vector3 = box[0]
		var size: Vector3 = box[1]
		if box[2] == ArenaBase.STACK:
			at.y += size.y * 0.5
			size.y *= 2.0
		var yaw := Turned.yaw_of(box)
		all.append([at, size, yaw])
		all.append([map.mirror(at), size, map.twin_turn(yaw)])
	for box: Array in map.center_boxes:
		all.append([box[0], box[1], Turned.yaw_of(box)])
	return all


static func _items(map_name: String, list: String) -> Array:
	var path := "res://maps/%s/decor_%s.gd" % [map_name, map_name]
	if not ResourceLoader.exists(path):
		return []
	var items: Array = (load(path) as Script).get_script_constant_map().get(list, [])
	var map := _map(map_name)
	var flat: bool = map.reflect
	map.free()
	return Props.mirrored(items, flat)


static func _solid(at: Vector3, boxes: Array, arena: Vector2) -> bool:
	if absf(at.x) > arena.x * 0.5 - 0.02 or absf(at.z) > arena.y * 0.5 - 0.02:
		return true
	return boxes.any(func(box: Array) -> bool: return _within(box, at, 0.0))


## 점이 상자(slack만큼 부풀린 것) 안에 있는지.
static func _within(box: Array, at: Vector3, slack: float) -> bool:
	var gap := Turned.gap(box, at)
	return gap[gap.max_axis_index()] <= slack


## 벽의 자국은 뒤가 막혀 있고 앞이 트여 있어야 한다. 바닥의 자국은 상자에 다 덮이면 안 된다.
static func _mark_shows(item: Array, boxes: Array, arena: Vector2) -> bool:
	var place := Props.transform_of(item)
	var size: Vector2 = item[3]
	if item.size() > 5 and item[5]:
		for spot: Vector2 in [Vector2(-0.35, 0.0), Vector2(0.35, 0.0), Vector2(0.0, 0.35)]:
			var at := Vector3(spot.x * size.x, spot.y * size.y, 0.0)
			if not _solid(place * (at + Vector3.FORWARD * 0.12), boxes, arena):
				return false
			if _solid(place * (at + Vector3.BACK * 0.06), boxes, arena):
				return false
		return true
	for spot: Vector2 in [Vector2.ZERO, Vector2(-0.4, -0.4), Vector2(0.4, 0.4)]:
		var at := place * Vector3(spot.x * size.x, 0.1, spot.y * size.y)
		if not _solid(at, boxes, arena):
			return true
	return false


static func _prop_fault(item: Array, boxes: Array, arena: Vector2) -> String:
	var mesh := Props._mesh(item[0])
	if mesh == null:
		return "is not in the kit"
	var shape := mesh.get_aabb()
	var place := Props.transform_of(item)
	var at: Vector3 = item[1]
	if at.y >= ROOFTOP:
		return ""
	# 무엇 위에 놓였는지: 바닥이거나 상자의 윗면. 벽에 거는 것은 받침이 없어도 된다.
	var hung := at.y > 0.5 and not _solid(at + Vector3.DOWN * 0.08, boxes, arena)
	for box: Array in boxes:
		var size: Vector3 = box[1]
		var top: float = (box[0] as Vector3).y + size.y * 0.5
		var cover := size.y > 0.4 and top > 0.4 and top < COVER_TOP
		if cover and absf(at.y - top) < 0.06 and _within(box, Vector3(at.x, top, at.z), 0.02):
			return "" if shape.end.y <= LOW_ITEM else "makes low cover look taller"
	if not hung and at.y >= COVER_TOP:
		return ""
	return _wall_fault(place, shape, boxes, arena)


## 벽가의 소품: 뒤에 벽이 있고, 상자에 묻히지 않고, 길로 많이 나오지 않아야 한다.
static func _wall_fault(place: Transform3D, shape: AABB, boxes: Array, arena: Vector2) -> String:
	var height := minf(shape.end.y * 0.5, 1.0)
	for x: float in [shape.position.x * 0.7, 0.0, shape.end.x * 0.7]:
		if not _solid(place * Vector3(x, height, shape.position.z - 0.12), boxes, arena):
			return "has no wall behind it"
		if _solid(place * Vector3(x, height, shape.end.z - 0.02), boxes, arena):
			return "is buried in a box"
	if place.origin.y < COVER_TOP and shape.size.z > REACH:
		return "sticks out %.2f m into the way" % shape.size.z
	return ""


## 탄흔과 먼지는 벽의 눈에 보이는 색에서 나온다: 적어 둔 평균 색이 실제 그림과 맞아야 한다.
func test_surface_colors_match_their_pictures() -> String:
	for name: String in Surfaces.MEANS:
		var picture := Image.load_from_file(
			ProjectSettings.globalize_path("%s%s_diff.jpg" % [Surfaces.TEXTURE_DIR, name])
		)
		picture.convert(Image.FORMAT_RGBF)
		picture.resize(64, 64, Image.INTERPOLATE_TRILINEAR)
		var total := Color.BLACK
		for y in 64:
			for x in 64:
				total += picture.get_pixel(x, y).srgb_to_linear() / 4096.0
		var seen := total.linear_to_srgb()
		var listed: Color = Surfaces.MEANS[name]
		if absf(seen.get_luminance() - listed.get_luminance()) > 0.04:
			return "%s looks like %s but is listed as %s" % [name, seen, listed]
	return ""


## 새로 난 탄흔은 벽보다 조금 밝을 뿐, 흰 종이처럼 튀지 않는다.
func test_bullet_marks_stay_close_to_the_wall() -> String:
	for kind: String in Surfaces.KINDS:
		var wall := Surfaces.average(kind).get_luminance()
		var mark := ImpactKinds.dust_color(kind).get_luminance()
		if mark < wall or (mark > wall * 1.9 and mark - wall > 0.22):
			return "%s: a mark of %.2f on a wall of %.2f" % [kind, mark, wall]
	return ""


## 거점의 고리는 턱과 수로를 따라가지만, 상자 하나 위로 올라가거나 허공에 뜨지 않는다.
func test_the_zone_ring_follows_the_floor() -> String:
	var heights := ZoneMarker.level_ring(0.0)
	for index in range(20, 50):
		heights[index] = 1.8
	for index in range(60, 65):
		heights[index] = 1.2
	var floors := ZoneMarker.floors(heights)
	if not is_equal_approx(floors[30], 1.8) or floors[62] != 0.0 or floors[0] != 0.0:
		return "yard %.1f, crate %.1f, channel %.1f" % [floors[30], floors[62], floors[0]]
	var top := ZoneMarker.build_mesh(floors, floors).get_aabb()
	if not is_equal_approx(top.end.y, 1.8 + ZoneMarker.RISE) or top.position.y != 0.0:
		return "the ring covers %s" % top
	return ""
