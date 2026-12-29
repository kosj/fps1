extends RefCounted
## 쓰러지는 병사와 놓친 총: 맞은 쪽 반대로 쓰러지고, 끝에는 땅에 누워 있고, 벽을 뚫지 않고, 비탈과 턱에 맞춰
## 눕고, 총은 바닥에서 멎는다.

const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const DeathClips := preload("res://game/player/death_clips.gd")
const FallenBody := preload("res://game/player/fallen_body.gd")
const DroppedGun := preload("res://game/player/dropped_gun.gd")
const TICK := 1.0 / 60.0
const TRAVEL := 1.0


## 평평한 땅과, 있으면 z = wall에 선 벽 하나. slope는 -Z로 갈수록 오르는 기울기다.
func _world(slope := 0.0, wall := INF) -> Callable:
	return func(from: Vector3, to: Vector3) -> Dictionary:
		if wall != INF and (from.z - wall) * (to.z - wall) < 0.0:
			var share := (wall - from.z) / (to.z - from.z)
			return {"position": from.lerp(to, share), "normal": Vector3(0.0, 0.0, signf(from.z - wall))}
		var above := from.y + from.z * slope
		var below := to.y + to.z * slope
		if above < 0.0 or below > 0.0:
			return {}
		return {"position": from.lerp(to, above / maxf(above - below, 0.0001)),
			"normal": Vector3(0.0, 1.0, slope).normalized()}


## 아바타 기준: 정면은 -Z. 앞에서 맞으면 뒤(+Z)로 밀린다.
func test_bodies_fall_away_from_the_shot() -> String:
	for push: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT,
			Vector3(0.7, 0.0, 0.7), Vector3(-0.7, 0.0, -0.7)]:
		for low: bool in [false, true]:
			for headshot: bool in [false, true]:
				var clip := DeathClips.choose(push, headshot, low, Vector3.ZERO)
				var turn := DeathClips.turn_to(clip, push, FallenBody.TURN_LIMIT)
				var way := (DeathClips.WAYS[clip] as Vector3).rotated(Vector3.UP, turn)
				if rad_to_deg(way.angle_to(push)) > 40.0:
					return "pushed to %s (low %s) the body falls to %s with %s" % [push, low, way, clip]
	if DeathClips.choose(Vector3.BACK, true, false, Vector3.ZERO) == DeathClips.choose(
			Vector3.BACK, false, false, Vector3.ZERO):
		return "a headshot should have its own fall"
	var sprinting := DeathClips.choose(Vector3.BACK, false, false, Vector3(0.0, 0.0, -7.0))
	return "" if sprinting == "run" else "a sprinting soldier stops dead and falls with %s" % sprinting


## 모델에 든 동작마다: 표에 적힌 쪽으로 나아가고, 끝에는 몸이 땅에 누워 있다.
func test_fall_clips_go_where_the_table_says_and_lie_down() -> String:
	var avatar := RemoteAvatar.new()
	avatar.build()
	var player: AnimationPlayer = avatar._animation
	var skeleton: Skeleton3D = avatar._skeleton
	var problem := ""
	for clip: String in DeathClips.WAYS:
		var name := DeathClips.LIBRARY + clip
		if not player.has_animation(name):
			problem = "%s is missing" % name
			break
		var travel := avatar._travel_of(name)
		if travel.length() < 0.3 or rad_to_deg(travel.angle_to(DeathClips.WAYS[clip])) > 8.0:
			problem = "%s goes to %s" % [name, travel.normalized()]
		var motion := player.get_animation(name)
		for track in motion.get_track_count():
			var bone := skeleton.find_bone(str(motion.track_get_path(track)).get_slice(":", 1))
			var last := motion.track_get_key_count(track) - 1
			var value: Variant = motion.track_get_key_value(track, last)
			if value is Vector3:
				skeleton.set_bone_pose_position(bone, value)
			else:
				skeleton.set_bone_pose_rotation(bone, value)
		for part: String in ["Head", "Hips", "LeftFoot", "RightFoot", "Spine2"]:
			var at := avatar._hold.pose_of(skeleton, skeleton.find_bone(part)).origin
			if at.y > 0.24 or at.y < 0.015:
				problem = "%s: %s ends %.2f above the ground" % [name, part, at.y]
	avatar.free()
	return problem


