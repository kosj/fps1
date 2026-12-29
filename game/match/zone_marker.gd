extends Node3D
## 거점 표시. 바닥의 고리와 그 위로 옅게 피어오르는 띠, 떠 있는 글자로 자리와 소유 팀을 보여 준다.
## 안쪽 바닥은 거의 그대로 비친다: 거점을 지키는 사람의 화면 아래를 칠로 덮지 않는다.
## 모양은 game/world/shaders/zone.gdshader가 그리고, 고리와 띠는 메시 하나다.
##
## 고리는 바닥 높이를 따라간다. 거점 가운데로 수로가 지나가거나 턱이 있어도(위아래 3 m 안이면 점령된다)
## 어디까지가 거점인지 보인다. 충돌이 준비된 뒤에 위에서 아래로 광선을 쏘아 높이를 한 번만 잰다.

const Domination := preload("res://game/match/domination.gd")
const ObjectiveMarkers := preload("res://game/ui/hud/objective_markers.gd")
const SHADER := "res://game/world/shaders/zone.gdshader"
const SEGMENTS := 96
## 고리가 바닥과 겹쳐 깜박이지 않게 띄우는 높이와, 띠의 높이(m).
const LIFT := 0.03
const RISE := 1.1
## 테두리 안팎의 폭(m): 바깥 여유, 점령 중의 눈금까지, 안쪽으로 옅어지는 빛까지.
const OUTSIDE := 0.1
const TICKS := 0.65
const GLOW := 1.1
const WORLD_LAYER := 1
## 높이가 이만큼(m) 안에서 같은 조각이 LEVEL_SHARE개는 있어야 바닥으로 본다. 상자 위로는 올라가지 않는다.
const SAME_LEVEL := 0.1
const LEVEL_SHARE := 10
## 충돌이 준비될 때까지 기다리는 물리 프레임 수.
const WARM_UP := 3

static var _flat: ArrayMesh

var _material := ShaderMaterial.new()
var _label := Label3D.new()
var _ring := MeshInstance3D.new()
var _wait := WARM_UP


func _init(zone_name: String = "A") -> void:
	if _flat == null:
		_flat = build_mesh(level_ring(0.0), level_ring(0.0))
	_material.shader = load(SHADER)
	_material.set_shader_parameter("radius", Domination.RADIUS)
	_ring.mesh = _flat
	_ring.material_override = _material
	_ring.position.y = LIFT
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_label.text = zone_name
	_label.font_size = 160
	_label.pixel_size = 0.01
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.position.y = 3.0
	# 멀리서는 HUD가 같은 자리에 글자와 거리를 적는다(objective_markers.gd). 둘이 겹쳐 보이지 않게 가까이에서만.
	_label.visibility_range_end = ObjectiveMarkers.NEAR
	add_child(_label)
	set_state(Color(0.7, 0.7, 0.7), 0.0)


func _physics_process(_delta: float) -> void:
	_wait -= 1
	if _wait > 0:
		return
	set_physics_process(false)
	var outer := floors(_probe(Domination.RADIUS - 0.2))
	if outer != level_ring(0.0):
		_ring.mesh = build_mesh(outer, _probe(Domination.RADIUS - (TICKS + GLOW) * 0.5))


## color는 소유한(또는 점령하는) 팀 색. progress만큼의 고리가 밝고 굵어진다(1이면 전부).
func set_state(color: Color, progress: float) -> void:
	_material.set_shader_parameter("color", color)
	_material.set_shader_parameter("progress", clampf(progress, 0.0, 1.0))
	_label.modulate = color


## 조각마다 그 가운데 바닥의 높이(거점 기준, m). 바닥이 없으면 0.
func _probe(radius: float) -> PackedFloat32Array:
	var found := level_ring(0.0)
	var space := get_world_3d().direct_space_state
	for index in SEGMENTS:
		var at := global_position + _toward(index + 0.5) * radius
		var query := PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * Domination.HEIGHT_TOLERANCE,
			at + Vector3.DOWN * Domination.HEIGHT_TOLERANCE, WORLD_LAYER)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			found[index] = float(hit["position"].y) - global_position.y
	return found


## 같은 높이가 넉넉히 이어지는 것만 바닥으로 남기고, 상자나 난간 위처럼 드문 높이는 거점의 높이(0)로 되돌린다.
static func floors(heights: PackedFloat32Array) -> PackedFloat32Array:
	var kept := heights.duplicate()
	for index in heights.size():
		var same := 0
		for other: float in heights:
			same += int(absf(other - heights[index]) <= SAME_LEVEL)
		if same < LEVEL_SHARE or absf(heights[index]) <= SAME_LEVEL * 0.2:
			kept[index] = 0.0
	return kept


static func level_ring(height: float) -> PackedFloat32Array:
	var ring := PackedFloat32Array()
	ring.resize(SEGMENTS)
	ring.fill(height)
	return ring


static func _toward(step: float) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, TAU * step / SEGMENTS)


## 가운데의 옅은 원판, 조각마다 제 높이에 놓인 테두리, 둘레를 두르는 띠. 띠의 꼭짓점은 COLOR.r이 1이고
## COLOR.g가 아래(0)에서 위(1)로 간다. inner는 테두리 안쪽 바닥의 높이다: 바깥과 다르면(수로의 가장자리)
## 허공에 뜨지 않게 안쪽 빛을 그리지 않는다.
static func build_mesh(outer: PackedFloat32Array, inner: PackedFloat32Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := Domination.RADIUS
	for index in SEGMENTS:
		var from := _toward(index)
		var to := _toward(index + 1)
		var high := Vector3.UP * outer[index]
		tool.set_color(Color.BLACK)
		for at: Vector3 in [Vector3.ZERO, from * (radius - GLOW), to * (radius - GLOW)]:
			tool.add_vertex(at)
		_band(tool, from, to, Vector2(radius - TICKS, radius + OUTSIDE), high)
		if absf(inner[index] - outer[index]) <= SAME_LEVEL:
			_band(tool, from, to, Vector2(radius - GLOW, radius - TICKS), high)
		for part: Array in [[from, 0.0], [to, 0.0], [to, 1.0], [from, 0.0], [to, 1.0], [from, 1.0]]:
			tool.set_color(Color(1.0, part[1], 0.0))
			tool.add_vertex(part[0] * radius + high + Vector3.UP * RISE * float(part[1]))
	return tool.commit()


static func _band(tool: SurfaceTool, from: Vector3, to: Vector3, reach: Vector2,
		high: Vector3) -> void:
	for at: Vector3 in [from * reach.x, from * reach.y, to * reach.y,
			from * reach.x, to * reach.y, to * reach.x]:
		tool.add_vertex(at + high)
