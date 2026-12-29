extends RefCounted
## 상자로 된 벽과 바닥판을 돌과 회벽처럼 다듬어 메시 하나로 만든다(game/world/map_look.gd가 쓴다).
## - 이웃한 상자와 맞붙은 면은 만들지 않고, 한 벽으로 이어지는 이음매는 깎지 않는다: 문 위의 인방과 옆 벽이
##   따로 놓인 상자로 보이지 않는다.
## - 드러난 모서리는 깎고, 재질의 깨짐(ragged, m)만큼 군데군데 이가 빠진다. 꼭짓점은 더 크게 깨진다.
## - 깨진 자리는 세계 좌표에서 정하므로 모든 화면에서 같다. 충돌은 상자 그대로다: 겉은 최대 MOST만큼만 들어간다.
##
## 정점 자료는 surface.gdshaderinc의 BOXES를 따른다. COLOR.a에는 그 면의 어느 변이 드러났는지를 적는다
## (위 1, 오른쪽 2, 아래 4, 왼쪽 8을 15로 나눈 값).

const Surfaces := preload("res://game/world/surfaces.gd")

## 면마다 [바깥 방향, 오른쪽(u), 아래(v)]. 오른쪽 x 아래 = 바깥의 반대가 되게 둔다.
const FACES := [
	[Vector3.RIGHT, Vector3.FORWARD, Vector3.DOWN],
	[Vector3.LEFT, Vector3.BACK, Vector3.DOWN],
	[Vector3.UP, Vector3.RIGHT, Vector3.BACK],
	[Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD],
	[Vector3.BACK, Vector3.RIGHT, Vector3.DOWN],
	[Vector3.FORWARD, Vector3.LEFT, Vector3.DOWN],
]
## 겉이 상자에서 들어가는 한도(m).
const MOST := 0.11
## 이웃을 더듬어 보는 거리와, 모서리를 살피는 간격(m).
const FEEL := 0.05
const PACE := 0.7
## 이보다 얇은 상자의 모서리는 깨지 않는다(판자, 봉).
const THIN := 0.085
## 깨진 자리가 놓이는 간격의 범위와 폭의 범위(m).
const GAP := Vector2(0.8, 3.1)
const BITE := Vector2(0.10, 0.46)
## 돌담의 돌 하나가 모서리를 차지하는 길이(m)와, 이보다 긴 상자(경기장 벽)는 돌마다 들쭉날쭉하게 하지 않는 길이.
const STONE := Vector2(0.17, 0.44)
const LONGEST := 30.0
## 갓돌 하나의 길이(m).
const COPING := Vector2(0.95, 1.8)

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _uvs := PackedVector2Array()
var _sizes := PackedVector2Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _rng := RandomNumberGenerator.new()
## 가로막는 것들(축에 나란한 상자만).
var _solids: Array[AABB] = []

# 지금 넣는 상자
var _place := Transform3D.IDENTITY
var _half := Vector3.ZERO
var _cut := 0.0
var _ragged := 0.0
var _rubble := false
var _mark := 0.0
var _sunk := 0.0
var _near: Array[AABB] = []
## 모서리마다 [t 목록, 첫 면 쪽 깎임 목록, 둘째 면 쪽 깎임 목록]. 열쇠는 축 * 4 + 부호 둘.
var _lines: Array = []
var _open := PackedByteArray()


