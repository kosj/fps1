extends RefCounted
## 쓰러지는 동작을 자세표에서 만든다: 앞에서 맞으면 뒤로 넘어지고(back), 뒤에서 맞으면 무릎을 꿇고 앞으로
## 엎어지고(front), 머리를 맞으면 고개가 꺾이며 힘없이 주저앉는다(head).
## 자세는 뼈마다 "몸통 기준으로 어느 쪽을 가리키는지"로 적는다(+X 왼쪽, +Y 위, +Z 앞). 그래서 뼈의
## 안쪽 축을 몰라도 되고, 같은 이름의 뼈를 가진 다른 병사 모델에도 그대로 쓸 수 있다.
## 시작 자세는 적지 않는다: 재생할 때 지금 동작에서 짧게 이어진다(remote_avatar.gd).

const KINDS := ["back", "front", "head"]
const LENGTH := 0.95
## 키 하나: [시각(초), 골반 높이(모델 키 1 기준), 몸통 기울기(도, 앞이 +), 옆 기울기(도),
## {뼈: 가리키는 방향}]. 적지 않은 뼈는 바로 앞 키의 방향을 이어 쓴다.
const POSES := {
	"back": [
		[0.0, 0.5, -6.0, 0.0, {
			"Spine": Vector3(0.0, 1.0, 0.05), "Spine1": Vector3(0.0, 1.0, 0.1),
			"Spine2": Vector3(0.0, 1.0, 0.15), "Neck": Vector3(0.0, 1.0, -0.2),
			"Head": Vector3(0.0, 1.0, -0.35),
			"LeftArm": Vector3(0.6, -0.5, 0.6), "LeftForeArm": Vector3(0.1, 0.3, 0.9),
			"RightArm": Vector3(-0.6, -0.5, 0.6), "RightForeArm": Vector3(-0.1, 0.3, 0.9),
			"LeftUpLeg": Vector3(0.15, -1.0, 0.25), "LeftLeg": Vector3(0.1, -1.0, -0.25),
			"RightUpLeg": Vector3(-0.15, -1.0, 0.1), "RightLeg": Vector3(-0.1, -1.0, -0.2)}],
		[0.24, 0.36, -34.0, 4.0, {
			"Neck": Vector3(0.0, 1.0, 0.25), "Head": Vector3(0.0, 1.0, 0.45),
			"LeftArm": Vector3(0.85, 0.1, 0.5), "LeftForeArm": Vector3(0.6, 0.5, 0.6),
			"RightArm": Vector3(-0.85, 0.0, 0.5), "RightForeArm": Vector3(-0.5, 0.5, 0.7),
			"LeftUpLeg": Vector3(0.2, -0.75, 0.75), "LeftLeg": Vector3(0.1, -1.0, -0.1),
			"RightUpLeg": Vector3(-0.2, -0.8, 0.55), "RightLeg": Vector3(-0.1, -0.9, -0.35)}],
		[0.5, 0.14, -74.0, 6.0, {
			"LeftArm": Vector3(0.95, 0.3, 0.15), "LeftForeArm": Vector3(0.7, 0.7, 0.2),
			"RightArm": Vector3(-0.95, 0.1, 0.2), "RightForeArm": Vector3(-0.8, 0.4, 0.4),
			"LeftUpLeg": Vector3(0.25, -0.7, 0.7), "LeftLeg": Vector3(0.1, -0.8, -0.55),
			"RightUpLeg": Vector3(-0.2, -0.95, 0.3), "RightLeg": Vector3(-0.1, -1.0, 0.0)}],
		[0.66, 0.075, -88.0, 5.0, {
			"Neck": Vector3(0.1, 1.0, 0.1), "Head": Vector3(0.25, 1.0, 0.0),
			"LeftArm": Vector3(0.95, 0.2, -0.12), "LeftForeArm": Vector3(0.75, 0.65, -0.1),
			"RightArm": Vector3(-0.95, -0.25, -0.12), "RightForeArm": Vector3(-0.9, 0.35, 0.0),
			"LeftUpLeg": Vector3(0.35, -0.85, 0.35), "LeftLeg": Vector3(0.15, -0.9, -0.4),
			"RightUpLeg": Vector3(-0.22, -1.0, 0.03), "RightLeg": Vector3(-0.15, -1.0, -0.04)}],
		[0.78, 0.088, -84.0, 4.0, {}],
		[0.95, 0.075, -89.0, 4.0, {"LeftUpLeg": Vector3(0.45, -0.88, 0.18)}],
	],
	"front": [
		[0.0, 0.5, 8.0, 0.0, {
			"Spine": Vector3(0.0, 1.0, -0.1), "Spine1": Vector3(0.0, 1.0, -0.15),
			"Spine2": Vector3(0.0, 1.0, -0.2), "Neck": Vector3(0.0, 1.0, -0.3),
			"Head": Vector3(0.0, 1.0, -0.5),
			"LeftArm": Vector3(0.7, -0.4, -0.3), "LeftForeArm": Vector3(0.4, -0.2, 0.8),
			"RightArm": Vector3(-0.7, -0.4, -0.3), "RightForeArm": Vector3(-0.4, -0.2, 0.8),
			"LeftUpLeg": Vector3(0.12, -1.0, 0.25), "LeftLeg": Vector3(0.05, -0.9, -0.5),
			"RightUpLeg": Vector3(-0.12, -1.0, 0.1), "RightLeg": Vector3(-0.05, -0.9, -0.4)}],
		[0.28, 0.31, 18.0, 3.0, {
			"Neck": Vector3(0.0, 1.0, 0.3), "Head": Vector3(0.0, 1.0, 0.5),
			"LeftArm": Vector3(0.7, -0.6, 0.3), "LeftForeArm": Vector3(0.3, -0.4, 0.8),
			"RightArm": Vector3(-0.7, -0.7, 0.2), "RightForeArm": Vector3(-0.3, -0.5, 0.7),
			"LeftUpLeg": Vector3(0.15, -1.0, 0.3), "LeftLeg": Vector3(0.05, -0.15, -1.0),
			"RightUpLeg": Vector3(-0.15, -1.0, 0.15), "RightLeg": Vector3(-0.05, -0.15, -1.0)}],
		[0.52, 0.2, 58.0, 5.0, {
			"Spine": Vector3(0.0, 1.0, 0.05), "Spine1": Vector3(0.0, 1.0, 0.05),
			"Spine2": Vector3(0.0, 1.0, 0.05),
			"LeftArm": Vector3(0.7, 0.5, 0.3), "LeftForeArm": Vector3(0.2, 0.9, 0.3),
			"RightArm": Vector3(-0.75, -0.3, 0.5), "RightForeArm": Vector3(-0.3, 0.2, 0.8),
			"LeftUpLeg": Vector3(0.18, -1.0, 0.0), "LeftLeg": Vector3(0.1, -0.6, -0.8),
			"RightUpLeg": Vector3(-0.18, -1.0, -0.05), "RightLeg": Vector3(-0.1, -0.6, -0.8)}],
		[0.7, 0.085, 88.0, 5.0, {
			"Neck": Vector3(0.15, 1.0, -0.1), "Head": Vector3(0.35, 1.0, -0.15),
			"LeftArm": Vector3(0.75, 0.75, 0.0), "LeftForeArm": Vector3(-0.1, 1.0, 0.08),
			"RightArm": Vector3(-0.9, -0.4, 0.0), "RightForeArm": Vector3(-0.35, -0.95, 0.05),
			"LeftUpLeg": Vector3(0.22, -1.0, 0.03), "LeftLeg": Vector3(0.12, -1.0, -0.12),
			"RightUpLeg": Vector3(-0.35, -0.95, 0.08), "RightLeg": Vector3(0.1, -1.0, -0.1)}],
		[0.8, 0.098, 85.0, 4.0, {}],
		[0.95, 0.085, 89.0, 4.0, {"LeftLeg": Vector3(0.12, -1.0, -0.03)}],
	],
	"head": [
		[0.0, 0.52, -4.0, 0.0, {
			"Spine": Vector3(0.0, 1.0, -0.05), "Spine1": Vector3(0.0, 1.0, -0.15),
			"Spine2": Vector3(0.0, 1.0, -0.25), "Neck": Vector3(0.1, 0.8, -0.6),
			"Head": Vector3(0.15, 0.6, -0.8),
			"LeftArm": Vector3(0.6, -0.8, 0.2), "LeftForeArm": Vector3(0.2, -0.6, 0.7),
			"RightArm": Vector3(-0.6, -0.8, 0.2), "RightForeArm": Vector3(-0.2, -0.6, 0.7),
			"LeftUpLeg": Vector3(0.12, -1.0, 0.15), "LeftLeg": Vector3(0.05, -1.0, -0.2),
			"RightUpLeg": Vector3(-0.12, -1.0, 0.1), "RightLeg": Vector3(-0.05, -1.0, -0.2)}],
		[0.2, 0.36, -10.0, -8.0, {
			"Neck": Vector3(0.0, 1.0, -0.2), "Head": Vector3(0.1, 1.0, -0.2),
			"LeftArm": Vector3(0.4, -1.0, 0.0), "LeftForeArm": Vector3(0.1, -1.0, 0.2),
			"RightArm": Vector3(-0.4, -1.0, 0.0), "RightForeArm": Vector3(-0.1, -1.0, 0.2),
			"LeftUpLeg": Vector3(0.25, -0.6, 0.8), "LeftLeg": Vector3(0.1, -0.9, -0.45),
			"RightUpLeg": Vector3(-0.2, -0.7, 0.7), "RightLeg": Vector3(-0.1, -0.7, -0.7)}],
		[0.4, 0.15, -30.0, -30.0, {
			"Neck": Vector3(-0.2, 1.0, 0.4), "Head": Vector3(-0.3, 0.8, 0.6),
			"LeftUpLeg": Vector3(0.4, -0.3, 0.9), "LeftLeg": Vector3(0.1, -0.5, -0.8),
			"RightUpLeg": Vector3(-0.35, -0.4, 0.8), "RightLeg": Vector3(-0.1, -0.3, -0.9)}],
		[0.62, 0.085, -78.0, -38.0, {
			"Neck": Vector3(-0.1, 1.0, 0.1), "Head": Vector3(-0.35, 1.0, 0.1),
			"LeftArm": Vector3(0.7, -0.45, 0.45), "LeftForeArm": Vector3(-0.35, -0.6, 0.6),
			"RightArm": Vector3(-0.8, 0.45, 0.1), "RightForeArm": Vector3(-0.4, 0.9, 0.1),
			"LeftUpLeg": Vector3(0.2, -0.75, 0.65), "LeftLeg": Vector3(0.0, -0.7, -0.7),
			"RightUpLeg": Vector3(-0.3, -0.85, 0.4), "RightLeg": Vector3(-0.05, -0.75, -0.65)}],
		[0.74, 0.095, -75.0, -36.0, {}],
		[0.95, 0.083, -80.0, -38.0, {
			"LeftUpLeg": Vector3(0.1, -0.85, 0.5),
			"LeftArm": Vector3(0.65, -0.7, 0.15), "LeftForeArm": Vector3(-0.75, -0.55, 0.05)}],
	],
}


