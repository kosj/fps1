extends RefCounted
## 1인칭 총의 몸짓: 꺼내면 정한 시간 안에 겨눌 수 있고, 어느 동작이든 끝나면 제자리이고, 근접 공격은 맞는 순간에 가장
## 멀리 나가고, 손은 탄창과 함께 움직이고, 다 쏜 총은 탄창을 떨어뜨린다.

const MotionCurve := preload("res://game/weapons/motion_curve.gd")
const CarryStyles := preload("res://game/weapons/carry_styles.gd")
const ReloadPoses := preload("res://game/weapons/reload_poses.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const GunPose := preload("res://game/weapons/gun_pose.gd")
const GunParts := preload("res://game/weapons/gun_parts.gd")
const RecoilRig := preload("res://game/weapons/recoil_rig.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Player := preload("res://game/player/player.gd")
const TICK := 1.0 / 60.0


func _pose_for(data: WeaponData) -> GunPose:
	var pose := GunPose.new()
	pose.set_style(data.carry, data.sprint_out)
	return pose


func _step(pose: GunPose, data: WeaponData) -> Transform3D:
	return pose.update(TICK, ReloadTrack.new(), data.reload_style, 0.0, 0.0, 0.0)


## 쏠 수 있게 된 때(swap_time)에 총은 이미 겨눈 자리 가까이에 있고, 왼손은 총을 잡았다.
func test_a_drawn_gun_is_up_when_it_may_fire() -> String:
	for data: WeaponData in Armory.WEAPONS:
		var pose := _pose_for(data)
		pose.play_draw(data.swap_time, false)
		var first := _step(pose, data)
		if first.origin.y > -0.15:
			return "%s is in view at once (%.2f m)" % [data.display_name, first.origin.y]
		var held := first
		for frame in int(data.swap_time / TICK):
			held = _step(pose, data)
		if held.origin.length() > 0.025 or held.basis.get_euler().length() > deg_to_rad(7.0):
			return "%s may fire %.0f mm and %.1f degrees off" % [data.display_name,
				held.origin.length() * 1000.0, rad_to_deg(held.basis.get_euler().length())]
		if pose.grab < 0.98:
			return "%s fires one-handed" % data.display_name
	return ""


## 달리다 멈추면 쏠 수 있는 때(sprint_out)에 총이 겨눈 자리로 돌아와 있다.
func test_a_running_gun_comes_back_in_time() -> String:
	for data: WeaponData in Armory.WEAPONS:
		if data.blade:
			continue
		var pose := _pose_for(data)
		pose.sprint_target = 1.0
		for frame in 40:
			_step(pose, data)
		var away := _step(pose, data)
		if away.basis.get_euler().length() < deg_to_rad(12.0):
			return "%s runs as if it were aiming" % data.display_name
		pose.sprint_target = 0.0
		for frame in ceili(data.sprint_out / TICK) + 1:
			_step(pose, data)
		if pose.sprint > 0.0:
			return "%s is still %.2f away" % [data.display_name, pose.sprint]
	return ""


func test_the_strike_lands_when_the_blow_does() -> String:
	if absf(CarryStyles.STRIKE * CarryStyles.MELEE_TIME - Player.MELEE_WINDUP) > 0.001:
		return "the strike and the blow are apart"
	for name: String in CarryStyles.STYLES:
		var rows: Array = CarryStyles.STYLES[name]["melee"]
		var strike := MotionCurve.move(rows, CarryStyles.STRIKE)
		if strike.z > -0.12 or MotionCurve.move(rows, 0.09).z < 0.0:
			return "%s: no wind-up or no reach (%.2f m)" % [name, strike.z]
		for step in 21:
			if MotionCurve.move(rows, step * 0.05).z < strike.z - 0.03:
				return "%s reaches further at %.2f than at the strike" % [name, step * 0.05]
	return ""


## 모든 표는 제자리에서 시작해(꺼내기는 화면 아래에서) 제자리로 끝나고, 한 프레임에 튀지 않는다.
func test_every_motion_ends_at_rest_without_jumps() -> String:
	var tables := {}
	for name: String in CarryStyles.STYLES:
		tables[name + " rack"] = [CarryStyles.STYLES[name]["rack"], CarryStyles.RACK_TIME]
		tables[name + " melee"] = [CarryStyles.STYLES[name]["melee"], CarryStyles.MELEE_TIME]
	for style: String in ReloadPoses.POSES:
		if style != "shells":
			tables[style + " reload"] = [ReloadPoses.POSES[style]["gun"], 1.4]
			tables[style + " racking"] = [ReloadPoses.rack_of(style), 0.3]
	tables["slap racking"] = [ReloadPoses.rack_of("slap"), 0.3]
	for name: String in tables:
		var rows: Array = tables[name][0]
		var frames := int(float(tables[name][1]) / TICK)
		if MotionCurve.move(rows, 0.0) != Vector3.ZERO or MotionCurve.move(rows, 1.0) != Vector3.ZERO \
				or MotionCurve.turn(rows, 1.0) != Vector3.ZERO:
			return "%s does not start and end at rest" % name
		var last := Vector3.ZERO
		for frame in frames + 1:
			var at := MotionCurve.move(rows, float(frame) / frames)
			if at.distance_to(last) > 0.13:
				return "%s jumps %.0f mm in one frame" % [name, at.distance_to(last) * 1000.0]
			last = at
	return ""


## 다 쏜 소총은 탄창을 떨어뜨리고 새것을 끼운다. 탄이 남았으면 손으로 빼 가져간다. 꽂히는 때는 탄이 차는 때다.
func test_an_empty_gun_drops_its_magazine() -> String:
	for id: int in [0, 1, 4, 6]:
		var data: WeaponData = Armory.WEAPONS[id]
		for empty: bool in [true, false]:
			var model := data.model.instantiate() as Node3D
			var parts := GunParts.new()
			parts.bind(model, data)
			parts.begin_reload(empty)
			var track := ReloadTrack.new()
			var total := data.reload_time * (data.empty_reload_scale if empty else 1.0)
			var drops := 0
			var seated := INF
			for frame in int(total / TICK):
				track.sample(data.reload_style, frame * TICK, data.reload_time, total, empty)
				parts.update(track, 1.0, 0.0, Transform3D.IDENTITY, 1.0, 0.0, TICK)
				drops += int(parts.mag_let_go)
				if track.now >= ReloadTrack.seated(data.reload_style) and seated == INF:
					seated = parts.mag.position.length()
			model.free()
			var expected := int(empty or data.reload_style == "pistol")
			if drops != expected:
				return "%s (empty: %s) dropped %d magazines" % [data.display_name, empty, drops]
			if seated > 0.001:
				return "%s: the magazine is %.0f mm out when the ammo counts" % [
					data.display_name, seated * 1000.0]
	return ""


## 다 쏜 총의 노리쇠는 새 탄창을 끼울 때까지 뒤에 걸려 있다.
func test_the_bolt_stays_back_on_an_empty_gun() -> String:
	var track := ReloadTrack.new()
	for id: int in [0, 1, 4, 6]:
		var data: WeaponData = Armory.WEAPONS[id]
		var total := data.reload_time * data.empty_reload_scale
		track.sample(data.reload_style, data.reload_time * 0.5, data.reload_time, total, true)
		if track.pull < 0.99:
			return "%s closes on an empty chamber" % data.display_name
		track.sample(data.reload_style, total - 0.05, data.reload_time, total, true)
		if track.pull > 0.01:
			return "%s is still open at the end" % data.display_name
		var rig := RecoilRig.new()
		rig.set_profile(data.kick_profile)
		if not rig.stays_open():
			return "%s should hold open" % data.display_name
	return ""


## 땅에 내려서면 총이 내려앉았다가 돌아온다. 높이서 떨어질수록 크다.
func test_a_landing_dips_the_gun() -> String:
	var data: WeaponData = Armory.WEAPONS[0]
	var dips := []
	for fall: float in [3.0, 8.0]:
		var pose := _pose_for(data)
		pose.on_floor = false
		for frame in 20:
			pose.update(TICK, ReloadTrack.new(), "mag", 0.0, 0.0, fall)
		pose.on_floor = true
		var lowest := 0.0
		for frame in 60:
			lowest = minf(lowest, pose.update(TICK, ReloadTrack.new(), "mag", 0.0, 0.0, 0.0).origin.y)
		dips.append(-lowest)
	if dips[0] < 0.004 or dips[1] < dips[0] * 1.5 or dips[1] > 0.08:
		return "the gun dips %.0f and %.0f mm" % [dips[0] * 1000.0, dips[1] * 1000.0]
	return ""


## 태어나 처음 꺼낸 총은 노리쇠를 당기고, 쏘거나 겨누면 곧 손을 거둔다.
func test_the_first_draw_racks_unless_interrupted() -> String:
	var data: WeaponData = Armory.WEAPONS[0]
	for cut: bool in [false, true]:
		var pose := _pose_for(data)
		pose.play_draw(data.swap_time, true)
		var racked := 0
		var last := 0
		for frame in 90:
			if cut and frame == 36:
				pose.interrupt()
			_step(pose, data)
			if pose.check_time() >= 0.0:
				racked += 1
				last = frame
		if cut and last > 42 or not cut and absf(racked * TICK - CarryStyles.RACK_TIME) > 0.05:
			return "interrupted: %s, racked for %d frames until frame %d" % [cut, racked, last]
	return ""
