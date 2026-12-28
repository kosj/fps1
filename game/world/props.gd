extends RefCounted
## 맵 소품(드럼통, 팔레트, 발전기 따위)을 놓는다. 모델은 maps/props/kit.glb 하나(메시 이름 = 소품 이름),
## 재질도 하나다. 같은 소품은 멀티메시 하나로 묶어, 수십 개를 놓아도 그리기 호출은 종류 수만큼이다.
##
## 맵마다 maps/<맵>/decor_<맵>.gd에 자리를 적는다(game/world/map_look.gd가 있으면 부른다):
##   const HALF := [["drum", Vector3(x, y, z), 도는 각도(도), 색, 충돌], ...]   색과 충돌은 생략 가능
##     상대편 짝도 놓는다(돌리거나 비춘다)
##   const CENTER := [...]            적은 그대로 놓는다
##   const HALF_MARKS, CENTER_MARKS := [["oil", 자리, 도는 각도, Vector2(가로, 세로), 색, 벽인지], ...]
##     바닥과 벽의 자국. 벽이면 자리는 벽면의 점이고 도는 각도는 벽이 바라보는 쪽(0이 +z)이다
##   static func build(map: Node3D)   랜드마크처럼 따로 짓는 것(생략 가능)
## 소품은 보이기만 한다: 길과 엄폐는 맵 스크립트의 상자가 정하므로, 사람이 지나지 않는 자리(벽가, 상자 위,
## 경기장 밖)에 놓는다. 꼭 막아야 하는 것은 다섯째 값으로 true를 적는다. 그러면 SOLIDS 표의 상자로
## 서버와 클라이언트에 똑같은 충돌이 생긴다.
## 자리는 바닥 가운데이고 도는 각도 0이면 정면이 +z를 본다.

