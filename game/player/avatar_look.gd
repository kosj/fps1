extends RefCounted
## 다른 병사의 겉모습: 팀 색으로 물든 군복과 테두리 빛(game/world/shaders/avatar.gdshaderinc),
## 적만 차는 어깨 갑옷(색을 못 가려도 윤곽으로 편을 알 수 있다), 저사양에서 발밑에 까는 그림자.
## 동작과 쓰러지기는 remote_avatar.gd가 맡고 여기는 재질과 붙임 장비만 맡는다.

const Settings := preload("res://game/core/settings.gd")
const WorldLight := preload("res://game/world/world_light.gd")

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


## 저사양 그림자를 두 발 사이에 놓는다. middle은 모델 좌표에서 몸의 가운데.
func put_shadow(middle: Vector3) -> void:
	if _blob != null:
		_blob.position = middle + Vector3.UP * BLOB_LIFT


func show_shadow(on: bool) -> void:
	if _blob != null:
		_blob.visible = on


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
