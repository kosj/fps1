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
const Masonry := preload("res://game/world/masonry.gd")
## 합친 메시의 층: 실내등이 닿지 않는 것, 남쪽과 북쪽의 등이 닿는 것. 등은 제가 닿는 층만 비춘다.
const LIT_LAYERS := [1 << 17, 1 << 18, 1 << 19]
## 바닥에 닿은 상자를 바닥 아래로 내리는 깊이(m).
const SINK := 0.15
const PAINT_BEVEL := 0.012
## 막돌을 쌓은 담의 재질: 모서리가 돌마다 들고 난다.
const RUBBLE := "stone"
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
	# 서로 맞붙은 면과 이음매를 가릴 상자들.
	var solid: Array = (map.get("layout_boxes") as Array).filter(func(box: Array) -> bool:
		return Surfaces.is_masonry(box[2]))
	for key: Array in groups:
		_add_group(map, key, groups[key], solid)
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


static func _add_group(map: Node3D, key: Array, items: Array, solid: Array) -> void:
	var instance := MeshInstance3D.new()
	if key[0] is Material:
		instance.name = "Merged_paint"
		instance.mesh = _merged_boxes(items, "", [])
		instance.material_override = key[0]
		_place(map, instance, key[3])
		return
	var kind: String = key[0]
	instance.name = "Merged_%s" % kind
	if bool(key[2]):
		instance.mesh = _merged_boxes(items, kind, solid)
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


## 상자들을 모서리를 깎고 이가 빠진 메시 하나로 만든다. kind가 비면 칠한 것이다. boxes는 이웃을 살필 배치 목록.
static func _merged_boxes(items: Array, kind: String, boxes: Array) -> ArrayMesh:
	var builder := Masonry.new()
	builder.surround(boxes)
	var bevel := PAINT_BEVEL if kind == "" else Surfaces.bevel(kind)
	var ragged := 0.0 if kind == "" else Surfaces.ragged(kind)
	for item: Array in items:
		var place: Transform3D = item[0]
		var size: Vector3 = item[1]
		var bottom := place.origin.y - size.y * 0.5
		if place.basis.y.is_equal_approx(Vector3.UP) and absf(bottom) < 0.02:
			size.y += SINK
			place.origin.y -= SINK * 0.5
		builder.add(place, size, bevel, ragged, kind == RUBBLE)
	return builder.commit()