const Fittings := preload("res://game/world/fittings.gd")
const Settings := preload("res://game/core/settings.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const KIT := "res://maps/props/kit.glb"
const SHEET := "res://maps/props/kit_diff.jpg"
const RELIEF := "res://maps/props/kit_nrm.jpg"
const SHADERS := "res://game/world/shaders/"
const DECALS := "res://maps/props/decals.png"
## decals.png의 칸 순서(tools/asset_pipeline/make_decals.py의 CELLS).
const MARKS := [
	"oil", "spill", "skid", "track", "crack", "drain", "manhole", "arrow",
	"number", "hatch", "gravel", "dirt", "streak", "posters", "leak", "letter",
]
## 같은 칸을 젖은 것으로 그리는 이름(하늘을 비추는 물웅덩이).
const WET := {"puddle": "spill"}
const WORLD_LAYER := 1
## 충돌 상자의 크기(가로, 높이, 세로). 원점은 바닥 가운데.
## 벽에 붙는 것은 원점이 벽면이고 앞(+z)으로 나온다.
const SOLIDS := {
	"drum": Vector3(0.58, 0.88, 0.58),
	"pallet_stack": Vector3(1.2, 0.73, 1.0),
	"cartons": Vector3(1.1, 0.6, 0.5),
	"ammo_case": Vector3(0.74, 0.36, 0.38),
	"cable_reel": Vector3(0.72, 1.1, 1.0),
	"tyre_stack": Vector3(0.68, 0.86, 0.68),
	"gas_bottles": Vector3(0.78, 1.45, 0.34),
	"sandbags": Vector3(1.85, 0.56, 0.34),
	"generator": Vector3(1.5, 1.05, 0.72),
	"power_box": Vector3(0.86, 1.39, 0.42),
	"air_unit": Vector3(0.94, 0.7, 0.38),
	"pipe_stack": Vector3(2.8, 0.5, 0.8),
	"flood_light": Vector3(0.3, 2.3, 0.3),
	"lamp_post": Vector3(0.36, 5.0, 0.36),
	"road_barrier": Vector3(1.84, 0.92, 0.4),
	"post": Vector3(0.2, 0.98, 0.2),
	"forklift": Vector3(1.1, 2.1, 2.0),
	"tarp_pile": Vector3(1.6, 0.85, 1.05),
	"workbench": Vector3(1.8, 0.92, 0.7),
	"rubble": Vector3(0.8, 0.35, 0.7),
	"scaffold": Vector3(2.1, 2.0, 0.86),
	"duct": Vector3(0.5, 2.0, 0.5),
}
## 충돌 상자의 가운데가 원점에서 벗어난 것(가로, 세로).
const SOLID_SHIFT := {"duct": Vector2(0.0, 0.25), "forklift": Vector2(0.0, -0.25)}
## 벽이나 높은 곳에 붙는 것: 접지 그림자가 없다.
const HUNG := ["wall_lamp", "hose_box", "wall_pipes", "ladder"]
const SHADE_MARGIN := 0.35
const SHADE_STRENGTH := 0.55

static var _material: ShaderMaterial
static var _material_low := false
static var _meshes := {}


## 맵의 소품 파일이 있으면 읽어 놓는다. 서버에서도 부른다(충돌).
static func decorate(map: Node3D) -> void:
	if DisplayServer.get_name() != "headless":
		Fittings.dress(map)
	var path := decor_path(map.scene_file_path)
	if map.scene_file_path.is_empty() or not ResourceLoader.exists(path):
		return
	var decor: Script = load(path)
	var constants := decor.get_script_constant_map()
	var flip: bool = map.get("reflect") == true
	place(map, mirrored(constants.get("HALF", []), flip) + (constants.get("CENTER", []) as Array))
	add_marks(map, mirrored(constants.get("HALF_MARKS", []), flip)
		+ (constants.get("CENTER_MARKS", []) as Array))
	for method: Dictionary in decor.get_script_method_list():
		if method["name"] == "build":
			decor.call("build", map)


## 맵 씬의 소품 파일: maps/<맵>/decor_<맵>.gd.
static func decor_path(scene_path: String) -> String:
	var folder := scene_path.get_base_dir()
	return "%s/decor_%s.gd" % [folder, folder.get_file()]


## 소품 목록에 상대편 짝을 더한다. 맵이 대칭이라 두 팀의 엄폐물이 같아야 한다.
## 짝은 180도 돌린 것이고, reflect면 z = 0 선에 비춘 것이다(maps/arena_base.gd와 같은 뜻).
static func mirrored(items: Array, reflect := false) -> Array:
	var all := items.duplicate()
	for item: Array in items:
		var twin := item.duplicate()
		var at: Vector3 = item[1]
		twin[1] = Vector3(at.x if reflect else -at.x, at.y, -at.z)
		twin[2] = 180.0 - float(item[2]) if reflect else float(item[2]) + 180.0
		all.append(twin)
	return all


## 소품을 놓는다. items의 각 항목은 [이름, 자리, 도는 각도(도), 색, 충돌 여부]. 뒤의 둘은 생략할 수 있다.
static func place(parent: Node3D, items: Array) -> void:
	_add_solids(parent, items)
	if DisplayServer.get_name() == "headless" or items.is_empty():
		return
	var groups := {}
	for item: Array in items:
		groups.get_or_add(item[0], []).append(item)
	for kind: String in groups:
		_add_group(parent, kind, groups[kind])
	_add_shades(parent, items)


## 바닥과 벽의 자국. 몇 개를 깔아도 그리기 호출 한 번이다. items의 각 항목은
## [이름(MARKS), 자리, 도는 각도(도), 크기(m), 색(생략 가능), 벽인지(생략하면 바닥)].
static func add_marks(parent: Node3D, items: Array) -> void:
	if DisplayServer.get_name() == "headless" or items.is_empty():
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = items.size()
	for index in items.size():
		var item: Array = items[index]
		var size: Vector2 = item[3]
		var place := transform_of(item)
		if item.size() > 5 and item[5]:
			# 세운 판: 판의 위(-z)가 하늘, 앞면이 바라보는 쪽이다.
			place.basis = place.basis * Basis(Vector3.RIGHT, PI * 0.5)
		place.basis = place.basis * Basis.from_scale(Vector3(size.x, 1.0, size.y))
		multimesh.set_instance_transform(index, place)
		multimesh.set_instance_color(index, item[4] if item.size() > 4 else Color.WHITE)
		var wet: bool = WET.has(item[0])
		var cell := MARKS.find(WET[item[0]] if wet else item[0])
		multimesh.set_instance_custom_data(index, Color(cell, 1.0 if wet else 0.0, 0.0))
	var look := ShaderMaterial.new()
	look.shader = load(SHADERS + "decal.gdshader")
	look.set_shader_parameter("atlas", load(DECALS))
	_instance(parent, multimesh, look).name = "Marks"


static func transform_of(item: Array) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(item[2]))), item[1])


