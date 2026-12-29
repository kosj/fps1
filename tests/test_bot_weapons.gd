extends "res://tests/bot_bench.gd"
## 봇이 무기마다 맞는 방법으로 싸우는지: 방아쇠, 거리, 장전, 칼, 권총.

const WeaponSense := preload("res://game/bots/weapon_sense.gd")


## 산탄총, 저격총, 권총은 방아쇠를 놓아야 다음 발이 나간다. 봇이 계속 누르고 있으면 한 발뿐이다.
func test_bot_keeps_shooting_semi_automatic_weapons() -> String:
	for id: int in [SHOTGUN, SNIPER, PISTOL]:
		var bot := CombatBot.new(11)
		var distance := 6.0 if id == SHOTGUN else 14.0
		var view := _view(id, Vector3(0.0, 0.0, -distance))
		var shots := 0
		var cooldown := 0.0
		var was_down := false
		for tick in 480:
			view.ready = cooldown <= 0.0
			var cmd := _step(bot, view)
			var down := cmd.has(InputCmd.FIRE)
			if down and not was_down and view.ready:
				shots += 1
				cooldown = float(view.weapon.get("fire_interval"))
			was_down = down
			cooldown -= TICK
		if shots < 5:
			return "%s: %d shots in 8 s at a standing enemy" % [view.weapon.get("display_name"), shots]
	return ""


func test_bot_fires_rifle_in_bursts_at_range() -> String:
	var bot := CombatBot.new(5)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -28.0))
	var held := 0
	var longest := 0
	var pulls := 0
	for tick in 600:
		if _step(bot, view).has(InputCmd.FIRE):
			pulls += int(held == 0)
			held += 1
			longest = maxi(longest, held)
		else:
			held = 0
	if pulls < 4 or longest > 90:
		return "at 28 m: %d bursts, longest %.1f s" % [pulls, longest * TICK]
	return ""


## 탄창이 반 넘게 비었고 주위가 조용하면 미리 장전한다. 싸우는 중에는 하지 않는다.
func test_bot_reloads_early_when_it_is_quiet() -> String:
	var bot := CombatBot.new(6)
	var view := _view(RIFLE)
	view.ammo = 10
	view.primary_ammo = 10
	var reloaded := false
	for tick in 150:
		reloaded = reloaded or _step(bot, view).has(InputCmd.RELOAD)
	if not reloaded:
		return "10 of 30 rounds left and nobody around, but no reload"
	bot = CombatBot.new(6)
	view = _view(RIFLE, Vector3(0.0, 0.0, -12.0))
	for tick in 30:
		_step(bot, view)
	view.ammo = 10
	view.primary_ammo = 10
	for tick in 150:
		if _step(bot, view).has(InputCmd.RELOAD):
			return "reloaded with 10 rounds left in front of an enemy"
	return ""


func test_empty_magazine_near_an_enemy_draws_the_pistol() -> String:
	var bot := CombatBot.new(6)
	var view := _view(RIFLE, Vector3(0.0, 0.0, -8.0))
	view.sidearm = Armory.WEAPONS[PISTOL]
	view.sidearm_ammo = 12
	view.ammo = 0
	view.primary_ammo = 0
	view.ready = false
	var cmd: InputCmd
	for tick in 60:
		cmd = _step(bot, view)
	return "" if cmd.weapon == 1 else "empty rifle at 8 m, but the bot kept it in hand"


## 무기의 알맞은 거리는 번호가 아니라 능력치에서 나온다.
func test_weapon_behaviour_comes_from_the_data() -> String:
	var wanted := {
		RIFLE: WeaponSense.Style.SPRAY, 1: WeaponSense.Style.SPRAY,
		SHOTGUN: WeaponSense.Style.SCATTER, SNIPER: WeaponSense.Style.SCOPE,
		PISTOL: WeaponSense.Style.TAP, KNIFE: WeaponSense.Style.BLADE,
	}
	for id: int in wanted:
		var sense: WeaponSense = WeaponSense.of(Armory.WEAPONS[id])
		if sense.style != wanted[id]:
			return "weapon %d got style %d, wanted %d" % [id, sense.style, wanted[id]]
	var gun: Resource = Armory.WEAPONS[RIFLE].duplicate()
	gun.set("magazine_size", 75)
	if WeaponSense.of(gun).style != WeaponSense.Style.SUPPORT:
		return "a 75-round automatic should be used as a support weapon"
	gun = Armory.WEAPONS[RIFLE].duplicate()
	gun.set("automatic", false)
	gun.set("fire_interval", 0.21)
	if WeaponSense.of(gun).style != WeaponSense.Style.TAP:
		return "a semi-automatic rifle should be tapped"
	var smg: WeaponSense = WeaponSense.of(Armory.WEAPONS[1])
	var rifle: WeaponSense = WeaponSense.of(Armory.WEAPONS[RIFLE])
	if smg.far >= rifle.far or WeaponSense.of(Armory.WEAPONS[SHOTGUN]).far >= smg.far:
		return "shotgun, SMG and rifle should like growing distances"
	return ""


