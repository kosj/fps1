extends RefCounted
## 다른 병사의 걸음: 가는 쪽과 빠르기에 맞는 동작을 고르고, 발이 땅에서 미끄러지지 않게 재생 속도와 보폭을 맞추고,
## 디딘 발은 그 자리에 머물고, 서서 돌면 발을 들어 옮긴다.

const Gait := preload("res://game/player/gait.gd")
const Legs := preload("res://game/player/legs.gd")
const MoveMath := preload("res://game/movement/move_math.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const TICK := 1.0 / 60.0


## 어느 쪽으로 어떤 빠르기로 가도 발이 땅을 미는 빠르기가 몸의 빠르기와 10% 안에서 같다.
func test_the_feet_push_as_fast_as_the_body_moves() -> String:
	for low: bool in [false, true]:
		for speed: float in [1.2, 2.8, MoveMath.WALK_SPEED, MoveMath.SPRINT_SPEED]:
			if low and speed > MoveMath.CROUCH_SPEED:
				continue
			for step in 16:
				var gait := Gait.new()
				var way := Vector2(0.0, -1.0).rotated(step * TAU / 16.0)
				# 옆과 뒤로는 달리지 못한다.
				if speed > MoveMath.WALK_SPEED and way.y > -0.7:
					continue
				gait.choose(way * speed, low, false)
				var pushed: float = Gait.SPEEDS[gait.clip] * gait.rate * gait.stride
				if absf(pushed / speed - 1.0) > 0.1:
					return "%s at %.1f m/s to %s pushes %.1f m/s" % [gait.clip, speed, way, pushed]
	return ""


## 골반은 가는 쪽으로 돌되 60도를 넘지 않고, 돌린 골반과 동작의 방향을 더하면 가는 쪽이 된다.
func test_the_hips_turn_towards_the_way() -> String:
	var straight := {"f": Vector2(0.0, -1.0), "b": Vector2(0.0, 1.0), "l": Vector2(-1.0, 0.0),
		"r": Vector2(1.0, 0.0)}
	for step in 24:
		var gait := Gait.new()
		var way := Vector2(0.0, -1.0).rotated(step * TAU / 24.0)
		gait.choose(way * 4.0, false, false)
		if absf(gait.warp) > deg_to_rad(68.0):
			return "the hips turn %.0f degrees" % rad_to_deg(gait.warp)
		# 위에서 보아 왼쪽으로 도는 각도는 (오른쪽, 뒤) 평면에서는 음의 회전이다.
		var made: Vector2 = (straight[gait.clip[-1]] as Vector2).rotated(-gait.warp)
		if made.distance_to(way) > 0.01:
			return "%s turned by %.2f goes to %s, not %s" % [gait.clip, gait.warp, made, way]
	return ""


func test_aiming_soldiers_walk_and_sprinters_sprint() -> String:
	var gait := Gait.new()
	gait.choose(Vector2(0.0, -2.8), false, true)
	if gait.clip != "walk_f":
		return "an aiming soldier at 2.8 m/s plays %s" % gait.clip
	gait.choose(Vector2(0.0, -MoveMath.SPRINT_SPEED), false, false)
	if gait.clip != "sprint":
		return "a sprinting soldier plays %s" % gait.clip
	if gait.choose(Vector2(0.1, 0.1), false, false) or gait.clip != "idle":
		return "a standing soldier plays %s" % gait.clip
	return ""


## 표의 동작이 모두 모델에 있다.
func test_every_step_is_in_the_model() -> String:
	var avatar := RemoteAvatar.new()
	avatar.build()
	var missing := Gait.SPEEDS.keys().filter(func(clip: String) -> bool:
		return not avatar._animation.has_animation(clip))
	avatar.free()
	return "" if missing.is_empty() else "missing clips: %s" % [missing]


func _foot() -> Legs.Foot:
	var skeleton := Skeleton3D.new()
	var foot := Legs.Foot.new(skeleton, "Left")
	skeleton.free()
	return foot


## 디딘 동안 동작의 발이 몸의 빠르기와 조금 달라도 월드의 발은 움직이지 않는다.
func test_a_planted_foot_does_not_slide() -> String:
	var foot := _foot()
	var first := Vector3.ZERO
	for tick in 12:
		var body := 5.0 * tick * TICK
		# 동작의 발은 10% 느리게 뒤로 민다.
		var want := Vector3(0.0, 0.14, -body + 4.5 * tick * TICK)
		var at := foot.place(want, true, true, true, TICK)
		if tick == 0:
			first = at
		elif at.distance_to(first) > 0.005:
			return "the planted foot slid %.3f m" % at.distance_to(first)
	return ""


## 서서 몸이 돌아 발이 어긋나면, 그 발을 들어 새 자리에 놓는다. 다른 발이 떠 있으면 기다린다.
func test_a_turning_soldier_steps_instead_of_skating() -> String:
	var foot := _foot()
	foot.place(Vector3.ZERO, false, true, true, TICK)
	var want := Vector3(0.2, 0.0, 0.1)
	if foot.place(want, false, true, false, TICK).length() > 0.01:
		return "the foot moved while the other one was in the air"
	var highest := 0.0
	var at := Vector3.ZERO
	for tick in 24:
		at = foot.place(want, false, true, true, TICK)
		highest = maxf(highest, at.y)
	if highest < 0.03:
		return "the foot was dragged along the ground"
	return "" if at.distance_to(want) < 0.01 else "the foot ended %.2f m off" % at.distance_to(want)
