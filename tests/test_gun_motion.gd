extends RefCounted
## 총격의 화면 계산: 재장전 순서, 조준선 정렬, 조준선 틈, 킬 마커, 화면 흔들림, 귓가를 스친 탄,
## 쓰러지는 쪽, 달리기 뒤 발사, 수류탄 쥐고 있기.

const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const CylinderRig := preload("res://game/weapons/cylinder_rig.gd")
const ViewModel := preload("res://game/weapons/view_model.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const Crosshair := preload("res://game/ui/crosshair.gd")
const HitMarker := preload("res://game/ui/hit_marker.gd")
const ShotPunch := preload("res://game/player/shot_punch.gd")
const SideGlow := preload("res://game/weapons/side_glow.gd")
const CameraShake := preload("res://game/player/camera_shake.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const BodyMotion := preload("res://game/player/body_motion.gd")
const DeathClips := preload("res://game/player/death_clips.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const GunHold := preload("res://game/player/gun_hold.gd")
const Recoil := preload("res://game/weapons/recoil.gd")
const TICK := 1.0 / 60.0


## 어느 방식이든 처음과 끝은 총을 든 자세이고, 탄창은 화면 밖에서 바뀌고, 끊긴 곳 없이 움직인다.
func test_reload_tracks_start_and_end_at_rest() -> String:
	var track := ReloadTrack.new()
	for style: String in ReloadTrack.TRACKS:
		for empty: bool in [false, true]:
			var total := 2.4 if empty else 2.0
			var hidden := false
			var deepest := 0.0
			var last := 0.0
			for step in 241:
				track.sample(style, total * step / 240.0, 2.0, total, empty)
				if step in [0, 240] and track.gun + track.hand + track.drop + track.hand_action > 0.01:
					return "%s does not rest at step %d" % [style, step]
				if absf(track.drop - last) > 0.2:
					return "%s: the magazine jumps" % style
				last = track.drop
				deepest = maxf(deepest, track.drop)
				hidden = hidden or not track.mag_shown
			if not hidden or deepest < 1.0:
				return "%s never swaps the magazine out of sight" % style
			if track.pull > 0.01 or track.cover > 0.01:
				return "%s leaves the action open" % style
	return ""


func test_only_an_empty_reload_racks_the_action() -> String:
	var track := ReloadTrack.new()
	for empty: bool in [false, true]:
		var pulled := 0.0
		for step in 240:
			track.sample("mag", 2.4 * step / 240.0 if empty else 2.0 * step / 240.0, 2.0,
				2.4 if empty else 2.0, empty)
			pulled = maxf(pulled, track.pull)
		if (pulled > 0.9) != empty:
			return "empty %s pulled the handle by %.2f" % [empty, pulled]
	return ""


## 한 발씩 넣는 총: 탄이 들어가는 순간(weapon_state.gd)에 손이 끝까지 밀어 넣은 자리에 있다.
func test_shells_go_in_when_the_hand_pushes() -> String:
	var gun: WeaponData = Armory.WEAPONS[2]
	var state := WeaponState.new(gun)
	state.ammo = 3
	state.start_reload()
	var track := ReloadTrack.new()
	var elapsed := 0.0
	var loaded := 0
	while state.phase == WeaponState.Phase.RELOADING and elapsed < 10.0:
		var before := state.ammo
		track.sample_shells(elapsed, state.reload_total, gun.reload_time * 0.5, gun.shell_time)
		var pushed := track.push
		state.update(TICK)
		elapsed += TICK
		if state.ammo != before:
			loaded += 1
			if pushed < 0.8:
				return "shell %d went in with the hand at %.2f" % [loaded, pushed]
	return "" if loaded == 3 else "loaded %d of 3 shells" % loaded


## 리볼버: 실린더가 열린 채로만 탄이 드나들고, 빈 탄피가 사라진 다음에 새 탄이 오고, 여섯 발이 다 꽂힌 때에
## 탄이 찬다. 쏠 때마다 실린더가 한 칸(60도) 돈다.
func test_the_revolver_reloads_through_an_open_cylinder() -> String:
	var gun: WeaponData = Armory.WEAPONS[8]
	var track := ReloadTrack.new()
	var emptied := false
	for step in 201:
		var now := step / 200.0
		track.sample(gun.reload_style, now, 1.0, 1.0, false)
		var moving := track.eject > 0.0 or track.drop > 0.0 and track.loader > 0.0
		if moving and track.cover < 0.99:
			return "rounds move at %.2f with the cylinder %.2f open" % [now, track.cover]
		emptied = emptied or not track.mag_shown
		if track.loader > 0.0 and track.mag_shown and not emptied:
			return "new rounds came before the old cases were gone"
	track.sample(gun.reload_style, ReloadTrack.seated(gun.reload_style), 1.0, 1.0, false)
	if not emptied or track.drop > 0.01:
		return "the rounds are not in when the ammo counts (%.2f)" % track.drop
	var model := gun.model.instantiate() as Node3D
	var rig: RefCounted = CylinderRig.of(model)
	track.clear()
	var cylinder := model.find_child("cylinder", true, false) as Node3D
	rig.fire()
	for frame in 60:
		rig.update(track, 0.0, Vector3.ZERO, TICK)
	var turned := absf(rad_to_deg(cylinder.rotation.z))
	var moved := (cylinder.transform * CylinderRig.AXIS).distance_to(CylinderRig.AXIS)
	model.free()
	if absf(turned - 60.0) > 1.0 or moved > 0.0001:
		return "a shot turned the cylinder %.1f degrees and moved it %.4f m" % [turned, moved]
	return ""


func test_firing_stops_a_shell_reload() -> String:
	var gun: WeaponData = Armory.WEAPONS[2]
	var state := WeaponState.new(gun)
	state.ammo = 1
	state.start_reload()
	for tick in roundi((gun.reload_time * 0.5 + gun.shell_time * 2.2) / TICK):
		state.update(TICK)
	if state.ammo != 3 or not state.can_fire() or not state.try_fire():
		return "with %d shells in, the reload should give way to a shot" % state.ammo
	if state.phase != WeaponState.Phase.READY or state.ammo != 2:
		return "the reload went on after the shot"
	var rifle := WeaponState.new(Armory.WEAPONS[0])
	rifle.ammo = 3
	rifle.start_reload()
	return "" if not rifle.can_fire() else "a magazine reload was interrupted by a shot"


func test_empty_reloads_take_longer() -> String:
	for id: int in Armory.PRIMARIES:
		var gun: WeaponData = Armory.WEAPONS[id]
		var some: float = WeaponState.reload_duration(gun, 1)
		var none: float = WeaponState.reload_duration(gun, 0)
		if none <= some:
			return "%s reloads as fast from empty" % gun.display_name
	return ""


## 가늠자로 겨누면 화면 한가운데가 가늠쇠 끝이고, 조준경을 달면 창의 가운데다. 총을 바꿔도 흔들림은
## 정조준 중에 거의 없다.
func test_aiming_puts_the_sight_on_the_shot() -> String:
	if ViewModel.ADS_SWAY > 0.1 or ViewModel.ADS_TURN > 0.03:
		return "the sights drift while aiming"
	# 총을 시선보다 늦게 끌고 다녀도(30도/초) 조준선은 0.1도 안에 머문다.
	var spring := preload("res://game/core/spring.gd").new(170.0, 17.0)
	var worst := 0.0
	for frame in 120:
		var pixels := 30.0 / 60.0 / 0.08
		spring.add_impulse(Vector3(-pixels * 0.0025, 0.0, 0.0))
		worst = maxf(worst, spring.update(Vector3.ZERO, TICK).length())
	var gun: WeaponData = Armory.WEAPONS[0]
	var off := rad_to_deg(atan(worst * ViewModel.ADS_SWAY / (gun.aim_distance + 0.55)))
	if off > 0.1:
		return "the front sight trails %.2f degrees behind at 30 degrees a second" % off
	for id: int in [0, 1, 2, 6, 7] + Armory.SIDEARMS:
		var plain: WeaponData = Armory.WEAPONS[id]
		# 총구를 든 산탄총도 구슬은 화면 가운데에 있다.
		var bead := Vector3(0.0, plain.sight_height, -plain.bead_distance)
		var seen: Vector3 = ViewModel.aimed_position(plain)
		seen += Basis(Vector3.RIGHT, deg_to_rad(plain.aim_tilt)) * bead
		if Vector2(seen.x, seen.y).length() > 0.0001 or seen.z > -plain.aim_distance:
			return "%s aims with its sight at %s" % [plain.display_name, seen]
		if not plain.takes_attachments:
			continue
		var dot: Resource = Attachments.apply(plain, Attachments.build_code(1, 0, 0))
		if float(dot.get("sight_height")) <= plain.sight_height:
			return "%s: the red dot sits below the iron sights" % plain.display_name
	return ""


## 정조준하고 쏠 때 총구 화염은 조준선 아래에 머문다(가늠쇠 끝과 목표를 가리지 않는다).
func test_the_aimed_flash_stays_below_the_sight_line() -> String:
	for id: int in [0, 1, 6, 7]:
		var data: Resource = Armory.WEAPONS[id]
		var gap := float(data.get("sight_height"))
		for full: float in [0.8, 1.2]:
			var aimed := ViewModel.flash_scale(full, gap, 1.0)
			if aimed * ViewModel.FLASH_REACH > gap + 0.0001:
				return "weapon %d flashes %.3f m high under a %.3f m sight" % [
					id, aimed * ViewModel.FLASH_REACH, gap]
			if not is_equal_approx(ViewModel.flash_scale(full, gap, 0.0), full):
				return "the hip flash of weapon %d should stay as it is" % id
	return ""


## 정조준하고 쏠 때 총구 옆으로 번지는 빛은 어느 총, 어느 조준경, 어느 자세에서도 조준선 위로 올라오지 않는다.
func test_the_side_glow_stays_under_the_sight_line() -> String:
	var shown := 0
	for id in Armory.WEAPONS.size():
		var gap := float((Armory.WEAPONS[id] as Resource).get("sight_height"))
		for aimed: float in [0.0, 0.5, 0.8, 1.0]:
			for size: float in [1.0, SideGlow.QUIET, SideGlow.CALM]:
				var form := SideGlow.shape(gap, aimed, size)
				if form.y > 0.0 and form.x + form.z > gap - 0.01:
					return "weapon %d glows %.3f m high under a %.3f m sight" % [
						id, form.x + form.z, gap]
				shown += int(form.y > 0.0 and aimed == 1.0 and size == 1.0)
	if shown < Armory.PRIMARIES.size():
		return "only %d guns glow when aimed" % shown
	return "" if SideGlow.shape(0.08, 0.0, 1.0).y == 0.0 else "it also shows from the hip"


## 쏠 때의 충격은 쏜 바로 다음 화면이 가장 크고 0.08~0.12초 안에 사라진다. 연사해도 쌓이지 않고, 조준점은 그대로다.
func test_the_camera_answers_every_shot_and_settles() -> String:
	for data: WeaponData in Armory.WEAPONS:
		if data.blade:
			continue
		if data.shot_return < 0.08 or data.shot_return > 0.12:
			return "%s takes %.2f s to settle" % [data.display_name, data.shot_return]
		var punch := ShotPunch.new()
		var peak := 0.0
		for shot in 12:
			punch.fire(data.recoil_pattern[mini(shot, data.recoil_pattern.size() - 1)],
				data.shot_roll_deg, data.shot_fov_deg, data.shot_return)
			var first := punch.update(1.0 / 60.0)
			peak = maxf(peak, absf(first.x))
			if absf(first.x) < deg_to_rad(data.shot_roll_deg) * 0.95 or first.y <= 0.0:
				return "%s: shot %d does not show at once" % [data.display_name, shot]
			var ahead := Basis.from_euler(Vector3(0.0, 0.0, first.x)) * Vector3.FORWARD
			if not ahead.is_equal_approx(Vector3.FORWARD):
				return "%s: the roll moves the aim point" % data.display_name
			for frame in ceili(data.fire_interval * 60.0) - 1:
				punch.update(1.0 / 60.0)
		if peak > deg_to_rad(data.shot_roll_deg) * 1.001:
			return "%s: the roll builds up over a burst" % data.display_name
		for frame in ceili(data.shot_return * 60.0) + 1:
			punch.update(1.0 / 60.0)
		if punch.update(1.0 / 60.0) != Vector2.ZERO:
			return "%s: still tilted after %.2f s" % [data.display_name, data.shot_return]
	var rifle: WeaponData = Armory.WEAPONS[0]
	var shotgun: WeaponData = Armory.WEAPONS[2]
	return "" if shotgun.shot_roll_deg > rifle.shot_roll_deg * 3.0 else "a shotgun kicks like a rifle"


## 왼손은 덮개를 아래에서 감싸 쥔다: 손바닥이 밑면에 닿고, 엄지와 손가락이 양옆으로 올라온다.
func test_the_support_hand_closes_around_every_long_gun() -> String:
	var arms := (load(ViewModel.ARMS) as PackedScene).instantiate()
	var glove := arms.find_child("arm_l", true, false) as MeshInstance3D
	var points := _points(glove)
	arms.free()
	for data: WeaponData in Armory.WEAPONS:
		if data.support_grips or data.blade:
			continue
		var gun := data.model.instantiate()
		var hold := GunHold.wrist(data.support_elbow, data.support_point, data.support_roll)
		var bottom := _bottom_over(gun, hold.origin.z - 0.06)
		gun.free()
		var left := -INF
		var right := -INF
		var palm := INF
		for point in points:
			# 손목에서 5 cm 넘게 나간 데만 손이다(장갑의 좌표에서 손끝이 -Z).
			if point.z > -0.05:
				continue
			var at := hold * point
			if absf(at.x) < 0.01:
				palm = minf(palm, absf(at.y - bottom))
			elif at.x < 0.0:
				left = maxf(left, at.y - bottom)
			else:
				right = maxf(right, at.y - bottom)
		if left < 0.02 or right < 0.025:
			return "%s: thumb %.3f and fingers %.3f m up its sides" % [data.display_name, left, right]
		if palm > 0.012:
			return "%s: the palm hangs %.3f m under it" % [data.display_name, palm]
	return ""


## 메시의 모든 점.
func _points(part: MeshInstance3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for surface in part.mesh.get_surface_count():
		points.append_array(part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	return points


## 총의 앞뒤 자리 z의 바로 위, 가운데의 가장 낮은 높이(면을 세로로 뚫어 본다).
func _bottom_over(gun: Node, z: float) -> float:
	var lowest := INF
	for part in gun.find_children("*", "MeshInstance3D", true, false):
		if str(part.name).begins_with("mag"):
			continue
		var place: Transform3D = (part as MeshInstance3D).transform
		var faces := (part as MeshInstance3D).mesh.get_faces()
		for corner in range(0, faces.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(
				place.affine_inverse() * Vector3(0.0, -1.0, z), place.basis.inverse() * Vector3.UP,
				faces[corner], faces[corner + 1], faces[corner + 2])
			if hit != null:
				lowest = minf(lowest, (place * (hit as Vector3)).y)
	return lowest


## 조준선 틈은 실제 퍼짐 각도와 같은 화면 길이다.
func test_crosshair_gap_matches_the_spread() -> String:
	var height := 720.0
	if absf(Crosshair.gap_pixels(40.0, 80.0, height) - height * 0.5) > 0.5:
		return "half the field of view should reach the screen edge"
	var near := Crosshair.gap_pixels(2.0, 80.0, height)
	if absf(near - 15.0) > 0.5:
		return "2 degrees took %.1f pixels" % near
	if Crosshair.gap_pixels(2.0, 40.0, height) <= near * 2.0:
		return "zooming in should widen the same angle on screen"
	if HitMarker.kill_scale(1.0) < 1.4 or HitMarker.kill_scale(0.5) != 1.0:
		return "the kill marker should pop and settle"
	return ""


func test_shake_fades_and_follows_distance() -> String:
	if CameraShake.blast_trauma(1.0) <= CameraShake.blast_trauma(10.0):
		return "a near blast should shake more"
	if CameraShake.blast_trauma(20.0) != 0.0:
		return "a blast 20 m away should not shake"
	var shake := CameraShake.new()
	shake.add(5.0)
	var biggest := 0.0
	for frame in 90:
		biggest = maxf(biggest, shake.update(TICK).length())
	if biggest <= 0.0 or biggest > deg_to_rad(4.0):
		return "the biggest shake is %.1f degrees" % rad_to_deg(biggest)
	return "" if shake.update(TICK) == Vector3.ZERO else "still shaking after 1.5 s"


## 총에 맞으면 화면이 맞은 쪽 반대로 0.4~0.65도 꺾였다가 0.5초 안에 돌아온다(조준은 그대로다).
func test_a_bullet_hit_kicks_the_view_away_from_the_shooter() -> String:
	for row: Array in [[Vector2(0.0, -1.0), 28.0], [Vector2(-1.0, 0.0), 28.0],
			[Vector2(1.0, 0.0), 95.0]]:
		var shake := CameraShake.new()
		shake.punch(row[0], row[1])
		var peak := Vector3.ZERO
		for frame in 30:
			var turn := shake.update(TICK)
			if turn.length() > peak.length():
				peak = turn
		var degrees := rad_to_deg(peak.length())
		if degrees < 0.38 or degrees > 0.7:
			return "a hit for %.0f turned the view %.2f degrees" % [row[1], degrees]
		if rad_to_deg(shake.update(TICK).length()) > 0.05:
			return "the view is still turned half a second later"
		# 오른쪽에서 맞으면(탄은 왼쪽으로) 왼쪽으로 돌고, 앞에서 맞으면 고개가 들린다.
		if signf(peak.y) != -signf((row[0] as Vector2).x) or peak.x <= 0.0:
			return "a bullet flying %s turned the view by %s" % [row[0], peak]
	var many := CameraShake.new()
	var most := 0.0
	for frame in 60:
		if frame % 4 == 0:
			many.punch(Vector2(0.0, -1.0), 30.0)
		most = maxf(most, rad_to_deg(many.update(TICK).length()))
	return "" if most < 1.6 else "a burst turned the view %.1f degrees" % most


func test_bullets_passing_the_ear_are_noticed() -> String:
	var ear := Vector3(0.0, 1.6, 0.0)
	var near: Array = HitMath.closest_pass(Vector3(1.0, 1.6, -20.0), Vector3(1.0, 1.6, 20.0), ear)
	if absf(float(near[0]) - 1.0) > 0.01 or (near[1] as Vector3).z != 0.0:
		return "a bullet 1 m to the side passed at %s" % [near]
	var short: Array = HitMath.closest_pass(Vector3(0.0, 1.6, -20.0), Vector3(0.0, 1.6, -9.0), ear)
	if absf(float(short[0]) - 9.0) > 0.01:
		return "a bullet that stopped 9 m short passed at %s" % [short]
	return ""


func test_bodies_fall_away_from_the_shot() -> String:
	# 아바타 기준: 정면은 -Z. 앞에서 맞으면 뒤(+Z)로 밀린다.
	if RemoteAvatar.BodyMotion.fall_clip(Vector3.BACK, false) != "back":
		return "shot from the front should fall backwards"
	if RemoteAvatar.BodyMotion.fall_clip(Vector3.FORWARD, false) != "front":
		return "shot from behind should fall forwards"
	if RemoteAvatar.BodyMotion.fall_clip(Vector3.RIGHT, true) != "head":
		return "a headshot should have its own fall"
	if BodyMotion.flinch_curve(0.0) != 0.0 or BodyMotion.flinch_curve(1.0) != 0.0:
		return "a flinch should start and end at rest"
	if absf(BodyMotion.flinch_curve(BodyMotion.FLINCH_PEAK) - 1.0) > 0.001:
		return "a flinch should peak"
	return ""


## 병사 모델에서 쓰러지는 동작 셋이 만들어지고, 끝에는 몸이 땅에 누워 있다.
func test_fall_clips_lie_down_on_this_skeleton() -> String:
	var body := (load(RemoteAvatar.SOLDIER) as PackedScene).instantiate() as Node3D
	var skeleton := body.find_child("Skeleton3D", true, false) as Skeleton3D
	var library := DeathClips.build(skeleton, "Armature/Skeleton3D")
	var problem := ""
	for kind: String in DeathClips.KINDS:
		var clip := library.get_animation(kind)
		for track in clip.get_track_count():
			var bone := skeleton.find_bone(clip.track_get_path(track).get_concatenated_subnames())
			var last := clip.track_get_key_count(track) - 1
			var value: Variant = clip.track_get_key_value(track, last)
			if value is Vector3:
				skeleton.set_bone_pose_position(bone, value)
			else:
				skeleton.set_bone_pose_rotation(bone, value)
		for part: String in ["Head", "Hips", "LeftFoot", "RightFoot", "LeftHand", "RightHand"]:
			var at := _bone_at(skeleton, skeleton.find_bone(part))
			# 옆으로 누우면 위쪽 팔은 몸통 위에 얹힌다.
			if at.y > 0.3 or at.y < -0.06:
				problem = "%s: %s ends %.2f above the ground" % [kind, part, at.y]
	body.free()
	return problem


## 뼈의 자리(뼈대 기준). 트리 밖에서는 get_bone_global_pose가 새 자세를 따라오지 않아 직접 곱한다.
func _bone_at(skeleton: Skeleton3D, bone: int) -> Vector3:
	var at := Vector3.ZERO
	while bone >= 0:
		at = skeleton.get_bone_pose_position(bone) + skeleton.get_bone_pose_rotation(bone) * at
		bone = skeleton.get_bone_parent(bone)
	return at


## 누르고 있으면 신관이 타고, 놓으면 그만큼 빨리 터진다. 끝까지 쥐고 있으면 손에서 터진다.
func test_holding_a_frag_cooks_it() -> String:
	var timer := GrenadeThrow.new()
	timer.start("frag")
	var thrown := ""
	for tick in roundi(1.5 / TICK):
		thrown = timer.tick(TICK, true)
		if not thrown.is_empty():
			return "it left the hand while held"
	if not timer.holding() or absf(timer.cooked - (1.5 - GrenadeThrow.WIND)) > 0.05:
		return "cooked %.2f s after holding 1.5 s" % timer.cooked
	var ticks := 0
	while thrown.is_empty() and ticks < 60:
		thrown = timer.tick(TICK, false)
		ticks += 1
	if thrown != "frag" or absf(ticks * TICK - GrenadeThrow.SWING) > 0.04:
		return "let go, it left after %d ticks" % ticks
	timer = GrenadeThrow.new()
	timer.start("frag")
	for tick in roundi((GrenadeThrow.WIND + GrenadeThrow.FUSE) / TICK) + 3:
		if not timer.tick(TICK, true).is_empty():
			return ""
	return "a frag held past its fuse did not go off"


## 쏘는 동안에는 반동이 돌아오지 않고, 눌러 잡은 몫은 멈춘 뒤에도 되돌아오지 않는다.
func test_countered_recoil_stays_countered() -> String:
	var recoil := Recoil.new()
	for shot in 10:
		recoil.add_kick(Vector2(0.0, 0.4))
		for tick in 5:
			recoil.update(TICK, 10.0)
	if recoil.offset.y < 3.5:
		return "ten shots of 0.4 degrees climbed only %.2f" % recoil.offset.y
	var used := recoil.absorb(Vector2(0.0, -3.0))
	if absf(used.y - 3.0) > 0.01:
		return "pulling down 3 degrees absorbed %s" % used
	var left := recoil.offset.y
	for tick in 120:
		recoil.update(TICK, 10.0)
	if absf(recoil.offset.y) > 0.02 or left > 1.1:
		return "after pulling down, %.2f degrees were still to come back" % left
	return ""
