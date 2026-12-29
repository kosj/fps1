extends RefCounted
## 방 안의 덧칠: 벽 안쪽에 허리띠(아래쪽 칠)와 위쪽 칠을, 바닥에 깔개 재질을 얇은 면으로 입힌다. 벽 상자는
## 안팎이 한 재질이라, 안쪽만 다르게 보이려면 면을 덧댄다. 맵의 배치 표에서 방 안을 바라보는 벽면을 찾으므로
## 문과 창의 구멍은 저절로 빠지고, 벽을 옮기면 칠도 따라간다. 보이기만 하고 충돌은 없다.
##
## 방 하나: {"area": 방 안의 공간(AABB), "walls": 칠할 벽의 재질들, "low": 아래 재질, "belt": 허리띠 높이,
## "high": 위 재질, "floor": 바닥 재질}. 재질은 game/world/surfaces.gd의 이름이고 빈 글자면 칠하지 않는다.

const Surfaces := preload("res://game/world/surfaces.gd")
## 벽면이 방의 경계에서 이만큼 벗어나도 그 방의 벽으로 본다(m).
const SLACK := 0.06
## 이보다 좁은 조각은 칠하지 않는다.
const LEAST := 0.03
## 이보다 두꺼운 상자는 벽이 아니라 방 안의 짐이다.
const THICKEST := 0.6


static func paint(map: Node3D, rooms: Array) -> void:
	var tools := {}
	for room: Dictionary in rooms:
		for box: Array in map.get("layout_boxes") if not room["walls"].is_empty() else []:
			var size: Vector3 = box[1]
			if str(box[2]) in room["walls"] and minf(size.x, size.z) < THICKEST:
				for face: Array in faces(room["area"], box[0], size):
					_wall(tools, room, face)
		if room.get("floor", "") != "":
			var area: AABB = room["area"]
			var middle := area.get_center()
			_quad(tools, room["floor"], [
				Vector3(middle.x, area.position.y, middle.z), Vector3.RIGHT * area.size.x * 0.5,
				Vector3.FORWARD * area.size.z * 0.5, Vector3.UP
			])
	for kind: String in tools:
		var instance := MeshInstance3D.new()
		instance.name = "Coat_" + kind
		instance.mesh = (tools[kind] as SurfaceTool).commit()
		instance.material_override = Surfaces.look(kind, "coat")
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(instance)


## 상자의 옆면 가운데 방 안을 바라보는 것들: [바깥 방향, 왼쪽 아래 구석, 오른쪽 위 구석]. 방 밖은 잘라 낸다.
static func faces(area: AABB, center: Vector3, size: Vector3) -> Array:
	var found := []
	var half := size * 0.5
	for axis: int in [0, 2]:
		var along := 2 - axis
		var from := maxf(center[along] - half[along], area.position[along])
		var to := minf(center[along] + half[along], area.end[along])
		var foot := maxf(center.y - half.y, area.position.y)
		var top := minf(center.y + half.y, area.end.y)
		if to - from < LEAST or top - foot < LEAST:
			continue
		for side: float in [-1.0, 1.0]:
			var plane := center[axis] + side * half[axis]
			var air := plane + side * SLACK * 2.0
			var within := plane > area.position[axis] - SLACK and plane < area.end[axis] + SLACK
			if not within or air < area.position[axis] or air > area.end[axis]:
				continue
			var out := Vector3.ZERO
			out[axis] = side
			var low := Vector3(0.0, foot, 0.0)
			var high := Vector3(0.0, top, 0.0)
			low[axis] = plane
			high[axis] = plane
			low[along] = from
			high[along] = to
			found.append([out, low, high])
	return found


## 벽면 하나를 허리띠에서 위아래로 나눠 칠한다.
static func _wall(tools: Dictionary, room: Dictionary, face: Array) -> void:
	var out: Vector3 = face[0]
	var low: Vector3 = face[1]
	var high: Vector3 = face[2]
	var belt := clampf((room["area"] as AABB).position.y + float(room["belt"]), low.y, high.y)
	var right := Vector3.UP.cross(out)
	var reach := right * absf((high - low).dot(right)) * 0.5
	for part: Array in [[room["low"], low.y, belt], [room["high"], belt, high.y]]:
		var tall: float = part[2] - part[1]
		if part[0] == "" or tall < LEAST:
			continue
		var middle := (low + high) * 0.5
		middle.y = part[1] + tall * 0.5
		_quad(tools, part[0], [middle, reach, Vector3.UP * tall * 0.5, out])


## 네모 한 장을 그 재질의 메시에 더한다. at은 [가운데, 오른쪽 반, 위쪽 반, 바깥 방향].
static func _quad(tools: Dictionary, kind: String, at: Array) -> void:
	if not tools.has(kind):
		tools[kind] = SurfaceTool.new()
		(tools[kind] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
	var tool: SurfaceTool = tools[kind]
	tool.set_normal(at[3])
	for corner: Vector2 in [
		Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1),
		Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1),
	]:
		tool.add_vertex(
			(at[0] as Vector3) + (at[1] as Vector3) * corner.x + (at[2] as Vector3) * corner.y
		)
