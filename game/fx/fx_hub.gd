extends Node3D
## 짧은 시각 효과를 모아 그리는 곳. 연기·불꽃·파편은 멀티메시 하나, 예광탄 하나, 탄흔 하나라서
## 총알이 수십 발 오가도 그리기 호출은 셋이고, 효과마다 노드를 만들고 지우지 않는다.
## 조각 하나는 "언제, 어디서, 어떤 속도로" 태어났는지만 적어 두고, 움직임은 셰이더가 계산한다
## (game/fx/shaders). 자리가 차면 가장 오래된 것을 덮어쓴다. 무엇을 뿌릴지는 effects.gd가 정한다.
##
## 카메라 흔들림과 폭발 빛(모든 맵 재질이 읽는 global uniform 하나)도 여기서 맡는다.

const Settings := preload("res://game/core/settings.gd")
const ATLAS := "res://game/fx/fx_atlas.png"
const SHADERS := "res://game/fx/shaders/"
const PARTICLES := 640
const LOW_PARTICLES := 320
const TRACERS := 48
const MARKS := 128
const LOW_MARKS := 64
## fx_atlas.png의 칸 번호(tools/asset_pipeline/make_fx_atlas.py와 같다).
const FLASH := 0
const FLASH_SIDE := 4
const SMOKE := 8
const FIRE := 16
const SPARK := 24
const EMBER := 25
const CHUNK := 26
const SPRAY := 29
const GLOW := 31
const HOLE_CONCRETE := 32
const HOLE_METAL := 34
const HOLE_WOOD := 36
const HOLE_SOFT := 38
const HOLE_BRICK := 39
const BLOOD := 40
const FAN := 44
const SPLINTER := 46
const SCORCH := 48
const COLUMN := 50
const DUST_RING := 52
const STAR := 54
## emit의 frames.y가 0이면 두 칸짜리 큰 그림이다.
const BIG := 0
## emit의 motion.z(돌림): 속도 방향으로 늘이기(STRETCH + 배율), 돌리지 않고 세워 두기.
const STRETCH := 100.0
const UPRIGHT := -100.0
## 카메라가 흔들리는 가장 큰 폭(m)과 잦아드는 빠르기(1/초).
const SHAKE_REACH := 0.09
const SHAKE_DECAY := 1.9

static var _hub: Node3D

var _now := 0.0
var _low := false
## 풀마다 [멀티메시 노드, 다음 자리, 마지막 조각이 사라지는 시각].
var _pools := {}
var _light_at := Vector3.ZERO
var _light_reach := 0.0
var _light_left := 0.0
var _light_time := 1.0
var _trauma := 0.0
var _shaken: Camera3D


## parent가 있는 화면의 효과 모음. 없으면 만든다. 화면이 없는 서버에서는 null.
static func of(parent: Node) -> Node3D:
	if DisplayServer.get_name() == "headless" or not parent.is_inside_tree():
		return null
	if is_instance_valid(_hub) and _hub.is_inside_tree():
		return _hub
	var home := parent.get_tree().current_scene
	_hub = new()
	_hub.name = "FxHub"
	(home if home != null else parent).add_child(_hub)
	return _hub


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_low = Settings.low_graphics()
	_add_pool("particle", LOW_PARTICLES if _low else PARTICLES, 2)
	_add_pool("tracer", TRACERS, 3)
	_add_pool("mark", LOW_MARKS if _low else MARKS, 0)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("blast_light", Vector4.ZERO)
	_steady()


func _process(delta: float) -> void:
	_now += delta
	for pool: Array in _pools.values():
		var instance: MultiMeshInstance3D = pool[0]
		instance.visible = _now < float(pool[2])
		if instance.visible:
			(instance.material_override as ShaderMaterial).set_shader_parameter("now", _now)
	if _light_left > 0.0:
		_light_left -= delta
		var part := maxf(_light_left / _light_time, 0.0)
		RenderingServer.global_shader_parameter_set("blast_light", Vector4(
			_light_at.x, _light_at.y, _light_at.z, _light_reach * sqrt(part) if part > 0.0 else 0.0
		))
	if _trauma > 0.0:
		_shake_camera(delta)


