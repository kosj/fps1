extends RefCounted
## 굴뚝에서 오르는 연기와 플레어 스택의 불꽃. 맵 하나의 것을 메시 하나로 모아 그리기 호출이 한 번이고,
## 움직임은 셰이더(shaders/plume.gdshader)가 시각만으로 셈한다. 그림은 효과 그림(game/fx/fx_atlas.png)을 같이 쓴다.
## 적을 가리지 않게 지붕 위와 경기장 밖에만 피운다.

const Breeze := preload("res://game/world/breeze.gd")
const Settings := preload("res://game/core/settings.gd")
const FxHub := preload("res://game/fx/fx_hub.gd")
const SHADER := preload("res://game/world/shaders/plume.gdshader")

const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
const SMOKE_FRAMES := 8.0

var _vertices := PackedVector3Array()
var _corners := PackedVector2Array()
var _colors := PackedColorArray()
var _shape := PackedFloat32Array()
var _look := PackedFloat32Array()
var _indices := PackedInt32Array()


## 연기 기둥. size는 [입구의 반지름, 끝의 반지름], rise는 오르는 높이(m), life는 흩어질 때까지의 시간(초).
func smoke(at: Vector3, size: Vector2, rise: float, life: float, color: Color, puffs := 12) -> void:
	var count := puffs / 2 if Settings.low_graphics() else puffs
	for index in count:
		_puff(
			at, color, [size.x, size.y, rise, life],
			[FxHub.SMOKE, SMOKE_FRAMES, float(index) / count, 0.0]
		)


## 타오르는 불꽃과 그 둘레의 빛무리. size는 뿌리의 반지름, tall은 불꽃의 길이(m).
func flame(at: Vector3, size: float, tall: float) -> void:
	_puff(at + Vector3.UP * tall * 0.4, Color(1, 1, 1, 0.55), [tall, tall, 0.0, 1.0],
		[FxHub.GLOW, 1.0, 0.0, 0.42])
	var count := 7 if Settings.low_graphics() else 12
	for index in count:
		_puff(
			at, Color(0.5, 0.42, 0.36, 1.0), [size, size * 0.75, tall, 0.85],
			[FxHub.FIRE + 1, 4.0, float(index) / count, 1.0]
		)


func finish(parent: Node3D) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_TEX_UV] = _corners
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_CUSTOM0] = _shape
	arrays[Mesh.ARRAY_CUSTOM1] = _look
	arrays[Mesh.ARRAY_INDEX] = _indices
	var made := ArrayMesh.new()
	var shape := (
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	)
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, shape)
	var instance := MeshInstance3D.new()
	instance.name = "Plumes"
	instance.mesh = made
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("atlas", load(FxHub.ATLAS))
	look.set_shader_parameter("wind", Breeze.WIND)
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 200, 800))
	parent.add_child(instance)
	return instance


func _puff(at: Vector3, color: Color, shape: Array, look: Array) -> void:
	var first := _vertices.size()
	for corner: Vector2 in CORNERS:
		_vertices.append(at)
		_corners.append(corner)
		_colors.append(color)
		_shape.append_array(shape)
		_look.append_array(look)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
