extends RefCounted
## 맵 꾸밈(보이기만 하고 플레이에는 영향이 없다): 하늘 사진, 지평선까지 이어지는 땅,
## 물체 바닥의 접지 그림자, 경기장 밖 건물의 지붕과 문.
## 웹 빌드(Compatibility 렌더러)에는 SSAO가 없어서, 물체가 바닥에 떠 보이지 않도록 접지 그림자를 직접 깐다.

const Settings := preload("res://game/core/settings.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const MapLook := preload("res://game/world/map_look.gd")
## 접지 그림자가 물체 둘레로 번지는 폭(m)과 진하기. 해 그림자를 끄는 저사양 설정에서는
## 이것이 유일한 그림자라 더 넓고 진하게 깐다.
const CONTACT_MARGIN := 0.7
const CONTACT_STRENGTH := 0.6
const LOW_CONTACT_MARGIN := 1.0
const LOW_CONTACT_STRENGTH := 0.72
const CONTACT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
// 사각형 안쪽(물체 발자국)이 차지하는 비율. 0~1, 가로와 세로.
uniform vec2 inner = vec2(0.5);
uniform float strength = 0.5;
void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	vec2 d = max(p - inner, vec2(0.0)) / max(vec2(1.0) - inner, vec2(0.001));
	float fall = 1.0 - clamp(length(d), 0.0, 1.0);
	ALBEDO = vec3(0.0);
	ALPHA = fall * fall * strength;
}
"""
## 지평선까지 깔리는 땅의 한 변(m).
const FAR_GROUND_SIZE := 2400.0
## 먼 경치의 띠가 서는 거리(m)와 담는 높이(도). make_backdrop.py의 LOW, HIGH와 같다.
const FAR_RADIUS := 1050.0
const FAR_LIFT := Vector2(-3.0, 17.0)
## 나무 그림 한 칸이 담는 크기(m). tools/asset_pipeline/make_foliage.py의 FRAMES와 같다.
const CARDS := {
	"spruce": Vector2(5.6, 11.2), "palm": Vector2(7.0, 9.4), "tree": Vector2(9.0, 9.0),
}

static var _contact_shader: Shader
static var _contact_materials := {}


## 하늘 사진(파일 경로. 맵을 지을 때 읽는다)을 쓰고, 사진 속 해(sun_uv, 0~1)의 방위로 태양 조명을 돌린다.
## elevation_deg가 0보다 크면 조명의 고도는 그 값으로 둔다(해가 너무 낮은 사진에서 그림자가 지나치게 길지 않게).
static func use_sky(
	environment: Environment, panorama: String, sun_uv: Vector2, energy: float,
	sun: DirectionalLight3D, elevation_deg := 0.0
) -> void:
	var material := PanoramaSkyMaterial.new()
	material.panorama = load(panorama)
	material.energy_multiplier = energy
	var sky := Sky.new()
	sky.sky_material = material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.sky_rotation = Vector3.ZERO
	sun.basis = Basis.looking_at(-sky_direction(sun_uv, elevation_deg), Vector3.UP)


## 파노라마의 (u, v)가 가리키는 방향. Godot 하늘 셰이더는 u = atan2(x, -z) / TAU(0~1로 감음),
## v = acos(y) / PI로 읽는다: u = 0이 -Z, u = 0.25가 +X.
static func sky_direction(uv: Vector2, elevation_deg := 0.0) -> Vector3:
	var azimuth := uv.x * TAU
	var elevation := (0.5 - uv.y) * PI
	if elevation_deg > 0.0:
		elevation = deg_to_rad(elevation_deg)
	return Vector3(sin(azimuth) * cos(elevation), sin(elevation), -cos(azimuth) * cos(elevation))


## 경기장 바깥으로 지평선까지 이어지는 땅. 안개가 끝을 가린다.
static func add_far_ground(parent: Node3D, kind: String) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(FAR_GROUND_SIZE, FAR_GROUND_SIZE)
	plane.material = Surfaces.material(kind)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.position = Vector3(0.0, -0.02, 0.0)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ground)


## 바닥에 닿은 상자(중심 center, 크기 size) 둘레에 번지는 어두운 접지 그림자.
static func add_contact_shadow(parent: Node3D, center: Vector3, size: Vector3) -> void:
	# 땅에 닿지 않거나 땅 밑(판 바닥)에 있는 상자는 땅 위에 그림자를 남기지 않는다.
	if center.y - size.y * 0.5 > 0.05 or center.y + size.y * 0.5 < 0.05:
		return
	var low := Settings.low_graphics()
	var margin := LOW_CONTACT_MARGIN if low else CONTACT_MARGIN
	var outer := Vector2(size.x, size.z) + Vector2.ONE * margin * 2.0
	var quad := PlaneMesh.new()
	quad.size = outer
	quad.material = _contact_material(
		Vector2(size.x, size.z) / outer, LOW_CONTACT_STRENGTH if low else CONTACT_STRENGTH
	)
	var shadow := MeshInstance3D.new()
	shadow.mesh = quad
	shadow.position = Vector3(center.x, 0.012, center.z)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.add_to_group(MapLook.CONTACT_GROUP)
	parent.add_child(shadow)


static func _contact_material(inner: Vector2, strength: float) -> ShaderMaterial:
	var key := "%.3f,%.3f,%.2f" % [inner.x, inner.y, strength]
	if _contact_materials.has(key):
		return _contact_materials[key]
	if _contact_shader == null:
		_contact_shader = Shader.new()
		_contact_shader.code = CONTACT_SHADER
	var material := ShaderMaterial.new()
	material.shader = _contact_shader
	material.set_shader_parameter("inner", inner)
	material.set_shader_parameter("strength", strength)
	_contact_materials[key] = material
	return material


## 경기장 밖 건물 하나: 몸체, 지붕, 경기장 쪽 벽의 문과 창, 접지 그림자.
## kind가 "warehouse"면 박공지붕 창고, "planks_far"면 눈 덮인 박공지붕 통나무집,
## 아니면 평지붕에 난간이 있는 집.
static func add_building(parent: Node3D, center: Vector3, size: Vector3, kind: String) -> void:
	_add_mesh(parent, _box(size), center, Surfaces.material(kind))
	# 경기장(원점)을 바라보는 벽: x와 z 중 원점 쪽으로 더 많이 드러난 면.
	var facing := Vector3(-signf(center.x), 0.0, 0.0)
	if absf(center.z) - size.z * 0.5 > absf(center.x) - size.x * 0.5:
		facing = Vector3(0.0, 0.0, -signf(center.z))
	# along: 그 벽을 따라가는 방향, width: 벽의 길이.
	var along := Vector3(absf(facing.z), 0.0, absf(facing.x))
	var width := size.x if along.x > 0.5 else size.z
	var depth := size.z if along.x > 0.5 else size.x
	# 벽면 바로 앞, 바닥 높이(y = 0)를 기준으로 문과 창을 붙인다.
	var face := center + facing * (depth * 0.5 + 0.03) - Vector3.UP * center.y
	if kind == "warehouse":
		_add_warehouse_details(parent, center, size, face, along, width)
	elif kind == "planks_far":
		_add_cabin_details(parent, center, size, face, along, width)
	else:
		_add_house_details(parent, center, size, face, along, width, kind)
	add_contact_shadow(parent, center, size)


## 창고: 긴 쪽으로 용마루가 지나가는 박공지붕, 셔터 문 두 개, 높은 창 띠.
static func _add_warehouse_details(
	parent: Node3D, center: Vector3, size: Vector3, face: Vector3, along: Vector3, width: float
) -> void:
	var top := center + Vector3.UP * size.y * 0.5
	add_gable_roof(
		parent, top, Vector2(size.x, size.z), size.y * 0.22, _flat(Color(0.32, 0.34, 0.36), 0.7)
	)
	var door_height := minf(5.0, size.y * 0.55)
	for side: float in [-0.25, 0.25]:
		_add_mesh(
			parent, _face_box(along, 4.2, door_height),
			face + along * width * side + Vector3.UP * door_height * 0.5,
			_flat(Color(0.2, 0.22, 0.24), 0.6)
		)
	_add_mesh(
		parent, _face_box(along, width * 0.85, 0.9), face + Vector3.UP * size.y * 0.82,
		_flat(Color(0.08, 0.1, 0.12), 0.25)
	)


## 통나무집: 처마가 나온 눈 덮인 박공지붕, 문 하나, 양옆 창.
static func _add_cabin_details(
	parent: Node3D, center: Vector3, size: Vector3, face: Vector3, along: Vector3, width: float
) -> void:
	var top := center + Vector3.UP * size.y * 0.5
	var eaves := Vector2(size.x, size.z) + Vector2.ONE * 0.8
	add_gable_roof(parent, top, eaves, minf(size.x, size.z) * 0.45, Surfaces.material("roof_snow"))
	var dark := _flat(Color(0.07, 0.06, 0.05), 0.4, 0.0)
	_add_mesh(parent, _face_box(along, 1.2, 2.1), face + Vector3.UP * 1.05, dark)
	for side: float in [-0.3, 0.3]:
		var spot := face + along * width * side + Vector3.UP * 1.7
		_add_mesh(parent, _face_box(along, 1.0, 0.9), spot, dark)


## 박공지붕: 처마 밑면이 top(지붕 바닥 가운데)에 오고, 용마루가 긴 쪽으로 지나간다.
## footprint는 [x, z] 크기, height는 용마루까지의 높이.
static func add_gable_roof(
	parent: Node3D, top: Vector3, footprint: Vector2, height: float, material: Material
) -> MeshInstance3D:
	var prism := PrismMesh.new()
	var long_x := footprint.x >= footprint.y
	var span := footprint.y if long_x else footprint.x
	var length := footprint.x if long_x else footprint.y
	prism.size = Vector3(span, height, length)
	var roof := _add_mesh(parent, prism, top + Vector3.UP * height * 0.5, material)
	roof.rotation.y = PI * 0.5 if long_x else 0.0
	return roof


## 집: 난간으로 두른 평지붕과 그 위의 계단방, 층마다 깊이가 있는 창들.
static func _add_house_details(
	parent: Node3D, center: Vector3, size: Vector3, face: Vector3, along: Vector3, width: float,
	kind: String
) -> void:
	var look := Surfaces.material(kind)
	var top := center.y + size.y * 0.5
	for side: float in [-1.0, 1.0]:
		_add_mesh(parent, _box(Vector3(size.x + 0.3, 0.9, 0.35)),
			Vector3(center.x, top + 0.42, center.z + side * (size.z * 0.5 - 0.03)), look)
		_add_mesh(parent, _box(Vector3(0.35, 0.9, size.z - 0.4)),
			Vector3(center.x + side * (size.x * 0.5 - 0.03), top + 0.42, center.z), look)
	# 옥상의 계단방과 낮은 창고: 집마다 다른 구석에 선다.
	var pick := 1.0 if int(absf(center.x) + absf(center.z)) % 2 == 0 else -1.0
	var hut := Vector3(3.6, 2.3, 3.0)
	_add_mesh(parent, _box(hut), Vector3(center.x + pick * (size.x * 0.5 - 2.6), top + 1.15,
		center.z - pick * (size.z * 0.5 - 2.4)), look)
	_add_mesh(parent, _box(Vector3(2.4, 1.3, 4.2)), Vector3(center.x - pick * (size.x * 0.5 - 2.2),
		top + 0.65, center.z + pick * (size.z * 0.5 - 3.4)), look)
	var hollow := _flat(Color(0.09, 0.08, 0.08), 0.3)
	var columns := maxi(int(width / 4.0), 1)
	for row in maxi(int(size.y / 3.2), 1):
		for column in columns:
			var offset := (float(column) + 0.5) / columns - 0.5
			var spot := face + along * width * offset * 0.85 + Vector3.UP * (1.8 + row * 3.2)
			_add_mesh(parent, _face_box(along, 1.1, 1.2), spot, hollow)
			for edge: float in [-0.68, 0.68]:
				_add_mesh(parent, _face_box(along, 1.5, 0.14, 0.24), spot + Vector3.UP * edge, look)


## 벽면에 붙이는 얇은 판: 벽을 따라 length, 높이 height, 두께 thick.
static func _face_box(along: Vector3, length: float, height: float, thick := 0.08) -> BoxMesh:
	if along.x > 0.5:
		return _box(Vector3(length, height, thick))
	return _box(Vector3(thick, height, length))


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _add_mesh(
	parent: Node3D, mesh: Mesh, at: Vector3, material: Material
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
	return instance


## 텍스처 없는 칠한 재질. 금속(창고 지붕, 문)은 metallic을 그대로 두고, 나무와 잎은 0으로 준다.
static func _flat(color: Color, roughness: float, metallic := 0.0) -> Material:
	return Surfaces.flat(color, roughness, metallic)


## 경기장 둘레의 나무들: 그림(maps/textures/<kind>.webp)을 입힌 네모 두 장을 엇갈려 세운다. 가까이 갈 수 없는
## 데라 삼각형 넷이면 된다. inner(경기장 가로·세로 절반)보다 margin만큼 밖에서 radius까지 흩어 심고,
## avoid의 [중심, 크기] 상자(배경 건물) 자리는 비운다. 멀티메시 하나라 수백 그루도 그리기 호출은 하나다.
static func add_trees(
	parent: Node3D, kind: String, inner: Vector2, margin: float, radius: float, count: int,
	avoid: Array
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261128
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < count and tries < count * 20:
		tries += 1
		var away := lerpf(minf(inner.x, inner.y), radius, pow(rng.randf(), 0.8))
		var at := Vector3.BACK.rotated(Vector3.UP, rng.randf() * TAU) * away
		if absf(at.x) < inner.x + margin and absf(at.z) < inner.y + margin:
			continue
		if _inside_any(at, avoid, 3.0):
			continue
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		spots.append(Transform3D(turn.scaled(Vector3.ONE * rng.randf_range(0.75, 1.35)), at))
	plant_cards(parent, kind, spots, rng)


## 정해진 자리마다 나무 그림을 세운다(add_trees, maps/outskirts.gd).
static func plant_cards(
	parent: Node3D, kind: String, spots: Array[Transform3D], rng: RandomNumberGenerator
) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _card(CARDS[kind])
	multimesh.instance_count = spots.size()
	for index in spots.size():
		multimesh.set_instance_transform(index, spots[index])
		# 두 그루 가운데 하나, 밝기.
		multimesh.set_instance_custom_data(index, Color(float(rng.randi() % 2), rng.randf(), 0.0))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Trees"
	instance.multimesh = multimesh
	instance.material_override = _picture("cards", "sheet", Surfaces.TEXTURE_DIR + kind + ".webp")
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


## 엇갈린 네모 두 장. size는 그림 한 칸이 담는 크기(m).
static func _card(size: Vector2) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn: float in [0.0, PI * 0.5]:
		var side := Vector3.RIGHT.rotated(Vector3.UP, turn) * size.x * 0.5
		for corner: Vector2 in [
			Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)
		]:
			tool.set_uv(corner)
			tool.set_normal(Vector3.UP)
			tool.add_vertex(side * (corner.x * 2.0 - 1.0) + Vector3.UP * size.y * (1.0 - corner.y))
	return tool.commit()


## 지평선의 먼 경치(산, 숲, 도시): 맵의 해로 미리 그려 둔 띠(maps/sky/<맵>_far.webp,
## tools/asset_pipeline/make_backdrop.py)를 원통 안쪽에 입힌다. 삼각형 128개, 그리기 호출 하나.
## map은 WorldEnvironment를 가진 맵이다. 그 안개 색으로 산자락을 땅의 안개와 잇는다.
static func add_far_view(map: Node3D, title: String) -> void:
	const SEGMENTS := 64
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in SEGMENTS:
		for corner: Vector2 in [
			Vector2(0, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)
		]:
			var share := (index + corner.x) / SEGMENTS
			var lift := deg_to_rad(lerpf(FAR_LIFT.y, FAR_LIFT.x, corner.y))
			# 파노라마와 같은 방위: 0이 -Z, 0.25가 +X.
			var way := Vector3(sin(share * TAU), tan(lift), -cos(share * TAU))
			tool.set_uv(Vector2(share, corner.y))
			tool.add_vertex(way * FAR_RADIUS)
	var instance := MeshInstance3D.new()
	instance.name = "FarView"
	instance.mesh = tool.commit()
	instance.position.y = 2.0
	var look := _picture("far_view", "view", "res://maps/sky/%s_far.webp" % title)
	var air := (map.get_node("WorldEnvironment") as WorldEnvironment).environment
	look.set_shader_parameter("haze", air.fog_light_color)
	# 다른 투명한 것(연기, 먼지)보다 먼저 그린다.
	look.render_priority = -10
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(instance)


## 그림 한 장을 쓰는 재질.
static func _picture(shader: String, slot: String, path: String) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load("%s%s.gdshader" % [Surfaces.SHADER_DIR, shader])
	made.set_shader_parameter(slot, Surfaces.use(path))
	return made


static func _inside_any(at: Vector3, boxes: Array, margin: float) -> bool:
	for box: Array in boxes:
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		var near_x := absf(at.x - center.x) < size.x * 0.5 + margin
		if near_x and absf(at.z - center.z) < size.z * 0.5 + margin:
			return true
	return false
