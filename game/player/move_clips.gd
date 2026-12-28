extends RefCounted
## 원본에 없는 다리 동작을 자세표에서 만든다: 뛰어오르기(jump), 떨어지기(fall), 미끄러지기(slide).
## 표의 모양과 좌표는 death_clips.gd와 같다: 키는 [시각, 골반 높이, 앞뒤 기울기, 옆 기울기, {뼈: 가리키는 쪽},
## 등뼈만 더 돌리는 각도]. 뼈가 가리키는 쪽은 몸통이 기울기 전의 것이고 다리도 몸통과 함께 기운다.
## 총을 든 어깨처럼 왼 어깨가 앞으로 오게 윗몸을 오른쪽으로 조금 돌린다.
## 팔은 적지 않는다: 어느 동작에서든 gun_hold.gd가 두 손을 총에 붙인다.

const DeathClips := preload("res://game/player/death_clips.gd")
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
		var clip := DeathClips.make_clip(skeleton, track_root, POSES[kind], LENGTH)
		clip.loop_mode = Animation.LOOP_LINEAR
		library.add_animation(kind, clip)
	return library


## 낮은 자세(low)와 수평 속도로 미끄러지는 중인지 정한다. was는 방금까지 미끄러지고 있었는지.
static func is_sliding(low: bool, speed: float, was: bool) -> bool:
	return low and speed > (SLIDE_KEEP if was else SLIDE_SPEED)


## 공중에서 쓸 동작의 이름: 오르는 동안과 내려오는 동안이 다르다.
static func air_clip(rising: float) -> String:
	return LIBRARY + ("/jump" if rising > -0.5 else "/fall")
