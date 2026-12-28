extends RefCounted
## 소품과 자국이 제자리에 붙어 있는지 잰다(map_check가 쓴다). 벽이나 상자를 옮기고 소품을 그대로 두면
## 공중에 뜨거나 바위 속에 묻히는데, 충돌이 없어서 다른 검사로는 드러나지 않는다.

const Props := preload("res://game/world/props.gd")
const WORLD := 1
## 벽에 기대거나 걸린 것: 뒤(-z)에 벽이 있어야 한다.
const WALLED := [
	"pallet_lean", "boards_lean", "tyre_lean", "wall_lamp", "hose_box", "wall_pipes",
	"power_box", "ladder", "duct",
]
## 이만큼(m) 뜨거나 묻힌 것까지는 봐준다. 묻힘은 소품 크기를 이만큼 줄여 본다.
const SLACK := 0.1
const SINK := 0.14


## 잘못 놓인 것마다 한 줄.
static func problems(map: Node3D) -> PackedStringArray:
	var found := PackedStringArray()
	var path := Props.decor_path(map.scene_file_path)
	if not ResourceLoader.exists(path):
		return found
	var table := (load(path) as Script).get_script_constant_map()
	var space := map.get_world_3d().direct_space_state
	for item: Array in table.get("HALF", []) + table.get("CENTER", []):
		var wrong := _prop(space, item)
		if not wrong.is_empty():
			found.append("%s at %s %s" % [item[0], item[1], wrong])
	for item: Array in table.get("HALF_MARKS", []) + table.get("CENTER_MARKS", []):
		var wrong := _mark(space, item)
		if not wrong.is_empty():
			found.append("%s mark at %s %s" % [item[0], item[1], wrong])
	return found


static func _prop(space: PhysicsDirectSpaceState3D, item: Array) -> String:
	var place := Props.transform_of(item)
	var mesh := Props._mesh(item[0])
	if mesh == null:
		return "does not exist"
	var box := mesh.get_aabb()
	var solid: bool = item.size() > 4 and item[4]
	if not solid:
		var shape := BoxShape3D.new()
		shape.size = (box.size - Vector3.ONE * SINK * 2.0).max(Vector3.ONE * 0.02)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.collision_mask = WORLD
		query.transform = place * Transform3D(Basis.IDENTITY, box.get_center())
		if not space.intersect_shape(query, 1).is_empty():
			return "is buried"
	var middle := box.get_center()
	if item[0] in WALLED:
		var out := box.end.z + 0.2
		var gap := out - box.position.z
		if not _touches(space, place, Vector3(middle.x, middle.y, out), Vector3.FORWARD, gap):
			return "has no wall behind it"
	if not item[0] in Props.HUNG and item[1].y - floorf(item[1].y) < 1.0 and box.position.y > -0.05:
		if item[0] in ["duct", "air_unit"]:
			return ""
		var top := box.end.y + 0.1
		if not solid and not _touches(
			space, place, Vector3(middle.x, top, middle.z), Vector3.DOWN, top
		):
			return "floats"
	return ""


static func _mark(space: PhysicsDirectSpaceState3D, item: Array) -> String:
	var place := Props.transform_of(item)
	var size: Vector2 = item[3]
	var wall: bool = item.size() > 5 and item[5]
	var off := 0
	for corner: Vector2 in [Vector2.ZERO, Vector2(-0.4, -0.4), Vector2(0.4, 0.4),
			Vector2(-0.4, 0.4), Vector2(0.4, -0.4)]:
		var at := Vector3(corner.x * size.x, corner.y * size.y, 0.3)
		var way := Vector3.FORWARD
		if not wall:
			at = Vector3(corner.x * size.x, 0.3, corner.y * size.y)
			way = Vector3.DOWN
		if not _touches(space, place, at, way, 0.3):
			off += 1
	# 바닥 자국은 상자 밑으로 조금 들어가도 자연스럽다. 벽 자국은 벽 밖으로 나가면 공중에 뜬다.
	if off > (0 if wall else 2):
		return "is not on a wall" if wall else "is not on open floor"
	return ""


## from(소품 자리 기준)에서 way로 gap만큼 가면 표면에 닿는지.
static func _touches(
	space: PhysicsDirectSpaceState3D, place: Transform3D, from: Vector3, way: Vector3, gap: float
) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		place * from, place * (from + way * (gap + SLACK * 2.0)), WORLD
	)
	query.hit_from_inside = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	return absf((place * from).distance_to(hit["position"]) - gap) <= SLACK
