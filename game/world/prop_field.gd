extends Node3D
## 맵의 소품과 엄폐물 모델을 모아 그린다. 삼각형과 그리기 호출을 아끼는 방법:
## - 먼 모습(삼각형이 몇 분의 일)은 꾸러미마다 메시 하나로 합쳐 한 번에 그린다.
## - 카메라에 가까운 것만 자세한 모델로 바꾼다. 종류마다 멀티메시 하나이고, 카메라가 STEP만큼 움직일 때만 다시 나눈다.
##   합친 메시의 셰이더(prop.gdshaderinc의 MERGED)가 같은 자리와 거리로 그 물건을 감추므로 둘이 겹치지 않는다.
## 엔진의 LOD는 멀티메시 하나를 통째로 다뤄, 맵에 흩어진 소품은 늘 가장 자세한 모습으로 그려진다.
## 맵 그림자는 합친 메시가 드리운다. 서버(화면 없음)에는 이 노드가 없다.

const Settings := preload("res://game/core/settings.gd")
const Kits := preload("res://game/world/prop_kits.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const NAME := "PropField"
## 실내등이 비추지 않는 층(map_look.gd의 LIT_LAYERS 첫째와 같다).
const UNLIT_LAYER := 1 << 17
## 한 종류의 가장 많은 수(지금 보이는 것을 64비트 수 하나에 적는다).
const MOST := 62
const STEP := 0.8
## 자세한 모습으로 바뀌는 거리: 크기(대각선, m)에 비례하고 이 사이에 든다.
const NEAR := Vector2(6.0, 12.0)
const NEAR_PER_SIZE := 1.6
const NEAR_BASE := 5.5
## 저사양에서는 이만큼 줄인다.
const LOW_SHARE := 0.5

var _weather: Array = Kits.PLAIN
## 종류 -> [[자리, 칠 색], ...]. build가 비운다.
var _waiting := {}
## 종류마다 [멀티메시 노드, 자리들, 색들, 가운데들, 거리, 지금 보이는 것의 비트].
var _near: Array = []
var _far: Array[ShaderMaterial] = []
var _from := Vector3(0.0, -100000.0, 0.0)


## 이 맵의 필드(없으면 만든다). 처음 부른 프레임의 끝에 한꺼번에 짓는다.
static func of(map: Node3D) -> Node3D:
	var field := map.get_node_or_null(NAME) as Node3D
	if field == null:
		field = (load("res://game/world/prop_field.gd") as GDScript).new()
		field.name = NAME
		field.set("_weather", Kits.weather_of(map.scene_file_path))
		map.add_child(field)
		field.call_deferred("build")
	return field


## 모델 하나. place는 맵 좌표의 자리(원점은 바닥 가운데)다.
func add(kind: String, place: Transform3D, tint := Color.WHITE) -> void:
	_waiting.get_or_add(kind, []).append([place, tint])


func build() -> void:
	var share := LOW_SHARE if Settings.low_graphics() else 1.0
	# 꾸러미 -> [등이 닿지 않는 것, 닿는 것]의 합치는 도구.
	var merged := {}
	var looks := {}
	var lamps := get_parent().find_children("*", "OmniLight3D", true, false)
	for kind: String in _waiting:
		var mesh := Kits.mesh(kind)
		if mesh == null:
			push_error("no prop named " + kind)
			continue
		var kit := Kits.kit_of(kind)
		if not looks.has(kit):
			looks[kit] = Kits.material(kit, false, _weather)
			merged[kit] = [null, null]
		var box := mesh.get_aabb()
		var reach := clampf(NEAR_BASE + box.size.length() * NEAR_PER_SIZE, NEAR.x, NEAR.y) * share
		var items: Array = _waiting[kind]
		if items.size() > MOST:
			push_error("more than %d of %s" % [MOST, kind])
		var centers := PackedVector3Array()
		for item: Array in items:
			var middle: Vector3 = (item[0] as Transform3D) * box.get_center()
			centers.append(middle)
			var lit := int(_lit(item[0], box, lamps))
			if merged[kit][lit] == null:
				merged[kit][lit] = _tool()
			var where := Color(middle.x, middle.y, middle.z, reach)
			_append(merged[kit][lit], Kits.mesh(kind, true), item, where)
		_near.append(_add_near(kind, mesh, items, centers, looks[kit], reach))
	_waiting.clear()
	for kit: String in merged:
		var look := Kits.material(kit, true, _weather)
		_far.append(look)
		for lit in 2:
			if merged[kit][lit] != null:
				_add_far(kit, merged[kit][lit], look, lit == 1)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _near.is_empty():
		return
	var at := camera.global_position
	if at.distance_squared_to(_from) < STEP * STEP:
		return
	_from = at
	for look in _far:
		look.set_shader_parameter("near_from", at)
	for group: Array in _near:
		_share(group)


## 가까운 것만 멀티메시의 앞쪽에 채운다. 바뀐 것이 없으면 건드리지 않는다.
func _share(group: Array) -> void:
	var centers: PackedVector3Array = group[3]
	var reach: float = group[4]
	var shown := 0
	for index in centers.size():
		if _from.distance_to(centers[index]) < reach:
			shown |= 1 << index
	if shown == group[5]:
		return
	group[5] = shown
	var instance: MultiMeshInstance3D = group[0]
	var multimesh := instance.multimesh
	var count := 0
	var area := AABB()
	var box := multimesh.mesh.get_aabb()
	for index in centers.size():
		if shown & (1 << index):
			var place: Transform3D = group[1][index]
			multimesh.set_instance_transform(count, place)
			multimesh.set_instance_color(count, group[2][index])
			area = place * box if count == 0 else area.merge(place * box)
			count += 1
	multimesh.visible_instance_count = count
	instance.visible = count > 0
	instance.custom_aabb = area


func _add_near(
	kind: String, mesh: Mesh, items: Array, centers: PackedVector3Array, look: Material, reach: float
) -> Array:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = items.size()
	multimesh.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.name = "Near_" + kind.replace("/", "_")
	instance.multimesh = multimesh
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	add_child(instance)
	return [
		instance, items.map(func(item: Array) -> Transform3D: return item[0]),
		items.map(func(item: Array) -> Color: return item[1]), centers, reach, 0,
	]


func _add_far(kit: String, tool: SurfaceTool, look: Material, lit: bool) -> void:
	var instance := MeshInstance3D.new()
	instance.name = "Far_%s%s" % [kit, "_lit" if lit else ""]
	instance.mesh = tool.commit()
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 실내등이 닿지 않는 것은 등이 비추지 않는 층에 둔다(map_look.gd의 aim_lamps).
	if not lit:
		instance.layers = UNLIT_LAYER
	WorldLight.cast_static(instance)
	add_child(instance)


static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return tool


## 먼 모습 하나를 제자리에 놓아 합친다. 정점마다 물건의 가운데와 거리(where)를 적는다.
static func _append(tool: SurfaceTool, mesh: Mesh, item: Array, where: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var tint: Color = item[1]
	var colors: Variant = arrays[Mesh.ARRAY_COLOR]
	if colors == null:
		colors = PackedColorArray()
		(colors as PackedColorArray).resize(count)
		(colors as PackedColorArray).fill(Color.WHITE)
	if tint != Color.WHITE:
		for index in count:
			colors[index] *= tint
	arrays[Mesh.ARRAY_COLOR] = colors
	var custom := PackedFloat32Array()
	custom.resize(count * 4)
	for index in count:
		custom[index * 4] = where.r
		custom[index * 4 + 1] = where.g
		custom[index * 4 + 2] = where.b
		custom[index * 4 + 3] = where.a
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_BONES] = null
	arrays[Mesh.ARRAY_WEIGHTS] = null
	var part := ArrayMesh.new()
	part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	tool.append_from(part, 0, item[0])


static func _lit(place: Transform3D, box: AABB, lamps: Array) -> bool:
	var area := place * box
	for lamp: OmniLight3D in lamps:
		if lamp.position.clamp(area.position, area.end).distance_to(lamp.position) < lamp.omni_range:
			return true
	return false
