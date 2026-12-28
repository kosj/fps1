extends Node3D
## 거점 표시. 바닥의 고리와 그 위로 옅게 피어오르는 띠, 떠 있는 글자로 자리와 소유 팀을 보여 준다.
## 안쪽 바닥은 거의 그대로 비친다: 거점을 지키는 사람의 화면 아래를 칠로 덮지 않는다.
## 모양은 game/world/shaders/zone.gdshader가 그리고, 고리와 띠는 메시 하나다.

const Domination := preload("res://game/match/domination.gd")
const SHADER := "res://game/world/shaders/zone.gdshader"
const SEGMENTS := 48
## 고리가 바닥과 겹쳐 깜박이지 않게 띄우는 높이와, 띠의 높이(m).
const LIFT := 0.03
const RISE := 1.1

static var _mesh: ArrayMesh

var _material := ShaderMaterial.new()
var _label := Label3D.new()


func _init(zone_name: String = "A") -> void:
	if _mesh == null:
		_mesh = _build_mesh()
	_material.shader = load(SHADER)
	_material.set_shader_parameter("radius", Domination.RADIUS)
	_material.set_shader_parameter("rise", RISE)
	var ring := MeshInstance3D.new()
	ring.mesh = _mesh
	ring.material_override = _material
	ring.position.y = LIFT
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_label.text = zone_name
	_label.font_size = 160
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position.y = 3.0
	add_child(_label)
	set_state(Color(0.7, 0.7, 0.7), 0.0)


## color는 소유한(또는 점령하는) 팀 색. progress만큼의 고리가 밝고 굵어진다(1이면 전부).
func set_state(color: Color, progress: float) -> void:
	_material.set_shader_parameter("color", color)
	_material.set_shader_parameter("progress", clampf(progress, 0.0, 1.0))
	_label.modulate = color


## 바닥 판 하나와 둘레를 두르는 띠. 띠의 꼭짓점은 COLOR.r이 1이다.
static func _build_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reach := Domination.RADIUS + 0.1
	tool.set_color(Color.BLACK)
	for corner: Vector2 in [
		Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)
	]:
		tool.add_vertex(Vector3(corner.x * reach, 0.0, corner.y * reach))
	tool.set_color(Color.WHITE)
	for step in SEGMENTS:
		var from := Vector3.RIGHT.rotated(Vector3.UP, TAU * step / SEGMENTS) * Domination.RADIUS
		var to := Vector3.RIGHT.rotated(Vector3.UP, TAU * (step + 1) / SEGMENTS) * Domination.RADIUS
		var up := Vector3.UP * RISE
		for at: Vector3 in [from, to, to + up, from, to + up, from + up]:
			tool.add_vertex(at)
	return tool.commit()
