extends Node3D
## 총에 매단 장식. 내 손의 총(view_model.gd)에만 단다: 왼쪽 옆 고리에서 짧은 줄로 늘어져, 총을 기울이거나
## 뛰거나 쏘면 흔들린다. 고른 장식은 모든 총에 함께 쓴다(설정 loadout/charm).
## 장식 하나는 줄까지 메시 하나, 재질은 모두가 하나를 함께 쓴다(그리기 한 번). 색은 꼭짓점에 넣는다.

const HeldDepth := preload("res://game/weapons/held_depth.gd")
const Progression := preload("res://game/core/progression.gd")
const Settings := preload("res://game/core/settings.gd")
const Spring := preload("res://game/core/spring.gd")
const KEY := "loadout/charm"
const NONE := ""
const NODE_NAME := "charm"
## 고리의 자리(총 모델 좌표). 총마다 옆면의 두께가 달라 따로 둔다(무기 번호별).
const ANCHORS := {
	0: Vector3(-0.034, 0.03, 0.02), 1: Vector3(-0.034, 0.03, 0.03),
	2: Vector3(-0.032, 0.03, 0.02), 3: Vector3(-0.035, 0.022, 0.04),
	4: Vector3(-0.017, 0.012, -0.09), 6: Vector3(-0.035, 0.03, 0.03),
	7: Vector3(-0.046, 0.04, 0.01), 8: Vector3(-0.017, 0.012, -0.09),
}
const CORD := 0.022
const SIZE := 1.2
const CORD_COLOR := Color(0.1, 0.1, 0.11)
## 총이 갑자기 움직일 때 밀리는 정도와 한 번에 밀리는 한도, 가장 크게 기우는 정도(1이면 45도).
const PUSH := 0.35
const MOST_PUSH := 3.0
const MOST_TILT := 1.1

static var _meshes := {}
static var _material: StandardMaterial3D

var _swing := Node3D.new()
## 줄이 늘어지는 방향(총 좌표). 아래쪽을 따라가되 늦게 따라가며 흔들린다.
var _down := Spring.new(95.0, 4.5)
var _last_at := Vector3.INF
var _last_velocity := Vector3.ZERO


func _init(charm: String, at: Vector3) -> void:
	name = NODE_NAME
	position = at
	_down.value = Vector3.DOWN
	add_child(_swing)
	var body := MeshInstance3D.new()
	body.mesh = mesh_of(charm)
	body.material_override = _shared_material()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.scale = Vector3.ONE * SIZE
	_swing.add_child(body)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var turned := global_basis.orthonormalized().inverse()
	var velocity := (global_position - _last_at) / delta if _last_at != Vector3.INF else Vector3.ZERO
	_last_at = global_position
	# 다시 태어나며 멀리 옮겨진 순간은 흔들지 않는다.
	if velocity.length() < 40.0:
		_down.add_impulse((turned * (_last_velocity - velocity) * PUSH).limit_length(MOST_PUSH))
		_last_velocity = velocity
	var rest := turned * Vector3.DOWN
	var way := _down.update(rest, delta)
	# 총 안쪽(+x)으로는 파고들지 않는다.
	way = Vector3(minf(way.x, 0.05), way.y, way.z)
	if way.length() < 0.2 or way.distance_to(rest) > MOST_TILT:
		way = rest + (way - rest).limit_length(MOST_TILT)
	_swing.basis = Basis(Quaternion(Vector3.DOWN, way.normalized()))


## 고른 장식. 고르지 않았거나 level에서 아직 잠겨 있으면 NONE.
static func chosen(level: int) -> String:
	var charm := str(Settings.read(KEY, NONE))
	return charm if Progression.earned_rewards("charm", level).has(charm) else NONE


static func choose(charm: String) -> void:
	Settings.write(KEY, charm)


## 총 모델에 고른 장식을 단다(이미 달려 있던 것은 뗀다). 칼에는 달지 않는다.
static func hang(model: Node3D, weapon: int) -> void:
	var old := model.get_node_or_null(NODE_NAME)
	if old != null:
		model.remove_child(old)
		old.queue_free()
	var charm := chosen(Progression.saved_level())
	if charm != NONE and ANCHORS.has(weapon):
		var script: GDScript = load("res://game/weapons/charm.gd")
		model.add_child(script.new(charm, ANCHORS[weapon]))


# ---------------------------------------------------------------- 모양


