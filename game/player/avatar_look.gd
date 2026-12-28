extends RefCounted
## 다른 병사의 겉모습: 팀 색으로 물든 군복과 테두리 빛(game/world/shaders/avatar.gdshaderinc),
## 팀마다 다른 머리와 등 장비(색을 못 가려도 윤곽으로 편을 알 수 있다), 쓰러질 때 함께 떨어지는 총,
## 사라지기 전에 땅으로 가라앉는 몸. 동작은 remote_avatar.gd가 맡고 여기는 재질과 붙임 장비만 맡는다.

const Settings := preload("res://game/core/settings.gd")
const WorldLight := preload("res://game/world/world_light.gd")
## 쓰러진 병사의 총이 땅에 닿기까지(초)와 땅에 누운 높이(m).
const GUN_FALL_TIME := 0.45
const GUN_REST_HEIGHT := 0.06
## 시체가 사라지기 전 가라앉는 시간(초)과 깊이(m).
const SINK_TIME := 0.7
const SINK_DEPTH := 0.5

## 적만 차는 어깨 갑옷. 색을 못 가리거나 역광이어도 넓고 네모난 어깨로 적인지 안다. 머리보다 높이
## 올라가지 않으므로 엄폐물 위로 더 드러나지 않는다. 자리는 병사 모델의 좌표(키 1.0)다.
const ARMOR_BONE := "Spine2"
const CENTER_X := 0.029
## 병사 텍스처에서 고른 천(팀 색으로 물든다)과 장비(어두운 중립색)의 한 점.
const CLOTH_UV := Vector2(0.2373, 0.793)
const GEAR_UV := Vector2(0.8203, 0.8408)

## 저사양에서 발밑에 까는 둥근 그림자(실시간 그림자 지도가 없다)의 지름과 띄우는 높이. 모델 좌표다.
const BLOB_SIZE := 0.62
const BLOB_LIFT := 0.009

static var _armor_mesh: ArrayMesh
static var _blob_mesh: PlaneMesh

var _model: Node3D
var _material: ShaderMaterial
var _armor: MeshInstance3D
var _blob: MeshInstance3D
var _fall: Tween


## model은 soldier.glb 인스턴스. 텍스처를 팀 색 셰이더로 옮긴다. 병사마다 색이 달라 재질도 따로다.
func _init(model: Node3D) -> void:
	_model = model
	var low := Settings.low_graphics()
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var part := found as MeshInstance3D
		var source := part.mesh.surface_get_material(0) as BaseMaterial3D
		_material = ShaderMaterial.new()
		_material.shader = load(
			"res://game/world/shaders/avatar%s.gdshader" % ("_low" if low else "")
		)
		_material.set_shader_parameter("albedo_map", source.albedo_texture)
		_material.set_shader_parameter("normal_map", source.normal_texture)
		_material.set_shader_parameter("orm_map", source.roughness_texture)
		part.set_surface_override_material(0, _material)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		WorldLight.cast_actor(part)
	_wear_armor()
	if low:
		_blob = MeshInstance3D.new()
		_blob.mesh = _blob_shape()
		_blob.position.y = BLOB_LIFT
		_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(_blob)


func set_color(color: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("team", color)
	if _armor != null:
		# 아군은 푸른색, 적은 붉은색 계열이다(game/net/match_view.gd).
		_armor.visible = color.r > color.b


func _wear_armor() -> void:
	var skeleton := _model.find_child("Skeleton3D", true, false) as Skeleton3D
	var bone := skeleton.find_bone(ARMOR_BONE) if skeleton != null else -1
	if bone < 0:
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = ARMOR_BONE
	skeleton.add_child(holder)
	_armor = MeshInstance3D.new()
	_armor.mesh = _armor_shape()
	_armor.transform = skeleton.get_bone_global_rest(bone).affine_inverse()
	_armor.material_override = _material
	_armor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(_armor)


## 가운데가 짙고 가장자리로 풀리는 둥근 그림자 한 장. 병사 모두가 함께 쓴다.
static func _blob_shape() -> PlaneMesh:
	if _blob_mesh != null:
		return _blob_mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(0.0, 0.0, 0.0, 0.62))
	fade.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	fade.set_offset(0, 0.15)
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(1.0, 0.5)
	picture.width = 32
	picture.height = 32
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_texture = picture
	_blob_mesh = PlaneMesh.new()
	_blob_mesh.size = Vector2.ONE * BLOB_SIZE
	_blob_mesh.material = paint
	return _blob_mesh


