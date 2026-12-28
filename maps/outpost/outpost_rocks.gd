extends RefCounted
## Outpost의 바위. 충돌은 상자 그대로이고(걸리는 턱이 없다) 보이는 겉만 깎인 바위로 짓는다.
## - 겉은 세계 좌표의 잡음으로 안팎으로 민 것이라, 붙어 있는 바위끼리 이음매 없이 이어진다.
## - 윗면은 눈이다. 걸어 다니는 턱은 상자 윗면 그대로 평평하고, 못 올라가는 바위는 눈이 봉긋하다.
## - 눈 비탈(ramps)의 옆구리에도 바위를 둘러, 잘라 놓은 널빤지처럼 보이지 않게 한다.
## 바위 전체가 메시 하나, 눈 전체가 메시 하나다.

const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")
## 격자 한 칸(m), 모서리를 둥글리는 반지름, 충돌 상자에서 안과 밖으로 나가는 한도.
const STEP := 0.62
const ROUND := 0.34
const INSET := 0.2
const OUTSET := 0.06
## 이보다 낮은 윗면은 사람이 걷는 턱이다.
const WALKED := 2.7
## 눈이 가장자리 밖으로 내민 폭과 흘러내린 길이.
const LIP := 0.09
const DROOP := Vector2(0.1, 0.42)

var _rock := SurfaceTool.new()
var _snow := SurfaceTool.new()
var _noise := FastNoiseLite.new()
var _boxes: Array = []
var _limit := Vector2.ZERO


## boxes는 [중심, 크기], ramps는 [낮은 끝, 높은 끝, 너비]의 목록, limit은 경기장의 절반 크기(벽에 묻힌 면은 만들지 않는다).
static func build(parent: Node3D, boxes: Array, ramps: Array, limit: Vector2) -> void:
	var maker := new()
	maker._raise(parent, boxes, ramps, limit)


func _raise(parent: Node3D, boxes: Array, ramps: Array, limit: Vector2) -> void:
	_boxes = boxes
	_limit = limit
	_noise.seed = 9
	_noise.frequency = 0.36
	_noise.fractal_octaves = 3
	_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	_snow.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box: Array in boxes:
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			_side(box[0], box[1], way)
		_top(box[0], box[1])
	for ramp: Array in ramps:
		for side: float in [-1.0, 1.0]:
			_bank(ramp[0], ramp[1], float(ramp[2]) * 0.5, side)
	_finish(parent, _rock, "Rocks", "rock")
	_finish(parent, _snow, "RockSnow", "roof_snow")