## 이 뼈대로 쓰러지는 동작 셋을 만든다. track_root는 애니메이션 트랙이 뼈대를 찾는 경로("Armature/Skeleton3D").
## 필요한 뼈가 없으면 null.
static func build(skeleton: Skeleton3D, track_root: String) -> AnimationLibrary:
	if skeleton.find_bone("Hips") < 0 or skeleton.find_bone("Spine") < 0:
		return null
	var library := AnimationLibrary.new()
	for kind: String in KINDS:
		library.add_animation(kind, make_clip(skeleton, track_root, POSES[kind], LENGTH))
	return library


## 자세표 하나로 동작을 만든다. 키의 여섯째 칸이 있으면 윗몸만 더 돌리는 각도다(도: 앞뒤, 좌우, 옆).
static func make_clip(
	skeleton: Skeleton3D, track_root: String, keys: Array, length: float
) -> Animation:
	var clip := Animation.new()
	clip.length = length
	var hips := skeleton.find_bone("Hips")
	var mover := skeleton.get_bone_parent(hips)
	if mover < 0:
		mover = hips
	var hips_rest := skeleton.get_bone_global_rest(hips).origin
	var move := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(move, "%s:%s" % [track_root, skeleton.get_bone_name(mover)])
	var tracks := {}
	for bone in skeleton.get_bone_count():
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, "%s:%s" % [track_root, skeleton.get_bone_name(bone)])
		tracks[bone] = track
	var aims := {}
	for key: Array in keys:
		aims.merge(key[4], true)
		var at := float(key[0])
		var place := skeleton.get_bone_rest(mover).origin
		place.y += float(key[1]) - hips_rest.y
		clip.position_track_insert_key(move, at, place)
		var torso: Vector3 = key[5] if key.size() > 5 else Vector3.ZERO
		var turned := _pose(skeleton, aims, float(key[2]), float(key[3]), torso)
		for bone: int in turned:
			clip.rotation_track_insert_key(tracks[bone], at, turned[bone])
	return clip


