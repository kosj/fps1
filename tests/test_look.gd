extends RefCounted
## 맵의 겉모양 검사: 소품과 자국이 제자리에 있는지, 쓰는 소품이 꾸러미에 있는지, 빛 볼륨의 열쇠.
## 소품에는 충돌이 없으므로 길 한가운데에 서거나 엄폐물을 높여 보이게 하면 안 된다.

const ImpactKinds := preload("res://game/fx/impact_kinds.gd")
const Props := preload("res://game/world/props.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")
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