## 장식의 메시. 원점이 고리이고 아래(-y)로 늘어진다. 크기는 3 cm 안팎.
static func mesh_of(charm: String) -> ArrayMesh:
	if _meshes.has(charm):
		return _meshes[charm]
	var color: Color = Progression.CHARMS[charm][1]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_solid(tool, _box(Vector3(0.0016, CORD, 0.0016)), Vector3(0.0, -CORD * 0.5, 0.0), CORD_COLOR)
	_solid(tool, _torus(0.0022, 0.0038), Vector3(0.0, -CORD - 0.002, 0.0),
		Color(0.6, 0.6, 0.62), Vector3(0.0, 0.0, PI / 2.0))
	_shape(tool, charm, Vector3(0.0, -CORD - 0.019, 0.0), color)
	_meshes[charm] = tool.commit()
	return _meshes[charm]


static func _shape(tool: SurfaceTool, charm: String, at: Vector3, color: Color) -> void:
	var dark := color.darkened(0.75)
	match charm:
		"dog_tag":
			_plate(tool, _rounded(0.0075, 0.0135, 0.006), 0.0014, at, color)
			_plate(tool, _rounded(0.0075, 0.0135, 0.006), 0.0014,
				at + Vector3(0.0, -0.003, 0.003), color.darkened(0.25))
		"bullet":
			_solid(tool, _cylinder(0.005, 0.005, 0.021), at + Vector3(0.0, -0.004, 0.0), color)
			_solid(tool, _cylinder(0.0008, 0.0046, 0.011), at + Vector3(0.0, 0.012, 0.0),
				Color(0.75, 0.42, 0.26))
			_solid(tool, _cylinder(0.0054, 0.0054, 0.002), at + Vector3(0.0, -0.0145, 0.0), dark)
		"dice":
			_dice(tool, at, color, dark)
		"anchor":
			_plate(tool, _anchor(), 0.004, at, color)
			_solid(tool, _torus(0.002, 0.0042), at + Vector3(0.0, 0.014, 0.0), color,
				Vector3(0.0, 0.0, PI / 2.0))
		"compass":
			_plate(tool, _circle(0.0135, 0.0135, 28), 0.005, at, color)
			_plate(tool, _circle(0.0112, 0.0112, 28), 0.0056, at, Color(0.93, 0.92, 0.86))
			_plate(tool, PackedVector2Array([Vector2(-0.0022, 0.0), Vector2(0.0, 0.0095),
				Vector2(0.0022, 0.0)]), 0.0064, at, Color(0.8, 0.12, 0.1))
			_plate(tool, PackedVector2Array([Vector2(-0.0022, 0.0), Vector2(0.0022, 0.0),
				Vector2(0.0, -0.0095)]), 0.0064, at, Color(0.15, 0.16, 0.2))
		"gear":
			_plate(tool, _gear(8, 0.0105, 0.0138), 0.005, at, color)
			_plate(tool, _circle(0.005, 0.005, 18), 0.0056, at, dark)
		"flame":
			_plate(tool, _flame(1.0), 0.005, at, color)
			_plate(tool, _flame(0.58), 0.0064, at + Vector3(0.0, -0.004, 0.0), Color(1.0, 0.8, 0.25))
		"skull":
			_skull(tool, at, color)
		"lightning":
			_plate(tool, PackedVector2Array([Vector2(0.003, 0.015), Vector2(-0.0075, -0.002),
				Vector2(-0.001, -0.002), Vector2(-0.004, -0.0155), Vector2(0.0078, 0.0035),
				Vector2(0.0012, 0.0035), Vector2(0.0075, 0.015)]), 0.0045, at, color)
		"crown":
			_plate(tool, PackedVector2Array([Vector2(-0.0125, -0.009), Vector2(0.0125, -0.009),
				Vector2(0.0145, 0.0095), Vector2(0.0065, 0.0005), Vector2(0.0, 0.0125),
				Vector2(-0.0065, 0.0005), Vector2(-0.0145, 0.0095)]), 0.005, at, color)
			for side: float in [-0.0075, 0.0, 0.0075]:
				_solid(tool, _sphere(0.0018), at + Vector3(side, -0.0055, 0.0026),
					Color(0.75, 0.08, 0.12))
				_solid(tool, _sphere(0.0018), at + Vector3(side, -0.0055, -0.0026),
					Color(0.75, 0.08, 0.12))
		"star":
			_plate(tool, _star(0.0148, 0.0062), 0.005, at + Vector3(0.0, -0.001, 0.0), color)
			_plate(tool, _star(0.0098, 0.0041), 0.0064, at + Vector3(0.0, -0.001, 0.0),
				color.lightened(0.35))
		"trophy":
			_solid(tool, _cylinder(0.0098, 0.0045, 0.013), at + Vector3(0.0, 0.0075, 0.0), color)
			_solid(tool, _cylinder(0.0018, 0.0018, 0.008), at + Vector3(0.0, -0.002, 0.0), color)
			_solid(tool, _cylinder(0.006, 0.0075, 0.0055), at + Vector3(0.0, -0.0085, 0.0),
				Color(0.18, 0.13, 0.1))
			for side: float in [-0.0095, 0.0095]:
				_solid(tool, _torus(0.003, 0.0046), at + Vector3(side, 0.008, 0.0), color,
					Vector3(PI / 2.0, 0.0, 0.0))
		_:
			_solid(tool, _cylinder(0.0085, 0.013, 0.006, 8), at + Vector3(0.0, 0.0075, 0.0),
				color.lightened(0.35))
			_solid(tool, _cylinder(0.013, 0.0, 0.017, 8), at + Vector3(0.0, -0.004, 0.0), color)


