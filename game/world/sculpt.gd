extends RefCounted
## 랜드마크처럼 맵마다 하나뿐인 구조물을 상자, 관, 봉, 격자로 짜서 메시 하나로 만든다(그리기 호출 한 번).
## 색은 정점 색이고 재질은 Surfaces.painted(긁힘과 얼룩이 들어간 칠)다. 보이기만 하고 충돌은 없다.
##
## 쓰는 법(maps/<맵>/decor_<맵>.gd의 build에서):
##   var work := Sculpt.new()
##   work.box(자리, 크기, 색)
##   work.finish(map, "Crane")

const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")

## 상자 여섯 면: [바깥 방향, 가로 축, 세로 축].
const FACES := [
	[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
	[Vector3.UP, Vector3.LEFT, Vector3.BACK], [Vector3.DOWN, Vector3.LEFT, Vector3.FORWARD],
	[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.LEFT, Vector3.UP],
]

## 칠의 밝기에 곱하는 값. 텍스처를 입힌 맵 재질 옆에서 새로 칠한 것처럼 떠 보이지 않게 맞춘다.
const TONE := 0.72

## 땅보다 낮은 수로 바닥에 선 것이면 참: 재질이 튄 흙을 땅이 아니라 수로 바닥에서부터 잰다.
var sunk := false
## 유리면 참: 재질이 하늘과 땅을 비춘다(paint.gdshaderinc). pane과 lens가 켰다 끈다.
var _glazed := false
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
## 앞으로 더할 모양에 곱하는 자리. 같은 구조물을 돌려 세울 때 쓴다.
var _place := Transform3D.IDENTITY
## 법선에 곱하는 것. 눌러 편 자리(눈더미)에서도 법선이 면에 곧게 선다.
var _tilt := Basis.IDENTITY
## 자리가 비춘 것(거울상)이면 삼각형의 앞뒤가 바뀐다.
var _flipped := false


func at(place: Transform3D) -> void:
	_place = place
	_tilt = place.basis.inverse().transposed()
	_flipped = place.basis.determinant() < 0.0


func box(center: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	var half := size * 0.5
	for face: Array in FACES:
		var side: Vector3 = face[1] * half
		var up: Vector3 = face[2] * half
		var out: Vector3 = face[0] * half
		var first := _vertices.size()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_add(center + turn * (out + side * corner.x + up * corner.y), turn * face[0], color)
		_quad(first, first + 1, first + 2, first + 3)


## 하늘이 비치는 유리 상자. 창과 유리문에 쓴다.
func pane(center: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	_glazed = true
	box(center, size, color, turn)
	_glazed = false


## 볼록한 등 유리: way 쪽으로 부푼 낮은 돔.
func lens(center: Vector3, way: Vector3, radius: float, color: Color) -> void:
	_glazed = true
	var turn := _aim(way)
	var first := _vertices.size()
	const SIDES := 10
	for ring in 3:
		var share := ring / 2.0
		for index in SIDES:
			var angle := TAU * index / SIDES
			var out := turn * Vector3(cos(angle), sin(angle), 0.0)
			var spot := out * radius * (1.0 - share) + turn.z * radius * 0.45 * sqrt(share)
			_add(center + spot, (out * (1.0 - share) + turn.z * (0.5 + share)).normalized(), color)
	for ring in 2:
		for index in SIDES:
			var next := (index + 1) % SIDES
			var spot := first + ring * SIDES
			_quad(spot + index, spot + next, spot + SIDES + next, spot + SIDES + index)
	_glazed = false


## 모서리를 비스듬히 깎은 상자. 깎은 면이 빛을 따로 받아 얇은 철판을 접은 것처럼 보인다(삼각형 마흔넷).
func bevelled(
	center: Vector3, size: Vector3, cut: float, color: Color, turn := Basis.IDENTITY
) -> void:
	var half := size * 0.5
	var inner := half - Vector3.ONE * cut
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = side
			# 넓은 면
			var corners: Array = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var spot := out * half
				spot[u] = corner.x * side * inner[u]
				spot[v] = corner.y * inner[v]
				corners.append(center + turn * spot)
			patch(corners, color)
			# 이 면(axis)과 다음 축의 면이 만나는 모서리
			for other: float in [-1.0, 1.0]:
				var edge: Array = []
				for step: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, 1)]:
					var spot := Vector3.ZERO
					spot[axis] = side * (inner[axis] if step.x > 0.0 else half[axis])
					spot[u] = other * (half[u] if step.x > 0.0 else inner[u])
					spot[v] = step.y * side * other * inner[v]
					edge.append(center + turn * spot)
				patch(edge, color)
	for corner in 8:
		var way := Vector3(
			1.0 if corner & 1 else -1.0, 1.0 if corner & 2 else -1.0, 1.0 if corner & 4 else -1.0
		)
		var points: Array = []
		for axis in 3:
			var spot := inner * way
			spot[axis] = half[axis] * way[axis]
			points.append(center + turn * spot)
		if way.x * way.y * way.z < 0.0:
			points.reverse()
		patch(points, color)


## 면에 붙은 판: 뒷면이 없는 상자(삼각형 열). turn의 z가 바깥 방향이다.
func plate(center: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	var half := size * 0.5
	face(center + turn.z * half.z, Vector2(size.x, size.y), color, turn)
	for side: Array in [[turn.x, turn.y, half.x, size.y], [turn.y, -turn.x, half.y, size.x]]:
		for way: float in [-1.0, 1.0]:
			var out: Vector3 = side[0] * way
			var up: Vector3 = side[1]
			var spot := center + out * float(side[2])
			face(spot, Vector2(size.z, side[3]), color, Basis(up.cross(out), up, out))


## 앞에서만 보이는 네모 한 장(삼각형 둘). 살창의 살처럼 많고 뒤가 안 보이는 것에 쓴다.
## turn의 z가 바깥 방향이다.
func face(center: Vector3, size: Vector2, color: Color, turn := Basis.IDENTITY) -> void:
	var first := _vertices.size()
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var spot := Vector3(corner.x * size.x * 0.5, corner.y * size.y * 0.5, 0.0)
		_add(center + turn * spot, turn.z, color)
	_quad(first, first + 1, first + 2, first + 3)


## 꼭짓점을 바깥에서 봤을 때 반시계 방향으로 적은 면(셋이면 세모, 넷이면 네모). 천과 비스듬한 판에 쓴다.
func patch(corners: Array, color: Color) -> void:
	var first := _vertices.size()
	var normal := ((corners[1] - corners[0]) as Vector3).cross(corners[2] - corners[0]).normalized()
	for corner: Vector3 in corners:
		_add(corner, normal, color)
	_triangle(first, first + 1, first + 2)
	if corners.size() > 3:
		_triangle(first, first + 2, first + 3)


## 두 점을 잇는 네모 각재.
func beam(from: Vector3, to: Vector3, thick: float, color: Color, deep := 0.0) -> void:
	var size := Vector3(thick, deep if deep > 0.0 else thick, from.distance_to(to))
	box((from + to) * 0.5, size, color, _aim(to - from))


## 두 점을 잇는 둥근 관. 끝의 반지름을 달리하면 원뿔대, 0이면 뿔이다. 뚜껑도 막는다.
func tube(
	from: Vector3, to: Vector3, radius: float, color: Color, end := -1.0, sides := 10
) -> void:
	var turn := _aim(to - from)
	var last := radius if end < 0.0 else end
	_shell(from, to, Vector2(radius, last), color, sides)
	_cap(from, turn, radius, -turn.z, color, sides)
	_cap(to, turn, last, turn.z, color, sides)


## 한쪽 끝(from)이 다른 것에 박힌 관: 그쪽 뚜껑을 만들지 않는다. 바퀴처럼 많은 것에 쓴다.
func stub(
	from: Vector3, to: Vector3, radius: float, color: Color, end := -1.0, sides := 10
) -> void:
	var last := radius if end < 0.0 else end
	_shell(from, to, Vector2(radius, last), color, sides)
	var turn := _aim(to - from)
	_cap(to, turn, last, turn.z, color, sides)


## 관의 옆면만. 두 끝이 다른 것에 묻혀 보이지 않을 때 쓴다. wide는 두 끝의 반지름.
func _shell(from: Vector3, to: Vector3, wide: Vector2, color: Color, sides: int) -> void:
	var turn := _aim(to - from)
	var radius := wide.x
	var last := wide.y
	var slope := (radius - last) / maxf(from.distance_to(to), 0.001)
	var first := _vertices.size()
	for index in sides + 1:
		var angle := TAU * index / sides
		var out := turn * Vector3(cos(angle), sin(angle), 0.0)
		var normal := (out - turn.z * -slope).normalized()
		_add(from + out * radius, normal, color)
		_add(to + out * last, normal, color)
	for index in sides:
		var spot := first + index * 2
		_quad(spot, spot + 2, spot + 3, spot + 1)


## 네 줄 기둥과 지그재그 가새로 짠 격자탑. wide는 [아래 폭, 위 폭].
func lattice(
	from: Vector3, to: Vector3, wide: Vector2, thick: float, color: Color, steps: int
) -> void:
	var turn := _aim(to - from)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var spots: Array = []
	for level in steps + 1:
		var share := float(level) / steps
		var ring: Array = []
		for corner: Vector2 in corners:
			var out := corner * lerpf(wide.x, wide.y, share) * 0.5
			ring.append(from.lerp(to, share) + turn * Vector3(out.x, out.y, 0.0))
		spots.append(ring)
	for corner in 4:
		beam(spots[0][corner], spots[steps][corner], thick, color)
	for level in steps:
		for corner in 4:
			var next := (corner + 1) % 4
			beam(spots[level + 1][corner], spots[level + 1][next], thick * 0.6, color)
			if (level + corner) % 2 == 0:
				beam(spots[level][corner], spots[level + 1][next], thick * 0.6, color)
			else:
				beam(spots[level][next], spots[level + 1][corner], thick * 0.6, color)


## 반구(위쪽이 up). 레이더 지붕, 둥근 꼭대기. 멀리서만 보이는 것은 sides와 rings를 줄인다.
func dome(
	center: Vector3, radius: float, color: Color, up := Vector3.UP, sides := 14, rings := 5
) -> void:
	var turn := _aim(up)
	var first := _vertices.size()
	for ring in rings + 1:
		var lift := PI * 0.5 * ring / rings
		for index in sides + 1:
			var angle := TAU * index / sides
			var out := turn * Vector3(cos(angle) * cos(lift), sin(angle) * cos(lift), sin(lift))
			_add(center + out * radius, out, color)
	for ring in rings:
		for index in sides:
			var spot := first + ring * (sides + 1) + index
			_quad(spot, spot + 1, spot + sides + 2, spot + sides + 1)


## 둥근 고리(구명환, 감은 밧줄, 타이어). normal은 고리가 바라보는 쪽.
func ring(
	center: Vector3, normal: Vector3, radius: float, thick: float, color: Color,
	stripe := Color.TRANSPARENT
) -> void:
	var turn := _aim(normal)
	var last := center + turn.x * radius
	for index in range(1, 13):
		var angle := TAU * index / 12.0
		var spot := center + (turn.x * cos(angle) + turn.y * sin(angle)) * radius
		var paint := stripe if stripe.a > 0.0 and index % 3 == 0 else color
		_shell(last, spot, Vector2(thick, thick), paint, 6)
		last = spot


## 모은 모양을 메시 하나로 만들어 단다. far면 경기장 밖 배경(빛과 그림자 계산이 싸다).
## look을 주면 칠 대신 그 재질을 쓴다(눈더미).
func finish(
	parent: Node3D, title: String, roughness := 0.65, far := false, look: Material = null
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = mesh()
	instance.material_override = look if look != null else Surfaces.painted(roughness, 0.0, far)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	if not far:
		WorldLight.cast_static(instance)
	return instance


## 모은 모양의 메시(여러 번 놓을 것은 MultiMesh에 넣는다).
func mesh() -> ArrayMesh:
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays())
	return made


## 메시의 자료. 정점마다 값을 더 붙이는 쪽(breeze.gd)이 쓴다.
func arrays() -> Array:
	var made: Array = []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = _vertices
	made[Mesh.ARRAY_NORMAL] = _normals
	made[Mesh.ARRAY_COLOR] = _colors
	made[Mesh.ARRAY_INDEX] = _indices
	return made


## 지금까지 더한 정점의 수.
func count() -> int:
	return _vertices.size()


func triangles() -> int:
	return _indices.size() / 3


## z축이 direction을 보는 자세.
static func _aim(direction: Vector3) -> Basis:
	var forward := direction.normalized()
	var side := Vector3.UP if absf(forward.y) < 0.99 else Vector3.RIGHT
	var x := side.cross(forward).normalized()
	return Basis(x, forward.cross(x), forward)


func _cap(
	center: Vector3, turn: Basis, radius: float, normal: Vector3, color: Color, sides: int
) -> void:
	if radius < 0.01:
		return
	var first := _vertices.size()
	_add(center, normal, color)
	for index in sides + 1:
		var angle := TAU * index / sides
		_add(center + turn * Vector3(cos(angle), sin(angle), 0.0) * radius, normal, color)
	for index in sides:
		if normal.dot(turn.z) > 0.0:
			_triangle(first, first + 1 + index, first + 2 + index)
		else:
			_triangle(first, first + 2 + index, first + 1 + index)


func _add(point: Vector3, normal: Vector3, color: Color) -> void:
	_vertices.append(_place * point)
	_normals.append((_tilt * normal).normalized())
	var foot := 0.5 if _glazed else (0.0 if sunk else 1.0)
	_colors.append(Color(color.r * TONE, color.g * TONE, color.b * TONE, foot))


func _quad(a: int, b: int, c: int, d: int) -> void:
	_triangle(a, b, c)
	_triangle(a, c, d)


## 고도는 시계 방향이 앞면이다. 적은 순서는 바깥에서 봤을 때 반시계 방향이라 뒤집는다.
func _triangle(a: int, b: int, c: int) -> void:
	_indices.append_array([a, b, c] if _flipped else [a, c, b])
