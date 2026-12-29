extends RefCounted
## 장비와 킬스트릭의 선택(field_kit.gd), 연막(smoke_field.gd), 점착 폭탄, 보급과 융단 폭격, 숨 흔들림(sway.gd).

const FieldKit := preload("res://game/match/field_kit.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Authority := preload("res://game/net/authority.gd")
const Progression := preload("res://game/core/progression.gd")
const Vitals := preload("res://game/match/vitals.gd")
const SmokeField := preload("res://game/combat/smoke_field.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const BotDirector := preload("res://game/bots/bot_director.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const KitPage := preload("res://game/ui/menu/kit_page.gd")
const Sway := preload("res://game/weapons/sway.gd")
const Participant := preload("res://game/net/participant.gd")
const People := preload("res://tests/people.gd")
const EYE := Vector3(0.0, 1.6, 0.0)


class FakeGun:
	extends RefCounted
	var filled := 0

	func fill_magazines() -> void:
		filled += 1


class FakePlayer:
	extends RefCounted
	var alive := true
	var streak_request := 0
	var health := 40.0
	var max_health := 100.0
	var global_position := Vector3.ZERO
	var weapon := FakeGun.new()
	var grenades := 0
	var flashes := 0
	var frags_per_life := 1
	var flashes_per_life := 1
	var streak_kinds: Array = Killstreaks.DEFAULT
	var code := 0

	func set_primary(loadout: int) -> void:
		code = loadout


static func _entry(team: int, picks: Array, at := Vector3.ZERO) -> Participant:
	var player := FakePlayer.new()
	player.streak_kinds = picks
	player.global_position = at
	return People.make({
		"team": team, "kind": "local", "player": player, "swap_left": 1.0, "primary": 0,
	})


func test_every_kit_has_its_own_code_and_old_codes_keep_the_old_kit() -> String:
	var seen := {}
	for kit in FieldKit.COUNT:
		var picks := FieldKit.streaks_of(kit)
		if picks.size() != 3 or Killstreaks.COST[picks[0]] >= Killstreaks.COST[picks[1]] \
				or Killstreaks.COST[picks[1]] >= Killstreaks.COST[picks[2]]:
			return "kit %d has the streaks %s" % [kit, picks]
		seen[[FieldKit.lethal_of(kit), FieldKit.tactical_of(kit), picks]] = true
		var code := Attachments.pack(7, 100, kit)
		if Attachments.kit_of(code) != kit or Attachments.build_of(code) != 100 \
				or Attachments.primary_of(code) != 7:
			return "kit %d does not survive the loadout code" % kit
	if seen.size() != FieldKit.COUNT:
		return "%d kits mean only %d different things" % [FieldKit.COUNT, seen.size()]
	# 이 자리가 없던 로드아웃 코드(주무기 + 빌드 0~35)는 예전 장비 그대로다.
	for old: int in [0, 7, 35 * Attachments.PRIMARY_SPAN + 6]:
		var kit := Attachments.kit_of(old)
		if FieldKit.lethal_of(kit) != "frag" or FieldKit.tactical_of(kit) != "flash" \
				or FieldKit.streaks_of(kit) != Killstreaks.DEFAULT:
			return "the old code %d changed its equipment" % old
	return ""


func test_the_server_clamps_a_made_up_kit() -> String:
	var peers_entry := _entry(0, Killstreaks.DEFAULT)
	for asked: int in [Attachments.CODE_COUNT, Attachments.CODE_COUNT * 9 + 3, -5]:
		Authority.choose_primary(peers_entry, asked)
		if Attachments.kit_of(peers_entry.wanted) != 0:
			return "code %d got the kit %d" % [asked, Attachments.kit_of(peers_entry.wanted)]
	# 무기는 규칙이 바꿔도 장비는 고른 그대로다.
	Authority.choose_primary(peers_entry, Attachments.pack(1, 5, 23))
	peers_entry.primary = Armory.KNIFE
	Authority.arm(peers_entry)
	var held: int = (peers_entry.player as FakePlayer).code
	if Attachments.primary_of(held) != Armory.KNIFE or Attachments.kit_of(held) != 23:
		return "with a knife forced on you the kit became %d" % Attachments.kit_of(held)
	var locked := Progression.allowed_code(Attachments.pack(7, 3, 23), 0)
	if Attachments.kit_of(locked) != 23:
		return "a locked gun should not take the equipment away"
	return ""


func test_choosing_a_streak_swaps_one_of_the_three() -> String:
	var kit := FieldKit.with_streak(0, 1, "carpet")
	if FieldKit.streaks_of(kit) != ["uav", "airstrike", "carpet"]:
		return "swapping the second for the carpet gave %s" % [FieldKit.streaks_of(kit)]
	if FieldKit.with_streak(kit, 0, "airstrike") != kit:
		return "choosing one you already have should change nothing"
	var other := FieldKit.with_item(FieldKit.with_item(kit, 0, 1), 1, 1)
	if FieldKit.lethal_of(other) != "sticky" or FieldKit.tactical_of(other) != "smoke" \
			or FieldKit.streaks_of(other) != FieldKit.streaks_of(kit):
		return "changing the grenades should leave the streaks alone"
	return ""


func test_the_equipment_page_always_leaves_three_streaks() -> String:
	var page := KitPage.new(0, false)
	var heard := []
	page.picked.connect(func(kit: int) -> void: heard.append(kit))
	# 뺄 것을 누르고 넣을 것을 누른다.
	page.press_streak("uav")
	if not heard.is_empty():
		page.queue_free()
		return "marking a streak should not change anything yet"
	page.press_streak("carpet")
	var first := FieldKit.streaks_of(page.kit)
	# 표시 없이 누르면 값이 비슷한 것과 바꾼다(보급 5킬은 카운터 UAV 4킬 자리에).
	page.press_streak("resupply")
	var second := FieldKit.streaks_of(page.kit)
	page.choose(0, 1)
	page.choose(1, 1)
	var kit: int = page.kit
	page.queue_free()
	if first != ["counter_uav", "airstrike", "carpet"] \
			or second != ["resupply", "airstrike", "carpet"]:
		return "the page left %s, then %s" % [first, second]
	if FieldKit.lethal_of(kit) != "sticky" or FieldKit.tactical_of(kit) != "smoke" \
			or heard.size() != 4:
		return "the grenades were not taken (%d, heard %s)" % [kit, heard]
	return ""


func test_you_earn_and_use_the_streaks_you_picked() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0, ["uav", "resupply", "carpet"])
	var peers := People.crowd({1: me})
	for kill in 8:
		streaks.on_kill(me, _entry(1, Killstreaks.DEFAULT))
	if Killstreaks.ready_list(me) != ["uav", "resupply", "carpet"]:
		return "eight kills earned %s" % [Killstreaks.ready_list(me)]
	# 한 바퀴는 가장 비싼 것(8킬)까지다: 9킬은 다시 첫 킬이다.
	if Killstreaks.lap_kills(9, 0, me.player.streak_kinds) != 1:
		return "the lap should last eight kills"
	me.player.streak_request = 2
	streaks.tick(peers, 1.0 / 60.0)
	if Killstreaks.ready_list(me) != ["uav", "carpet"] or streaks.used != 1:
		return "the second button should call the resupply, left %s" % [Killstreaks.ready_list(me)]
	return ""


func test_a_resupply_heals_armors_and_refills_the_team_nearby() -> String:
	var streaks := Killstreaks.new()
	var me := _entry(0, ["uav", "counter_uav", "resupply"])
	var peers := People.crowd({
		1: me, 2: _entry(0, Killstreaks.DEFAULT, Vector3(8.0, 0.0, 0.0)),
		3: _entry(0, Killstreaks.DEFAULT, Vector3(30.0, 0.0, 0.0)), 4: _entry(1, Killstreaks.DEFAULT),
	})
	Killstreaks.ready_list(me).append("resupply")
	streaks.use(me, "resupply", 1, peers)
	for id: int in [1, 2]:
		var player: FakePlayer = peers[id].player
		if player.health != 150.0 or player.weapon.filled != 1 or player.grenades != 1:
			return "teammate %d has %.0f health and %d grenades" % [id, player.health, player.grenades]
	for id: int in [3, 4]:
		if peers[id].player.health != 40.0:
			return "%d should have been left out" % id
	# 방탄복은 저절로 줄지도 차지도 않고, 다른 회복이 깎지도 않는다.
	if Vitals.regenerate(150.0, 100.0, 99.0, 1.0) != 150.0 or Vitals.heal(130.0, 20.0, 100.0) != 130.0:
		return "healing should leave the armor alone"
	if streaks.status_for(me)[7] != 1:
		return "the HUD should hear about the resupply"
	return ""


func test_a_carpet_falls_in_two_rows() -> String:
	var ground := func(from: Vector3, way: Vector3) -> Variant:
		return from + way * (from.y / -way.y) if way.y < 0.0 else null
	var points := Killstreaks.strike_points(
		Vector3(0.0, 10.0, 0.0), Vector3(0.0, -1.0, -1.0).normalized(), Vector3.FORWARD, ground, true)
	if points.size() != Killstreaks.CARPET_BOMBS * Killstreaks.CARPET_ROWS:
		return "a carpet drops %d bombs" % points.size()
	var gap: float = (points[0] as Vector3).distance_to(points[1])
	if absf(gap - Killstreaks.CARPET_GAP) > 0.01:
		return "the rows are %.1f m apart" % gap
	var streaks := Killstreaks.new()
	streaks.call_strike(1, 0, points)
	var fallen := 0
	for tick in 60 * 8:
		fallen += streaks.tick({}, 1.0 / 60.0).size()
	if fallen != points.size() or not streaks.strikes.is_empty():
		return "%d of %d bombs fell" % [fallen, points.size()]
	return ""


func test_nobody_sees_through_smoke_until_it_thins() -> String:
	var smoke := SmokeField.new()
	smoke.add(Vector3(0.0, 0.0, -12.0))
	var far := Vector3(0.0, 1.2, -24.0)
	if smoke.blocks(EYE, far):
		return "a canister that just burst should not hide anyone yet"
	smoke.tick(SmokeField.GROW)
	if not smoke.blocks(EYE, far):
		return "a full cloud should hide the man behind it"
	if smoke.blocks(EYE, far + Vector3(12.0, 0.0, 0.0)) or smoke.blocks(EYE, Vector3(0.0, 1.2, -6.0)):
		return "beside and in front of the cloud the view should be clear"
	var inside := Vector3(0.0, 1.6, -12.0)
	if smoke.blocks(inside, inside + Vector3(1.0, 0.0, 0.0)) or smoke.depth(inside) < 0.5:
		return "inside the cloud you should still see the man in front of you"
	smoke.tick(SmokeField.LIFE - SmokeField.GROW - 0.01)
	if smoke.blocks(EYE, far):
		return "a thinning cloud should not hide anyone from bots only"
	smoke.tick(0.1)
	return "" if smoke.clouds.is_empty() else "the cloud should be gone"


func test_bots_neither_see_through_smoke_nor_wait_in_it() -> String:
	var director := BotDirector.new()
	director.smoke = SmokeField.new()
	director.smoke.add(Vector3(0.0, 0.0, -12.0))
	director.smoke.tick(2.0)
	if float(director.call("_visible_height", EYE, Vector3(0.0, 0.0, -24.0), false)) != 0.0:
		return "a bot saw through the smoke"
	if float(director.call("_visible_height", EYE, Vector3(12.0, 0.0, -20.0), false)) <= 0.0:
		return "a bot should see past the smoke"
	# 자리를 지키는 봇도 연기 속에서는 움직인다.
	var still := 0
	var bot := CombatBot.new(5, 0.0)
	var view := BotView.new()
	view.order = BotView.Order.HOLD
	view.leash = 5.0
	view.weapon = Armory.WEAPONS[Armory.DEFAULT_PRIMARY]
	view.delta = 0.1
	view.in_smoke = true
	for step in 60:
		view.now += view.delta
		still += int(bot.make_cmd(view).move.length() < 0.5)
	return "" if still < 10 else "the bot stood still in the smoke %d times out of 60" % still


func test_a_sticky_bomb_catches_enemies_only() -> String:
	var grenades := Grenades.new()
	grenades.bodies = func() -> Array: return [
		[1, Vector3.ZERO, false, 0], [2, Vector3(0.0, 0.0, -3.0), false, 0],
		[3, Vector3(0.0, 0.0, -6.0), false, 1],
	]
	grenades.throw(1, Vector3(0.0, 1.3, 0.0), Vector3.FORWARD, "sticky", 0.0, 0, 7)
	var item: Variant = grenades.get("_live")[0]
	var caught: Array = grenades.call(
		"_caught", item, Vector3(0.0, 1.3, 0.0), Vector3(0.0, 1.3, -8.0))
	var missed: Array = grenades.call(
		"_caught", item, Vector3(0.0, 1.3, 0.0), Vector3(0.0, 1.3, -4.0))
	var full: float = Grenades.damage_at(0.5, "sticky")
	var wide: float = Grenades.damage_at(5.5, "frag")
	var narrow: float = Grenades.damage_at(5.5, "sticky")
	grenades.clear()
	grenades.free()
	if caught.is_empty() or int(caught[0]) != 3 or absf((caught[1] as Vector3).z + 5.6) > 0.15:
		return "it should pass the thrower and the teammate and stick to the enemy: %s" % [caught]
	if not missed.is_empty():
		return "it should not stick to anyone it has not reached"
	if full < 100.0 or wide <= 0.0 or narrow != 0.0:
		return "a stuck bomb should kill, but reach less far than a grenade"
	return ""


func test_only_a_frag_can_be_cooked() -> String:
	for kind: String in FieldKit.LETHALS + FieldKit.TACTICALS:
		var throw := GrenadeThrow.new()
		throw.start(kind)
		for tick in 60:
			throw.tick(1.0 / 60.0, true)
		if (throw.cooked > 0.0) != (kind == "frag"):
			return "%s burnt %.1f s of its fuse in the hand" % [kind, throw.cooked]
	return ""


func test_holding_your_breath_steadies_the_scope_for_a_while() -> String:
	var loose := _wander(false, 3.0)
	var held := _wander(true, 3.0)
	if loose < 0.2 or held > loose * 0.35:
		return "the scope wanders %.2f, with held breath %.2f" % [loose, held]
	var sway := Sway.new()
	for frame in int(60.0 * (Sway.BREATH + 0.5)):
		sway.update(1.0 / 60.0, 0.32, true)
	if not sway.winded:
		return "nobody can hold their breath for ever"
	for frame in 240:
		sway.update(1.0 / 60.0, 0.0, false)
	return "" if sway.offset.length() < 0.001 else "a lowered gun should leave the view alone"


## seconds초 동안 조준점이 돌아다닌 폭(도). 숨을 참기 시작한 첫 1초는 세지 않는다.
static func _wander(holding: bool, seconds: float) -> float:
	var sway := Sway.new()
	var low := Vector2.INF
	var high := -Vector2.INF
	for frame in int(seconds * 60.0):
		sway.update(1.0 / 60.0, 0.32, holding)
		if frame > 60:
			low = low.min(sway.offset)
			high = high.max(sway.offset)
	return (high - low).length()