## 등 뒤에 벽이 있으면 다른 쪽으로 쓰러지거나 덜 밀린다: 골반도 머리도 벽을 넘지 않는다.
func test_bodies_stay_on_this_side_of_a_wall() -> String:
	for gap: float in [0.45, 0.8, 1.3, 2.4]:
		var body := FallenBody.new()
		body.start(Transform3D.IDENTITY, [Vector3.BACK, false], false, Vector3.ZERO, TRAVEL,
			_world(0.0, gap))
		var way := (DeathClips.WAYS[body.clip] as Vector3).rotated(Vector3.UP, body.turn)
		var moved: Array = []
		for tick in 90:
			moved = body.advance(tick * TICK, TICK)
		var hips: Vector3 = way * TRAVEL * body.stretch + (moved[1] as Vector3)
		var head: Vector3 = hips + way * 0.8
		if maxf(hips.z, head.z) > gap - 0.05:
			return "with a wall %.2f m behind the head ends at %.2f m" % [gap, head.z]
	var free := FallenBody.new()
	free.start(Transform3D.IDENTITY, [Vector3.BACK, false], false, Vector3.ZERO, TRAVEL, _world())
	return "" if free.stretch == 1.0 else "an open field shortens the fall"


## 비탈에서는 몸이 비탈을 따라 기울고, 턱 너머로 쓰러지면 아래 땅까지 내려간다.
func test_bodies_follow_the_ground() -> String:
	var body := FallenBody.new()
	body.start(Transform3D.IDENTITY, [Vector3.BACK, false], false, Vector3.ZERO, TRAVEL, _world(0.4))
	var moved: Array = []
	for tick in 90:
		moved = body.advance(tick * TICK, TICK)
	var up: Vector3 = (moved[2] as Basis) * Vector3.UP
	if rad_to_deg(up.angle_to(Vector3(0.0, 1.0, 0.4))) > 4.0:
		return "on a slope the body lies along %s" % up
	var ledge := func(from: Vector3, to: Vector3) -> Dictionary:
		var floor_at := -1.5 if from.z > 0.5 else 0.0
		if from.y < floor_at or to.y > floor_at:
			return {}
		return {"position": Vector3(from.x, floor_at, from.z), "normal": Vector3.UP}
	var falling := FallenBody.new()
	falling.start(Transform3D.IDENTITY, [Vector3.BACK, false], false, Vector3.ZERO, TRAVEL, ledge)
	for tick in 150:
		moved = falling.advance(tick * TICK, TICK)
	if (moved[1] as Vector3).y > -1.0:
		return "a body over a ledge hangs at %.2f m" % (moved[1] as Vector3).y
	return ""


## 총은 어떤 자세로 놓쳐도 1.5초 안에 바닥에 닿아 옆으로 눕고, 벽을 뚫지 않는다.
func test_a_dropped_gun_comes_to_rest_on_its_side() -> String:
	for slope: float in [0.0, 0.35]:
		var world := _world(slope, -1.2)
		for turn: Vector3 in [Vector3.ZERO, Vector3(0.8, 0.4, 0.0), Vector3(-1.2, 2.0, 0.5)]:
			var gun := DroppedGun.new()
			gun.start(Transform3D(Basis.from_euler(turn), Vector3(0.0, 1.3, 0.0)),
				Vector3(0.6, 0.8, -3.0), -0.5, 0.35)
			var through := false
			for tick in 150:
				gun.step(TICK, world)
				through = through or gun.at.origin.z < -1.22
			var normal := Vector3(0.0, 1.0, slope).normalized()
			var height := gun.at.origin.y + gun.at.origin.z * slope
			if through:
				return "the gun went through the wall"
			if not gun.is_done() or height < -0.02 or height > 0.12:
				return "the gun rests %.2f m above the ground" % height
			if absf(gun.at.basis.x.dot(normal)) < 0.96:
				return "the gun stands on its edge"
			if gun.hits < 1:
				return "the gun never hit the ground"
	return ""