## 담 위에 한 줄로 얹은 갓돌: 돌마다 길이와 높이, 자리가 조금씩 다르다. area는 [가운데, 크기, 각도(도)]이고
## 긴 쪽으로 나눈다. gap은 비워 둘 구간 [시작, 끝](긴 쪽의 몫, 0~1).
static func coping(area: Array, gap := Vector2.ZERO) -> Array:
	var center: Vector3 = area[0]
	var size: Vector3 = area[1]
	var yaw: float = area[2]
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var long_x := size.x >= size.z
	var long := maxf(size.x, size.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i((center * 20.0).round()))
	var stones: Array = []
	var at := 0.0
	while at < long - 0.01:
		var step := rng.randf_range(COPING.x, COPING.y)
		if long - at - step < COPING.x * 0.7:
			step = long - at
		var middle := (at + step * 0.5) / long
		if middle < gap.x or middle > gap.y:
			var slip := Vector3(rng.randf_range(-0.012, 0.012), rng.randf_range(-0.022, 0.0), 0.0)
			var spot := Vector3(at + step * 0.5 - long * 0.5, slip.y, slip.x)
			var stone := Vector3(step - rng.randf_range(0.006, 0.022), size.y, minf(size.x, size.z))
			if not long_x:
				spot = Vector3(spot.z, spot.y, spot.x)
				stone = Vector3(stone.z, stone.y, stone.x)
			var twist := yaw + rng.randf_range(-0.5, 0.5)
			stones.append([center + turn * spot, stone, twist])
		at += step
	return stones


## 이웃으로 볼 상자들: 맵의 배치 목록 [[중심, 크기, 종류, (각도)], ...].
func surround(boxes: Array) -> void:
	for box: Array in boxes:
		if box.size() > 3 and box[-1] is float and box[-1] != 0.0:
			continue
		if str(box[2]) == "ramp":
			continue
		_solids.append(AABB((box[0] as Vector3) - (box[1] as Vector3) * 0.5, box[1]))


## 상자 하나. cut은 모서리를 깎는 폭, ragged는 깨진 자리의 깊이(0이면 고르다). rubble이면 막돌을 쌓은 담이라
## 모서리가 돌마다 들고 난다.
func add(
	place: Transform3D, size: Vector3, cut: float, ragged := 0.0, rubble := false
) -> void:
	_rubble = rubble and maxf(size.x, size.z) < LONGEST
	_place = place
	_half = size * 0.5
	var thin := minf(_half.x, minf(_half.y, _half.z))
	_cut = minf(cut, thin * 0.3)
	_ragged = minf(ragged, MOST) if thin * 2.0 > THIN else 0.0
	# 깨지 않는 얇은 테와 갓돌은 깎지도 않는다: 낮은 그래픽 설정에서 삼각형이 넷에 하나로 준다.
	if _ragged == 0.0 and thin < THIN:
		_cut = 0.0
	_mark = Surfaces.mark_at(place.origin)
	var foot := place.origin.y - (place.basis * _half).abs().y
	_sunk = 1.0 if foot < -0.2 else 0.0
	_find_neighbours()
	_rng.seed = hash(Vector3i((place.origin * 40.0).round()))
	_trace_edges()
	for face: int in FACES.size():
		if not _is_hidden(face):
			_add_face(face)
	# 갓돌의 밑 모서리도 빼지 않는다: 면은 모두 깎인 만큼 물러나 있어, 띠가 없으면 틈으로 하늘이 비친다.
	for key in 12:
		_add_strip(key)
	for index in 8:
		_add_corner(Vector3(
			1.0 if index & 1 else -1.0, 1.0 if index & 2 else -1.0, 1.0 if index & 4 else -1.0
		))


func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _sizes
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	if not _indices.is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _find_neighbours() -> void:
	_near.clear()
	if not _place.basis.is_equal_approx(Basis.IDENTITY):
		return
	var own := AABB(_place.origin - _half, _half * 2.0)
	var reach := own.grow(FEEL * 2.0)
	for solid in _solids:
		if solid.intersects(reach) and not own.is_equal_approx(solid):
			# 저 자신(바닥 밑으로 조금 내린 것 포함)은 뺀다.
			var same := solid.position.distance_to(own.position) + solid.end.distance_to(own.end)
			if same > 0.35 or absf(solid.end.y - own.end.y) > 0.01:
				_near.append(solid)


