extends RefCounted
## 봇 테스트가 함께 쓰는 도구: 봇이 아는 것(BotView)을 손으로 채우고 한 틱씩 돌린다.

const InputCmd := preload("res://game/player/input_cmd.gd")
const Armory := preload("res://game/weapons/armory.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const TICK := 1.0 / 60.0
const RIFLE := 0
const SHOTGUN := 2
const SNIPER := 3
const PISTOL := 4
const KNIFE := 5
const ENEMY := 7


## 봇이 아는 것 하나: 원점에 서서 -z를 보고 있다. enemy를 주면 그 자리에 보이는 적.
func _view(weapon: int, enemy := Vector3.INF) -> BotView:
	var view := BotView.new()
	view.weapon = Armory.WEAPONS[weapon]
	view.ammo = int(view.weapon.get("magazine_size"))
	view.primary_ammo = view.ammo
	if enemy != Vector3.INF:
		view.enemies = [[ENEMY, enemy, Vector3.ZERO, 1.15, true, false, false, false]]
	return view


func _step(bot: CombatBot, view: BotView) -> InputCmd:
	view.now += TICK
	return bot.make_cmd(view)
