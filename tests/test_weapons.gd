extends RefCounted
## 무기 밸런스 데이터가 의도한 역할을 지키는지 확인한다. 수치를 고치다 역할이 뒤바뀌면 여기서 걸린다.

const WeaponData := preload("res://game/weapons/weapon_data.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const RIFLE: WeaponData = preload("res://game/weapons/data/rifle_vk7.tres")
const SMG: WeaponData = preload("res://game/weapons/data/smg_kestrel.tres")
const SHOTGUN: WeaponData = preload("res://game/weapons/data/shotgun_m90.tres")
const SNIPER: WeaponData = preload("res://game/weapons/data/sniper_lr12.tres")
const PISTOL: WeaponData = preload("res://game/weapons/data/pistol_p9.tres")
const REVOLVER: WeaponData = preload("res://game/weapons/data/revolver_rv6.tres")
const DMR: WeaponData = preload("res://game/weapons/data/dmr_dr8.tres")
const LMG: WeaponData = preload("res://game/weapons/data/lmg_l75.tres")
const PRIMARIES := [RIFLE, SMG, SHOTGUN, SNIPER, DMR, LMG]
const HEALTH := 100.0


func test_all_weapons_have_sane_values() -> String:
	for weapon: WeaponData in PRIMARIES + [PISTOL, REVOLVER]:
		var name := weapon.display_name
		if weapon.damage <= 0.0 or weapon.min_damage <= 0.0 or weapon.min_damage > weapon.damage:
			return "%s has invalid damage values" % name
		if weapon.fire_interval <= 0.0 or weapon.magazine_size <= 0 or weapon.reload_time <= 0.0:
			return "%s has invalid handling values" % name
		if weapon.falloff_end <= weapon.falloff_start or weapon.max_range < weapon.falloff_end:
			return "%s has invalid range values" % name
		if weapon.pellets < 1 or weapon.recoil_pattern.is_empty():
			return "%s has no pellets or no recoil pattern" % name
	return ""


func test_aiming_trades_speed_for_accuracy() -> String:
	for weapon: WeaponData in PRIMARIES + [PISTOL, REVOLVER]:
		var name := weapon.display_name
		if weapon.ads_spread_deg > weapon.hip_spread_deg:
			return "%s is less accurate when aiming than from the hip" % name
		if weapon.ads_move_scale >= weapon.move_scale:
			return "%s moves as fast while aiming as from the hip" % name
	return ""


func test_time_to_kill_fits_each_role() -> String:
	# 근거리(5 m) 몸통 기준 처치 시간. 기관단총이 소총보다 빠르고, 둘 다 0.2~0.5초 사이여야 한다.
	var rifle := _time_to_kill(RIFLE, 5.0)
	var smg := _time_to_kill(SMG, 5.0)
	if smg >= rifle:
		return "SMG (%.2f s) should kill faster than the rifle (%.2f s) up close" % [smg, rifle]
	if rifle < 0.2 or rifle > 0.5:
		return "rifle time to kill %.2f s is outside 0.2-0.5 s" % rifle
	# 중거리(40 m)에서는 소총이 앞선다.
	var rifle_far := _time_to_kill(RIFLE, 40.0)
	var smg_far := _time_to_kill(SMG, 40.0)
	if rifle_far >= smg_far:
		return "rifle (%.2f s) should beat the SMG (%.2f s) at 40 m" % [rifle_far, smg_far]
	return ""


func test_shotgun_kills_close_but_not_far() -> String:
	var close: float = WeaponState.damage_at(SHOTGUN, 3.0, false) * SHOTGUN.pellets
	var far: float = WeaponState.damage_at(SHOTGUN, 25.0, false) * SHOTGUN.pellets
	if close < HEALTH:
		return "all pellets at 3 m deal %.0f, not enough for a one-shot kill" % close
	if far >= HEALTH / 2.0:
		return "all pellets at 25 m deal %.0f, the shotgun reaches too far" % far
	return ""


func test_sniper_kills_with_a_chest_or_head_shot_only() -> String:
	for distance: float in [10.0, 50.0]:
		var limb: float = WeaponState.damage_at(SNIPER, distance, false)
		var chest: float = WeaponState.damage_at(SNIPER, distance, false, true)
		var head: float = WeaponState.damage_at(SNIPER, distance, true)
		if limb >= HEALTH or limb * 2.0 < HEALTH:
			return "a shot in the legs at %.0f m deals %.0f (wanted two hits)" % [distance, limb]
		if chest < HEALTH or head < HEALTH:
			return "chest %.0f and head %.0f at %.0f m should both kill" % [chest, head, distance]
	return ""


## 거리마다 가장 빨리 죽이는 총이 다르다(사람처럼 조금씩 빗나가며 쏘는 흉내, tools/telemetry/ttk.py와
## 같은 계산). 기관총은 처치 시간 대신 탄창 하나로 잡는 사람 수에서 앞선다.
func test_every_primary_has_a_range_it_owns() -> String:
	for row: Array in [[4.0, SHOTGUN], [12.0, SMG], [22.0, RIFLE], [40.0, DMR], [60.0, SNIPER]]:
		var best: WeaponData = null
		var best_time := INF
		for weapon: WeaponData in PRIMARIES:
			var time := _human_time(weapon, row[0])
			if time < best_time:
				best = weapon
				best_time = time
		if best != row[1]:
			return "%s beats %s at %.0f m (%.2f s)" % [
				best.display_name, (row[1] as WeaponData).display_name, row[0], best_time]
	for weapon: WeaponData in PRIMARIES:
		if weapon != LMG and _downs(LMG) < _downs(weapon) * 1.5:
			return "%s downs nearly as many people per magazine as the machine gun" % (
				weapon.display_name)
	return ""


## 쓰러뜨리는 발수의 계단. [무기, 거리, 가슴인지, 발수]. 지정사수 소총은 가슴이라야 두 발이다.
func test_shots_to_kill_breakpoints() -> String:
	var wanted := [
		[RIFLE, 20.0, false, 4], [RIFLE, 50.0, false, 5], [SMG, 7.0, false, 4],
		[SMG, 12.0, false, 5], [SMG, 28.0, false, 8],
		[DMR, 40.0, true, 2], [DMR, 40.0, false, 3], [DMR, 80.0, true, 3],
		[LMG, 35.0, false, 4], [LMG, 70.0, false, 5], [PISTOL, 8.0, false, 4],
	]
	for row: Array in wanted:
		var shots := _shots_to_kill(row[0], row[1], 0, row[2])
		if shots != int(row[3]):
			return "%s needs %d shots at %.0f m, not %d" % [
				(row[0] as WeaponData).display_name, shots, row[1], row[3]]
	return ""


## 연사하는 총은 어느 것이든 머리 하나면 한 발을 아낀다. 지정사수 소총도 머리 하나가 팔다리의 한 발을 메운다.
## 머리만 맞혀도 한 발로, 연사하는 총은 두 발로 쓰러뜨리지는 못한다.
func test_one_headshot_saves_a_bullet() -> String:
	for weapon: WeaponData in [RIFLE, SMG, LMG, DMR]:
		var body := _shots_to_kill(weapon, 10.0, 0, false)
		var mixed := _shots_to_kill(weapon, 10.0, 1, false)
		if mixed >= body:
			return "%s needs %d shots with or without a headshot" % [weapon.display_name, body]
		var heads := _shots_to_kill(weapon, 10.0, 99, false)
		if heads < (3 if weapon.automatic else 2):
			return "%s kills with %d headshots" % [weapon.display_name, heads]
	return ""


## 두 보조 무기는 서로 다른 때에 낫다. 다친 적을 마무리할 때는 빨리 꺼내는 권총이, 멀쩡한 적을 처음부터
## 상대할 때는 두 발(머리면 한 발)에 쓰러뜨리는 리볼버가 빠르다. 어느 쪽도 가까이서 기관단총을 이기지 못한다.
func test_each_sidearm_has_its_moment() -> String:
	for wounded: float in [25.0, HEALTH]:
		var pistol := PISTOL.swap_time + _finish_time(PISTOL, wounded, 10.0)
		var revolver := REVOLVER.swap_time + _finish_time(REVOLVER, wounded, 10.0)
		if (pistol < revolver) != (wounded < HEALTH):
			return "with %.0f health left the P-9 takes %.2f s and the RV-6 %.2f s" % [
				wounded, pistol, revolver]
	if WeaponState.damage_at(REVOLVER, REVOLVER.falloff_start, true) < HEALTH:
		return "a close headshot should be enough"
	if WeaponState.damage_at(REVOLVER, 20.0, true) >= HEALTH:
		return "a revolver should not take heads off across the yard"
	if _finish_time(SMG, HEALTH, 8.0) >= _finish_time(REVOLVER, HEALTH, 8.0):
		return "a revolver should not outgun the SMG up close"
	return "" if REVOLVER.magazine_size < PISTOL.magazine_size else "the revolver holds too much"


## 패턴을 다 외운 뒤에도 좌우로 움직이되 한쪽으로 흐르지는 않는다(탄창 끝까지 눌러 잡을 거리가 있다).
func test_recoil_keeps_moving_to_the_end_of_the_magazine() -> String:
	for weapon: WeaponData in [RIFLE, SMG, LMG]:
		var widest := 0.0
		var drift := 0.0
		var from := weapon.recoil_pattern.size()
		for index in range(from, from + 40):
			var kick: Vector2 = WeaponState.kick_at(weapon, index)
			widest = maxf(widest, absf(kick.x))
			drift += kick.x * weapon.ads_recoil_scale
			if kick.y <= 0.0:
				return "%s stops climbing at shot %d" % [weapon.display_name, index]
		if widest < 0.2:
			return "%s climbs in a straight line after shot %d" % [weapon.display_name, from]
		if absf(drift) > 0.8:
			return "%s drifts %.1f degrees sideways in 40 shots" % [weapon.display_name, drift]
	return ""


## 정조준하고 이어 쏘면 조준점이 눈에 띄게 올라간다: 눌러 줘야 한다. 자동 화기만 본다.
func test_sustained_fire_climbs() -> String:
	for weapon: WeaponData in [RIFLE, SMG, LMG]:
		var climb := 0.0
		for index in 10:
			climb += WeaponState.kick_at(weapon, index).y
		climb *= weapon.ads_recoil_scale
		if climb < 2.4 or climb > 6.0:
			return "%s climbs %.1f degrees in ten aimed shots" % [weapon.display_name, climb]
		if weapon.recoil_pattern.size() < 12:
			return "%s has only %d steps of recoil to learn" % [
				weapon.display_name, weapon.recoil_pattern.size()]
	return ""


## 가벼운 총일수록 빨리 겨누고, 달리다 빨리 쏘고, 빨리 움직인다.
func test_handling_follows_weight() -> String:
	var order := [PISTOL, SMG, RIFLE, DMR, LMG]
	for index in order.size() - 1:
		var light: WeaponData = order[index]
		var heavy: WeaponData = order[index + 1]
		var name := "%s against %s" % [light.display_name, heavy.display_name]
		if light.ads_time > heavy.ads_time or light.sprint_out > heavy.sprint_out:
			return name + ": the lighter gun is slower to aim"
		if light.move_scale < heavy.move_scale or light.swap_time > heavy.swap_time:
			return name + ": the lighter gun carries slower"
	return ""


## 정조준부터 쓰러뜨릴 때까지의 평균 시간(초). 조준 오차와 다 눌러 잡지 못한 반동으로 빗나간다.
func _human_time(weapon: WeaponData, distance: float) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var error := 0.42 * (0.25 + 0.75 * weapon.ads_fov / 55.0)
	var settled := exp(-weapon.recoil_recovery * maxf(weapon.fire_interval - 0.12, 0.0))
	var meter := deg_to_rad(1.0) * distance
	var cone := maxf(weapon.ads_pellet_spread_deg, weapon.ads_spread_deg)
	var total := 0.0
	for trial in 400:
		var left := HEALTH
		# 좁은 조준경을 들면 그 안에서 적을 다시 찾는다.
		var time := weapon.ads_time + 0.2 * maxf(1.0 - weapon.ads_fov / 55.0, 0.0)
		var fired := 0
		while left > 0.0 and fired < 40:
			var kick: Vector2 = WeaponState.kick_at(weapon, fired)
			var loose := error
			if fired > 0:
				loose += 0.25 * weapon.ads_recoil_scale * settled * kick.length()
			var aim := Vector2(rng.randfn(0.0, loose), rng.randfn(0.0, loose))
			for pellet in weapon.pellets:
				var off := Vector2.RIGHT.rotated(rng.randf() * TAU) * cone * sqrt(rng.randf())
				var at := (aim + off) * meter + Vector2(0.0, 1.3)
				if absf(at.x) < 0.3 and at.y > 0.0 and at.y < 1.52:
					left -= WeaponState.damage_at(weapon, distance, false, at.y > 1.1)
				elif absf(at.x) < 0.14 and at.y >= 1.52 and at.y < 1.8:
					left -= WeaponState.damage_at(weapon, distance, true)
			fired += 1
			time += weapon.fire_interval if left > 0.0 else 0.0
		total += time
	return total / 400.0


## 체력을 다 깎는 데 드는 발수. 처음 heads발은 머리에, 나머지는 몸(chest면 가슴)에 맞는다.
func _shots_to_kill(weapon: WeaponData, distance: float, heads: int, chest: bool) -> int:
	var left := HEALTH
	var shots := 0
	while left > 0.0 and shots < 50:
		left -= weapon.pellets * WeaponState.damage_at(weapon, distance, shots < heads, chest)
		shots += 1
	return shots


## 남은 체력을 몸을 맞혀 다 깎는 데 걸리는 시간(초).
func _finish_time(weapon: WeaponData, left: float, distance: float) -> float:
	var hit := weapon.pellets * float(WeaponState.damage_at(weapon, distance, false))
	return (ceilf(left / hit) - 1.0) * weapon.fire_interval


## 30 m에서 탄창 하나를 모두 몸통에 맞히면 쓰러뜨리는 사람 수.
func _downs(weapon: WeaponData) -> float:
	var each: float = WeaponState.damage_at(weapon, 30.0, false) * weapon.pellets
	return weapon.magazine_size / ceilf(HEALTH / each)


## 몸통에 모두 맞혔을 때 처치까지 걸리는 시간(첫 발은 0초에 나간다).
func _time_to_kill(weapon: WeaponData, distance: float) -> float:
	var per_shot: float = WeaponState.damage_at(weapon, distance, false) * weapon.pellets
	var shots := int(ceilf(HEALTH / per_shot))
	return (shots - 1) * weapon.fire_interval
