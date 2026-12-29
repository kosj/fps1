extends RefCounted
## 공기 중에 떠다니는 눈송이와 먼지. 카메라 둘레의 상자 하나를 채운 세모 몇백 개이고(그리기 호출 한 번),
## 자리는 셰이더(shaders/drift.gdshader)가 시각과 카메라 자리로 셈한다. 지붕 밑에서는 구운 하늘빛을 읽어 감춘다.
## 알갱이가 작고 옅어 적을 가리지 않는다. 저사양에서는 눈만 줄여서 남기고 먼지는 뺀다.

const Breeze := preload("res://game/world/breeze.gd")
const Settings := preload("res://game/core/settings.gd")
const SHADER := preload("res://game/world/shaders/drift.gdshader")

const SNOW_COUNT := 620
const LOW_SNOW_COUNT := 200
const DUST_COUNT := 320
## 세모 하나가 지름 2의 원을 담는다.
const CORNERS := [Vector2(-1.74, -1.0), Vector2(1.74, -1.0), Vector2(0.0, 2.0)]


## 바람을 타고 비스듬히 내리는 가벼운 눈.
static func snow(parent: Node3D) -> void:
	var count := LOW_SNOW_COUNT if Settings.low_graphics() else SNOW_COUNT
	_add(parent, count, {
		"span": Vector3(26.0, 13.0, 26.0), "flow": Breeze.WIND * 1.3 + Vector3(0.0, -0.95, 0.0),
		"swirl": 0.35, "size": 0.017, "strength": 0.85, "tint": Color(0.98, 0.99, 1.0),
	})


## 햇빛에 비치는 마른 먼지. 거의 떠 있다.
static func dust(parent: Node3D, tint: Color) -> void:
	if Settings.low_graphics():
		return
	_add(parent, DUST_COUNT, {
		"span": Vector3(18.0, 7.0, 18.0), "flow": Breeze.WIND * 0.55 + Vector3(0.0, -0.05, 0.0),
		"swirl": 0.55, "size": 0.009, "strength": 0.5, "tint": tint,
	})


static func _add(parent: Node3D, count: int, look: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seeds := PackedVector3Array()
	var corners := PackedVector2Array()
	for index in count:
		var spot := Vector3(rng.randf(), rng.randf(), rng.randf())
		for corner: Vector2 in CORNERS:
			seeds.append(spot)
			corners.append(corner)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = seeds
	arrays[Mesh.ARRAY_TEX_UV] = corners
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = "Drift"
	instance.mesh = made
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	for value: String in look:
		paint.set_shader_parameter(value, look[value])
	instance.material_override = paint
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-400, -100, -400), Vector3(800, 300, 800))
	parent.add_child(instance)
