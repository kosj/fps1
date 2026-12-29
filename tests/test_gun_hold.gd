extends RefCounted
## 총 모델과 손 자리가 게임과 맞는지: 정조준하면 탄이 가는 곳이 비어 있는지, 가늠쇠 끝이 그 바로 아래에 있는지,
## 권총의 손잡이가 두 손 안에 들어오는지. 모델이나 무기 데이터 한쪽만 고치면 여기서 걸린다.

const Armory := preload("res://game/weapons/armory.gd")
const AttachmentParts := preload("res://game/weapons/attachment_parts.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const ViewModel := preload("res://game/weapons/view_model.gd")
## 눈으로 겨누는 총(저격총은 조준경 화면이 따로 있다).
const AIMED := [0, 1, 2, 4, 6, 7, 8]
const HANDGUNS := [4, 8]
## 조준점 위와 양옆으로 비어 있어야 하는 폭(도).
const CLEAR_DEG := 0.18
## 가늠쇠 끝이 조준점에서 이만큼(도) 안에 있어야 한다.
const TIP_DEG := 0.45


func test_nothing_stands_between_the_eye_and_the_target() -> String:
	for id: int in AIMED:
		var faces := _faces(id)
		for way: Vector2 in [Vector2(0.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(0.0, 2.5)]:
			var ray := Vector3(tan(deg_to_rad(way.x * CLEAR_DEG)), tan(deg_to_rad(way.y * CLEAR_DEG)), -1.0)
			if _hits(faces, ray):
				return "%s covers the target %s x %.2f deg from the aim point" % [
					Armory.WEAPONS[id].display_name, way, CLEAR_DEG]
	return ""


func test_the_front_sight_ends_at_the_aim_point() -> String:
	for id: int in AIMED:
		var ray := Vector3(0.0, -tan(deg_to_rad(TIP_DEG)), -1.0)
		if not _hits(_faces(id), ray):
			return "%s has no front sight just below the aim point" % Armory.WEAPONS[id].display_name
	return ""


## 정조준한 눈에서 보아 손잡이 아래가 두 손 밑으로 삐져나오지 않는다.
func test_handgun_grips_stay_in_the_hands() -> String:
	var fault := ""
	for id: int in HANDGUNS:
		var data: Resource = Armory.WEAPONS[id]
		var view := ViewModel.new()
		view.set_weapon(data)
		var foot := 0.0
		var model := view.get("_model") as Node3D
		for mesh: MeshInstance3D in _shown(model):
			foot = minf(foot, (mesh.transform * mesh.mesh.get_aabb()).position.y)
		var hands := 0.0
		var parts: RefCounted = view.get("_parts")
		# 쏘지도 장전하지도 않을 때의 두 손.
		parts.update(ReloadTrack.new(), 0.0, 0.0, Transform3D.IDENTITY, 1.0, 0.0, 0.0)
		for arm: String in ["arm_right", "arm_left"]:
			var hand := parts.get(arm) as MeshInstance3D
			for point: Vector3 in hand.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				# 손목보다 앞(손)만 본다. 팔뚝은 어차피 더 낮다.
				if point.z < -0.03:
					hands = minf(hands, (hand.transform * point).y)
		view.free()
		if foot < hands - 0.012:
			fault = "%s: the grip ends %.0f mm below the hands" % [
				data.display_name, (hands - foot) * 1000.0]
	return fault


## 정조준한 화면에서 본 총의 삼각형(눈이 원점, 앞이 -Z). 단위는 cm다: 엔진은 몇 mm짜리 삼각형을 넓이가 없는
## 것으로 보고 지나친다.
static func _faces(id: int) -> PackedVector3Array:
	var data: Resource = Armory.WEAPONS[id]
	var model := data.model.instantiate() as Node3D
	AttachmentParts.attach(model, data, Vector3.ZERO)
	var aimed := Transform3D(
		Basis(Vector3.RIGHT, deg_to_rad(data.aim_tilt)), ViewModel.aimed_position(data))
	var faces := PackedVector3Array()
	for mesh: MeshInstance3D in _shown(model):
		var place := mesh.transform
		var above := mesh.get_parent() as Node3D
		while above != model and above != null:
			place = above.transform * place
			above = above.get_parent() as Node3D
		faces.append_array(
			Transform3D(Basis.from_scale(Vector3.ONE * 100.0)) * aimed * place * mesh.mesh.get_faces())
	model.free()
	return faces


static func _shown(model: Node3D) -> Array:
	return model.find_children("*", "MeshInstance3D", true, false).filter(
		func(mesh: MeshInstance3D) -> bool: return mesh.visible and mesh.name != "mag_ext")


static func _hits(faces: PackedVector3Array, ray: Vector3) -> bool:
	for index in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(
				Vector3.ZERO, ray, faces[index], faces[index + 1], faces[index + 2]) != null:
			return true
	return false
