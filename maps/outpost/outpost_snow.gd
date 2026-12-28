extends RefCounted
## 바람에 날려 벽과 바위 밑에 쌓인 눈. 맵의 배치 표에서 땅에 선 벽을 찾아, 벽을 따라 높이가 들쭉날쭉한
## 비탈을 한 메시로 짓는다. 문, 처마 밑, 다른 상자에 막힌 자리에서는 낮아져 사라진다.
## 보이기만 하고 충돌은 없다. 가장 높은 곳도 정강이(0.45 m)보다 낮아 아무것도 가리지 않는다.

const Surfaces := preload("res://game/world/surfaces.gd")
const Turned := preload("res://maps/turned.gd")

const WALLS := [
	"stone", "planks", "rock_unseen", "machine", "container", "container_blue", "container_rust",
]
## 막사 안(maps/outpost/outpost.gd의 CABIN_*). 북쪽 막사는 180도 돌린 자리다.
const INDOORS := AABB(Vector3(-24.2, -1.0, 5.8), Vector3(11.4, 8.0, 12.4))
const HILL := 2.6
const STEP := 0.65
const TALL := 0.42
const LONG_ENOUGH := 1.4
## 비탈의 단면: [벽에서 나온 몫, 높이의 몫].
const PROFILE := [
	Vector2(0.0, 1.0), Vector2(0.2, 0.7), Vector2(0.45, 0.36), Vector2(0.75, 0.11),
	Vector2(1.0, -0.04),
]
## 바위의 겉은 충돌 상자보다 안쪽이라 눈이 벽 속에서 시작한다.
const TUCK := 0.12


static func add(map: Node3D) -> void:
	var boxes: Array = map.get("layout_boxes")
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for box: Array in boxes:
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		var foot := center.y - size.y * 0.5
		var grounded := absf(foot) < 0.05 or absf(foot - HILL) < 0.05
		if not str(box[2]) in WALLS or size.y < 0.9 or not grounded:
			continue
		var turn := Turned.basis_of(box)
		for axis: int in [0, 2]:
			if size[2 - axis] < LONG_ENOUGH:
				continue
			for side: float in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = side
				out = turn * out
				var middle := center + out * (size[axis] * 0.5)
				middle.y = foot
				_bank(tool, boxes, [middle, out, size[2 - axis]])
	tool.generate_normals()
	# 색인이 없는 메시는 다른 메시와 합칠 때 사라진다(game/world/map_look.gd의 SurfaceTool.append_from).
	tool.index()
	var instance := MeshInstance3D.new()
	instance.name = "SnowBanks"
	instance.mesh = tool.commit()
	instance.material_override = Surfaces.material("roof_snow")
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(instance)


## 벽면 하나의 눈 비탈. wall은 [벽 밑의 가운데, 바깥 방향, 길이].
static func _bank(tool: SurfaceTool, boxes: Array, wall: Array) -> void:
	var out: Vector3 = wall[1]
	var long: float = wall[2]
	var right := Vector3.UP.cross(out)
	var count := maxi(roundi(long / STEP), 2)
	var heights := PackedFloat32Array()
	var spots := PackedVector3Array()
	for index in count + 1:
		var spot: Vector3 = (wall[0] as Vector3) + right * ((float(index) / count - 0.5) * long)
		spots.append(spot)
		heights.append(height_at(boxes, spot, out) if index > 0 and index < count else 0.0)
	for index in range(1, count):
		heights[index] = minf(heights[index], minf(heights[index - 1], heights[index + 1]) + 0.25)
	for index in count:
		if heights[index] + heights[index + 1] < 0.02:
			continue
		for row in PROFILE.size() - 1:
			var a := _point(spots[index], out, heights[index], PROFILE[row])
			var b := _point(spots[index + 1], out, heights[index + 1], PROFILE[row])
			var c := _point(spots[index + 1], out, heights[index + 1], PROFILE[row + 1])
			var d := _point(spots[index], out, heights[index], PROFILE[row + 1])
			for corner: Vector3 in [a, b, c, a, c, d]:
				tool.add_vertex(corner)


static func _point(spot: Vector3, out: Vector3, tall: float, share: Vector2) -> Vector3:
	var reach := -TUCK + (TUCK + 0.15 + tall * 1.9) * share.x
	return spot + out * reach + Vector3.UP * (tall * share.y - 0.01)


## 벽 밑 한 점의 눈 높이. 막사 안, 지붕 밑, 다른 상자에 막힌 자리는 0이다.
static func height_at(boxes: Array, spot: Vector3, out: Vector3) -> float:
	var probe := spot + out * 0.4 + Vector3.UP * 0.3
	var twin := Vector3(-probe.x, probe.y, -probe.z)
	if INDOORS.has_point(probe) or INDOORS.has_point(twin):
		return 0.0
	for box: Array in boxes:
		var gap := Turned.gap(box, probe)
		var above := (box[0] as Vector3).y + (box[1] as Vector3).y * 0.5 > probe.y
		if above and gap.x < 0.0 and gap.z < 0.0:
			return 0.0
	var wave := 0.5 + 0.3 * sin(spot.x * 0.9 + spot.z * 1.3) + 0.2 * sin(spot.x * 2.3 - spot.z * 1.9)
	return TALL * (0.3 + 0.7 * wave)
