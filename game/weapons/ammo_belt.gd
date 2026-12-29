extends RefCounted
## 경기관총의 탄띠: 탄통에서 급탄구까지 휘어 올라가는 탄들이, 쏠 때마다 한 칸씩 끌려 들어간다.
## 모델(tools/asset_pipeline/guns/lmg.py)은 탄통과 탄띠를 한 메시로 담고 있다. 그래서 탄 하나를 떼어 내 멀티메시로
## 길을 따라 늘어놓고, 원래 메시에서는 탄띠를 뺀다. 한 칸을 옮기면 처음과 같은 모습이라 되풀이해도 티가 나지 않는다.
## 모델의 탄띠가 이 길과 다르면(탄이 길 위에 고르게 있지 않으면) 아무것도 하지 않는다.

## 탄마다의 축이 지나는 자리(총 좌표의 x, y). lmg.py의 path와 같다.
const PATH: Array[Vector2] = [
	Vector2(-0.05, -0.052), Vector2(-0.0535, -0.0395), Vector2(-0.0555, -0.027),
	Vector2(-0.056, -0.0142), Vector2(-0.055, -0.0015), Vector2(-0.0515, 0.0108),
	Vector2(-0.0445, 0.0212), Vector2(-0.0345, 0.0282), Vector2(-0.022, 0.0305),
	Vector2(-0.009, 0.0305), Vector2(0.004, 0.0305)]
## 길 가운데의 한 발을 떼어 본으로 쓴다.
const PATTERN := 5
## 탄 하나의 반지름보다 조금 큰 값(m). 이 안의 삼각형은 그 탄의 것이다.
const ROUND := 0.0068
## 한 칸 끌려 들어가는 시간(초). 노리쇠가 뒤로 가며 당긴다.
const FEED_TIME := 0.06

static var _made := {}

var _rounds: MultiMesh
var _since := 100.0


## 탄통 메시에서 탄띠를 떼어 움직이게 한다. 그런 메시가 아니면 null.
static func of(mag: MeshInstance3D) -> RefCounted:
	if mag == null or mag.mesh == null:
		return null
	if not _made.has(mag.mesh):
		_made[mag.mesh] = _split(mag.mesh)
	var parts: Array = _made[mag.mesh]
	if parts.is_empty():
		return null
	var belt: RefCounted = new()
	belt._bind(mag, parts)
	return belt


func _bind(mag: MeshInstance3D, parts: Array) -> void:
	var material := mag.get_surface_override_material(0)
	mag.mesh = parts[0]
	mag.set_surface_override_material(0, material)
	_rounds = MultiMesh.new()
	_rounds.transform_format = MultiMesh.TRANSFORM_3D
	_rounds.mesh = parts[1]
	_rounds.instance_count = PATH.size()
	var shown := MultiMeshInstance3D.new()
	shown.name = "belt"
	shown.multimesh = _rounds
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mag.add_child(shown)
	_place(0.0)


func feed() -> void:
	_since = 0.0


func update(delta: float) -> void:
	if _since > FEED_TIME:
		return
	_since += delta
	_place(smoothstep(0.0, 1.0, _since / FEED_TIME) if _since < FEED_TIME else 0.0)


## 모든 탄을 길을 따라 share칸만큼 옮긴다.
func _place(share: float) -> void:
	for index in PATH.size():
		var here := PATH[index]
		var ahead := PATH[mini(index + 1, PATH.size() - 1)]
		var at := here.lerp(ahead, share)
		_rounds.set_instance_transform(
			index, Transform3D(Basis.IDENTITY, Vector3(at.x, at.y, 0.0)))


## [탄띠를 뺀 메시, 원점으로 옮긴 탄 하나]. 탄이 길 위에 고르게 없으면 빈 배열.
static func _split(whole: Mesh) -> Array:
	if whole.get_surface_count() != 1:
		return []
	var arrays := whole.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var rest := PackedInt32Array()
	var pattern := PackedInt32Array()
	var counts := PackedInt32Array()
	counts.resize(PATH.size())
	for corner in range(0, indices.size(), 3):
		var owner := _owner_of([points[indices[corner]], points[indices[corner + 1]],
			points[indices[corner + 2]]])
		var triangle := indices.slice(corner, corner + 3)
		if owner < 0:
			rest.append_array(triangle)
			continue
		counts[owner] += 1
		if owner == PATTERN:
			pattern.append_array(triangle)
	for index in range(1, PATH.size()):
		if counts[PATTERN] < 40 or absi(counts[index] - counts[PATTERN]) > counts[PATTERN] / 4:
			return []
	var box := ArrayMesh.new()
	arrays[Mesh.ARRAY_INDEX] = rest
	box.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	box.surface_set_material(0, whole.surface_get_material(0))
	var moved := points.duplicate()
	for index in moved.size():
		moved[index] -= Vector3(PATH[PATTERN].x, PATH[PATTERN].y, 0.0)
	arrays[Mesh.ARRAY_VERTEX] = moved
	arrays[Mesh.ARRAY_INDEX] = pattern
	# 본으로 쓰는 한 발에는 다른 점이 필요 없다.
	var one := SurfaceTool.new()
	var spare := ArrayMesh.new()
	spare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	one.create_from(spare, 0)
	one.deindex()
	one.index()
	return [box, one.commit()]


## 세 점이 모두 한 탄의 둘레 안에 있으면 그 탄의 번호, 아니면 -1.
static func _owner_of(corners: Array) -> int:
	for index in PATH.size():
		var inside := true
		for point: Vector3 in corners:
			inside = inside and Vector2(point.x, point.y).distance_to(PATH[index]) < ROUND
		if inside:
			return index
	return -1
