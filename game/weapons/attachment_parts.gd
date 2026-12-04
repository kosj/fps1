extends RefCounted
## 1인칭 총 모델에 부착물(game/weapons/attachments.gd)을 단순한 상자와 원통으로 붙인다.
## 총 모델 좌표: -Z가 총구 쪽, +Y가 위, 원점은 총열 축(tools/asset_pipeline/build_weapons.py).
## 조준경의 조준점은 무기 데이터의 sight_height 높이, x = 0에 둔다. 정조준하면 화면 한가운데에 온다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
## 무기 번호별 조준경 자리: [레일 윗면 높이, 조준경 가운데의 z]. 가늠자 바로 앞(눈 쪽)에 둬서
## 정조준했을 때 창이 넉넉히 보이게 한다. 저격총은 붙박이 조준경이다.
const MOUNTS := {0: [0.0525, 0.0], 1: [0.0545, 0.0], 2: [0.044, 0.0]}
## 무기 번호별 총구 장치 반지름(m).
const BORE := {0: 0.0135, 1: 0.0125, 2: 0.0145, 3: 0.0125}
const SUPPRESSOR_LENGTH := 0.15
## 소음기가 총구 뒤로 겹치는 길이(소염기를 덮는다).
const SUPPRESSOR_OVERLAP := 0.02
const COMPENSATOR_LENGTH := 0.05
const EXTENSION_HEIGHT := 0.045
const RETICLE := Color(1.0, 0.16, 0.1)

static var _materials := {}


## 부착물 모델을 붙이고 새 총구 위치(총 모델 좌표)를 돌려준다.
static func attach(model: Node3D, data: Resource, muzzle_at: Vector3) -> Vector3:
	var id := Armory.id_of(data)
	var optic := int(data.get("optic"))
	if optic != Attachments.NO_OPTIC and MOUNTS.has(id):
		var mount: Array = MOUNTS[id]
		_optic(model, optic, float(mount[0]), float(mount[1]), float(data.get("sight_height")))
	var bore := float(BORE.get(id, 0.0125))
	match int(data.get("muzzle")):
		Attachments.SUPPRESSOR:
			muzzle_at = _suppressor(model, muzzle_at, bore)
		Attachments.COMPENSATOR:
			muzzle_at = _compensator(model, muzzle_at, bore)
	if bool(data.get("extended_mag")):
		_extend_mag(model)
	return muzzle_at


## 레드 닷(둥근 창, 점 하나) 또는 홀로그래픽(넓은 네모 창, 고리와 점).
static func _optic(model: Node3D, optic: int, rail: float, at_z: float, center: float) -> void:
	var holo := optic == Attachments.HOLO
	var half := Vector2(0.017, 0.0125) if holo else Vector2(0.0125, 0.0125)
	var length := 0.034 if holo else 0.022
	var frame := 0.002
	var root := Node3D.new()
	root.name = "optic"
	root.position = Vector3(0.0, 0.0, at_z)
	model.add_child(root)
	var metal := _material("optic")
	var bottom := center - half.y - frame
	# 레일 고정대와 받침.
	_box(root, Vector3(0.0, rail + 0.003, 0.0), Vector3(0.022, 0.006, length * 0.9), metal)
	_box(root, Vector3(0.0, (rail + 0.006 + bottom) * 0.5, 0.0),
		Vector3(0.012, bottom - rail - 0.006, length * 0.7), metal)
	# 창틀: 아래, 위, 양옆.
	var width := half.x * 2.0 + frame * 2.0
	_box(root, Vector3(0.0, center - half.y - frame * 0.5, 0.0), Vector3(width, frame, length), metal)
	_box(root, Vector3(0.0, center + half.y + frame * 0.5, 0.0), Vector3(width, frame, length), metal)
	for side: float in [-1.0, 1.0]:
		_box(root, Vector3(side * (half.x + frame * 0.5), center, 0.0),
			Vector3(frame, half.y * 2.0, length), metal)
	# 앞쪽 유리와 그 위에 비치는 조준점.
	var glass_z := -length * 0.5 + 0.003
	var glass := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = half * 2.0
	quad.material = _material("glass")
	glass.mesh = quad
	glass.position = Vector3(0.0, center, glass_z)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glass)
	var dot := SphereMesh.new()
	dot.radius = 0.0007 if holo else 0.0009
	dot.height = dot.radius * 2.0
	dot.radial_segments = 8
	dot.rings = 4
	dot.material = _material("reticle")
	_mesh(root, dot, Vector3(0.0, center, glass_z + 0.0006))
	if holo:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.0043
		ring.outer_radius = 0.0051
		ring.rings = 24
		ring.ring_segments = 4
		ring.material = _material("reticle")
		var placed := _mesh(root, ring, Vector3(0.0, center, glass_z + 0.0006))
		placed.rotation.x = PI * 0.5


