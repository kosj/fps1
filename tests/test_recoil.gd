extends RefCounted
## 총이 손안에서 튀는 모양과 탄피: 두 프레임 안에 튀고, 조금 지나쳤다 자리 잡고, 총마다 다르고, 정조준한 조준선은 다음
## 발을 쏘는 순간 탄이 가는 곳을 가리킨다. 탄피는 배출구 쪽으로 나가 바닥에 눕고, 겨눈 데를 지나지 않는다.

const RecoilRig := preload("res://game/weapons/recoil_rig.gd")
const CasingPool := preload("res://game/fx/casing_pool.gd")
const ViewModel := preload("res://game/weapons/view_model.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const Armory := preload("res://game/weapons/armory.gd")
const TICK := 1.0 / 60.0
const VK7 := 0
const KESTREL := 1
const M90 := 2
const LR12 := 3
const P9 := 4
const DR8 := 6
const L75 := 7
const RV6 := 8


func _guns() -> Array:
	return Armory.WEAPONS.filter(func(data: WeaponData) -> bool: return not data.blade)


func _rig(data: WeaponData) -> RecoilRig:
	var rig := RecoilRig.new()
	rig.set_profile(data.kick_profile)
	rig.seed_chance(7)
	return rig


## 정조준한 가늠쇠 끝이 화면 가운데에서 벗어난 각도(도).
func _sight_error(data: WeaponData, rig: RecoilRig) -> float:
	var ahead := data.bead_distance if data.bead_distance > 0.0 else 0.55
	var held := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(data.aim_tilt)),
		ViewModel.aimed_position(data))
	var seen := held * rig.kick * Vector3(0.0, data.sight_height, -ahead)
	return rad_to_deg(Vector2(seen.x, seen.y).length() / -seen.z)


## 화면이 느리든(30) 빠르든(144) 다음 발이 나가는 때의 조준선은 0.1도 안에 있다. 그사이에는 눈에 띄게 튄다.
func test_the_sight_tells_the_truth_when_the_next_shot_leaves() -> String:
	for data: WeaponData in _guns():
		# 발사는 물리 틱에 맞춰 나가므로 간격보다 한 틱까지 이를 수 있다.
		var gap := floorf(data.fire_interval / TICK) * TICK
		for fps: float in [30.0, 60.0, 144.0]:
			var rig := _rig(data)
			var jumped := 0.0
			for shot in 10:
				rig.fire(data.recoil_pattern[shot % data.recoil_pattern.size()].x, data.fire_interval)
				var left := gap
				while left > 0.0001:
					rig.update(minf(left, 1.0 / fps), 1.0, data.sight_height)
					left -= 1.0 / fps
					if left > gap * 0.5:
						jumped = maxf(jumped, _sight_error(data, rig))
				if _sight_error(data, rig) > 0.1:
					return "%s at %d fps: the sight is %.2f degrees off when shot %d leaves" % [
						data.display_name, fps, _sight_error(data, rig), shot + 2]
			if fps > 100.0 and jumped < 0.15:
				return "%s: the sight barely moves (%.2f degrees)" % [data.display_name, jumped]
	return ""


## 튀는 것은 두 프레임 안이고, 돌아오며 제자리를 조금만 지나치고, 1초 안에 멈춘다.
func test_every_gun_snaps_back_overshoots_and_rests() -> String:
	for data: WeaponData in _guns():
		var rig := _rig(data)
		rig.fire(0.0, data.fire_interval)
		var rise := PackedFloat32Array()
		for frame in 60:
			rig.update(TICK, 0.0, data.sight_height)
			rise.append(rig.kick.basis.get_euler().x)
		var peak := rise[0]
		var when := 0
		for frame in rise.size():
			if rise[frame] > peak:
				peak = rise[frame]
				when = frame
		if when > 1:
			return "%s takes %d frames to kick" % [data.display_name, when + 1]
		var lowest := 0.0
		for angle in rise:
			lowest = minf(lowest, angle)
		if -lowest > peak * 0.3:
			return "%s swings back by %.0f %%" % [data.display_name, -lowest / peak * 100.0]
		if absf(rise[59]) > peak * 0.03 or rig.kick.origin.length() > 0.001:
			return "%s is not at rest after a second" % data.display_name
	return ""


## 이어 쏘면 어깨가 밀려 쌓이지만 끝없이 물러나지는 않는다.
func test_a_burst_pushes_the_shoulder_back() -> String:
	var data: WeaponData = Armory.WEAPONS[L75]
	var rig := _rig(data)
	var lows := PackedFloat32Array()
	for shot in 40:
		rig.fire(0.0, data.fire_interval)
		for frame in 6:
			rig.update(TICK, 0.0, data.sight_height)
		lows.append(rig.kick.origin.z)
	if lows[7] < lows[0] * 1.5:
		return "after eight shots the gun sits %.1f mm back, after one %.1f" % [
			lows[7] * 1000.0, lows[0] * 1000.0]
	return "" if lows[39] < lows[12] * 1.3 else "the gun keeps sliding back"


