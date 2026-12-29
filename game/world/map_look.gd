extends RefCounted
## 맵의 겉모습을 마무리한다. 맵 스크립트가 구조물을 다 놓은 뒤(다음 프레임) 한 번 돈다:
## 1. 같은 재질의 상자와 모델을 큰 메시 몇 개로 합친다(그리기 호출이 수백에서 수십으로 준다).
##    상자는 모서리를 살짝 깎아 빛을 받게 하고, 바닥에 닿은 것은 바닥 아래로 조금 내려 빛이 새지 않게 한다.
## 2. 해 그림자 지도와 구운 간접광을 켠다(world_light.gd).
## 3. 저사양 설정이면 후처리(번짐, 색 보정)를 끈다.
## 충돌은 건드리지 않는다. 서버(화면 없음)에서는 아무것도 하지 않는다.

const Settings := preload("res://game/core/settings.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const Props := preload("res://game/world/props.gd")
const Turned := preload("res://maps/turned.gd")
## 합친 메시의 층: 실내등이 닿지 않는 것, 남쪽과 북쪽의 등이 닿는 것. 등은 제가 닿는 층만 비춘다.
const LIT_LAYERS := [1 << 17, 1 << 18, 1 << 19]
## 바닥에 닿은 상자를 바닥 아래로 내리는 깊이(m).
const SINK := 0.15
const PAINT_BEVEL := 0.012
## 접지 그림자 판의 묶음 이름(maps/dressing.gd). 구운 간접광이 있으면 필요 없다.
const CONTACT_GROUP := &"contact_shadow"
## 상자 여러 개를 이미 한 메시로 묶은 것(maps/arena_kit.gd의 add_box_batch)이 갖는 상자 목록
## [[중심, 크기, (선택) 각도], ...]. 이것이 있으면 상자로 다시 풀어 모서리를 깎고 구역별로 나눈다.
const BOXES_META := &"boxes"


## maps/arena_base.gd의 build_arena가 부른다. 맵의 _ready가 끝난 뒤에 돌도록 미룬다.
static func dress(map: Node3D) -> void:
	Props.decorate(map)
	if DisplayServer.get_name() == "headless":
		return
	_finish.call_deferred(map)


static func _finish(map: Node3D) -> void:
	if not is_instance_valid(map) or not map.is_inside_tree():
		return
	var sun := map.get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		return
	merge(map)
	var light := WorldLight.new()
	light.name = "WorldLight"
	var boxes: Array = map.get("layout_boxes")
	light.setup(map, map.get("arena_size"), WorldLight.layout_hash(boxes, sun.global_basis.z))
	if map.get("bounce_color") != null:
		light.bounce = map.get("bounce_color")
	map.add_child(light)
	if light.has_volume():
		for quad in map.find_children("*", "MeshInstance3D", true, false):
			if quad.is_in_group(CONTACT_GROUP):
				quad.queue_free()
	light.redraw()
	_tune_environment(map)


## 저사양에서는 번짐과 색 보정을 끈다: 화면 전체를 한 번 더 그리는 일이라 휴대폰에서 비싸다.
static func _tune_environment(map: Node3D) -> void:
	var holder := map.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if holder == null or not Settings.low_graphics():
		return
	holder.environment.glow_enabled = false
	holder.environment.adjustment_enabled = false
	holder.environment.ssao_enabled = false


## map 아래에서 Surfaces 재질을 쓰는 메시를 재질별로 합친다. 자리로는 나누지 않는다: 다 해도 삼각형이 몇만이라,
## 화면 밖을 덜 그리는 것보다 호출이 느는 값이 컸다. 다만 실내등이 닿는 것은 남쪽과 북쪽을 따로 묶는다. 그리는 쪽은
## 메시에 닿는 등을 모두 픽셀마다 셈하므로, 바깥벽이나 반대편 건물이 그 값을 치르지 않게 한다.
static func merge(map: Node3D) -> void:
	var groups := {}
	var paints := _paints(map)
	var lamps := map.find_children("*", "OmniLight3D", true, false)
	# 등 -> 그 등이 닿는 층.
	var reach := {}
	for found in map.find_children("*", "MeshInstance3D", true, false):
		var instance := found as MeshInstance3D
		if instance.mesh == null or not instance.is_visible_in_tree():
			continue
		var casts := instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var taken := false
		for surface in instance.mesh.get_surface_count():
			var material := instance.get_active_material(surface) as ShaderMaterial
			var square := instance.mesh is BoxMesh or instance.has_meta(BOXES_META)
			# 한 색으로 칠한 것(난간, 진영 띠)은 상자만 합친다.
			var painted := material != null and square and material.has_meta("flat")
			if material == null or not (painted or material.has_meta("kind")):
				if casts:
					WorldLight.cast_static(instance)
				continue
			var kind: Variant = material if painted else material.get_meta("kind")
			if not painted and Surfaces.is_ground(kind):
				continue
			var place := map.global_transform.affine_inverse() * instance.global_transform
			for part: Array in _parts(instance, surface, place):
				var at: Vector3 = (part[0] as Transform3D).origin
				var shown: Variant = kind if painted else _painted_as(paints, kind, at)
				if shown is String and shown == "":
					continue
				var side := lit_side(part, lamps, reach)
				var key := [shown, material.get_meta("variant", ""), square, casts, side]
				if not groups.has(key):
					groups[key] = []
				groups[key].append(part)
			taken = true
		if taken:
			instance.set_meta("merged", true)
	for key: Array in groups:
		_add_group(map, key, groups[key])
		var made: MeshInstance3D = map.get_child(-1)
		made.layers = made.layers & ~1 | int(LIT_LAYERS[key[4]])
	aim_lamps(lamps, reach)
	for found in map.find_children("*", "MeshInstance3D", true, false):
		if found.has_meta("merged"):
			found.queue_free()


## 건물마다 다른 칠: maps/<맵>/decor_<맵>.gd의 PAINTS는 [원래 재질, 구역(AABB), 보일 재질]의 목록이다.
## 보일 재질이 ""이면 감춘다(꾸밈이 그 상자의 겉모습을 대신 짓는다. game/world/furniture.gd).
## 보이는 것만 바뀐다. 충돌, 탄흔, 구운 빛은 맵의 배치 표에 적힌 재질을 따른다.
static func _paints(map: Node3D) -> Array:
	var path := Props.decor_path(map.scene_file_path)
	if map.scene_file_path.is_empty() or not ResourceLoader.exists(path):
		return []
	var both: Array = (load(path) as Script).get_script_constant_map().get("PAINTS", [])
	for item: Array in both.duplicate():
		var area: AABB = item[1]
		var far := Vector3(-area.end.x, area.position.y, -area.end.z)
		if map.get("reflect") == true:
			far.x = area.position.x
		both = both + [[item[0], AABB(far, area.size), item[2]]]
	return both


static func _painted_as(paints: Array, kind: String, at: Vector3) -> String:
	for item: Array in paints:
		if item[0] == kind and (item[1] as AABB).has_point(at):
			return item[2]
	return kind


## 실내등이 닿지 않는 조각은 0, 닿으면 놓인 쪽(남쪽 1, 북쪽 2). 닿는 등에는 그 층을 적어 둔다.
static func lit_side(part: Array, lamps: Array, reach: Dictionary) -> int:
	var size: Variant = part[1]
	var box: AABB = AABB(size * -0.5, size) if size is Vector3 else (size as Mesh).get_aabb()
	box = (part[0] as Transform3D) * box
	var side := 1 if box.get_center().z > 0.0 else 2
	var lit := false
	for lamp: OmniLight3D in lamps:
		if lamp.position.clamp(box.position, box.end).distance_to(lamp.position) < lamp.omni_range:
			reach[lamp] = int(reach.get(lamp, 0)) | int(LIT_LAYERS[side])
			lit = true
	return side if lit else 0


## 등마다 제 빛이 닿는 층만 비추게 한다. 병사와 총이 있는 1번 층은 언제나 비춘다.
static func aim_lamps(lamps: Array, reach: Dictionary) -> void:
	for lamp: OmniLight3D in lamps:
		for layer: int in LIT_LAYERS:
			if int(reach.get(lamp, 0)) & layer == 0:
				lamp.light_cull_mask &= ~layer


## 메시 하나를 합칠 조각으로: 상자는 [자리, 크기], 다른 모양은 [자리, 메시, 표면 번호].
static func _parts(instance: MeshInstance3D, surface: int, place: Transform3D) -> Array:
	if instance.has_meta(BOXES_META):
		return (instance.get_meta(BOXES_META) as Array).map(func(box: Array) -> Array:
			return [place * Turned.place_of(box), box[1]])
	if instance.mesh is BoxMesh:
		return [[place, (instance.mesh as BoxMesh).size]]
	return [[place, instance.mesh, surface]]


static func _add_group(map: Node3D, key: Array, items: Array) -> void:
	var instance := MeshInstance3D.new()
	if key[0] is Material:
		instance.name = "Merged_paint"
		instance.mesh = _merged_boxes(items, PAINT_BEVEL)
		instance.material_override = key[0]
		_place(map, instance, key[3])
		return
	var kind: String = key[0]
	instance.name = "Merged_%s" % kind
	if bool(key[2]):
		instance.mesh = _merged_boxes(items, Surfaces.bevel(kind))
		instance.material_override = Surfaces.boxes(kind)
	else:
		instance.mesh = _merged_models(items)
		instance.material_override = Surfaces.look(kind, key[1])
	_place(map, instance, key[3])


static func _place(map: Node3D, instance: MeshInstance3D, casts: bool) -> void:
	map.add_child(instance)
	if casts:
		WorldLight.cast_static(instance)
	else:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 모델들을 메시 하나로 합친다. 모델마다 다른 0~1 값을 정점 색의 빨강에 적고 알파를 0으로 두면
## 셰이더(surface.gdshaderinc)가 그 값으로 색을 조금씩 달리한다: 같은 컨테이너가 나란히 서지 않는다.
static func _merged_models(items: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	for item: Array in items:
		var arrays := (item[1] as Mesh).surface_get_arrays(item[2])
		var colors := PackedColorArray()
		colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		colors.fill(Color(Surfaces.mark_at((item[0] as Transform3D).origin), 0.0, 0.0, 0.0))
		arrays[Mesh.ARRAY_COLOR] = colors
		var part := ArrayMesh.new()
		part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		tool.append_from(part, 0, item[0])
	return tool.commit()


## 상자들을 모서리를 깎은 메시 하나로 만든다. 정점 자료의 뜻은 surface.gdshaderinc의 BOXES 참고.
static func _merged_boxes(items: Array, wanted_bevel: float) -> ArrayMesh:
	var builder := BoxBuilder.new()
	for item: Array in items:
		var place: Transform3D = item[0]
		var size: Vector3 = item[1]
		var bottom := place.origin.y - size.y * 0.5
		if place.basis.y.is_equal_approx(Vector3.UP) and absf(bottom) < 0.02:
			size.y += SINK
			place.origin.y -= SINK * 0.5
		builder.add(place, size, wanted_bevel)
	return builder.commit()


## 모서리를 깎은 상자를 모아 메시 하나로 만든다. 상자 하나에 정점 72개, 삼각형 44개.
class BoxBuilder:
	## 면마다 [바깥 방향, 오른쪽(u), 아래(v)]. 오른쪽 x 아래 = 바깥의 반대가 되게 둔다.
	const FACES := [
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.DOWN],
		[Vector3.LEFT, Vector3.BACK, Vector3.DOWN],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK],
		[Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
		[Vector3.BACK, Vector3.RIGHT, Vector3.DOWN],
		[Vector3.FORWARD, Vector3.LEFT, Vector3.DOWN],
	]

	var _vertices := PackedVector3Array()
	var _normals := PackedVector3Array()
	var _uvs := PackedVector2Array()
	var _sizes := PackedVector2Array()
	var _colors := PackedColorArray()
	var _indices := PackedInt32Array()
	## 지금 넣는 상자가 파 놓은 수로의 바닥에 섰으면 1: 때를 재는 땅이 다르다(above_floor).
	var _sunk := 0.0

	func add(place: Transform3D, size: Vector3, wanted_bevel: float) -> void:
		var half := size * 0.5
		var cut := minf(wanted_bevel, minf(half.x, minf(half.y, half.z)) * 0.3)
		var mark := Surfaces.mark_at(place.origin)
		var foot := place.origin.y - (place.basis * half).abs().y
		_sunk = 1.0 if foot < -0.05 else 0.0
		for face: Array in FACES:
			_face(place, half, cut, face, mark)
		for a in 3:
			var b := (a + 1) % 3
			for sign_a: float in [-1.0, 1.0]:
				for sign_b: float in [-1.0, 1.0]:
					_edge(place, half, cut, [a, b, (a + 2) % 3], [sign_a, sign_b], mark)
		for index in 8:
			_corner(place, half, cut, Vector3(
				1.0 if index & 1 else -1.0, 1.0 if index & 2 else -1.0, 1.0 if index & 4 else -1.0
			), mark)

	func _face(place: Transform3D, half: Vector3, cut: float, face: Array, mark: float) -> void:
		var out: Vector3 = face[0]
		var right: Vector3 = face[1]
		var down: Vector3 = face[2]
		var extent := Vector2(absf(right.dot(half)), absf(down.dot(half)))
		var start := _vertices.size()
		var normal := (place.basis * out).normalized()
		for corner: Vector2 in [
			Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)
		]:
			var at := corner * (extent - Vector2.ONE * cut)
			_vertices.append(place * (out * absf(out.dot(half)) + right * at.x + down * at.y))
			_normals.append(normal)
			_uvs.append(at + extent)
			_sizes.append(extent * 2.0)
			_colors.append(Color(mark, 0.0, _sunk))
		_indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])

	## 두 면 사이의 빗면. axes는 [첫 면의 축, 둘째 면의 축, 모서리가 뻗은 축].
	func _edge(
		place: Transform3D, half: Vector3, cut: float, axes: Array, signs: Array, mark: float
	) -> void:
		var a := Vector3.ZERO
		var b := Vector3.ZERO
		var along := Vector3.ZERO
		a[axes[0]] = signs[0]
		b[axes[1]] = signs[1]
		along[axes[2]] = 1.0
		var reach: float = half[axes[2]] - cut
		var on_a: Vector3 = a * half[axes[0]] + b * (half[axes[1]] - cut)
		var on_b: Vector3 = a * (half[axes[0]] - cut) + b * half[axes[1]]
		var start := _vertices.size()
		for corner: Array in [[on_a, -1.0, a], [on_a, 1.0, a], [on_b, 1.0, b], [on_b, -1.0, b]]:
			_mark(place, (corner[0] as Vector3) + along * reach * float(corner[1]), corner[2], mark)
		_triangle(start, start + 1, start + 2)
		_triangle(start, start + 2, start + 3)

	func _corner(
		place: Transform3D, half: Vector3, cut: float, way: Vector3, mark: float
	) -> void:
		var start := _vertices.size()
		for axis in 3:
			var at := (half - Vector3.ONE * cut) * way
			at[axis] = half[axis] * way[axis]
			var normal := Vector3.ZERO
			normal[axis] = way[axis]
			_mark(place, at, normal, mark)
		_triangle(start, start + 1, start + 2)

	func _mark(place: Transform3D, at: Vector3, normal: Vector3, mark: float) -> void:
		_vertices.append(place * at)
		_normals.append((place.basis * normal).normalized())
		_uvs.append(Vector2.ZERO)
		_sizes.append(Vector2.ONE)
		_colors.append(Color(mark, 1.0, _sunk))

	## 앞면(시계 방향)이 정점 법선 쪽을 보게 순서를 맞춘다.
	func _triangle(a: int, b: int, c: int) -> void:
		var side := (_vertices[b] - _vertices[a]).cross(_vertices[c] - _vertices[a])
		if side.dot(_normals[a] + _normals[b] + _normals[c]) > 0.0:
			_indices.append_array([a, c, b])
		else:
			_indices.append_array([a, b, c])

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_TEX_UV2] = _sizes
		arrays[Mesh.ARRAY_COLOR] = _colors
		arrays[Mesh.ARRAY_INDEX] = _indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