## 주사위: 모서리를 깎은 상자와 여섯 면의 눈.
static func _dice(tool: SurfaceTool, at: Vector3, color: Color, dark: Color) -> void:
	const HALF := 0.0095
	const SPOTS := {
		1: [[0, 0]], 2: [[-1, -1], [1, 1]], 3: [[-1, -1], [0, 0], [1, 1]],
		4: [[-1, -1], [1, 1], [-1, 1], [1, -1]],
		5: [[-1, -1], [1, 1], [-1, 1], [1, -1], [0, 0]],
		6: [[-1, -1], [-1, 0], [-1, 1], [1, -1], [1, 0], [1, 1]],
	}
	_solid(tool, _box(Vector3.ONE * HALF * 2.0), at, color)
	var faces := [Vector3.BACK, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.RIGHT,
		Vector3.FORWARD]
	for number in faces.size():
		var out: Vector3 = faces[number]
		var across := Vector3(out.y, out.z, out.x).abs()
		var up := out.cross(across)
		for spot: Array in SPOTS[number + 1]:
			_solid(tool, _sphere(0.0019), at + out * HALF
				+ (across * spot[0] + up * spot[1]) * HALF * 0.52, dark)


static func _skull(tool: SurfaceTool, at: Vector3, color: Color) -> void:
	var dark := Color(0.05, 0.05, 0.06)
	_solid(tool, _sphere(0.0115), at + Vector3(0.0, 0.002, 0.0), color)
	_solid(tool, _box(Vector3(0.0125, 0.009, 0.011)), at + Vector3(0.0, -0.0095, 0.002), color)
	for side: float in [-1.0, 1.0]:
		_solid(tool, _sphere(0.0036), at + Vector3(side * 0.0046, 0.0015, 0.0088), dark)
		_solid(tool, _box(Vector3(0.0008, 0.006, 0.001)),
			at + Vector3(side * 0.002, -0.011, 0.0076), dark)
	_solid(tool, _sphere(0.0017), at + Vector3(0.0, -0.0035, 0.0108), dark)