## 산탄총은 다가가고, 소총은 코앞의 적에게서 물러나고, 저격총은 자리를 지킨다.
func test_bot_moves_to_the_range_of_its_weapon() -> String:
	var forward := {}
	for case: Array in [["shotgun", SHOTGUN, 13.0], ["rifle", RIFLE, 4.0], ["sniper", SNIPER, 35.0]]:
		var bot := CombatBot.new(12)
		var view := _view(case[1], Vector3(0.0, 0.0, -case[2]))
		var sum := 0.0
		for tick in 180:
			sum -= _step(bot, view).move.y
		forward[case[0]] = sum / 180.0
	if forward["shotgun"] < 0.5:
		return "shotgun at 13 m should close in, forward %.2f" % forward["shotgun"]
	if forward["rifle"] > -0.2:
		return "rifle at 4 m should back off, forward %.2f" % forward["rifle"]
	if absf(forward["sniper"]) > 0.2:
		return "sniper at 35 m should hold its spot, forward %.2f" % forward["sniper"]
	return ""


## 한 발이 귀한 총은 겨눠졌을 때만 쏜다: 40 m 밖의 적에게 방아쇠를 당기는 순간의 조준이 소총보다 가깝다.
func test_a_sniper_waits_for_the_shot() -> String:
	var gaps := {}
	for id: int in [RIFLE, SNIPER]:
		var sum := 0.0
		var shots := 0
		for number in 6:
			var bot := CombatBot.new(40 + number)
			var view := _view(id, Vector3(0.0, 0.0, -40.0))
			for tick in 360:
				if _step(bot, view).has(InputCmd.FIRE):
					sum += bot.aim.off_target
					shots += 1
		if shots == 0:
			return "weapon %d never fired at an enemy 40 m away" % id
		gaps[id] = sum / shots
	if gaps[SNIPER] > gaps[RIFLE] * 0.8:
		return "off by %.3f with the sniper, %.3f with the rifle" % [gaps[SNIPER], gaps[RIFLE]]
	return ""


## 칼(칼전 규칙)을 든 봇은 달려가서 휘두른다.
func test_knife_bot_charges_and_swings() -> String:
	var bot := CombatBot.new(9)
	var view := _view(KNIFE, Vector3(0.0, 0.0, -12.0))
	view.enemies[0][4] = false
	for tick in 420:
		var cmd := _step(bot, view)
		var way := Vector3(cmd.move.x, 0.0, cmd.move.y).rotated(Vector3.UP, cmd.yaw)
		view.velocity = way * (7.5 if cmd.has(InputCmd.SPRINT) else 5.0)
		view.feet += view.velocity * TICK
		view.eye = view.feet + Vector3.UP * 1.6
		var distance := view.feet.distance_to(view.enemies[0][1])
		if cmd.has(InputCmd.MELEE):
			return "" if distance < 2.6 else "swung the knife from %.1f m" % distance
	return "7 s, and the knife bot has not reached an enemy 12 m away"


## 산탄이 흩어지는 거리에서는 권총을 꺼내 쏘며 다가가고, 붙으면 산탄총으로 돌아온다.
func test_shotgun_bot_uses_the_pistol_beyond_its_range() -> String:
	var bot := CombatBot.new(6)
	var view := _view(SHOTGUN, Vector3(0.0, 0.0, -19.0))
	view.sidearm = Armory.WEAPONS[PISTOL]
	view.sidearm_ammo = 12
	var cmd: InputCmd
	for tick in 90:
		cmd = _step(bot, view)
	if cmd.weapon != 1:
		return "an enemy at 19 m, but the shotgun stayed in hand"
	view.slot = 1
	view.weapon = view.sidearm
	var forward := 0.0
	var shots := 0
	for tick in 120:
		cmd = _step(bot, view)
		forward -= cmd.move.y
		shots += int(cmd.has(InputCmd.FIRE))
	if forward < 40.0 or shots == 0:
		return "with the pistol out it should advance and shoot: forward %.0f, %d shots" % [
			forward, shots]
	view.enemies[0][1] = Vector3(0.0, 0.0, -7.0)
	for tick in 30:
		cmd = _step(bot, view)
	return "" if cmd.weapon == 0 else "at 7 m the shotgun should come back"