func _taken(at: Vector3) -> bool:
	if at.y < 0.0 and _sunk == 0.0:
		return true
	for solid in _near:
		if solid.has_point(at):
			return true
	return false


## 면 전체가 다른 상자나 땅에 묻혀 있는지.
func _is_hidden(face: int) -> bool:
	var out: Vector3 = FACES[face][0]
	var middle := out * (absf(out.dot(_half)) + FEEL)
	if _near.is_empty():
		return out.y < -0.5 and not _place.basis.is_equal_approx(Basis.IDENTITY) \
			and _place.origin.y - _half.y < 0.05 or out.y < -0.5 and _taken(_place * middle)
	var right: Vector3 = FACES[face][1] * absf((FACES[face][1] as Vector3).dot(_half)) * 0.98
	var down: Vector3 = FACES[face][2] * absf((FACES[face][2] as Vector3).dot(_half)) * 0.98
	for row in 5:
		for column in 5:
			var spot := middle + right * (column * 0.5 - 1.0) + down * (row * 0.5 - 1.0)
			if not _taken(_place * spot):
				return false
	return true


## 모서리의 번호: 뻗은 축 c와 두 면의 부호. 두 면의 축은 (c + 1) % 3, (c + 2) % 3이다.
static func _key(axis: int, first: float, second: float) -> int:
	return axis * 4 + (1 if first > 0.0 else 0) + (2 if second > 0.0 else 0)


## 모서리마다 드러난 데를 살피고 깎을 줄을 긋는다.
func _trace_edges() -> void:
	_lines.resize(12)
	_open.resize(12)
	for axis in 3:
		for signs in 4:
			var key := axis * 4 + signs
			var way := _ways(key)
			var long := _half[axis]
			var out: Vector3 = way[0] + way[1]
			var ragged := _ragged if out.y > -0.5 else 0.0
			# 경기장 벽의 바깥쪽 모서리는 아무도 보지 못한다.
			out.y = 0.0
			if long * 2.0 > LONGEST and out.dot(_place.origin) > 0.0:
				ragged = 0.0
			var line := _line(axis, way[0], way[1], long, ragged)
			_lines[key] = line
			_open[key] = 1 if (line[1] as PackedFloat32Array).size() > 0 and line[3] else 0


## 모서리에 닿은 두 면의 바깥 방향.
static func _ways(key: int) -> Array:
	var axis := key / 4
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	a[(axis + 1) % 3] = 1.0 if key & 1 else -1.0
	b[(axis + 2) % 3] = 1.0 if key & 2 else -1.0
	return [a, b]


func _is_bare(spot: Vector3, a: Vector3, b: Vector3) -> bool:
	if _near.is_empty():
		return not _taken(_place * (spot + (a + b) * FEEL))
	return not (_taken(_place * (spot + (a + b) * FEEL)) or _taken(_place * (spot + (a - b) * FEEL))
		or _taken(_place * (spot + (b - a) * FEEL)))


