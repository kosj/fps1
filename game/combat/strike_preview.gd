extends Node3D
## 공습 미리보기: 킬스트릭 버튼을 누르고 있는 동안 폭탄(정밀 공습 다섯, 융단 폭격 열둘)이 떨어질 자리를
## 바닥에 고리로 보여 준다. 자리 계산은 실제 공습과 같은 함수(killstreaks.gd의 strike_points)를 쓴다.

const Killstreaks := preload("res://game/match/killstreaks.gd")
const RING_RADIUS := 2.3
const RING_WIDTH := 0.16
const COLOR := Color(1.0, 0.55, 0.12, 0.85)
const WORLD_MASK := 1
const REACH := 120.0

## 지금 그리고 있는 폭탄 자리.
var points: Array = []

var _rings: MultiMeshInstance3D


func _ready() -> void:
	top_level = true
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = COLOR
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# 턱이나 상자에 반쯤 가려도 어디인지 보이게 깊이를 따지지 않는다.
	material.no_depth_test = true
	var ring := TorusMesh.new()
	ring.inner_radius = RING_RADIUS - RING_WIDTH
	ring.outer_radius = RING_RADIUS
	ring.rings = 40
	ring.ring_segments = 4
	ring.material = material
	_rings = MultiMeshInstance3D.new()
	_rings.multimesh = MultiMesh.new()
	_rings.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_rings.multimesh.mesh = ring
	_rings.multimesh.instance_count = Killstreaks.CARPET_BOMBS * Killstreaks.CARPET_ROWS
	_rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rings)
	visible = false


## origin에서 aim 방향으로 부르면 떨어질 자리를 다시 계산해 그린다.
func aim_at(origin: Vector3, aim: Vector3, carpet := false) -> void:
	points = Killstreaks.strike_points(origin, aim, aim, _ray, carpet)
	_rings.multimesh.visible_instance_count = points.size()
	for index in points.size():
		var at: Vector3 = points[index]
		# 납작하게 눌러 바닥에 붙은 고리로.
		var flat := Basis.from_scale(Vector3(1.0, 0.25, 1.0))
		_rings.multimesh.set_instance_transform(index, Transform3D(flat, at + Vector3.UP * 0.06))
	visible = true


func clear() -> void:
	visible = false


func _ray(from: Vector3, direction: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(from, from + direction * REACH, WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else null
