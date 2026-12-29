extends RefCounted
## 원본에 없는 다리 동작을 자세표에서 만든다: 뛰어오르기(jump), 떨어지기(fall), 미끄러지기(slide).
## 자세는 뼈마다 "몸통 기준으로 어느 쪽을 가리키는지"로 적는다(+X 왼쪽, +Y 위, +Z 앞). 그래서 뼈의 안쪽 축을
## 몰라도 된다. 키는 [시각(초), 골반 높이(모델 키 1 기준), 앞뒤 기울기(도, 앞이 +), 옆 기울기, {뼈: 가리키는 쪽},
## 등뼈만 더 돌리는 각도]다. 적지 않은 뼈는 바로 앞 키의 방향을 이어 쓰고, 다리도 몸통과 함께 기운다.
## 총을 든 어깨처럼 왼 어깨가 앞으로 오게 윗몸을 오른쪽으로 조금 돌린다.
## 팔은 적지 않는다: 어느 동작에서든 gun_hold.gd가 두 손을 총에 붙인다.

const LIBRARY := "move"
const LENGTH := 0.8
const POSES := {
	"jump": [
		[0.0, 0.565, 9.0, 0.0, {
			"Spine": Vector3(0.0, 1.0, 0.03), "Spine1": Vector3(0.0, 1.0, 0.06),
			"Spine2": Vector3(0.0, 1.0, 0.1), "Neck": Vector3(0.0, 1.0, 0.1),
			"Head": Vector3(0.0, 1.0, -0.1),
			"LeftUpLeg": Vector3(0.16, -0.62, 0.77), "LeftLeg": Vector3(0.06, -0.86, -0.5),
			"LeftFoot": Vector3(0.05, -0.75, 0.66),
			"RightUpLeg": Vector3(-0.12, -0.98, 0.12), "RightLeg": Vector3(-0.05, -0.62, -0.78),
			"RightFoot": Vector3(-0.05, -0.95, 0.1)}, Vector3(4.0, -24.0, 0.0)],
		[0.4, 0.565, 11.0, 0.0, {
			"LeftUpLeg": Vector3(0.18, -0.55, 0.82), "LeftLeg": Vector3(0.06, -0.82, -0.57),
			"RightLeg": Vector3(-0.05, -0.7, -0.7)}, Vector3(5.0, -24.0, 0.0)],
		[0.8, 0.565, 9.0, 0.0, {
			"LeftUpLeg": Vector3(0.16, -0.62, 0.77), "LeftLeg": Vector3(0.06, -0.86, -0.5),
			"RightLeg": Vector3(-0.05, -0.62, -0.78)}, Vector3(4.0, -24.0, 0.0)],
	],
	"fall": [
		[0.0, 0.55, 5.0, 0.0, {
			"Spine": Vector3(0.0, 1.0, 0.03), "Spine1": Vector3(0.0, 1.0, 0.08),
			"Spine2": Vector3(0.0, 1.0, 0.14), "Neck": Vector3(0.0, 1.0, 0.2),
			"Head": Vector3(0.0, 1.0, 0.05),
			"LeftUpLeg": Vector3(0.2, -0.86, 0.47), "LeftLeg": Vector3(0.1, -0.98, -0.16),
			"LeftFoot": Vector3(0.05, -0.6, 0.8),
			"RightUpLeg": Vector3(-0.2, -0.97, 0.12), "RightLeg": Vector3(-0.1, -0.86, -0.5),
			"RightFoot": Vector3(-0.05, -0.8, 0.6)}, Vector3(5.0, -24.0, 0.0)],
		[0.4, 0.55, 7.0, 0.0, {
			"LeftUpLeg": Vector3(0.22, -0.82, 0.53), "LeftLeg": Vector3(0.1, -0.96, -0.24),
			"RightUpLeg": Vector3(-0.22, -0.96, 0.18)}, Vector3(5.0, -24.0, 0.0)],
		[0.8, 0.55, 5.0, 0.0, {
			"LeftUpLeg": Vector3(0.2, -0.86, 0.47), "LeftLeg": Vector3(0.1, -0.98, -0.16),
			"RightUpLeg": Vector3(-0.2, -0.97, 0.12)}, Vector3(5.0, -24.0, 0.0)],
	],
	"slide": [
		[0.0, 0.118, -24.0, -6.0, {
			"Spine": Vector3(0.0, 1.0, 0.04), "Spine1": Vector3(0.0, 1.0, 0.10),
			"Spine2": Vector3(0.0, 1.0, 0.17), "Neck": Vector3(0.0, 1.0, 0.35),
			"Head": Vector3(0.0, 1.0, 0.2),
			"LeftUpLeg": Vector3(0.12, -0.44, 0.89), "LeftLeg": Vector3(0.05, -0.54, 0.84),
			"LeftFoot": Vector3(0.05, 0.38, 0.92),
			"RightUpLeg": Vector3(-0.30, 0.20, 0.93), "RightLeg": Vector3(-0.06, -0.97, 0.22),
			"RightFoot": Vector3(-0.10, -0.78, 0.62)}, Vector3(-4.0, -26.0, 0.0)],
		[0.4, 0.113, -25.5, -7.0, {
			"LeftLeg": Vector3(0.05, -0.52, 0.86),
			"RightUpLeg": Vector3(-0.31, 0.17, 0.93)}, Vector3(-5.0, -27.0, 0.0)],
		[0.8, 0.118, -24.0, -6.0, {
			"LeftLeg": Vector3(0.05, -0.54, 0.84),
			"RightUpLeg": Vector3(-0.30, 0.20, 0.93)}, Vector3(-4.0, -26.0, 0.0)],
	],
}
## 이 속도(m/s)보다 빠르게 낮은 자세로 움직이면 미끄러지는 중이다(앉아 걷기는 2.8 m/s다). 소리와 같은 값.
const SLIDE_SPEED := 5.5
## 미끄러지던 사람은 이보다 느려질 때까지 계속 미끄러진다(경계에서 자세가 떨지 않는다).
const SLIDE_KEEP := 3.4
## 위아래로 이보다 빠르면(m/s) 발밑을 살펴 공중인지 본다. 비탈과 계단에서는 발밑에 땅이 있다.
const LIFT_SPEED := 1.2


static func build(skeleton: Skeleton3D, track_root: String) -> AnimationLibrary:
	if skeleton.find_bone("Hips") < 0 or skeleton.find_bone("Spine") < 0:
		return null
	var library := AnimationLibrary.new()
	for kind: String in POSES:
		var clip := make_clip(skeleton, track_root, POSES[kind], LENGTH)
		clip.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(kind, clip)
	return library


## 낮은 자세(low)와 수평 속도로 미끄러지는 중인지 정한다. was는 방금까지 미끄러지고 있었는지.
static func is_sliding(low: bool, speed: float, was: bool) -> bool:
	return low and speed > (SLIDE_KEEP if was else SLIDE_SPEED)


## 공중에서 쓸 동작의 이름: 오르는 동안과 내려오는 동안이 다르다.
static func air_clip(rising: float) -> String:
	return LIBRARY + ("/jump" if rising > -0.5 else "/fall")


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