## [t 목록(-long ~ long), a 쪽 깎임, b 쪽 깎임, 드러난 데가 있는지].
func _line(axis: int, a: Vector3, b: Vector3, long: float, ragged: float) -> Array:
	var along := Vector3.ZERO
	along[axis] = 1.0
	var edge := a * _half + b * _half
	edge = Vector3(edge.x, edge.y, edge.z)
	var probes := 1 if _near.is_empty() else maxi(ceili(long * 2.0 / PACE), 2)
	var bare := PackedByteArray()
	var any := false
	var all := true
	for index in probes + 1:
		var t := lerpf(-long + 0.02, long - 0.02, float(index) / probes)
		var shown := _is_bare(edge + along * t, a, b)
		bare.append(1 if shown else 0)
		any = any or shown
		all = all and shown
	var spots := PackedFloat32Array()
	var first := PackedFloat32Array()
	var second := PackedFloat32Array()
	var push := func(t: float, deep_a: float, deep_b: float) -> void:
		spots.append(t)
		first.append(deep_a)
		second.append(deep_b)
	var cut_at := func(t: float) -> float:
		var index := clampi(roundi((t + long) / (long * 2.0) * probes), 0, probes)
		return _cut if bare[index] else 0.0
	push.call(-long, cut_at.call(-long), cut_at.call(-long))
	if any and not all:
		# 가려진 데와 드러난 데가 바뀌는 곳마다 줄을 나눈다.
		for index in range(1, probes + 1):
			if bare[index] != bare[index - 1]:
				var t := lerpf(-long, long, (index - 0.5) / probes)
				push.call(t - 0.01, _cut * bare[index - 1], _cut * bare[index - 1])
				push.call(t + 0.01, _cut * bare[index], _cut * bare[index])
	if any and ragged > 0.0 and all:
		# 얇은 판에서는 두께의 몫만큼만 파인다.
		var room_a: float = _half[(axis + 2) % 3] * 0.8
		var room_b: float = _half[(axis + 1) % 3] * 0.8
		if _rubble:
			_stack(spots, first, second, [long, ragged, room_a, room_b])
		else:
			_bite(spots, first, second, [long, ragged, room_a, room_b])
	push.call(long, cut_at.call(long), cut_at.call(long))
	return [spots, first, second, any]


## 막돌의 줄: 돌마다 모서리에서 다른 깊이로 물러나고, 돌과 돌 사이는 짧게 꺾인다.
func _stack(
	spots: PackedFloat32Array, first: PackedFloat32Array, second: PackedFloat32Array, about: Array
) -> void:
	var long: float = about[0]
	var t := -long + 0.04
	while t < long - STONE.x:
		var step := minf(_rng.randf_range(STONE.x, STONE.y), long - 0.05 - t)
		var deep_a := _cut * 0.4 + float(about[1]) * pow(_rng.randf(), 1.4)
		var deep_b := _cut * 0.4 + float(about[1]) * pow(_rng.randf(), 1.4)
		for share: float in [0.1, 0.92]:
			spots.append(t + step * share)
			first.append(minf(deep_a * lerpf(0.8, 1.2, _rng.randf()), about[2]))
			second.append(minf(deep_b * lerpf(0.8, 1.2, _rng.randf()), about[3]))
		t += step


## 이 빠진 자리들을 줄에 넣는다. 큰 것은 드물고 잔 것은 많다.
func _bite(
	spots: PackedFloat32Array, first: PackedFloat32Array, second: PackedFloat32Array, about: Array
) -> void:
	var long: float = about[0]
	var ragged: float = about[1]
	var t := -long + _rng.randf_range(0.1, 0.8)
	while true:
		var wide := lerpf(BITE.x, BITE.y, pow(_rng.randf(), 1.8))
		if t + wide > long - 0.08:
			return
		var deep := ragged * lerpf(0.35, 1.0, pow(_rng.randf(), 1.5)) * lerpf(0.6, 1.0, wide / BITE.y)
		var lean := _rng.randf_range(0.45, 1.0)
		var other := _rng.randf_range(0.45, 1.0)
		var waist := _rng.randf_range(0.18, 0.42)
		var steps := [Vector2.ZERO, Vector2(waist + 0.2, 1.0), Vector2(1.0, 0.0)]
		if wide > BITE.x * 2.0:
			steps = [Vector2.ZERO, Vector2(waist * 0.7, 1.0), Vector2(waist + 0.35, 0.72), Vector2(1.0, 0.0)]
		for step: Vector2 in steps:
			spots.append(t + wide * step.x)
			first.append(minf(_cut + deep * lean * step.y, about[2]))
			second.append(minf(_cut + deep * other * step.y, about[3]))
		t += wide + _rng.randf_range(GAP.x, GAP.y)