func test_guns_kick_like_what_they_are() -> String:
	var rise := {}
	for id: int in [VK7, KESTREL, M90, LR12, P9, DR8, L75, RV6]:
		var data: WeaponData = Armory.WEAPONS[id]
		var rig := _rig(data)
		rig.fire(0.0, data.fire_interval)
		var peak := 0.0
		for frame in 4:
			rig.update(TICK, 0.0, data.sight_height)
			peak = maxf(peak, rad_to_deg(rig.kick.basis.get_euler().x))
		rise[id] = peak
	for pair: Array in [[RV6, P9], [P9, VK7], [M90, DR8], [LR12, DR8], [DR8, VK7], [VK7, KESTREL],
			[VK7, L75]]:
		if rise[pair[0]] < rise[pair[1]] * 1.3:
			return "%s rises %.1f degrees and %s %.1f" % [
				Armory.WEAPONS[pair[0]].display_name, rise[pair[0]],
				Armory.WEAPONS[pair[1]].display_name, rise[pair[1]]]
	return ""


## 개머리판은 어깨에 붙어 있다: 총구가 크게 튀어도 뒤끝은 밀린 만큼만 움직인다.
func test_the_stock_stays_on_the_shoulder() -> String:
	for id: int in [VK7, M90, LR12, L75]:
		var data: WeaponData = Armory.WEAPONS[id]
		var rig := _rig(data)
		rig.fire(0.3, data.fire_interval)
		rig.update(TICK, 0.0, data.sight_height)
		rig.update(TICK, 0.0, data.sight_height)
		var butt: Vector3 = data.kick_profile.pivot
		var muzzle := Vector3(0.0, 0.012, -0.75)
		var stock_up := absf((rig.kick * butt - butt).y)
		var muzzle_up := absf((rig.kick * muzzle - muzzle).y)
		if stock_up * 2.0 > muzzle_up:
			return "%s: the stock jumps %.0f mm, the muzzle %.0f" % [
				data.display_name, stock_up * 1000.0, muzzle_up * 1000.0]
	return ""


## 노리쇠는 40~70 ms에 한 번 오가고, 연사 간격 안에 닫힌다.
func test_the_bolt_cycles_with_the_shot() -> String:
	for data: WeaponData in _guns():
		var seconds: float = data.kick_profile.bolt_time
		if data.hand_cycled() or data.reload_style == "revolver":
			if seconds > 0.0:
				return "%s is worked by hand" % data.display_name
			continue
		if seconds < 0.04 or seconds > 0.07 or seconds >= data.fire_interval:
			return "%s cycles in %.0f ms" % [data.display_name, seconds * 1000.0]
		if RecoilRig.bolt_curve(RecoilRig.open_at(data.kick_profile) / seconds) < 0.99:
			return "%s throws the case before the bolt is back" % data.display_name
	return ""


## 정조준하고 쏠 때 탄피는 겨눈 데(화면 가운데)로 오지 않고, 화면을 벗어날 때까지 조준선 아래 오른쪽에 있다.
func test_aimed_casings_stay_clear_of_the_target() -> String:
	for data: WeaponData in _guns():
		if data.casing.is_empty() or data.hand_cycled():
			continue
		var held := ViewModel.aimed_position(data)
		for chance: Vector3 in [Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(1, -1, 0), Vector3.ZERO]:
			var at := held + data.eject_point
			var speed := ViewModel.case_speed(data.eject_way, 1.0, chance)
			var frames := 0
			while at.z < -0.02 and rad_to_deg(atan2(at.x, -at.z)) < data.ads_fov * 0.8:
				if at.x <= 0.0 or rad_to_deg(atan2(at.y, -at.z)) > -0.3:
					return "%s: a casing passes at %s" % [data.display_name, at]
				speed.y -= 9.8 * TICK
				at += speed * TICK
				frames += 1
			# 권총은 팔을 뻗어 들어 화면을 벗어나는 데 더 걸리지만, 그만큼 멀고 작다.
			if frames > (9 if data.carry == "pistol" else 5):
				return "%s: the casing hangs in view for %d frames" % [data.display_name, frames]
	return ""


## 탄피는 오른쪽으로 나가 바닥에서 튀다 눕고, 몇 초 뒤 사라진다. 자리 수를 넘지 않는다.
func test_a_casing_bounces_lies_down_and_goes() -> String:
	var pool := CasingPool.new()
	pool.resize(4)
	for shot in 9:
		pool.eject("556", Transform3D(Basis.IDENTITY, Vector3(0.2, 1.4, -0.4)),
			Vector3(3.0, 1.5, -0.5), Vector3(8.0, 20.0, 3.0))
	if pool.count() != 4:
		pool.free()
		return "%d casings with room for four" % pool.count()
	for slot in 4:
		pool.set("_ground_at", PackedFloat32Array([0.0, 0.0, 0.0, 0.0]))
	var bounced := false
	var problem := ""
	var before := 1.4
	var falling := true
	for frame in 180:
		pool.advance(TICK)
		var at: Vector3 = pool.places()[0]
		bounced = bounced or not falling and at.y > before + 0.001 and frame > 20
		falling = at.y < before
		before = at.y
		if at.y < 0.004:
			problem = "it sank into the floor (%.4f m)" % at.y
	var end: Vector3 = pool.places()[0]
	if not bounced:
		problem = "it did not bounce"
	elif end.x < 0.8 or absf(end.y - 0.0048) > 0.001:
		problem = "it came to rest at %s" % end
	for frame in 600:
		pool.advance(TICK)
	if problem.is_empty() and pool.count() != 0:
		problem = "%d casings never go away" % pool.count()
	pool.free()
	return problem