## 조각 하나. timing (늦게 나오는 시간, 수명), sizes (처음, 끝 m), frames (칸, 장면 수),
## motion (중력, 공기 저항, 돌림), glow 열의 세기(0 없음, 음수 흰 섬광).
func emit(
	at: Vector3, velocity: Vector3, timing: Vector2, sizes: Vector2, frames: Vector2i,
	color: Color, motion := Vector3(0.0, 1.0, 0.0), glow := 0.0
) -> void:
	var birth := _now + timing.x
	var index := _take("particle", birth + timing.y)
	var mesh: MultiMesh = _pools["particle"][0].multimesh
	mesh.set_instance_transform(index, Transform3D(
		velocity, Vector3(birth, timing.y, sizes.x), Vector3(sizes.y, motion.x, motion.y), at
	))
	mesh.set_instance_color(index, color)
	mesh.set_instance_custom_data(index, Color(frames.x, frames.y, motion.z, glow))


## 날아가는 예광탄 한 토막. speed m/s, length m.
func streak(from: Vector3, to: Vector3, speed: float, length: float, strength := 1.0) -> void:
	var index := _take("tracer", _now + (from.distance_to(to) + length) / speed)
	var mesh: MultiMesh = _pools["tracer"][0].multimesh
	mesh.set_instance_transform(index, Transform3D(from, to, Vector3(_now, speed, length), from))
	mesh.set_instance_color(index, Color(1.0, 1.0, 1.0, strength))


## 표면에 남는 자국. roll은 돌린 각도(라디안), big이면 두 칸짜리 그림.
func mark(
	at: Vector3, normal: Vector3, size: float, cell: int, life: float, color: Color,
	roll := 0.0, big := false
) -> void:
	var side := Vector3.RIGHT if absf(normal.y) > 0.95 else Vector3.UP
	var right := side.cross(normal).normalized().rotated(normal, roll)
	var up := normal.cross(right).normalized()
	var index := _take("mark", _now + life)
	var mesh: MultiMesh = _pools["mark"][0].multimesh
	mesh.set_instance_transform(index, Transform3D(
		right * size, up * size, Vector3(_now, life, 0.0), at
	))
	mesh.set_instance_color(index, color)
	mesh.set_instance_custom_data(index, Color(cell, 2.0 if big else 1.0, 0.0, 0.0))


## 번쩍이는 빛. 한 번에 하나뿐이라, 지금 남은 빛보다 멀리 닿을 때만 바꾼다.
func light(at: Vector3, reach: float, time: float) -> void:
	if _light_left > 0.0 and reach < _light_reach * _light_left / _light_time:
		return
	_light_at = at
	_light_reach = reach
	_light_left = time
	_light_time = time


## 카메라 흔들림. at에서 reach(m)까지 거리에 따라 약해진다. strength 1이면 가장 세다.
func shake(at: Vector3, reach: float, strength: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var near := clampf(1.0 - camera.global_position.distance_to(at) / reach, 0.0, 1.0)
	_trauma = clampf(maxf(_trauma, near * strength), 0.0, 1.0)


func is_low() -> bool:
	return _low


func _shake_camera(delta: float) -> void:
	_trauma = maxf(_trauma - delta * SHAKE_DECAY * maxf(_trauma, 0.25), 0.0)
	var camera := get_viewport().get_camera_3d()
	if camera != _shaken:
		_steady()
		_shaken = camera
	if camera == null:
		return
	var reach := SHAKE_REACH * _trauma * _trauma
	camera.h_offset = reach * sin(_now * 61.0 + 1.3) * cos(_now * 23.0)
	camera.v_offset = reach * sin(_now * 71.0) * cos(_now * 17.0 + 0.7)
	if _trauma <= 0.0:
		_steady()


func _steady() -> void:
	if is_instance_valid(_shaken):
		_shaken.h_offset = 0.0
		_shaken.v_offset = 0.0
	_shaken = null


## 다음 자리의 번호. until은 그 조각이 사라지는 시각.
func _take(name: String, until: float) -> int:
	var pool: Array = _pools[name]
	var index: int = pool[1]
	pool[1] = (index + 1) % (pool[0].multimesh as MultiMesh).instance_count
	pool[2] = maxf(pool[2], until)
	return index


func _add_pool(name: String, count: int, priority: int) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = name != "tracer"
	multimesh.mesh = QuadMesh.new()
	multimesh.instance_count = count
	# 태어난 시각과 수명이 0이면 셰이더가 그리지 않는다.
	for index in count:
		multimesh.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var material := ShaderMaterial.new()
	material.shader = load("%s%s.gdshader" % [SHADERS, name])
	material.render_priority = priority
	if name != "tracer":
		material.set_shader_parameter("atlas", load(ATLAS))
	var instance := MultiMeshInstance3D.new()
	instance.name = name.capitalize()
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 자리가 셰이더 안에서 정해지므로 화면 밖 판정에서 빠지지 않게 넓게 잡는다.
	instance.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	instance.visible = false
	add_child(instance)
	_pools[name] = [instance, 0, 0.0]