## 등을 보인 코앞의 적과, 저격총을 든 채 만난 코앞의 적은 개머리판으로 친다.
func test_bots_strike_enemies_within_arms_reach() -> String:
	for weapon: int in [RIFLE, SNIPER]:
		var bot := CombatBot.new(9)
		bot.skill.courage = 0.9
		var view := _view(weapon, Vector3(0.0, 0.0, -4.0))
		view.enemies[0][4] = weapon == SNIPER
		var struck := false
		for tick in 120:
			var cmd := _step(bot, view)
			var way := Vector3(cmd.move.x, 0.0, cmd.move.y).rotated(Vector3.UP, cmd.yaw)
			view.velocity = way * 5.0
			view.feet += view.velocity * TICK
			view.eye = view.feet + Vector3.UP * 1.6
			struck = struck or cmd.has(InputCmd.MELEE)
		if not struck:
			return "weapon %d never struck an enemy 4 m away" % weapon
	return ""


## 겹쳐 선 두 사람은 서로 못 맞힌다(가슴이 눈 바로 아래에 있다). 팔 길이만큼 물러나 몸을 겨눈다.
func test_a_knife_bot_keeps_an_arms_length() -> String:
	var bot := CombatBot.new(3)
	var view := _view(KNIFE, Vector3(0.0, 0.0, -0.4))
	bot.skill.head = 1.0
	var back := 0
	var cmd: InputCmd
	for tick in 90:
		cmd = _step(bot, view)
		back += int(cmd.move.y > 0.5)
	if back < 45:
		return "standing inside the enemy, but only %d of 90 ticks back" % back
	view.enemies[0][1] = Vector3(0.0, 0.0, -1.4)
	for tick in 60:
		cmd = _step(bot, view)
	return "" if cmd.pitch < -0.2 else "a blade should aim at the body, pitch %.2f" % cmd.pitch


## 칼을 들고 다가오는 적에게는 달려들지 않고, 쏘면서 물러난다.
func test_bots_back_away_from_a_knife() -> String:
	for weapon: int in [RIFLE, SHOTGUN]:
		var bot := CombatBot.new(9)
		bot.skill.courage = 0.9
		var view := _view(weapon, Vector3(0.0, 0.0, -4.0))
		view.enemies[0][4] = false
		view.enemies[0][7] = true
		var back := 0.0
		var shots := 0
		for tick in 90:
			var cmd := _step(bot, view)
			back += cmd.move.y
			shots += int(cmd.has(InputCmd.FIRE))
		if back < 30.0 or shots == 0:
			return "weapon %d against a knife: %.0f steps back, %d shots" % [weapon, back, shots]
	return ""


## 숨은 적에게 던질 때 잘하는 봇은 신관을 태워, 떨어진 뒤 1초 안에 터지게 한다.
func test_good_bots_cook_their_grenades() -> String:
	for level: String in ["easy", "veteran"]:
		var cooked := 0
		var throws := 0
		for number in 30:
			var bot := CombatBot.new(number)
			bot.set_difficulty(level)
			var view := _view(RIFLE, Vector3(0.0, 0.0, -16.0))
			view.frags = 2
			for tick in 500:
				if tick == 330:
					view.enemies.clear()
				var held := 0
				while _step(bot, view).has(InputCmd.GRENADE):
					held += 1
				if held > 0:
					throws += 1
					cooked += int(held * TICK > 0.8)
					break
		if throws < 5:
			return "%s bots threw only %d grenades at a hidden enemy" % [level, throws]
		var share := float(cooked) / throws
		if level == "easy" and share > 0.6 or level == "veteran" and share < 0.7:
			return "%s bots cooked %d of %d grenades" % [level, cooked, throws]
	return ""
