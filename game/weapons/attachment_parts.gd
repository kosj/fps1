extends RefCounted
## 1인칭 총 모델에 부착물(game/weapons/attachments.gd)을 붙인다.
## 조준경 몸통·소음기·보정기는 Blender로 만든 models/attachments.glb의 메시를 쓰고
## (tools/asset_pipeline/guns/attachments.py), 조준경의 유리와 조준점은 여기서 만든다.
## 확장 탄창은 총 모델마다 들어 있는 mag_ext 메시(더 긴 탄창)로 바꿔 낀다.
## 기계식 조준기(sight_rear, sight_front)는 경첩에 원점이 있는 따로 된 부품이다. 조준경을 달면 앞뒤로 눕혀
## 창을 가리지 않게 한다.
## 총 모델 좌표: -Z가 총구 쪽, +Y가 위, 원점은 총열 축(tools/asset_pipeline/build_weapons.py).
## 조준경의 창 가운데는 무기 데이터의 sight_height 높이, x = 0에 둔다. 정조준하면 화면 한가운데에 온다.
## 조준점은 진짜 조준경처럼 멀리 있는 빛이다(reticle.gdshader): 총이 흔들려도 늘 탄이 가는 곳을
## 가리키고, 유리 밖에서는 보이지 않는다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const HeldDepth := preload("res://game/weapons/held_depth.gd")
const AssetPack := preload("res://game/core/asset_pack.gd")
const PARTS := "res://game/weapons/models/attachments.glb"
## 무기 번호별 조준경 자리: [레일 윗면 높이, 조준경 가운데의 z]. 가늠자 바로 앞(눈 쪽)에 둬서
## 정조준했을 때 창이 넉넉히 보이게 한다. 저격총은 붙박이 조준경이다.
## 레일 높이를 바꾸면 guns/attachments.py의 RAIL_TOP도 바꿔 다시 구워야 한다.
const MOUNTS := {
	0: [0.0525, 0.0], 1: [0.0545, 0.0], 2: [0.044, 0.0], 6: [0.0525, 0.0], 7: [0.0645, 0.02],
}
## 무기 번호별 총구 장치 반지름(m). attachments.glb의 소음기·보정기 굵기를 이만큼 맞춘다.
const BORE := {0: 0.0135, 1: 0.0125, 2: 0.0145, 3: 0.0125, 6: 0.0132, 7: 0.0135}
## attachments.glb의 소음기·보정기 기준 반지름(guns/attachments.py와 같은 값).
const SUPPRESSOR_RADIUS := 0.0175
const COMPENSATOR_RADIUS := 0.0145
const SUPPRESSOR_LENGTH := 0.15
## 소음기가 총구 뒤로 겹치는 길이(소염기를 덮는다).
const SUPPRESSOR_OVERLAP := 0.02
const COMPENSATOR_LENGTH := 0.05
const COMPENSATOR_OVERLAP := 0.01
## 조준경 레일 고정대의 턱이 레일 윗면 아래로 내려오는 길이(시험이 메시 밑면을 이것으로 잰다).
const CLAMP_DEPTH := 0.0065
## 조준점의 반지름과 홀로그래픽 고리의 반지름(도, 시선 기준).
const DOT_DEG := 0.14
const RING_DEG := 1.25
## 조준경을 달았을 때 기계식 조준기를 눕히는 각도(라디안). 가늠자는 앞으로, 가늠쇠는 눈 쪽으로 눕는다.
const FOLDED := {"sight_rear": -PI * 0.5, "sight_front": PI * 0.5}
## 남이 든 총의 잔 부품(기계식 조준기, 리볼버의 팔과 탄)은 이 거리(m) 밖에서 그리지 않는다.
## 몇 픽셀도 안 되는데 그리기 횟수만 늘린다.
const SMALL_PARTS := ["sight_rear", "sight_front", "crane", "rounds", "hammer"]
const SMALL_SEEN := 9.0
const LENS := preload("res://game/weapons/reticle.gdshader")

static var _materials := {}
static var _meshes := {}


## 부착물 모델을 붙이고 새 총구 위치(총 모델 좌표)를 돌려준다. own은 내가 든 총인지: 조준점은 눈을 댄
## 사람에게만 보인다.
static func attach(model: Node3D, data: Resource, muzzle_at: Vector3, own := true) -> Vector3:
	var id := Armory.id_of(data)
	var optic := int(data.get("optic"))
	var fitted := optic != Attachments.NO_OPTIC and MOUNTS.has(id)
	_iron_sights(model, fitted)
	if fitted:
		_optic(model, optic, id, float(data.get("sight_height")), own)
	var bore := float(BORE.get(id, 0.0125))
	match int(data.get("muzzle")):
		Attachments.SUPPRESSOR:
			muzzle_at = _muzzle_device(model, "suppressor", muzzle_at,
				(bore + 0.005) / SUPPRESSOR_RADIUS, SUPPRESSOR_LENGTH - SUPPRESSOR_OVERLAP)
		Attachments.COMPENSATOR:
			muzzle_at = _muzzle_device(model, "compensator", muzzle_at,
				(bore + 0.0015) / COMPENSATOR_RADIUS, COMPENSATOR_LENGTH - COMPENSATOR_OVERLAP)
	_magazine(model, bool(data.get("extended_mag")))
	_small_parts(model, own)
	return muzzle_at