static func _add_solids(parent: Node3D, items: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "PropSolids"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var shapes := {}
	for item: Array in items:
		var kind: String = item[0]
		if item.size() < 5 or not item[4] or not SOLIDS.has(kind):
			continue
		var size: Vector3 = SOLIDS[kind]
		if not shapes.has(kind):
			shapes[kind] = BoxShape3D.new()
			(shapes[kind] as BoxShape3D).size = size
		var shift: Vector2 = SOLID_SHIFT.get(kind, Vector2.ZERO)
		var solid := CollisionShape3D.new()
		solid.shape = shapes[kind]
		solid.transform = transform_of(item) * Transform3D(
			Basis.IDENTITY, Vector3(shift.x, size.y * 0.5, shift.y)
		)
		body.add_child(solid)
	if body.get_child_count() == 0:
		body.free()
		return
	parent.add_child(body)


static func _add_group(parent: Node3D, kind: String, items: Array) -> void:
	var mesh := _mesh(kind)
	if mesh == null:
		push_error("no prop named " + kind)
		return
	var multimesh := _multimesh(mesh, items.size(), false)
	for index in items.size():
		multimesh.set_instance_transform(index, transform_of(items[index]))
		var tint: Color = items[index][3] if items[index].size() > 3 else Color.WHITE
		multimesh.set_instance_color(index, tint)
	var instance := _instance(parent, multimesh, material())
	instance.name = "Props_" + kind
	WorldLight.cast_static(instance)


static func _add_shades(parent: Node3D, items: Array) -> void:
	var grounded := items.filter(func(item: Array) -> bool: return not item[0] in HUNG)
	if grounded.is_empty():
		return
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var multimesh := _multimesh(plane, grounded.size(), true)
	for index in grounded.size():
		var item: Array = grounded[index]
		var box := _mesh(item[0]).get_aabb()
		var inner := Vector2(box.size.x, box.size.z)
		var outer := inner + Vector2.ONE * SHADE_MARGIN * 2.0
		var spot := transform_of(item) * Transform3D(
			Basis.from_scale(Vector3(outer.x, 1.0, outer.y)),
			Vector3(box.get_center().x, 0.014, box.get_center().z)
		)
		multimesh.set_instance_transform(index, spot)
		# 판의 가운데 몫을 조금 줄여, 발이 가는 소품의 그림자가 네모로 도드라지지 않게 한다.
		var share := inner / outer * 0.8
		multimesh.set_instance_custom_data(index, Color(share.x, share.y, SHADE_STRENGTH))
	var shade := ShaderMaterial.new()
	shade.shader = load(SHADERS + "prop_shade.gdshader")
	_instance(parent, multimesh, shade).name = "PropShades"


static func _multimesh(mesh: Mesh, count: int, custom: bool) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = not custom
	multimesh.use_custom_data = custom
	multimesh.mesh = mesh
	multimesh.instance_count = count
	return multimesh


static func _instance(parent: Node3D, multimesh: MultiMesh, look: Material) -> MultiMeshInstance3D:
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func material() -> ShaderMaterial:
	var low := Settings.low_graphics()
	if _material == null or _material_low != low:
		_material_low = low
		_material = ShaderMaterial.new()
		_material.shader = load("%sprop%s.gdshader" % [SHADERS, "_low" if low else ""])
		_material.set_shader_parameter("sheet", load(SHEET))
		_material.set_shader_parameter("relief", load(RELIEF))
	return _material


static func _mesh(kind: String) -> Mesh:
	if _meshes.is_empty():
		var kit := (load(KIT) as PackedScene).instantiate()
		for found in kit.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(found.name)] = (found as MeshInstance3D).mesh
		kit.free()
	return _meshes.get(kind)
