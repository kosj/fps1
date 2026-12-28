extends RefCounted
## 다른 병사의 몸: 어떤 총을 들고 무엇을 하든 두 손이 총에 붙어 있고, 겨눈 쪽을 가리키고, 재장전하고,
## 뛰고 미끄러지는 자세가 판정 상자와 어울리고, 적과 아군의 차림이 다르다.

const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const AvatarLook := preload("res://game/player/avatar_look.gd")
const MoveClips := preload("res://game/player/move_clips.gd")
const GunHold := preload("res://game/player/gun_hold.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const Armory := preload("res://game/weapons/armory.gd")
const TICK := 1.0 / 60.0
const KNIFE := 5
const PISTOL := 4
const CLIPS := ["idle", "run_f", "run_l", "crouch_idle", "crouch_walk", "move/jump", "move/fall",
	"move/slide"]


## 동작 하나의 한 순간을 뼈대에 얹고, 그 위에 총을 쥐게 한다.
func _hold_at(avatar: RemoteAvatar, clip: String, share: float) -> void:
	var player: AnimationPlayer = avatar._animation
	var motion := player.get_animation(clip)
	var skeleton: Skeleton3D = avatar._skeleton
	for track in motion.get_track_count():
		var bone := skeleton.find_bone(str(motion.track_get_path(track)).get_slice(":", 1))
		if bone < 0:
			continue
		var time := motion.length * share
		if motion.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			skeleton.set_bone_pose_rotation(bone, motion.rotation_track_interpolate(track, time))
		elif motion.track_get_type(track) == Animation.TYPE_POSITION_3D:
			skeleton.set_bone_pose_position(bone, motion.position_track_interpolate(track, time))
	avatar._hold.apply(skeleton)


func _soldier(gun: int) -> RemoteAvatar:
	var avatar := RemoteAvatar.new()
	avatar.build()
	avatar.set_weapon(gun)
	return avatar


func _settle(hold: GunHold, seconds: float) -> void:
	for tick in roundi(seconds / TICK):
		hold.advance(TICK)


func _bone_at(avatar: RemoteAvatar, bone: String) -> Vector3:
	var hold: GunHold = avatar._hold
	var skeleton: Skeleton3D = avatar._skeleton
	return hold._frame * GunHold.pose_of(skeleton, skeleton.find_bone(bone)).origin


## 총마다, 동작마다, 위아래로 겨눌 때에도 두 손목이 손잡이와 덮개에서 3 cm 안에 있다. 여기서는 상체를
## 숙이는 움직임(body_motion.gd) 없이 팔만 보므로 겨눈 각도를 좁게 잡는다.
func test_both_hands_stay_on_every_gun() -> String:
	for gun in Armory.WEAPONS.size():
		var avatar := _soldier(gun)
		var hold: GunHold = avatar._hold
		for pitch: float in [-0.3, 0.0, 0.3]:
			for aiming: bool in [false, true]:
				hold.pitch = pitch
				hold.aiming = aiming
				_settle(hold, 1.0)
				for clip: String in CLIPS:
					_hold_at(avatar, clip, 0.37)
					var right := _bone_at(avatar, "RightHand").distance_to((hold.gun * hold._grip).origin)
					var left := _bone_at(avatar, "LeftHand").distance_to((hold.gun * hold._support).origin)
					if right > 0.02 or (left > 0.03 and gun != KNIFE):
						var report := "%s in %s at pitch %.1f, aiming %s: hands off by %.3f and %.3f m" % [
							Armory.WEAPONS[gun].display_name, clip, pitch, aiming, right, left]
						avatar.free()
						return report
		avatar.free()
	return ""


## 정조준하면 총열이 보는 쪽과 나란하고, 총의 조준 장치가 눈높이 가까이 온다.
func test_aimed_guns_point_where_the_soldier_looks() -> String:
	for gun in Armory.WEAPONS.size():
		if gun == KNIFE:
			continue
		var avatar := _soldier(gun)
		var hold: GunHold = avatar._hold
		hold.aiming = true
		var report := ""
		for pitch: float in [-0.5, 0.0, 0.5]:
			hold.pitch = pitch
			_settle(hold, 1.0)
			_hold_at(avatar, "idle", 0.2)
			var look := Basis(Vector3.RIGHT, pitch) * Vector3.FORWARD
			var off := rad_to_deg((-hold.gun.basis.z).angle_to(look))
			if off > 1.5:
				report = "%s points %.1f degrees off" % [Armory.WEAPONS[gun].display_name, off]
		hold.pitch = 0.0
		_settle(hold, 0.5)
		_hold_at(avatar, "idle", 0.2)
		var sight: Vector3 = hold.gun * Vector3(0.0, avatar._data.sight_height, 0.0)
		var head := _bone_at(avatar, "Head")
		if report == "" and (sight.y < head.y - 0.03 or sight.y > head.y + 0.16):
			report = "%s sits at %.2f m, the head at %.2f" % [
				Armory.WEAPONS[gun].display_name, sight.y, head.y]
		avatar.free()
		if report != "":
			return report
	return ""


## 재장전하면 왼손이 덮개를 떠났다가 돌아오고, 탄창이 있는 총은 새 탄창이 제자리에 온다.
func test_reloading_moves_the_left_hand_and_the_magazine() -> String:
	for gun: int in [0, 1, 2, 3, PISTOL, 6, 7]:
		var avatar := _soldier(gun)
		var hold: GunHold = avatar._hold
		_settle(hold, 1.0)
		hold.reloading(true)
		var farthest := 0.0
		var hidden := false
		for tick in roundi((avatar._data.reload_time * 1.4 + avatar._data.shell_time) / TICK):
			hold.advance(TICK)
			_hold_at(avatar, "idle", 0.0)
			farthest = maxf(farthest, _bone_at(avatar, "LeftHand").distance_to(
				(hold.gun * hold._support).origin))
			hidden = hidden or (hold._mag != null and not hold._mag.visible)
		hold.reloading(false)
		_settle(hold, 0.5)
		_hold_at(avatar, "idle", 0.0)
		var back := _bone_at(avatar, "LeftHand").distance_to((hold.gun * hold._support).origin)
		var name: String = avatar._data.display_name
		var mag_home: bool = hold._mag == null or (
			hold._mag.visible and hold._mag.transform.is_equal_approx(Transform3D.IDENTITY))
		var swaps: bool = hold._mag != null and not avatar._data.loads_shells()
		avatar.free()
		if farthest < 0.08:
			return "%s: the hand only moved %.2f m" % [name, farthest]
		if back > 0.02 or not mag_home:
			return "%s: the hand (%.3f m) or the magazine did not come back" % [name, back]
		if swaps and not hidden:
			return "%s: the old magazine never went away" % name
	return ""


## 장전하다 쓰러지면 탄창이 끼워진 총을 놓치고, 고개를 억지로 앞으로 돌리지 않는다. 다시 서면 돌아온다.
func test_dying_mid_reload_drops_a_whole_gun() -> String:
	for gun: int in [0, 2, PISTOL, 7]:
		var avatar := _soldier(gun)
		var hold: GunHold = avatar._hold
		hold.reloading(true)
		var moved := false
		for tick in roundi(avatar._data.reload_time * 0.5 / TICK):
			hold.advance(TICK)
			_hold_at(avatar, "idle", 0.0)
			moved = moved or hold.reload_weight() > 0.5
		avatar._fall()
		var whole: bool = hold._mag == null or (
			hold._mag.visible and hold._mag.transform.is_equal_approx(Transform3D.IDENTITY))
		var closed: bool = hold._cover == null or hold._cover.transform.is_equal_approx(
			Transform3D.IDENTITY)
		var limp: bool = not avatar._motion.facing
		avatar._stand_up()
		var alert: bool = avatar._motion.facing
		var name: String = avatar._data.display_name
		avatar.free()
		if not moved:
			return "%s never started to reload" % name
		if not whole or not closed:
			return "%s fell with loose parts" % name
		if not limp or not alert:
			return "%s: the head follows the aim at the wrong time" % name
	return ""


## 총을 바꾼 바로 그 프레임에 쓰러져도 새 총은 발밑이 아니라 손이 있던 높이에서 떨어진다.
func test_a_gun_swapped_at_death_falls_from_the_hands() -> String:
	var avatar := _soldier(0)
	_hold_at(avatar, "idle", 0.0)
	avatar.set_weapon(PISTOL)
	avatar._fall()
	var from: float = avatar._gun_from.origin.y
	avatar.free()
	return "" if from > 0.9 else "the new gun falls from %.2f m" % from


## 미끄러지는 몸은 낮은 자세의 판정 상자 높이를 넘지 않고, 공중의 발은 판정 상자의 바닥 근처에 있다.
func test_slide_and_air_poses_match_the_hitbox() -> String:
	var avatar := _soldier(0)
	_settle(avatar._hold, 0.5)
	_hold_at(avatar, "move/slide", 0.5)
	var head := _bone_at(avatar, "Head").y
	var heel := minf(_bone_at(avatar, "LeftFoot").y, _bone_at(avatar, "RightFoot").y)
	var report := ""
	if head > HitMath.LOW_HEIGHT or head < HitMath.LOW_HEIGHT * 0.5:
		report = "sliding head at %.2f m, the low hitbox is %.2f m" % [head, HitMath.LOW_HEIGHT]
	elif heel < 0.0 or heel > 0.25:
		report = "sliding feet at %.2f m" % heel
	for clip: String in ["move/jump", "move/fall"]:
		_hold_at(avatar, clip, 0.5)
		var top := _bone_at(avatar, "Head").y
		var feet := minf(_bone_at(avatar, "LeftFoot").y, _bone_at(avatar, "RightFoot").y)
		if report == "" and (top > HitMath.STAND_HEIGHT or top < 1.35 or feet < 0.0 or feet > 0.45):
			report = "%s: head %.2f m, feet %.2f m" % [clip, top, feet]
	avatar.free()
	return report


func test_sliding_starts_fast_and_does_not_flicker() -> String:
	if MoveClips.is_sliding(true, 2.8, false) or MoveClips.is_sliding(false, 9.0, false):
		return "crouch walking or standing up counts as sliding"
	if not MoveClips.is_sliding(true, 9.0, false) or not MoveClips.is_sliding(true, 4.5, true):
		return "a slide ends while the soldier is still going"
	if MoveClips.air_clip(3.0) == MoveClips.air_clip(-4.0):
		return "going up and coming down look the same"
	return ""


## 색을 못 가려도 편을 알 수 있다: 갑옷은 적만 찬다. 왼손은 언제나 한 가지 모양만 보인다.
func test_only_enemies_wear_the_shoulder_plates() -> String:
	var armor := 1 << AvatarLook.Part.ARMOR
	var hands := (1 << AvatarLook.Part.LEFT_SUPPORT) | (1 << AvatarLook.Part.LEFT_WRAP)
	for kit in AvatarLook.KITS.size():
		for wrapped: bool in [false, true]:
			var enemy := AvatarLook.part_mask(wrapped, true, kit)
			var ally := AvatarLook.part_mask(wrapped, false, kit)
			if not enemy & armor or ally & armor or enemy & ~armor != ally:
				return "kit %d: the plates do not mark the side" % kit
			var shown := ally & hands
			if shown == 0 or shown == hands or not ally & 1:
				return "kit %d shows the wrong hands" % kit
	return ""