## 조준경 몸통의 부품 이름: red_dot_<받침 높이> 또는 holo_<받침 높이>. 받침 높이는 조준점
## (center)에서 레일 윗면까지 0.1 mm 단위다(guns/attachments.py가 같은 이름으로 굽는다).
static func optic_part(optic: int, id: int, center: float) -> String:
	var kind := "holo" if optic == Attachments.HOLO else "red_dot"
	return "%s_%d" % [kind, roundi((center - float(MOUNTS[id][0])) * 10000.0)]


## attachments.glb의 부품 메시(조준경 몸통 optic_part, suppressor, compensator).
static func part_mesh(part: String) -> Mesh:
	if _meshes.is_empty():
		var scene := AssetPack.scene(PARTS).instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[str(node.name)] = (node as MeshInstance3D).mesh
		scene.free()
	return _meshes.get(part) as Mesh


## 기계식 조준기를 세우거나(조준경이 없을 때) 눕힌다. 경기관총의 가늠자는 덮개를 따라 들린다.
static func _iron_sights(model: Node3D, folded: bool) -> void:
	var cover := model.find_child("cover", true, false)
	for part: String in FOLDED:
		var sight := model.find_child(part, true, false) as MeshInstance3D
		if sight == null:
			continue
		sight.rotation.x = float(FOLDED[part]) if folded else 0.0
		if cover != null and part == "sight_rear" and sight.get_parent() != cover:
			sight.get_parent().remove_child(sight)
			sight.owner = null
			cover.add_child(sight)


## 레드 닷(둥근 관, 점 하나) 또는 홀로그래픽(넓은 네모 창, 고리와 점). center는 창 가운데의 높이.
## 덮개가 열리는 총(경기관총)은 덮개에 붙어 함께 들린다.
static func _optic(model: Node3D, optic: int, id: int, center: float, own: bool) -> void:
	var holo := optic == Attachments.HOLO
	var half := Vector2(0.017, 0.0125) if holo else Vector2(0.0125, 0.0125)
	var length := 0.034 if holo else 0.022
	var root := Node3D.new()
	root.name = "optic"
	root.position = Vector3(0.0, center, float(MOUNTS[id][1]))
	var cover := model.find_child("cover", true, false)
	(cover if cover != null else model).add_child(root)
	var body := part_mesh(optic_part(optic, id, center))
	if body != null:
		_mesh(root, body, Vector3.ZERO)
	# 앞쪽 유리. 레드 닷 유리는 관에 맞춘 둥근 판이다.
	var glass_z := -length * 0.5 + 0.003
	var glass: MeshInstance3D
	if holo:
		var quad := QuadMesh.new()
		quad.size = half * 2.0
		glass = _mesh(root, quad, Vector3(0.0, 0.0, glass_z))
	else:
		var disc := CylinderMesh.new()
		disc.top_radius = half.x + 0.0002
		disc.bottom_radius = half.x + 0.0002
		disc.height = 0.0003
		disc.radial_segments = 32
		disc.rings = 1
		glass = _mesh(root, disc, Vector3(0.0, 0.0, glass_z))
		glass.rotation.x = PI * 0.5
	var kind := "glass"
	if own:
		kind = "holo" if holo else "dot"
	glass.material_override = _material(kind)


## 소음기·보정기: 기준점(총구)을 총구에 맞추고 총마다 굵기(thickness 배)만 맞춘다.
## 새 총구는 reach만큼 앞이다.
static func _muzzle_device(
	model: Node3D, part: String, muzzle_at: Vector3, thickness: float, reach: float
) -> Vector3:
	var mesh := part_mesh(part)
	if mesh != null:
		var placed := _mesh(model, mesh, muzzle_at)
		placed.name = part
		placed.scale = Vector3(thickness, thickness, 1.0)
	return muzzle_at + Vector3(0.0, 0.0, -reach)


## 확장 탄창: 총 모델의 mag_ext(더 긴 탄창)를 mag 메시 대신 끼운다(재장전 때 mag와 함께 움직인다).
## 탄창이 따로 없는 총(산탄총의 관형 탄창 연장)은 mag_ext를 그대로 둔다. 안 달면 mag_ext를 없앤다.
static func _magazine(model: Node3D, extended: bool) -> void:
	var longer := model.find_child("mag_ext", true, false) as MeshInstance3D
	if longer == null:
		return
	var mag := model.find_child("mag", true, false) as MeshInstance3D
	if extended and mag == null:
		return
	if extended:
		mag.mesh = longer.mesh
	longer.get_parent().remove_child(longer)
	longer.free()


## 재장전 때만 보이는 리볼버의 장전기를 감추고, 남이 든 총이면 멀리서 잔 부품을 그리지 않게 한다.
static func _small_parts(model: Node3D, own: bool) -> void:
	var loader := model.find_child("loader", true, false) as Node3D
	if loader != null:
		loader.visible = false
	if own:
		return
	for part: String in SMALL_PARTS:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		if mesh != null:
			mesh.visibility_range_end = SMALL_SEEN


static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


## 유리 재질: glass(푸른 유리만), dot(점 하나), holo(고리와 점). material_override로 씌워서
## 총 재질을 바꾸는 gun_look.prepare가 건드리지 않는다.
static func _material(kind: String) -> Material:
	if _materials.has(kind):
		return _materials[kind]
	var made := ShaderMaterial.new()
	made.shader = LENS
	made.set_shader_parameter("dot_deg", 0.0 if kind == "glass" else DOT_DEG)
	made.set_shader_parameter("ring_deg", RING_DEG if kind == "holo" else 0.0)
	if kind != "glass":
		HeldDepth.apply(made)
	_materials[kind] = made
	return made