## 뼈마다 부모 기준 회전. lean은 앞뒤, tilt는 옆으로 몸통 전체가 기운 각도(도). torso는 등뼈에만 더하는 회전.
static func _pose(
	skeleton: Skeleton3D, aims: Dictionary, lean: float, tilt: float, torso := Vector3.ZERO
) -> Dictionary:
	var hips := skeleton.find_bone("Hips")
	var body := Basis(Vector3.RIGHT, deg_to_rad(lean)) * Basis(Vector3.BACK, deg_to_rad(tilt))
	var chest := body * Basis.from_euler(torso * (PI / 180.0))
	var globals := {}
	var turned := {}
	for bone in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(bone)
		var above: Basis = globals.get(parent, Basis.IDENTITY)
		var rest := skeleton.get_bone_global_rest(bone).basis.orthonormalized()
		var name := skeleton.get_bone_name(bone)
		var made: Basis
		if bone == hips:
			made = body * rest
		elif aims.has(name):
			var want: Vector3 = (aims[name] as Vector3).normalized()
			var frame := chest if name.begins_with("Spine") else body
			made = frame * Basis(Quaternion(rest.y.normalized(), want)) * rest
		else:
			made = above * skeleton.get_bone_rest(bone).basis.orthonormalized()
		globals[bone] = made
		turned[bone] = (above.inverse() * made).get_rotation_quaternion()
	return turned
