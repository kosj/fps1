extends RefCounted
## 노리쇠와 장전 손잡이가 한 메시("action")로 붙어 있는 총에서 손잡이를 떼어 낸다. AR 계열은 쏠 때 노리쇠만 오가고
## 손잡이는 가만히 있어야 하는데, 붙은 채로 움직이면 정조준한 눈앞에서 손잡이가 튀어나온다.
## 두 부품은 앞뒤로 떨어져 있어(배출구 안의 노리쇠, 리시버 뒤끝의 손잡이) 삼각형의 자리로 가른다.

## 총 원점에서 이보다 뒤(+Z)에 있는 삼각형은 손잡이다.
const BEHIND := 0.05

static var _made := {}


## action에는 노리쇠만 남기고, 손잡이를 담은 새 노드를 형제로 붙여 돌려준다. 손잡이가 없으면 null.
static func take_handle(action: MeshInstance3D) -> Node3D:
	var whole := action.mesh
	if not _made.has(whole):
		_made[whole] = [_pick(whole, false), _pick(whole, true)]
	var parts: Array = _made[whole]
	if parts[0] == null or parts[1] == null:
		return null
	var handle := action.duplicate() as MeshInstance3D
	handle.name = "handle"
	var materials: Array[Material] = []
	for surface in whole.get_surface_count():
		materials.append(action.get_surface_override_material(surface))
	action.mesh = parts[0]
	handle.mesh = parts[1]
	for surface in mini(materials.size(), action.mesh.get_surface_count()):
		action.set_surface_override_material(surface, materials[surface])
	for surface in mini(materials.size(), handle.mesh.get_surface_count()):
		handle.set_surface_override_material(surface, materials[surface])
	action.get_parent().add_child(handle)
	return handle


## 뒤쪽(behind) 또는 앞쪽 삼각형만 담은 메시. 하나도 없으면 null.
static func _pick(whole: Mesh, behind: bool) -> ArrayMesh:
	var made := ArrayMesh.new()
	for surface in whole.get_surface_count():
		var arrays := whole.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for corner in range(0, indices.size(), 3):
			var middle := points[indices[corner]].z + points[indices[corner + 1]].z \
				+ points[indices[corner + 2]].z
			if (middle / 3.0 > BEHIND) == behind:
				kept.append_array(indices.slice(corner, corner + 3))
		if kept.is_empty():
			return null
		arrays[Mesh.ARRAY_INDEX] = kept
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		made.surface_set_material(surface, whole.surface_get_material(surface))
	return made