## 모서리 양 끝에서 이 면(axis, sign)이 깎인 폭.
func _end_cut(face_axis: int, face_sign: float, other_axis: int, way: Array) -> float:
	# way는 [다른 면의 부호, 모서리가 뻗은 축에서의 끝(-1 또는 1)].
	var run := 3 - face_axis - other_axis
	var signs := Vector3.ZERO
	signs[face_axis] = face_sign
	signs[other_axis] = way[0]
	var key := _key(run, signs[(run + 1) % 3], signs[(run + 2) % 3])
	var side: PackedFloat32Array = _lines[key][1 if (run + 1) % 3 == face_axis else 2]
	return side[0] if float(way[1]) < 0.0 else side[side.size() - 1]


## 면 하나: 네 변의 줄을 이어 두른 다각형. 가운데에서 부채꼴로 채운다.
func _add_face(index: int) -> void:
	var out: Vector3 = FACES[index][0]
	var right: Vector3 = FACES[index][1]
	var down: Vector3 = FACES[index][2]
	var extent := Vector2(absf(right.dot(_half)), absf(down.dot(_half)))
	var axis := 0 if out.x != 0.0 else (1 if out.y != 0.0 else 2)
	var rim := PackedVector2Array()
	var shown := 0
	# 위, 오른쪽, 아래, 왼쪽 변을 시계 방향으로.
	for side in 4:
		var toward: Vector3 = [-down, right, down, -right][side]
		var along: Vector3 = [right, down, -right, -down][side]
		var toward_axis := 0 if toward.x != 0.0 else (1 if toward.y != 0.0 else 2)
		var run := 3 - axis - toward_axis
		var signs := out + toward
		var key := _key(run, signs[(run + 1) % 3], signs[(run + 2) % 3])
		if _open[key]:
			shown |= 1 << side
		var line: Array = _lines[key]
		var spots: PackedFloat32Array = line[0]
		var cuts: PackedFloat32Array = line[1 if (run + 1) % 3 == axis else 2]
		var forward := along[run] > 0.0
		var edge := absf(toward[toward_axis] * _half[toward_axis])
		var count := spots.size()
		for step in count - 1:
			var at := step if forward else count - 1 - step
			var t := spots[at] * (1.0 if forward else -1.0)
			var inset := cuts[at]
			if step == 0:
				# 꼭짓점: 앞 변이 깎인 폭만큼 안으로 들어온다.
				t = -_half[run] + _end_cut(axis, out[axis], run, [-along[run], toward[toward_axis]])
			rim.append(_on_face(side, t, edge - inset))
	var paint := Color(_mark, 0.0, _sunk, shown / 15.0)
	var normal := (_place.basis * out).normalized()
	var first := _vertices.size()
	var base := out * absf(out.dot(_half))
	var points := rim.duplicate()
	if rim.size() > 4:
		points.append(Vector2.ZERO)
	for at in points:
		_vertices.append(_place * (base + right * at.x + down * at.y))
		_normals.append(normal)
		_uvs.append(at + extent)
		_sizes.append(extent * 2.0)
		_colors.append(paint)
	if rim.size() == 4:
		_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		return
	for step in rim.size():
		_indices.append_array([first + rim.size(), first + step, first + (step + 1) % rim.size()])


## 변을 따라 t만큼, 바깥쪽으로 reach만큼 간 자리의 면 좌표(오른쪽, 아래).
static func _on_face(side: int, t: float, reach: float) -> Vector2:
	match side:
		0:
			return Vector2(t, -reach)
		1:
			return Vector2(reach, t)
		2:
			return Vector2(-t, reach)
	return Vector2(-reach, -t)


