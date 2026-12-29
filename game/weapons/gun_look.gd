extends RefCounted
## 총 모델을 쓸 수 있게 다듬는다. 내 손의 총(view_model)과 다른 병사가 든 총(remote_avatar)이 함께 쓴다.
## 부착물(조준경, 총구 장치)과 탄창을 고르고, 총 재질(game/world/shaders/gun.gdshaderinc)로 바꾼다.
## 이것을 거치지 않으면 은색 총에 보통 탄창과 확장 탄창이 겹쳐 보인다.

const Settings := preload("res://game/core/settings.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const AttachmentParts := preload("res://game/weapons/attachment_parts.gd")
const Armory := preload("res://game/weapons/armory.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const Career := preload("res://game/match/career.gd")
const Charm := preload("res://game/weapons/charm.gd")
## 위장 무늬의 차례(camo.gdshaderinc의 번호).
const PATTERNS := ["", "solid", "splinter", "stripes", "digital", "waves", "hex"]
## 총구 자리(muzzle)가 없는 모델일 때 쓰는 총구 위치.
const MUZZLE_POSITION := Vector3(0.0, 0.0, -0.72)
## 쇠 부분에 곱하는 색(sRGB). 재질마다의 밝기는 텍스처(tools/asset_pipeline/gun_paint.py)가 정한다.
const METAL := Color(0.47, 0.47, 0.475)
## 총마다 플라스틱 부분에 곱하는 색. 멀리서도 무슨 총인지 알 수 있게 다르게 둔다(무기 번호별).
const POLYMERS := {
	0: Color(0.66, 0.67, 0.68), # 소총: 늑대털 회색
	1: Color(0.78, 0.70, 0.58), # 기관단총: 바랜 모래색
	2: Color(0.72, 0.63, 0.53), # 산탄총: 짙은 갈회색
	3: Color(0.76, 0.76, 0.74), # 저격총: 텍스처의 국방색 그대로
	4: Color(0.62, 0.63, 0.66), # 권총: 검정
	6: Color(0.76, 0.74, 0.71), # 지정사수소총: 텍스처의 황갈색 그대로
	7: Color(0.74, 0.74, 0.70), # 경기관총: 텍스처의 국방색 그대로
	8: Color(0.80, 0.74, 0.69), # 리볼버: 텍스처의 호두나무 손잡이 그대로
}

static var _materials := {}


## 총 하나에 부착물을 달고 재질을 입힌다. 부착물까지 단 총구 위치(총 모델 좌표)를 돌려준다.
## own은 내가 든 총인지: 조준경에 조준점이 비치고, 재질이 가까이서 볼 결까지 그린다. camo는 dress와 같다.
static func prepare(
	model: Node3D, data: Resource, own: bool, camo := WeaponMastery.PLAIN
) -> Vector3:
	var muzzle := model.find_child("muzzle", true, false) as Node3D
	var muzzle_at := muzzle.position if muzzle != null else MUZZLE_POSITION
	muzzle_at = AttachmentParts.attach(model, data, muzzle_at, own)
	dress(model, data, own, camo)
	return muzzle_at


## 총의 재질만 입히고, 내 총이면 고른 장식을 단다(위장이나 장식을 바꿨을 때 다시 부른다). 내 총의 위장은
## 저장된 것, 남의 총은 서버가 알려 준 camo다.
static func dress(model: Node3D, data: Resource, own: bool, camo := WeaponMastery.PLAIN) -> void:
	var id := Armory.id_of(data)
	var polymer: Color = POLYMERS.get(id, METAL)
	if own:
		camo = camo_for(id)
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := found as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not own:
			WorldLight.cast_actor(mesh)
		if mesh.material_override != null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if source != null:
				mesh.set_surface_override_material(
					surface, _gun_material(source, polymer, own, camo)
				)
	if own:
		Charm.hang(model, id)


## 이 총에 고른 위장(무기 레벨이 모자라면 없다).
static func camo_for(id: int) -> String:
	return WeaponMastery.camo_of(id, Career.saved().weapon_level(id))


## 재질에 위장의 무늬와 색을 넣는다.
static func paint(made: ShaderMaterial, camo: String) -> void:
	var look: Array = WeaponMastery.CAMOS[camo]
	made.set_shader_parameter("camo", PATTERNS.find(look[2]))
	made.set_shader_parameter("camo_base", look[3][0])
	made.set_shader_parameter("camo_second", look[3][1])
	made.set_shader_parameter("camo_accent", look[3][2])
	made.set_shader_parameter("camo_metal", look[4])
	made.set_shader_parameter("camo_rough", look[5])


## 1인칭 팔 모델(models/arms.glb)에 장갑과 소매의 재질을 입힌다.
static func dress_arms(arms: Node3D) -> void:
	var low := Settings.low_graphics()
	var key := ["arms", low]
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = load("res://game/world/shaders/arm%s.gdshader" % ("_low" if low else ""))
		for map in ["skin", "relief", "detail"]:
			made.set_shader_parameter(map, load("res://game/weapons/models/arm_%s.jpg" % map))
		_materials[key] = made
	var parts := arms.find_children("*", "MeshInstance3D", true, false)
	if arms is MeshInstance3D:
		parts.append(arms)
	for found in parts:
		(found as MeshInstance3D).material_override = _materials[key]
		(found as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 구운 텍스처를 총 셰이더로 옮긴 재질. 같은 총이면 하나를 함께 쓴다.
static func _gun_material(
	source: BaseMaterial3D, polymer: Color, first_person: bool, camo: String
) -> ShaderMaterial:
	var low := Settings.low_graphics()
	var key := [source.get_rid(), polymer, first_person, low, camo]
	if _materials.has(key):
		return _materials[key]
	var made := ShaderMaterial.new()
	made.shader = load("res://game/world/shaders/%s%s.gdshader" % [
		"gun" if first_person else "gun_far", "_low" if low else ""
	])
	made.set_shader_parameter("albedo_map", source.albedo_texture)
	made.set_shader_parameter("normal_map", source.normal_texture)
	made.set_shader_parameter("orm_map", source.roughness_texture)
	made.set_shader_parameter("grunge", load(Surfaces.GRUNGE))
	made.set_shader_parameter("tint", METAL)
	made.set_shader_parameter("polymer", polymer)
	if camo != WeaponMastery.PLAIN:
		paint(made, camo)
	_materials[key] = made
	return made