## 어깨마다 천을 씌운 둥근 판과 그 밑의 어두운 테, 목 뒤의 판. 병사 모두가 메시 하나를 함께 쓴다.
static func _armor_shape() -> ArrayMesh:
	if _armor_mesh != null:
		return _armor_mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var tilt := Basis(Vector3.BACK, -side * 0.55)
		var spot := Vector3(CENTER_X + side * 0.128, 0.832, -0.188)
		_add_shell(tool, Transform3D(tilt.scaled_local(Vector3(0.062, 0.034, 0.066)), spot), CLOTH_UV)
		var rim := spot + tilt * Vector3(0.0, -0.010, 0.0)
		_add_shell(tool, Transform3D(tilt.scaled_local(Vector3(0.067, 0.022, 0.071)), rim), GEAR_UV)
	var nape := Vector3(CENTER_X, 0.846, -0.236)
	_add_shell(tool, Transform3D(Basis.from_scale(Vector3(0.070, 0.036, 0.026)), nape), CLOTH_UV)
	_armor_mesh = tool.commit()
	return _armor_mesh


## 눌러 편 공 하나를 더한다. 텍스처는 한 점(uv)만 읽어 판 전체가 한 색이 된다.
static func _add_shell(tool: SurfaceTool, place: Transform3D, uv: Vector2) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 10
	ball.rings = 5
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tilt := place.basis.inverse().transposed()
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		var normal := (tilt * points[index]).normalized()
		tool.set_normal(normal)
		tool.set_tangent(Plane(normal.cross(Vector3(0.31, 0.2, 0.93)).normalized(), 1.0))
		tool.set_uv(uv)
		tool.add_vertex(place * points[index])


## 살아 있거나 쓰러졌을 때 한 번씩 부른다. 쓰러지면 총을 몸 옆 땅에 떨어뜨리고, show_time이 끝나기
## 직전에 몸과 총을 함께 가라앉힌다. 살아나면 제자리로 돌린다(총 자리는 매 프레임 손에 맞춘다).
func set_alive(alive: bool, gun: Node3D, show_time: float) -> void:
	if _fall != null:
		_fall.kill()
		_fall = null
	_model.position.y = 0.0
	if _blob != null:
		_blob.visible = alive
	if gun == null:
		return
	gun.visible = true
	if alive or not _model.is_inside_tree():
		return
	var start := gun.position
	var turned := gun.basis.get_rotation_quaternion()
	var ahead := -gun.basis.z
	var yaw := atan2(-ahead.x, -ahead.z) + 0.6
	# 옆으로 누운 총: 총열이 땅과 나란하고 옆면이 위를 본다.
	var lying := Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.BACK, PI * 0.5)
	var rest := Vector3(start.x * 1.4, GUN_REST_HEIGHT, start.z * 1.3)
	_fall = _model.create_tween()
	_fall.tween_method(_drop.bind(gun, start, rest, turned, lying), 0.0, 1.0, GUN_FALL_TIME)
	_fall.tween_interval(maxf(show_time - GUN_FALL_TIME - SINK_TIME, 0.0))
	_fall.tween_method(_sink.bind(gun), 0.0, SINK_DEPTH, SINK_TIME)


func _drop(
	t: float, gun: Node3D, from: Vector3, to: Vector3, turned: Quaternion, lying: Quaternion
) -> void:
	if not is_instance_valid(gun):
		return
	var at := from.lerp(to, t)
	at.y = lerpf(from.y, to.y, t * t)
	gun.transform = Transform3D(Basis(turned.slerp(lying, sqrt(t))), at)


func _sink(depth: float, gun: Node3D) -> void:
	_model.position.y = -depth
	if is_instance_valid(gun):
		gun.position.y = GUN_REST_HEIGHT - depth
