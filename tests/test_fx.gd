extends RefCounted
## 화면 효과의 규칙: 총구 화염은 배율 조준경의 표적을 가리지 않고, 총마다 제 모양이 있고, 불꽃은 쇠에서만 튄다.

const Armory := preload("res://game/weapons/armory.gd")
const FxHub := preload("res://game/fx/fx_hub.gd")
const ImpactKinds := preload("res://game/fx/impact_kinds.gd")
const MuzzleFlash := preload("res://game/fx/muzzle_flash.gd")
const SideGlow := preload("res://game/weapons/side_glow.gd")
## 정조준한 눈에서 총구까지(m). 긴 총과 짧은 총.
const REACHES := [0.7, 1.0, 1.3]


## 배율 조준경으로 쏠 때 불길은 화면 가운데(표적과 그 둘레)를 비우고, 화면 너비의 절반을 넘게 덮지 않는다.
func test_a_scoped_shot_leaves_the_target_visible() -> String:
	var sniper: Resource = null
	for data: Resource in Armory.WEAPONS:
		if bool(data.get("hide_when_aimed")):
			sniper = data
	if sniper == null:
		return "no gun has a scope to look through"
	var gap := float(sniper.get("sight_height"))
	for away: float in REACHES:
		for fov: float in [12.0, 18.0, float(sniper.get("ads_fov"))]:
			var form := SideGlow.scoped(gap, 1.0, 1.0, fov, away)
			var half := tan(deg_to_rad(fov * 0.5)) * away
			var top := (form.x + form.z - gap) / half
			if top > -0.4:
				return "at %d degrees the flash reaches %.2f of the way to the middle" % [fov, top]
			if form.y / (half * 16.0 / 9.0) > 0.5:
				return "at %d degrees the flash is %.2f screens wide" % [fov, form.y / half]
	return ""


## 배율이 없는 조준에서는 지금까지의 모양(shape)이 그대로 나온다.
func test_open_sights_keep_the_full_side_flash() -> String:
	var plain := SideGlow.shape(0.08, 1.0, 1.0)
	return "" if SideGlow.scoped(0.08, 1.0, 1.0, SideGlow.PLAIN_FOV, 0.9) == plain \
		else "the flash changed without a scope"


func test_every_gun_has_its_own_flash() -> String:
	var kinds := {}
	for data: Resource in Armory.WEAPONS:
		if bool(data.get("blade")):
			continue
		var gun := str(data.get("model_path")).get_file().get_basename()
		if not MuzzleFlash.GUNS.has(gun):
			return "%s has no flash" % gun
		var look := MuzzleFlash.of_gun(data)
		if not MuzzleFlash.KINDS.has(look[0]):
			return "%s flashes like an unknown %s" % [gun, look[0]]
		kinds[look[0]] = true
	if kinds.size() < 5:
		return "only %d different flashes" % kinds.size()
	var silenced := (Armory.WEAPONS[0] as Resource).duplicate()
	silenced.set("suppressed", true)
	return "" if MuzzleFlash.of_gun(silenced)[0] == "quiet" else "a suppressor does not hide the flash"


func test_only_metal_sparks_and_every_surface_leaves_a_hole() -> String:
	for family: String in ImpactKinds.LOOKS:
		var look: Dictionary = ImpactKinds.LOOKS[family]
		if (int(look["sparks"]) > 0) != (family == "metal"):
			return "%s throws %d sparks" % [family, look["sparks"]]
		for cell: int in look["hole"]:
			if not cell in FxHub.HOLES:
				return "%s points at cell %d, which is not a hole" % [family, cell]
	return ""
