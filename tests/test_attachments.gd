extends RefCounted
## 총기 부착물: 코드 주고받기, 능력치 바꾸기, 고를 수 없는 부착물, 플레이어와 서버 기록,
## 소음기 표시(스냅샷 플래그), 1인칭 모델에 붙는 부품.

const Attachments := preload("res://game/weapons/attachments.gd")
const AttachmentParts := preload("res://game/weapons/attachment_parts.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Authority := preload("res://game/net/authority.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const PlayerScript := preload("res://game/player/player.gd")
const People := preload("res://tests/people.gd")
const RIFLE := 0
const SNIPER := 3


## 스냅샷 줄을 만드는 데 필요한 부분만 흉내 낸 플레이어.
class FakeWeapon:
	var data: Resource
	var aim_blend := 0.0

	func weapon_id() -> int:
		return Armory.id_of(data)


class FakeBody:
	var alive := true
	var global_position := Vector3.ZERO
	var rotation := Vector3.ZERO
	var view_pitch := 0.0
	var weapon := FakeWeapon.new()

	func is_low() -> bool:
		return false


## choose_primary가 쓰는 부분만 흉내 낸 플레이어.
class FakePlayer:
	var alive := true
	var code := 0

	func set_primary(loadout: int) -> void:
		code = loadout


func test_codes_round_trip_and_plain_ids_mean_no_attachments() -> String:
	for primary: int in Armory.PRIMARIES:
		for build in Attachments.BUILD_COUNT:
			var code := Attachments.pack(primary, build)
			if Attachments.primary_of(code) != primary or Attachments.build_of(code) != build:
				return "code %d did not round trip (%d, %d)" % [code, primary, build]
		# 예전 클라이언트가 보내는 주무기 번호는 부착물 없는 코드와 같다.
		if Attachments.pack(primary, 0) != primary or Attachments.build_of(primary) != 0:
			return "a plain primary id should be a code without attachments"
	for wrong: int in [-1, Attachments.CODE_COUNT]:
		if Attachments.primary_of(wrong) != -1 or Attachments.build_of(wrong) != 0:
			return "code %d out of range should mean the default" % wrong
	return ""


func test_build_parts_and_summary() -> String:
	var build := Attachments.build_code(Attachments.HOLO, Attachments.SUPPRESSOR, 1)
	if Attachments.parts(build) != [2, 1, 1, 0, 0]:
		return "parts of build %d are %s" % [build, Attachments.parts(build)]
	if Attachments.with_part(build, 1, Attachments.COMPENSATOR) != build + 3:
		return "changing one slot changed the others"
	var named := Attachments.summary(build)
	if named != "HOLO  ·  SUPPRESSOR  ·  EXT. MAG" or Attachments.summary(0) != "":
		return "summary is wrong: %s" % Attachments.summary(build)
	return ""


func test_extended_mag_holds_more_and_handles_worse() -> String:
	var rifle: Resource = Armory.WEAPONS[RIFLE]
	if Attachments.apply(rifle, 0) != rifle:
		return "no attachments should give the original weapon"
	var extended: Resource = Attachments.apply(rifle, Attachments.build_code(0, 0, 1))
	if extended.magazine_size != 40 or extended.reload_time <= rifle.reload_time:
		return "extended mag should hold 40 and reload slower"
	if extended.ads_time <= rifle.ads_time or Armory.id_of(extended) != RIFLE:
		return "extended mag should aim slower and still be the rifle"
	if Attachments.apply(rifle, Attachments.build_code(0, 0, 1)) != extended:
		return "the same build should reuse the same data"
	if WeaponState.new(extended).ammo != 40:
		return "a fresh weapon with an extended mag should start with 40 rounds"
	return ""


func test_muzzles_optics_and_card_stats() -> String:
	var rifle: Resource = Armory.WEAPONS[RIFLE]
	var quiet: Resource = Attachments.apply(rifle, Attachments.build_code(0, 1, 0))
	if not quiet.suppressed or quiet.falloff_start >= rifle.falloff_start:
		return "a suppressor should be quiet and cut range"
	if rifle.suppressed or rifle.build != 0:
		return "the original weapon data was changed"
	var comp: Resource = Attachments.apply(rifle, Attachments.build_code(0, 2, 0))
	if comp.recoil_pattern[0].y >= rifle.recoil_pattern[0].y or comp.suppressed:
		return "a compensator should lower vertical recoil"
	var holo: Resource = Attachments.apply(rifle, Attachments.build_code(Attachments.HOLO, 0, 0))
	if holo.ads_fov >= rifle.ads_fov or holo.sight_height <= rifle.sight_height:
		return "a holographic sight should zoom a little and sit above the iron sights"
	var full: Array = Armory.stats(RIFLE, Attachments.build_code(Attachments.HOLO, 1, 1))
	var plain: Array = Armory.stats(RIFLE)
	if float(full[3]) >= float(plain[3]) or float(full[2]) >= float(plain[2]):
		return "attachments should lower handling and the suppressor range on the card"
	return ""


## 어느 부착물이든 손에 느껴지는 값을 치른다: 정조준이 두 틱 넘게 늦거나, 겨눈 채 걷는 것이 10 % 넘게 느리다.
func test_every_attachment_costs_something_you_can_feel() -> String:
	for id: int in Armory.PRIMARIES:
		var plain: Resource = Armory.WEAPONS[id]
		for slot: int in [0, 1, 2, Attachments.STOCK_SLOT]:
			for choice in range(1, Attachments.choices(plain, slot)):
				var fitted: Resource = Attachments.apply(plain, Attachments.with_part(0, slot, choice))
				var later: float = fitted.ads_time - plain.ads_time
				var slower: float = 1.0 - fitted.ads_move_scale / plain.ads_move_scale
				var reload: float = fitted.reload_time / plain.reload_time - 1.0
				# 가벼운 개머리판은 반동과 지향 사격으로 값을 치른다.
				var wild: float = fitted.recoil_pattern[0].length() / plain.recoil_pattern[0].length() - 1.0
				# 기관단총은 정조준이 0.14초라 한 틱 남짓이면 이미 6분의 1이 늦은 것이다.
				if later < 0.02 and slower < 0.1 and reload < 0.1 and wild < 0.1:
					return "%s on the %s costs %.0f ms and %.0f %% of its pace" % [
						Attachments.choice_name(slot, choice), plain.display_name,
						later * 1000.0, slower * 100.0]
	var comp: Resource = Attachments.apply(Armory.WEAPONS[RIFLE],
		Attachments.build_code(0, Attachments.COMPENSATOR, 0))
	if absf(comp.recoil_pattern[5].x) <= absf(Armory.WEAPONS[RIFLE].recoil_pattern[5].x):
		return "a compensator should trade climb for side kick"
	return ""


## 개머리판은 셋이 저마다 다른 때에 낫다: 무거우면 반동이 작고, 가벼우면 달리다 빨리 쏘고 겨눈 채 빨리 걷는다.
func test_each_stock_is_better_at_something() -> String:
	for id: int in Armory.PRIMARIES:
		var plain: Resource = Armory.WEAPONS[id]
		var heavy: Resource = Attachments.apply(plain, Attachments.build_code(0, 0, 0, 0, 1))
		var light: Resource = Attachments.apply(plain, Attachments.build_code(0, 0, 0, 0, 2))
		if heavy.recoil_pattern[0].length() >= plain.recoil_pattern[0].length() \
				or heavy.sprint_out <= plain.sprint_out or heavy.ads_move_scale >= plain.ads_move_scale:
			return "the heavy stock on the %s should steady it and slow it down" % plain.display_name
		if light.recoil_pattern[0].length() <= plain.recoil_pattern[0].length() \
				or light.sprint_out >= plain.sprint_out or light.ads_move_scale <= plain.ads_move_scale:
			return "the light stock on the %s should quicken it and kick harder" % plain.display_name
	return ""


## 소음기의 짧아진 사거리는 어느 총에서든 지도 안의 거리(65 m까지)에서 드러난다. 저격총도 마찬가지다.
func test_a_suppressor_costs_range_on_every_gun() -> String:
	for id: int in Armory.PRIMARIES:
		var plain: Resource = Armory.WEAPONS[id]
		if not Attachments.choices(plain, 1) > Attachments.SUPPRESSOR:
			continue
		var quiet: Resource = Attachments.apply(
			plain, Attachments.build_code(0, Attachments.SUPPRESSOR, 0))
		var weaker := false
		for distance in range(5, 66, 5):
			weaker = weaker or (WeaponState.damage_at(quiet, distance, false, true)
				< WeaponState.damage_at(plain, distance, false, true) - 1.0)
		if not weaker:
			return "a suppressed %s hits as hard as a loud one out to 65 m" % plain.display_name
	return ""


func test_the_sniper_keeps_its_scope() -> String:
	var sniper: Resource = Armory.WEAPONS[SNIPER]
	if Attachments.choices(sniper, 0) != 1 or Attachments.choices(sniper, 1) != 3:
		return "the sniper should have no optic choice but muzzle choices"
	var wanted := Attachments.build_code(Attachments.RED_DOT, Attachments.SUPPRESSOR, 1)
	var kept := Attachments.allowed(sniper, wanted)
	if Attachments.parts(kept) != [0, 1, 1, 0, 0]:
		return "a red dot on the sniper should be dropped: %s" % [Attachments.parts(kept)]
	if Attachments.extended_size(5) != 7:
		return "the sniper's extended mag should hold 7"
	return ""


func test_player_and_server_record_the_build() -> String:
	var player: Node = PlayerScript.new()
	var build := Attachments.build_code(Attachments.RED_DOT, Attachments.COMPENSATOR, 1)
	player.set_primary(Attachments.pack(1, build))
	var result := ""
	if player.primary != 1 or player.build != build or player.loadout_code != 1 + build * 16:
		result = "player kept %d / %d" % [player.primary, player.build]
	player.set_primary(Attachments.pack(SNIPER, Attachments.build_code(Attachments.HOLO, 0, 0)))
	if result.is_empty() and (player.primary != SNIPER or player.build != 0):
		result = "the sniper should not take a holographic sight (build %d)" % player.build
	# 예전 클라이언트처럼 주무기 번호만 보내면 부착물이 없다.
	player.set_primary(2)
	if result.is_empty() and (player.primary != 2 or player.build != 0):
		result = "a plain id should clear the attachments"
	player.free()
	if not result.is_empty():
		return result
	var entry := People.make({"player": FakePlayer.new(), "swap_left": 2.0, "primary": 0})
	Authority.choose_primary(entry, Attachments.pack(RIFLE, build))
	if entry.primary != Attachments.pack(RIFLE, build):
		return "the server should keep the whole loadout code"
	if (entry.player as FakePlayer).code != Attachments.pack(RIFLE, build):
		return "a fresh spawn should take the build at once"
	Authority.choose_primary(entry, 99999)
	if entry.primary != Armory.DEFAULT_PRIMARY:
		return "a broken code should fall back to the default rifle"
	return ""


func test_suppressed_shots_are_flagged_in_snapshots() -> String:
	var loud := FakeBody.new()
	loud.weapon.data = Armory.WEAPONS[RIFLE]
	var quiet := FakeBody.new()
	quiet.weapon.data = Attachments.apply(Armory.WEAPONS[1], Attachments.build_code(0, 1, 0))
	var peers := People.crowd({
		1: {"player": loud, "fired": true, "team": 0, "since_damage": 0.0},
		2: {"player": quiet, "fired": true, "team": 1, "since_damage": 9.0},
	})
	var rows := Authority.snapshot_rows(peers)
	var loud_flags := int(rows[0][3])
	var quiet_flags := int(rows[1][3])
	var loud_flagged := (loud_flags & Protocol.FLAG_SUPPRESSED) != 0
	if loud_flagged or (quiet_flags & Protocol.FLAG_SUPPRESSED) == 0:
		return "only the suppressed weapon should carry the flag"
	if ((quiet_flags >> Protocol.SLOT_SHIFT) & Protocol.SLOT_MASK) != 1:
		return "the suppressor flag broke the weapon id"
	if ((quiet_flags >> Protocol.BUILD_SHIFT) & Protocol.BUILD_MASK) != quiet.weapon.data.build:
		return "the attachments did not reach the other players"
	if (loud_flags & Protocol.FLAG_HURT) == 0 or (quiet_flags & Protocol.FLAG_HURT) != 0:
		return "only the player who was just hit should flinch"
	peers[peers.keys()[0]].protected = 0.4
	rows = Authority.snapshot_rows(peers)
	if (int(rows[0][3]) & Protocol.FLAG_PROTECTED) == 0 \
			or (int(rows[1][3]) & Protocol.FLAG_PROTECTED) != 0:
		return "only the player who just spawned should be marked as protected"
	return ""


func test_view_model_parts_move_the_muzzle() -> String:
	var model := Node3D.new()
	var build := Attachments.build_code(Attachments.RED_DOT, Attachments.SUPPRESSOR, 0)
	var data: Resource = Attachments.apply(Armory.WEAPONS[RIFLE], build)
	var start := Vector3(0.0, 0.012, -0.725)
	var muzzle := AttachmentParts.attach(model, data, start)
	var optic := model.find_child("optic", false, false) != null
	var can := model.find_child("suppressor", false, false) as MeshInstance3D
	var made := can != null and can.mesh != null
	model.free()
	if muzzle.z > start.z - 0.1:
		return "the suppressor should move the muzzle forward (%s)" % [muzzle]
	if not optic or not made:
		return "the red dot and suppressor should be added to the model"
	return ""


## 보조 무기는 로드아웃 코드에 실려 주무기, 부착물과 함께 서버로 간다. 주무기의 능력치는 그대로다.
func test_the_sidearm_travels_with_the_loadout() -> String:
	if Attachments.SIDEARMS != Armory.SIDEARMS.map(Armory.title):
		return "the sidearm slot offers %s" % [Attachments.SIDEARMS]
	for index in Armory.SIDEARMS.size():
		var build := Attachments.build_code(Attachments.RED_DOT, 0, 1, index)
		var code := Attachments.pack(1, build)
		var entry := People.make({
			"player": FakePlayer.new(), "bot": null, "primary": 0, "since_damage": 999.0,
			"respawn": 0.0, "fired": false, "swap_left": 0.0,
		})
		Authority.choose_primary(entry, code)
		var kept := entry.wanted
		if kept != code:
			return "the server kept loadout %d instead of %d" % [kept, code]
		var carried := Armory.loadout(1, Attachments.build_of(kept))
		if carried[1] != Armory.WEAPONS[Armory.SIDEARMS[index]]:
			return "sidearm %d came out as %s" % [index, carried[1].display_name]
		if carried[0].build >= Attachments.PARTS_COUNT or carried[0].magazine_size != 43:
			return "the primary was changed by the sidearm"
	return ""


## 조준경을 달면 기계식 조준기가 누워 창 아래로 내려가고, 떼면 다시 선다(가늠쇠 끝이 조준점에 온다).
func test_iron_sights_fold_under_an_optic() -> String:
	for id: int in [0, 1, 6, 7]:
		for optic: int in [0, Attachments.RED_DOT, Attachments.HOLO]:
			var data: Resource = Attachments.apply(Armory.WEAPONS[id],
				Attachments.build_code(optic, 0, 0))
			var model := (data.get("model") as PackedScene).instantiate() as Node3D
			AttachmentParts.attach(model, data, Vector3.ZERO)
			var fault := _sight_fault(model, data, optic)
			model.free()
			if not fault.is_empty():
				return "%s with optic %d: %s" % [data.get("display_name"), optic, fault]
	return ""


## 눈에서 볼 때 조준기의 맨 위가 어디인지 본다. 조준경의 창은 조준점 아래로 0.0125 m까지다.
static func _sight_fault(model: Node3D, data: Resource, optic: int) -> String:
	var eye := float(data.get("aim_distance"))
	var line := float(data.get("sight_height"))
	for part: String in ["sight_rear", "sight_front"]:
		var sight := model.find_child(part, true, false) as MeshInstance3D
		if sight == null:
			return "no %s" % part
		var box := sight.transform * sight.mesh.get_aabb()
		if optic == 0:
			if box.end.y < line - 0.0005 or box.end.y > line + 0.014:
				return "%s ends at %.4f, the aim line is %.4f" % [part, box.end.y, line]
			continue
		var away := eye + box.position.z
		if box.end.y > line - 0.0125 * away / eye:
			return "%s stands %.4f high in the window" % [part, box.end.y]
	return ""


## 조준경 몸통(attachments.glb)의 레일 고정대 밑면이 총마다 레일 윗면 바로 아래(턱 깊이)에 온다.
## 조준점 높이(sight_height)나 레일 높이를 바꾸고 모델을 다시 굽지 않으면 여기서 걸린다.
func test_optic_bodies_sit_on_each_rail() -> String:
	for id: int in AttachmentParts.MOUNTS:
		for optic: int in [Attachments.RED_DOT, Attachments.HOLO]:
			var build := Attachments.build_code(optic, 0, 0)
			var data: Resource = Attachments.apply(Armory.WEAPONS[id], build)
			var center := float(data.get("sight_height"))
			var part := AttachmentParts.optic_part(optic, id, center)
			var mesh := AttachmentParts.part_mesh(part)
			if mesh == null:
				return "attachments.glb has no %s" % part
			var bottom := center + mesh.get_aabb().position.y
			var rail := float(AttachmentParts.MOUNTS[id][0]) - AttachmentParts.CLAMP_DEPTH
			if absf(bottom - rail) > 0.001:
				return "%s clamps at %.4f, the rail wants %.4f" % [part, bottom, rail]
	return ""


## 확장 탄창: 소총은 mag 메시가 더 긴 mag_ext로 바뀌고, 안 달면 mag_ext가 없어진다.
## 산탄총(움직이는 탄창 없음)은 관형 탄창 연장을 몸통에 그대로 둔다.
func test_extended_mag_swaps_in_the_longer_magazine() -> String:
	var result := ""
	for extended: int in [0, 1]:
		var data: Resource = Attachments.apply(Armory.WEAPONS[RIFLE],
			Attachments.build_code(0, 0, extended))
		var model := (data.get("model") as PackedScene).instantiate() as Node3D
		var mag := model.find_child("mag", true, false) as MeshInstance3D
		var plain := mag.mesh
		var longer := (model.find_child("mag_ext", true, false) as MeshInstance3D).mesh
		AttachmentParts.attach(model, data, Vector3.ZERO)
		var left := model.find_child("mag_ext", true, false) != null
		var deeper := longer.get_aabb().position.y < plain.get_aabb().position.y - 0.03
		if left or mag.mesh != (longer if extended else plain) or not deeper:
			result = "the rifle magazine swap went wrong (extended %d)" % extended
		model.free()
	var shotgun: Resource = Attachments.apply(Armory.WEAPONS[2], Attachments.build_code(0, 0, 1))
	var gun := (shotgun.get("model") as PackedScene).instantiate() as Node3D
	AttachmentParts.attach(gun, shotgun, Vector3.ZERO)
	if gun.find_child("mag_ext", true, false) == null:
		result = "the shotgun should keep its tube extension"
	gun.free()
	return result