## 소음기: 총구 앞으로 뻗은 굵은 원통. 새 총구는 소음기 끝이다.
static func _suppressor(model: Node3D, muzzle_at: Vector3, bore: float) -> Vector3:
	var radius := bore + 0.005
	var middle := muzzle_at.z - SUPPRESSOR_LENGTH * 0.5 + SUPPRESSOR_OVERLAP
	_tube(model, Vector3(muzzle_at.x, muzzle_at.y, middle), radius, SUPPRESSOR_LENGTH,
		_material("suppressor"))
	# 양 끝의 조금 굵은 띠.
	for end: float in [-1.0, 1.0]:
		var z: float = middle + end * (SUPPRESSOR_LENGTH * 0.5 - 0.006)
		_tube(model, Vector3(muzzle_at.x, muzzle_at.y, z), radius + 0.0012, 0.01, _material("optic"))
	return Vector3(muzzle_at.x, muzzle_at.y, middle - SUPPRESSOR_LENGTH * 0.5)


## 보정기: 짧은 원통 위에 가스가 빠지는 구멍(어두운 홈) 셋.
static func _compensator(model: Node3D, muzzle_at: Vector3, bore: float) -> Vector3:
	var middle := muzzle_at.z - COMPENSATOR_LENGTH * 0.5 + 0.01
	_tube(model, Vector3(muzzle_at.x, muzzle_at.y, middle), bore + 0.0015, COMPENSATOR_LENGTH,
		_material("optic"))
	for index in 3:
		var z := middle - 0.012 + index * 0.012
		_box(model, Vector3(muzzle_at.x, muzzle_at.y + bore + 0.0012, z),
			Vector3(0.011, 0.003, 0.005), _material("port"))
	return Vector3(muzzle_at.x, muzzle_at.y, middle - COMPENSATOR_LENGTH * 0.5)


## 확장 탄창: 탄창 바닥에 같은 재질로 길이를 더하고 바닥판을 붙인다(재장전 때 함께 움직인다).
static func _extend_mag(model: Node3D) -> void:
	var mag := model.find_child("mag", true, false)
	var mesh_node := mag as MeshInstance3D
	if mesh_node == null and mag != null:
		var found := mag.find_children("*", "MeshInstance3D", true, false)
		mesh_node = found[0] as MeshInstance3D if not found.is_empty() else null
	if mesh_node == null or mesh_node.mesh == null:
		return
	var foot := _bottom_face(mesh_node.mesh)
	var at: Vector3 = foot["position"]
	var spread: Vector2 = foot["size"]
	var size := Vector3(spread.x, EXTENSION_HEIGHT, spread.y) * 0.92
	var middle := Vector3(at.x, at.y - EXTENSION_HEIGHT * 0.5 + 0.004, at.z)
	_box(mesh_node, middle, size, mesh_node.get_active_material(0))
	_box(mesh_node, Vector3(at.x, at.y - EXTENSION_HEIGHT, at.z),
		Vector3(size.x + 0.006, 0.01, size.z + 0.006), _material("port"))


## 메시에서 가장 낮은 면: {"position": (x, 가장 낮은 y, z) 가운데, "size": 그 둘레의 (x, z) 크기}.
static func _bottom_face(mesh: Mesh) -> Dictionary:
	var lowest := INF
	var points := PackedVector3Array()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		points.append_array(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	for point in points:
		lowest = minf(lowest, point.y)
	var low_min := Vector2(INF, INF)
	var low_max := Vector2(-INF, -INF)
	for point in points:
		if point.y <= lowest + 0.02:
			low_min = low_min.min(Vector2(point.x, point.z))
			low_max = low_max.max(Vector2(point.x, point.z))
	var middle := (low_min + low_max) * 0.5
	return {"position": Vector3(middle.x, lowest, middle.y), "size": low_max - low_min}


static func _tube(
	parent: Node3D, center: Vector3, radius: float, length: float, mat: Material
) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = length
	cylinder.radial_segments = 16
	cylinder.rings = 1
	cylinder.material = mat
	var placed := _mesh(parent, cylinder, center)
	placed.rotation.x = PI * 0.5


static func _box(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	return _mesh(parent, box, center)


static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


## 재질: optic(검은 금속), suppressor(무광 검정), port(구멍과 바닥판), glass(푸른 유리),
## reticle(빛나는 빨간 조준점).
static func _material(kind: String) -> Material:
	if _materials.has(kind):
		return _materials[kind]
	var made := StandardMaterial3D.new()
	match kind:
		"optic":
			made.albedo_color = Color(0.085, 0.09, 0.095)
			made.metallic = 0.55
			made.roughness = 0.45
		"suppressor":
			made.albedo_color = Color(0.06, 0.062, 0.065)
			made.metallic = 0.3
			made.roughness = 0.75
		"port":
			made.albedo_color = Color(0.025, 0.025, 0.028)
			made.roughness = 0.9
		"glass":
			made.albedo_color = Color(0.32, 0.5, 0.56, 0.1)
			made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			made.metallic_specular = 0.6
			made.roughness = 0.1
			made.cull_mode = BaseMaterial3D.CULL_DISABLED
		"reticle":
			made.albedo_color = RETICLE
			made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials[kind] = made
	return made