static func _circle(wide: float, high: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for step in steps:
		var angle := TAU * step / steps
		points.append(Vector2(cos(angle) * wide, sin(angle) * high))
	return points


static func _rounded(half_wide: float, half_high: float, corner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for step in 20:
		var angle := TAU * (step + 0.5) / 20.0
		var way := Vector2(cos(angle), sin(angle))
		points.append(Vector2(signf(way.x) * (half_wide - corner), signf(way.y) * (half_high - corner))
			+ way * corner)
	return points


static func _gear(teeth: int, inner: float, outer: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for tooth in teeth:
		for corner: Array in [[-0.3, inner], [-0.18, outer], [0.18, outer], [0.3, inner]]:
			var angle := TAU * (tooth + float(corner[0])) / teeth
			points.append(Vector2(cos(angle), sin(angle)) * float(corner[1]))
	return points


static func _star(outer: float, inner: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner in 10:
		var angle := PI * 0.5 + TAU * corner / 10.0
		points.append(Vector2(cos(angle), sin(angle)) * (outer if corner % 2 == 0 else inner))
	return points


static func _flame(size: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner: Vector2 in [Vector2(0.0, -14.0), Vector2(6.5, -12.0), Vector2(9.5, -6.0),
			Vector2(8.5, 0.5), Vector2(5.0, 5.0), Vector2(4.8, 1.0), Vector2(2.2, 6.0),
			Vector2(1.5, 14.5), Vector2(-3.5, 8.0), Vector2(-5.0, 3.0), Vector2(-6.5, 4.5),
			Vector2(-9.0, -3.0), Vector2(-8.5, -9.0), Vector2(-5.0, -13.0)]:
		points.append(corner * 0.001 * size)
	return points


static func _anchor() -> PackedVector2Array:
	var right: Array = [Vector2(1.4, 11.0), Vector2(1.4, 7.0), Vector2(6.0, 7.0), Vector2(6.0, 4.6),
		Vector2(1.4, 4.6), Vector2(1.4, -9.0), Vector2(6.5, -6.0), Vector2(7.6, -2.0),
		Vector2(11.5, -4.0), Vector2(8.5, -10.0), Vector2(0.0, -14.5)]
	var points := PackedVector2Array()
	for corner: Vector2 in right:
		points.append(corner * 0.001)
	for index in range(right.size() - 2, -1, -1):
		points.append(Vector2(-right[index].x, right[index].y) * 0.001)
	return points


# ---------------------------------------------------------------- 메시 만들기


static func _shared_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.metallic = 0.35
		_material.roughness = 0.38
		HeldDepth.apply(_material)
	return _material


static func _box(size: Vector3) -> PrimitiveMesh:
	var made := BoxMesh.new()
	made.size = size
	return made


static func _sphere(radius: float) -> PrimitiveMesh:
	var made := SphereMesh.new()
	made.radius = radius
	made.height = radius * 2.0
	made.radial_segments = 16 if radius > 0.005 else 8
	made.rings = 8 if radius > 0.005 else 4
	return made


static func _cylinder(top: float, bottom: float, height: float, sides := 16) -> PrimitiveMesh:
	var made := CylinderMesh.new()
	made.top_radius = top
	made.bottom_radius = bottom
	made.height = height
	made.radial_segments = sides
	made.rings = 0
	return made


static func _torus(inner: float, outer: float) -> PrimitiveMesh:
	var made := TorusMesh.new()
	made.inner_radius = inner
	made.outer_radius = outer
	made.rings = 12
	made.ring_segments = 6
	return made


## 기본 도형을 한 가지 색으로 더한다. turn은 돌리기(라디안).
static func _solid(
	tool: SurfaceTool, mesh: PrimitiveMesh, at: Vector3, color: Color, turn := Vector3.ZERO
) -> void:
	var arrays := mesh.get_mesh_arrays()
	var basis := Basis.from_euler(turn)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		tool.set_color(color)
		tool.set_normal(basis * normals[index])
		tool.add_vertex(at + basis * points[index])


## 납작한 판: 앞뒤 면과 옆면. 외곽선은 시계 방향이든 아니든 된다.
static func _plate(
	tool: SurfaceTool, outline: PackedVector2Array, depth: float, at: Vector3, color: Color
) -> void:
	if Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	var half := depth * 0.5
	var faces := Geometry2D.triangulate_polygon(outline)
	for side: float in [1.0, -1.0]:
		for face in faces.size() / 3:
			var corners: Array = [0, 1, 2].map(func(corner: int) -> Vector3:
				var point := outline[faces[face * 3 + corner]]
				return at + Vector3(point.x, point.y, half * side))
			_triangle(tool, corners, Vector3(0.0, 0.0, side), color)
	for index in outline.size():
		var from := outline[index]
		var to := outline[(index + 1) % outline.size()]
		var out := (to - from).orthogonal().normalized()
		var edge := color.darkened(0.2)
		var ring := [Vector3(from.x, from.y, half), Vector3(to.x, to.y, half),
			Vector3(to.x, to.y, -half), Vector3(from.x, from.y, -half)]
		for corners: Array in [[0, 1, 2], [0, 2, 3]]:
			_triangle(tool, corners.map(func(corner: int) -> Vector3: return at + ring[corner]),
				Vector3(out.x, out.y, 0.0), edge)


## 바깥에서 보아 시계 방향이 되게(앞면) 세모 하나를 더한다.
static func _triangle(tool: SurfaceTool, corners: Array, normal: Vector3, color: Color) -> void:
	var facing := (corners[1] - corners[0] as Vector3).cross(corners[2] - corners[0])
	for index: int in ([0, 1, 2] if facing.dot(normal) < 0.0 else [0, 2, 1]):
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[index])
