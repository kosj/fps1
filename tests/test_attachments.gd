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
const RIFLE := 0
const SNIPER := 3


## 스냅샷 줄을 만드는 데 필요한 부분만 흉내 낸 플레이어.
class FakeWeapon:
	var data: Resource

	func weapon_id() -> int:
		return Armory.id_of(data)


class FakeBody:
	var alive := true
	var global_position := Vector3.ZERO
	var rotation := Vector3.ZERO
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
	for wrong: int in [-1, Attachments.PRIMARY_SPAN * Attachments.BUILD_COUNT]:
		if Attachments.primary_of(wrong) != -1 or Attachments.build_of(wrong) != 0:
			return "code %d out of range should mean the default" % wrong
	return ""


func test_build_parts_and_summary() -> String:
	var build := Attachments.build_code(Attachments.HOLO, Attachments.SUPPRESSOR, 1)
	if Attachments.parts(build) != [2, 1, 1]:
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


func test_the_sniper_keeps_its_scope() -> String:
	var sniper: Resource = Armory.WEAPONS[SNIPER]
	if Attachments.choices(sniper, 0) != 1 or Attachments.choices(sniper, 1) != 3:
		return "the sniper should have no optic choice but muzzle choices"
	var wanted := Attachments.build_code(Attachments.RED_DOT, Attachments.SUPPRESSOR, 1)
	var kept := Attachments.allowed(sniper, wanted)
	if Attachments.parts(kept) != [0, 1, 1]:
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
	var entry := {"player": FakePlayer.new(), "swap_left": 2.0, "primary": 0}
	Authority.choose_primary(entry, Attachments.pack(RIFLE, build))
	if int(entry["primary"]) != Attachments.pack(RIFLE, build):
		return "the server should keep the whole loadout code"
	if (entry["player"] as FakePlayer).code != Attachments.pack(RIFLE, build):
		return "a fresh spawn should take the build at once"
	Authority.choose_primary(entry, 99999)
	if int(entry["primary"]) != Armory.DEFAULT_PRIMARY:
		return "a broken code should fall back to the default rifle"
	if Attachments.primary_of(Authority.bot_loadout(5)) != (5 >> 1) % 3:
		return "bots should keep their weapon order"
	return ""


func test_suppressed_shots_are_flagged_in_snapshots() -> String:
	var loud := FakeBody.new()
	loud.weapon.data = Armory.WEAPONS[RIFLE]
	var quiet := FakeBody.new()
	quiet.weapon.data = Attachments.apply(Armory.WEAPONS[1], Attachments.build_code(0, 1, 0))
	var peers := {
		1: {"player": loud, "fired": true, "team": 0},
		2: {"player": quiet, "fired": true, "team": 1},
	}
	var rows := Authority.snapshot_rows(peers)
	var loud_flags := int(rows[0][3])
	var quiet_flags := int(rows[1][3])
	var loud_flagged := (loud_flags & Protocol.FLAG_SUPPRESSED) != 0
	if loud_flagged or (quiet_flags & Protocol.FLAG_SUPPRESSED) == 0:
		return "only the suppressed weapon should carry the flag"
	# 예전 클라이언트가 읽는 무기 번호는 그대로다.
	if ((quiet_flags >> Protocol.SLOT_SHIFT) & Protocol.SLOT_MASK) != 1:
		return "the suppressor flag broke the weapon id"
	return ""


func test_view_model_parts_move_the_muzzle() -> String:
	var model := Node3D.new()
	var build := Attachments.build_code(Attachments.RED_DOT, Attachments.SUPPRESSOR, 0)
	var data: Resource = Attachments.apply(Armory.WEAPONS[RIFLE], build)
	var start := Vector3(0.0, 0.012, -0.725)
	var muzzle := AttachmentParts.attach(model, data, start)
	var optic := model.find_child("optic", false, false) != null
	var parts := model.get_child_count()
	model.free()
	if muzzle.z > start.z - 0.1:
		return "the suppressor should move the muzzle forward (%s)" % [muzzle]
	if not optic or parts < 3:
		return "the red dot and suppressor should be added to the model"
	return ""