func _finish(parent: Node3D, tool: SurfaceTool, title: String, kind: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = tool.commit()
	instance.material_override = Surfaces.material(kind)
	parent.add_child(instance)
	WorldLight.cast_static(instance)


## 옆면 하나. 다른 바위나 경기장 벽 속에 묻힌 칸은 건너뛴다.
func _side(center: Vector3, size: Vector3, way: Vector3) -> void:
	var half := size * 0.5
	var along := Vector3(absf(way.z), 0.0, absf(way.x))
	var wide := size.dot(along)
	var face := center + way * half
	var flat := absf(face.dot(way))
	if flat > (_limit.x if absf(way.x) > 0.5 else _limit.y) - 0.1:
		return
	var columns := maxi(int(ceil(wide / STEP)), 2)
	var rows := maxi(int(ceil(size.y / STEP)), 2)
	var low := face - along * wide * 0.5 - Vector3.UP * half.y
	var spots: Array[Vector3] = []
	for row in rows + 1:
		for column in columns + 1:
			var at := low + along * wide * column / columns + Vector3.UP * size.y * row / rows
			spots.append(at)
	# 보는 쪽에서 시계 방향으로 돌게 한다.
	var turned := along.cross(Vector3.UP).dot(way) < 0.0
	for row in rows:
		for column in columns:
			var first := row * (columns + 1) + column
			var ring := [first, first + columns + 1, first + columns + 2, first + 1]
			var middle := (spots[ring[0]] + spots[ring[2]]) * 0.5
			if _buried(middle + way * 0.12, center):
				continue
			var corners: Array[Vector3] = []
			for index: int in ring:
				corners.append(_carve(spots[index], center, half))
			if turned:
				corners.reverse()
			# 칸마다 대각선을 바꿔 결이 한쪽으로 쏠리지 않게 한다.
			if (row + column) % 2 == 0:
				_face(_rock, [corners[0], corners[1], corners[2]])
				_face(_rock, [corners[0], corners[2], corners[3]])
			else:
				_face(_rock, [corners[1], corners[2], corners[3]])
				_face(_rock, [corners[1], corners[3], corners[0]])


## 상자 겉의 점을 바위 겉으로 옮긴다. 자리만으로 정해지므로 이웃한 면의 같은 점은 같은 곳으로 간다.
func _carve(at: Vector3, center: Vector3, half: Vector3) -> Vector3:
	var inner := half - Vector3.ONE * ROUND
	var core := at.clamp(center - inner, center + inner)
	core.y = minf(at.y, center.y + inner.y)
	var out := (at - core).normalized()
	var ledge := sin((at.y + _noise.get_noise_3d(at.x * 0.4, 0.0, at.z * 0.4) * 1.6) * 4.6)
	var push := _noise.get_noise_3d(at.x, at.y * 1.7, at.z) * 0.24 + ledge * 0.05 - 0.07
	return core + out * (ROUND + clampf(push, -INSET, OUTSET))


## 비탈의 옆구리: 비탈 윗면 바로 아래까지 쌓인 바위.
func _bank(low: Vector3, high: Vector3, half: float, side: float) -> void:
	var run := Vector3(high.x - low.x, 0.0, high.z - low.z)
	var way := Vector3(-run.z, 0.0, run.x).normalized() * side
	var columns := maxi(int(ceil(run.length() / STEP)), 3)
	const ROWS := 4
	var spots: Array[Vector3] = []
	for column in columns + 1:
		var share := float(column) / columns
		for row in ROWS + 1:
			var lift := float(row) / ROWS
			var at := low + run * share + way * half
			at.y = low.y + (high.y - low.y) * share * lift - 0.03
			var push := 0.10 + _noise.get_noise_3d(at.x, at.y * 1.7, at.z) * 0.22 + (1.0 - lift) * 0.22
			spots.append(at + way * clampf(push, 0.02, 0.42) * minf(share * 5.0, 1.0))
	for column in columns:
		for row in ROWS:
			var first := column * (ROWS + 1) + row
			var ring: Array[Vector3] = [
				spots[first], spots[first + 1], spots[first + ROWS + 2], spots[first + ROWS + 1],
			]
			if side < 0.0:
				ring.reverse()
			_face(_rock, [ring[0], ring[1], ring[2]])
			_face(_rock, [ring[0], ring[2], ring[3]])


## 윗면의 눈: 가운데 판과 가장자리에서 흘러내린 자락.
func _top(center: Vector3, size: Vector3) -> void:
	var walked := center.y + size.y * 0.5 < WALKED
	# 못 올라가는 바위의 눈은 둥글린 어깨에 맞춰 조금 안쪽에 얹는다.
	if not walked:
		size -= Vector3(0.44, 0.16, 0.44)
	var half := size * 0.5
	var high := center.y + half.y
	var mound := 0.0 if walked else minf(minf(size.x, size.z) * 0.18, 0.55)
	var columns := maxi(int(ceil(size.x / 1.1)), 3)
	var rows := maxi(int(ceil(size.z / 1.1)), 3)
	var grid := func(column: int, row: int) -> Vector3:
		var share := Vector2(float(column) / columns, float(row) / rows)
		var rise := pow(sin(share.x * PI) * sin(share.y * PI), 0.6) * mound
		var at := Vector3(
			center.x + (share.x - 0.5) * size.x, high + 0.012, center.z + (share.y - 0.5) * size.z
		)
		return at + Vector3.UP * rise * (0.85 + 0.3 * _noise.get_noise_2d(at.x * 2.0, at.z * 2.0))
	for row in rows:
		for column in columns:
			var corners: Array[Vector3] = [
				grid.call(column, row), grid.call(column + 1, row),
				grid.call(column + 1, row + 1), grid.call(column, row + 1),
			]
			_face(_snow, [corners[0], corners[1], corners[2]])
			_face(_snow, [corners[0], corners[2], corners[3]])
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		_lip(Vector3(center.x, high + 0.012, center.z), half, way)


func _lip(top: Vector3, half: Vector3, way: Vector3) -> void:
	var along := Vector3.UP.cross(way)
	var reach := absf(half.dot(along))
	var edge := top + way * absf(half.dot(way))
	if absf(edge.dot(way)) > (_limit.x if absf(way.x) > 0.5 else _limit.y) - 0.1:
		return
	var steps := maxi(int(ceil(reach * 2.0 / 0.4)), 3)
	var last: Array[Vector3] = []
	for step in steps + 1:
		var at := edge + along * lerpf(-reach - LIP, reach + LIP, float(step) / steps)
		var pull := _noise.get_noise_2d(at.x * 3.1 + at.z * 2.3, at.z * 3.1 - at.x * 1.7)
		var droop := lerpf(DROOP.x, DROOP.y, clampf(pull + 0.45, 0.0, 1.0))
		var line: Array[Vector3] = [
			at - way * 0.02, at + way * LIP - Vector3.UP * 0.05, at + way * 0.05 - Vector3.UP * droop,
		]
		if not last.is_empty() and not _buried((at + last[0]) * 0.5 + way * 0.12, top):
			for part in 2:
				_face(_snow, [last[part], line[part], line[part + 1]])
				_face(_snow, [last[part], line[part + 1], last[part + 1]])
		last = line


## 이 점이 center가 아닌 다른 바위 속인지.
func _buried(at: Vector3, center: Vector3) -> bool:
	for box: Array in _boxes:
		var other: Vector3 = box[0]
		if Vector2(other.x - center.x, other.z - center.z).length() < 0.01:
			continue
		var gap := (at - other).abs() - (box[1] as Vector3) * 0.5
		if maxf(gap.x, maxf(gap.y, gap.z)) < 0.03:
			return true
	return false


## 세모 하나. 법선은 면 그대로라 모가 난다.
func _face(tool: SurfaceTool, corners: Array[Vector3]) -> void:
	var normal := (corners[2] - corners[0]).cross(corners[1] - corners[0])
	if normal.length_squared() < 0.000001:
		return
	normal = normal.normalized()
	for corner in corners:
		tool.set_normal(normal)
		tool.set_color(Color(0.5, 0.0, 0.0))
		tool.add_vertex(corner)
