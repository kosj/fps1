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

var _model: Node3D
var _material: ShaderMaterial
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


func set_color(color: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("team", color)


## 살아 있거나 쓰러졌을 때 한 번씩 부른다. 쓰러지면 총을 몸 옆 땅에 떨어뜨리고, show_time이 끝나기
## 직전에 몸과 총을 함께 가라앉힌다. 살아나면 제자리로 돌린다(총 자리는 매 프레임 손에 맞춘다).
func set_alive(alive: bool, gun: Node3D, show_time: float) -> void:
	if _fall != null:
		_fall.kill()
		_fall = null
	_model.position.y = 0.0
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