## 두 면 사이의 빗면.
func _add_strip(key: int) -> void:
	if not _open[key]:
		return
	var axis := key / 4
	var way := _ways(key)
	var a: Vector3 = way[0]
	var b: Vector3 = way[1]
	var axis_a := (axis + 1) % 3
	var axis_b := (axis + 2) % 3
	var line: Array = _lines[key]
	var spots: PackedFloat32Array = line[0]
	var last: Array = []
	for index in spots.size():
		var ends := [spots[index], spots[index]]
		if index == 0 or index == spots.size() - 1:
			var end := -1.0 if index == 0 else 1.0
			ends[0] = end * (_half[axis] - _end_cut(axis_a, a[axis_a], axis, [end, b[axis_b]]))
			ends[1] = end * (_half[axis] - _end_cut(axis_b, b[axis_b], axis, [end, a[axis_a]]))
		var on_a := Vector3.ZERO
		on_a[axis] = ends[0]
		on_a[axis_a] = a[axis_a] * _half[axis_a]
		on_a[axis_b] = b[axis_b] * (_half[axis_b] - line[1][index])
		var on_b := Vector3.ZERO
		on_b[axis] = ends[1]
		on_b[axis_a] = a[axis_a] * (_half[axis_a] - line[2][index])
		on_b[axis_b] = b[axis_b] * _half[axis_b]
		var deep := maxf(line[1][index], line[2][index])
		if not last.is_empty() and maxf(deep, last[2]) > 0.0001:
			_add_facet([last[0], on_a, on_b, last[1]], a, b, maxf(deep, last[2]) > _cut + 0.004)
		last = [on_a, on_b, deep]


## 빗면 한 칸. 고르게 깎인 데는 두 면의 법선을 이어 둥글어 보이고, 깨진 데는 모가 난다.
func _add_facet(corners: Array, a: Vector3, b: Vector3, broken: bool) -> void:
	var flat: Vector3 = (corners[2] - corners[0] as Vector3).cross(corners[1] - corners[0])
	if flat.length_squared() < 0.00000001:
		flat = (corners[3] - corners[0] as Vector3).cross(corners[2] - corners[0])
	if flat.length_squared() < 0.00000001:
		return
	flat = flat.normalized()
	if flat.dot(a + b) < 0.0:
		flat = -flat
	var normals: Array = [flat, flat, flat, flat] if broken else [a, a, b, b]
	var start := _vertices.size()
	for index in 4:
		_put(corners[index], normals[index], 1.0 if broken else 0.5)
	_triangle(start, start + 1, start + 2)
	_triangle(start, start + 2, start + 3)


func _add_corner(way: Vector3) -> void:
	var points: Array = []
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var at := _half * way
		at[u] = way[u] * (_half[u] - _end_cut(axis, way[axis], u, [way[u], way[v]]))
		at[v] = way[v] * (_half[v] - _end_cut(axis, way[axis], v, [way[v], way[u]]))
		points.append(at)
	var flat: Vector3 = (points[1] - points[0] as Vector3).cross(points[2] - points[0])
	# 이웃과 맞붙은 꼭짓점은 세모가 그 이음매 속에 납작하게 눕는다.
	var most := flat.abs()[flat.abs().max_axis_index()]
	if flat.length_squared() < 0.00000001 or most > flat.length() * 0.99:
		return
	var start := _vertices.size()
	for axis in 3:
		var normal := Vector3.ZERO
		normal[axis] = way[axis]
		_put(points[axis], normal, 0.5)
	_triangle(start, start + 1, start + 2)


func _put(at: Vector3, normal: Vector3, broken: float) -> void:
	_vertices.append(_place * at)
	_normals.append((_place.basis * normal).normalized())
	_uvs.append(Vector2.ONE)
	_sizes.append(Vector2.ONE * 2.0)
	_colors.append(Color(_mark, broken, _sunk, 0.0))


## 앞면(시계 방향)이 정점 법선 쪽을 보게 순서를 맞춘다.
func _triangle(a: int, b: int, c: int) -> void:
	var side := (_vertices[b] - _vertices[a]).cross(_vertices[c] - _vertices[a])
	if side.dot(_normals[a] + _normals[b] + _normals[c]) > 0.0:
		_indices.append_array([a, c, b])
	else:
		_indices.append_array([a, b, c])
