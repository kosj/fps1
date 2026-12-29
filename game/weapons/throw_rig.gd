extends Node3D
## 1인칭 수류탄 던지기 동작. 수류탄을 쥔 오른팔이 화면 오른쪽 아래에서 올라와 귀 옆까지 젖혔다가,
## 위로 크게 휘둘러 손을 놓고(그 순간이 실제로 수류탄이 나가는 틱과 같다) 왼쪽 아래로 빠진다.
## 그동안 총은 아래로 내려 비켜 둔다(gun_dip을 view_model이 읽는다).
## 팔 모델은 1인칭 팔(arms.glb)에서 "hand_throw"가 있으면 그것을, 없으면 "arm_r"을 쓴다
## (원점이 손목, -Z가 손끝, +Y가 손등).

const AssetPack := preload("res://game/core/asset_pack.gd")
const ARMS := "res://game/weapons/models/arms.glb"
const GunLook := preload("res://game/weapons/gun_look.gd")
const HeldDepth := preload("res://game/weapons/held_depth.gd")
## 키 프레임: [시각(초), 손목 위치, 팔꿈치 위치, 손목 회전(도)]. 위치는 카메라 기준
## (+X 오른쪽, +Y 위, -Z 앞). 시각은 손을 놓는 순간이 KEY_RELEASE초가 되게 적었고,
## play에 준 놓는 시각에 맞춰 늘이거나 줄인다.
const KEYS := [
	[0.0, Vector3(0.26, -0.44, -0.32), Vector3(0.34, -0.72, 0.05), 80.0],
	[0.1, Vector3(0.21, -0.17, -0.3), Vector3(0.33, -0.46, 0.02), 80.0],
	[0.22, Vector3(0.23, 0.04, -0.18), Vector3(0.35, -0.16, 0.1), 65.0],
	[0.3, Vector3(0.08, 0.1, -0.52), Vector3(0.22, -0.06, -0.2), 100.0],
	[0.42, Vector3(-0.08, -0.14, -0.48), Vector3(0.12, -0.3, -0.15), 115.0],
	[0.56, Vector3(-0.07, -0.5, -0.3), Vector3(0.12, -0.72, 0.0), 115.0],
]
const KEY_RELEASE := 0.3
## 젖힌 자세의 시각. 버튼을 누르고 있으면(held) 여기서 멈춰 기다린다(grenade_throw.gd의 WIND와 같다).
const KEY_HOLD := 0.22
## 들고 있는 동안의 자세: 앞을 가리지 않게 손을 화면 오른쪽 아래로 내린다. [손목, 팔꿈치, 회전(도)].
const COOK_POSE := [Vector3(0.23, -0.14, -0.34), Vector3(0.36, -0.42, 0.0), 78.0]
## 그 자세로 내려가는 시간과, 놓는 순간 다시 휘두르러 올라오는 시간(초).
const COOK_IN := 0.2
const COOK_OUT := 0.06
## 총이 내려갔다 올라오는 시간(초): 내리기, 다시 올리기 시작, 다 올라옴.
const DIP_IN := 0.12
const DIP_HOLD := 0.42
const TOTAL := 0.7
## 손 안의 수류탄 자리(팔 모델 기준, 손바닥 안쪽).
const HELD_AT := Vector3(0.0, -0.042, -0.1)

## 젖힌 채 들고 있는지. 놓으면 이어서 던진다.
var held := false

var _time := TOTAL
var _scale := 1.0
var _arm: Node3D
## 손에 쥔 것: 종류 → 모델.
var _in_hand := {}
var _hold_time := 0.0
var _cook_blend := 0.0


## kind(game/match/field_kit.gd의 이름)를 던지는 동작을 처음부터. release는 누른 뒤 손을 놓을 때까지(초).
func play(kind: String, release: float) -> void:
	if _arm == null:
		_build_arm()
	_scale = release / KEY_RELEASE
	_time = 0.0
	_hold_time = 0.0
	_cook_blend = 0.0
	held = false
	for key: String in _in_hand:
		(_in_hand[key] as Node3D).visible = key == kind
	_pose()


func playing() -> bool:
	return _time < TOTAL


## 총을 얼마나 내렸는지(0~1).
func gun_dip() -> float:
	if _time >= TOTAL:
		return 0.0
	if _time < DIP_IN:
		return smoothstep(0.0, DIP_IN, _time)
	if _time < DIP_HOLD:
		return 1.0
	return 1.0 - smoothstep(DIP_HOLD, TOTAL, _time)


func _process(delta: float) -> void:
	if _time >= TOTAL:
		return
	if held and _time + delta >= KEY_HOLD * _scale:
		_time = KEY_HOLD * _scale
		_hold_time += delta
		_cook_blend = minf(_cook_blend + delta / COOK_IN, 1.0)
	else:
		_cook_blend = maxf(_cook_blend - delta / COOK_OUT, 0.0)
		_time += delta
	_pose()


