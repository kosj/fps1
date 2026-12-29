extends Node3D
## 짧은 시각 효과를 모아 그리는 곳. 연기와 불(volume), 불꽃과 파편(particle), 예광탄, 탄흔이 저마다 멀티메시
## 하나라서 총알이 수십 발 오가도 그리기 호출은 넷이고, 효과마다 노드를 만들고 지우지 않는다.
## 조각 하나는 "언제, 어디서, 어떤 속도로" 태어났는지만 적어 두고, 움직임은 셰이더가 계산한다
## (game/fx/shaders). 자리가 차면 가장 오래된 것을 덮어쓴다. 무엇을 뿌릴지는 effects.gd가 정한다.
##
## 카메라 흔들림과 폭발 빛(모든 맵 재질이 읽는 global uniform 하나)도 여기서 맡는다.

const Settings := preload("res://game/core/settings.gd")
const ATLAS := "res://game/fx/fx_atlas.png"
const SHADERS := "res://game/fx/shaders/"
## 유체로 풀어 그린 연기와 불(tools/asset_pipeline/fx_sims.py), 그리고 장면 사이의 흐름.
const SMOKE_SHEET := "res://game/fx/fx_smoke.png"
const BLAST_SHEET := "res://game/fx/fx_blast.png"
const FLOW_SHEET := "res://game/fx/fx_flow.png"
const VOLUMES := 384
const LOW_VOLUMES := 128
const PARTICLES := 640
const LOW_PARTICLES := 288
const TRACERS := 48
const MARKS := 128
const LOW_MARKS := 64
## fx_atlas.png의 칸 번호(tools/asset_pipeline/make_fx_atlas.py와 같다).
const SMOKE := 8
const FIRE := 16
## 폭발의 마지막 장면: 구멍 난 재. 바닥에 깔면 터진 자리의 옅은 테두리가 된다.
const CINDER := 23
const SPARK := 24
const EMBER := 25
const CHUNK := 26
const SPRAY := 29
const RING := 30
const GLOW := 31
## 파인 모양이 있는 탄흔 칸(impact_kinds.gd의 hole).
const HOLES := [0, 1, 2, 3, 4, 5, 32, 33, 34, 35, 36, 37, 38, 39]
const BLOOD := 40
const SPLINTER := 46
const SCORCH := 48
const FLARE := 52
const STAR := 54
## volume의 그림: [첫 칸(폭발 그림은 100부터), 장면 수]. shaders/volume.gdshaderinc와 같다.
const PUFF := Vector2i(0, 16)
const DUST := Vector2i(16, 16)
const DUST_TOP := Vector2i(32, 16)
const WISP := Vector2i(48, 16)
const BLAST := Vector2i(100, 32)
const DIRT := Vector2i(132, 16)
## volume의 motion.z: 바닥에 세우기, 속도 방향으로 세우기. 두 배면 좌우를 뒤집는다.
const STAND := -100.0
const ALONG := 100.0
## emit의 frames.y가 0이면 두 칸짜리 큰 그림이다.
const BIG := 0
## emit의 motion.z(돌림): 속도 방향으로 늘이기(STRETCH + 배율), 돌리지 않고 세워 두기.
const STRETCH := 100.0
const UPRIGHT := -100.0

## 열린 하늘이 흰 물체에 주는 빛(선형, 하늘의 밝기 1에서).
const SKY := Vector3(0.48, 0.53, 0.60)

static var _hub: Node3D

var _now := 0.0
var _low := false
## 풀마다 [멀티메시 노드, 다음 자리, 마지막 조각이 사라지는 시각].
var _pools := {}
var _lit_by: Node
var _light_at := Vector3.ZERO
var _light_reach := 0.0
var _light_left := 0.0
var _light_time := 1.0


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
	_add_pool("volume", LOW_VOLUMES if _low else VOLUMES, 2)
	_add_pool("particle", LOW_PARTICLES if _low else PARTICLES, 3)
	_add_pool("tracer", TRACERS, 4)
	_add_pool("mark", LOW_MARKS if _low else MARKS, 0)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("blast_light", Vector4.ZERO)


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


## 연기, 먼지, 불덩이 한 조각(유체로 푼 그림). clip은 위의 PUFF 같은 [첫 칸, 장면 수], 나머지는 emit과 같다.
## motion.z는 돌리는 빠르기이거나 STAND, ALONG. heat은 폭발 그림에서 불의 세기.
func volume(
	at: Vector3, velocity: Vector3, timing: Vector2, sizes: Vector2, clip: Vector2i,
	color: Color, motion := Vector3(0.0, 1.0, 0.0), heat := 1.0
) -> void:
	_match_daylight()
	var birth := _now + timing.x
	var index := _take("volume", birth + timing.y)
	var mesh: MultiMesh = _pools["volume"][0].multimesh
	mesh.set_instance_transform(index, Transform3D(
		velocity, Vector3(birth, timing.y, sizes.x), Vector3(sizes.y, motion.x, motion.y), at
	))
	mesh.set_instance_color(index, color)
	mesh.set_instance_custom_data(index, Color(clip.x, clip.y, motion.z, heat))


## 그 맵의 해와 하늘이 흰 물체에 주는 빛을 연기에 알린다. 맵이 바뀐 때만 다시 잰다.
func _match_daylight() -> void:
	var map := get_tree().get_first_node_in_group(&"arena")
	if map == _lit_by:
		return
	_lit_by = map
	var sun := map.get_node_or_null("Sun") as DirectionalLight3D if map != null else null
	var holder := map.get_node_or_null("WorldEnvironment") as WorldEnvironment if map != null else null
	var ambient := holder.environment.ambient_light_energy if holder != null else 1.0
	var material: ShaderMaterial = _pools["volume"][0].material_override
	material.set_shader_parameter("sky_tint", SKY * ambient)
	if sun != null:
		var tint := sun.light_color.srgb_to_linear() * sun.light_energy
		material.set_shader_parameter("sun_tint", Vector3(tint.r, tint.g, tint.b))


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
	mesh.set_instance_custom_data(index, Color(cell, 2.0 if big else 1.0, float(cell in HOLES), 0.0))


## 번쩍이는 빛. 한 번에 하나뿐이라, 지금 남은 빛보다 멀리 닿을 때만 바꾼다. cold면 섬광탄의 푸른 흰빛이다
## (셰이더에는 닿는 거리를 음수로 넘겨 알린다. world_light.gdshaderinc의 blast_on).
func light(at: Vector3, reach: float, time: float, cold := false) -> void:
	if _light_left > 0.0 and reach < absf(_light_reach) * _light_left / _light_time:
		return
	_light_at = at
	_light_reach = -reach if cold else reach
	_light_left = time
	_light_time = time


func is_low() -> bool:
	return _low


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
	# 조각은 화면의 깊이를 읽어 바닥에 닿는 자리를 푼다. 저사양은 깊이를 읽지 않는 것을 쓴다.
	var drawn := name + "_low" if _low and name in ["particle", "volume"] else name
	material.shader = load("%s%s.gdshader" % [SHADERS, drawn])
	material.render_priority = priority
	if name == "volume":
		material.set_shader_parameter("smoke_sheet", load(SMOKE_SHEET))
		material.set_shader_parameter("blast_sheet", load(BLAST_SHEET))
		if not _low:
			material.set_shader_parameter("flow_sheet", load(FLOW_SHEET))
	elif name != "tracer":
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
