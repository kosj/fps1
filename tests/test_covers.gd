extends RefCounted
## 엄폐물의 겉모습 검사: 모델은 충돌 상자를 꽉 채워야 하고(보이는데 뚫리거나, 보이지 않는데 막히면 안 된다), 가까운
## 이웃끼리는 모습이 달라야 하고, 먼 모습이 가까운 모습으로 바뀔 때 크기가 튀지 않아야 한다.

const Crates := preload("res://game/world/crates.gd")
const Kits := preload("res://game/world/prop_kits.gd")
const Field := preload("res://game/world/prop_field.gd")
const Vehicles := preload("res://game/world/vehicles.gd")
const Turned := preload("res://maps/turned.gd")
const MAPS := ["depot", "compound", "outpost", "harbor", "refinery"]
## 겉이 상자에서 벗어나도 되는 만큼(m).
const SLACK := 0.07


func test_covers_fill_the_boxes_that_stop_bullets() -> String:
	for kind: String in Crates.SIZES:
		for size: Vector3 in Crates.SIZES[kind]:
			# 여러 자리에 놓아 보아 모든 모습이 한 번씩은 나오게 한다.
			var seen := {}
			for index in 40:
				var center := Vector3(index * 23.0, size.y * 0.5, index * 7.0)
				var area := AABB()
				for item: Array in Crates.choose([[center, size, kind]]):
					var mesh := Kits.mesh(item[0])
					if mesh == null:
						return "%s has no model" % item[0]
					seen[item[0]] = true
					var box := (item[1] as Transform3D) * mesh.get_aabb()
					area = box if not area.has_volume() else area.merge(box)
				var wrong := _misfit(area, AABB(center - size * 0.5, size))
				if wrong != "":
					return "%s %s %s" % [kind, size, wrong]
			if kind in ["crate", "barrier", "barrels"] and seen.size() < 3:
				return "%s %s has only the looks %s" % [kind, size, seen.keys()]
	return ""


static func _misfit(area: AABB, solid: AABB) -> String:
	for axis in 3:
		var low := area.position[axis] - solid.position[axis]
		var high := area.end[axis] - solid.end[axis]
		if absf(low) > SLACK or absf(high) > SLACK:
			return "leaves its box by %.2f and %.2f along %s" % [low, high, "xyz"[axis]]
	return ""


func test_trucks_fill_their_boxes() -> String:
	for size: Vector3 in Vehicles.SIZES:
		var area := AABB()
		for part: Array in Vehicles.parts(Vector3.ZERO, 0.0, size, [Color.WHITE, Color.WHITE]):
			var mesh := Kits.mesh(part[0])
			if mesh == null:
				return "%s has no model" % part[0]
			area = mesh.get_aabb() if not area.has_volume() else area.merge(mesh.get_aabb())
		if area.end.y > size.y + SLACK or area.end.y < size.y - SLACK:
			return "a truck %.2f m high stands in a box of %.2f" % [area.end.y, size.y]
		# 범퍼와 거울은 조금 나온다. 거울은 몸을 가리지 못할 만큼 작다.
		if absf(area.size.z - size.z) > 0.2 or area.size.x < size.x - SLACK:
			return "the truck measures %s in a box of %s" % [area.size, size]
	return ""


func test_neighbouring_crates_look_different() -> String:
	for title: String in MAPS:
		var map: Node3D = (load("res://maps/%s/%s.gd" % [title, title]) as Script).new()
		var boxes: Array = []
		for box: Array in map.half_boxes:
			var twin: Array = box.duplicate()
			twin[0] = map.mirror(box[0])
			boxes.append_array([box, twin])
		map.free()
		var crates := Crates.choose(boxes).filter(func(item: Array) -> bool:
			return str(item[0]).contains("/crate_") or str(item[0]).contains("/barrels_"))
		for index in crates.size():
			for other in range(index + 1, crates.size()):
				var away: float = (crates[index][1].origin as Vector3).distance_to(crates[other][1].origin)
				if crates[index][0] == crates[other][0] and away < 4.0:
					return "%s: %s twice, %.1f m apart" % [title, crates[index][0], away]
	return ""


## 먼 모습은 가까운 것보다 훨씬 가벼우면서 크기는 같다: 다가갈 때 튀어 보이지 않는다.
func test_far_models_are_lighter_and_the_same_size() -> String:
	for kit: String in ["cover", "yard", "goods", "skin"]:
		Kits.mesh(kit + "/")
		for name: String in Kits._meshes[kit]:
			if name.ends_with(Kits.FAR):
				continue
			var near := Kits.mesh("%s/%s" % [kit, name])
			var far := Kits.mesh("%s/%s" % [kit, name], true)
			if far == near:
				return "%s/%s has no far model" % [kit, name]
			var gap := (near.get_aabb().size - far.get_aabb().size).abs()
			# 트럭의 거울과 발전기의 배기관은 멀리서 빠진다.
			var loose := 0.55 if name.begins_with("truck") else 0.2
			if gap[gap.max_axis_index()] > loose:
				return "%s/%s changes by %s" % [kit, name, gap]
			if _triangles(far) * 2 > _triangles(near) and _triangles(near) > 100:
				return "%s/%s: far %d, near %d" % [kit, name, _triangles(far), _triangles(near)]
	return ""


static func _triangles(mesh: Mesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


## 다가간 것만 자세한 모델로 바뀌고, 물러나면 되돌아간다.
func test_only_near_props_get_the_detailed_model() -> String:
	var field: Node3D = Field.new()
	var spots := PackedVector3Array([Vector3.ZERO, Vector3(30.0, 0.0, 0.0), Vector3(4.0, 0.0, 0.0)])
	var items := Array(spots).map(func(at: Vector3) -> Array:
		return [Transform3D(Basis.IDENTITY, at), Color.WHITE])
	var mesh := Kits.mesh("cover/crate_200_120_200_a")
	var group: Array = field.call("_add_near", "crate", mesh, items, spots, null, 10.0)
	var shown: Array = []
	for eye: Vector3 in [Vector3(1.0, 1.6, 0.0), Vector3(29.0, 1.6, 0.0), Vector3(0.0, 60.0, 0.0)]:
		field.set("_from", eye)
		field.call("_share", group)
		var instance: MultiMeshInstance3D = group[0]
		shown.append(instance.multimesh.visible_instance_count if instance.visible else 0)
	field.free()
	return "" if shown == [2, 1, 0] else "expected 2, 1 and 0 detailed crates, got %s" % [shown]