func _pose() -> void:
	if _arm == null:
		return
	var last: Array = KEYS[KEYS.size() - 1]
	var shown := _time < float(last[0]) * _scale
	_arm.visible = shown
	if not shown:
		return
	var key_time := _time / _scale
	var index := 0
	while index < KEYS.size() - 2 and key_time >= float(KEYS[index + 1][0]):
		index += 1
	var a: Array = KEYS[index]
	var b: Array = KEYS[index + 1]
	var before: Array = KEYS[maxi(index - 1, 0)]
	var after: Array = KEYS[mini(index + 2, KEYS.size() - 1)]
	var weight := clampf(inverse_lerp(float(a[0]), float(b[0]), key_time), 0.0, 1.0)
	var hand := (a[1] as Vector3).cubic_interpolate(b[1], before[1], after[1], weight)
	var elbow := (a[2] as Vector3).cubic_interpolate(b[2], before[2], after[2], weight)
	var roll := lerpf(float(a[3]), float(b[3]), weight)
	var cook := smoothstep(0.0, 1.0, _cook_blend)
	hand = hand.lerp(COOK_POSE[0], cook)
	elbow = elbow.lerp(COOK_POSE[1], cook)
	roll = lerpf(roll, float(COOK_POSE[2]), cook)
	if held:
		# 들고 있는 동안 손이 조금씩 숨 쉬듯 흔들린다.
		hand += Vector3(0.0, sin(_hold_time * 5.0) * 0.004, 0.0)
	_aim(hand, elbow, roll)
	# 손을 놓은 뒤에는 손에 수류탄이 없다.
	if key_time >= KEY_RELEASE:
		for item: Node3D in _in_hand.values():
			item.visible = false


## 팔 모델을 팔꿈치에서 손목으로 뻗게 놓는다(view_model의 팔 배치와 같은 방법).
func _aim(hand: Vector3, elbow: Vector3, roll_deg: float) -> void:
	var forward := (hand - elbow).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var up := side.cross(forward)
	var basis := Basis(side, up, -forward).rotated(forward, deg_to_rad(roll_deg))
	_arm.transform = Transform3D(basis, hand)


func _build_arm() -> void:
	var arms := AssetPack.scene(ARMS).instantiate() as Node3D
	var found := arms.find_child("hand_throw", true, false) as Node3D
	if found == null:
		found = arms.find_child("arm_r", true, false) as Node3D
	found.get_parent().remove_child(found)
	arms.free()
	_arm = found
	add_child(_arm)
	var meshes := _arm.find_children("*", "MeshInstance3D", true, false)
	if _arm is MeshInstance3D:
		meshes.append(_arm)
	GunLook.dress_arms(_arm)
	for found_mesh in meshes:
		(found_mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_in_hand["frag"] = _frag()
	_in_hand["sticky"] = _sticky()
	_in_hand["flash"] = _can(Color(0.66, 0.68, 0.7), 0.6)
	_in_hand["smoke"] = _can(Color(0.3, 0.36, 0.28), 0.2)
	for item: Node3D in _in_hand.values():
		item.position = HELD_AT
		_arm.add_child(item)


## 손에 쥔 세열 수류탄: 짙은 녹색 달걀 몸통, 위에 신관과 안전 손잡이(스푼).
static func _frag() -> Node3D:
	var root := Node3D.new()
	var body := SphereMesh.new()
	body.radius = 0.031
	body.height = 0.074
	root.add_child(_part(body, Color(0.17, 0.21, 0.13), 0.0, Vector3.ZERO))
	var fuse := CylinderMesh.new()
	fuse.top_radius = 0.011
	fuse.bottom_radius = 0.013
	fuse.height = 0.022
	root.add_child(_part(fuse, Color(0.42, 0.43, 0.42), 0.7, Vector3(0.0, 0.043, 0.0)))
	var spoon := BoxMesh.new()
	spoon.size = Vector3(0.014, 0.062, 0.006)
	var lever := _part(spoon, Color(0.4, 0.41, 0.4), 0.7, Vector3(0.0, 0.024, 0.03))
	lever.rotation.x = -0.25
	root.add_child(lever)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.009
	ring.outer_radius = 0.012
	var pull := _part(ring, Color(0.5, 0.5, 0.48), 0.8, Vector3(0.018, 0.05, 0.0))
	pull.rotation.z = PI * 0.5
	root.add_child(pull)
	# 손 안에서 위(신관)가 엄지 쪽(앞)으로 오게 눕힌다.
	root.rotation.x = -PI * 0.5
	return root


## 손에 쥔 점착 폭탄: 검은 공에 붉은 띠와 짧은 손잡이.
static func _sticky() -> Node3D:
	var root := Node3D.new()
	var body := SphereMesh.new()
	body.radius = 0.034
	body.height = 0.068
	root.add_child(_part(body, Color(0.13, 0.12, 0.12), 0.0, Vector3.ZERO))
	var band := CylinderMesh.new()
	band.top_radius = 0.0352
	band.bottom_radius = 0.0352
	band.height = 0.016
	root.add_child(_part(band, Color(0.5, 0.13, 0.08), 0.0, Vector3.ZERO))
	var fuse := CylinderMesh.new()
	fuse.top_radius = 0.011
	fuse.bottom_radius = 0.013
	fuse.height = 0.024
	root.add_child(_part(fuse, Color(0.42, 0.43, 0.42), 0.7, Vector3(0.0, 0.042, 0.0)))
	root.rotation.x = -PI * 0.5
	return root


## 손에 쥔 원통: 밝은 회색은 섬광탄, 짙은 녹색은 연막탄.
static func _can(color: Color, metallic: float) -> Node3D:
	var root := Node3D.new()
	var can := CylinderMesh.new()
	can.top_radius = 0.022
	can.bottom_radius = 0.022
	can.height = 0.088
	root.add_child(_part(can, color, metallic, Vector3.ZERO))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.012
	cap.bottom_radius = 0.014
	cap.height = 0.018
	root.add_child(_part(cap, Color(0.3, 0.31, 0.32), 0.7, Vector3(0.0, 0.052, 0.0)))
	root.rotation.x = -PI * 0.5
	return root


static func _part(
	mesh: PrimitiveMesh, color: Color, metallic: float, at: Vector3
) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = 0.55
	HeldDepth.apply(material)
	mesh.material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part
