extends RefCounted
## 커스텀 게임의 미리 만든 규칙. 화면에서 고르면 그 규칙으로 채워지고, 거기서 더 바꿀 수 있다.
## 각 항목은 [이름, 아이콘(ui_style.gd의 ICONS), 한 줄 설명, 규칙(custom_rules.gd의 이름 -> 값)].

const CustomRules := preload("res://game/match/custom_rules.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const PRESETS := [
	["FREE-FOR-ALL", "person-rifle", "No teams. First to 20 kills wins",
		{"mode": "ffa", "enemies": 7, "score": 20}],
	["GUN GAME", "ranking-star", "Every kill hands you the next weapon. Finish with the knife",
		{"mode": "gun", "enemies": 7, "map": "compound", "streaks": false,
			"frags": 0, "flashes": 0, "respawn": 1.5}],
	["SURVIVAL", "shield-halved", "Hold out for 10 waves. Every wave fights differently",
		{"mode": "surv", "allies": 2, "ally_skill": "hard", "enemies": 8, "lives": 5,
			"map": "outpost", "time": 1200, "health": 200, "regen": "fast", "heal": 25}],
	["ONE IN THE CHAMBER", "bullseye", "One bullet, one kill, one more bullet. Fifteen lives",
		{"mode": "ffa", "enemies": 7, "map": "compound", "weapons": "pistol", "ammo": "one",
			"damage": 100.0, "lives": 15, "frags": 0, "flashes": 0, "streaks": false,
			"score": 50}],
	["HARDCORE", "skull", "30 health, no regeneration, friendly fire, minimal HUD",
		{"mode": "tdm", "allies": 5, "enemies": 6, "health": 30, "regen": "off", "respawn": 5.0,
			"friendly": true, "hud": "hardcore"}],
	["HEADHUNTERS", "crosshairs", "Only headshots count",
		{"mode": "tdm", "allies": 3, "enemies": 4, "headshots": true, "damage": 1.5, "frags": 0,
			"flashes": 2}],
	["MOON SNIPERS", "location-crosshairs", "One-shot rifles in low gravity",
		{"mode": "ffa", "enemies": 7, "map": "refinery", "weapons": "sniper", "gravity": 0.4,
			"damage": 100.0, "recoil": 0.5, "frags": 0, "flashes": 0, "score": 25}],
	["SHOTGUN RUSH", "burst", "Fast, close and loud. Kills heal you",
		{"mode": "kc", "allies": 4, "enemies": 5, "map": "compound", "weapons": "shotgun",
			"speed": 1.25, "heal": 50, "respawn": 1.5}],
	["KNIFE FIGHT", "hand-fist", "No guns allowed",
		{"mode": "ffa", "enemies": 9, "map": "compound", "weapons": "knife", "speed": 1.25,
			"frags": 0, "flashes": 1, "streaks": false, "respawn": 1.5, "score": 40}],
	["ACTION MOVIE", "bomb", "No reloading, unlimited grenades, 150 health",
		{"mode": "dom", "allies": 5, "enemies": 6, "map": "harbor", "ammo": "bottomless",
			"frags": 99, "flashes": 99, "health": 150, "regen": "fast", "respawn": 1.5}],
	["INFECTED", "person-running", "The fallen join the hunters. Be the last one standing",
		{"mode": "inf", "enemies": 11, "map": "harbor", "time": 120, "streaks": false,
			"difficulty": "mixed", "respawn": 3.0, "frags": 1, "protection": 0.0,
			"health": 150}],
	["ELIMINATION", "users", "One life per round. First team to win four rounds",
		{"mode": "elim", "allies": 3, "enemies": 4, "map": "depot", "streaks": false,
			"frags": 1}],
	["DODGEBALL", "rotate", "Knives and an endless supply of grenades",
		{"mode": "tdm", "allies": 4, "enemies": 5, "map": "depot", "weapons": "knife", "score": 40,
			"frags": 2, "flashes": 1, "refill": 8.0, "respawn": 1.5, "streaks": false}],
	["VAMPIRES", "heart-pulse", "No healing. Take health from the enemy by hurting them",
		{"mode": "tdm", "allies": 4, "enemies": 5, "map": "refinery", "regen": "off",
			"drain": 0.5, "speed": 1.25, "health": 150}],
	["QUICK HILLS", "bolt", "Hills move twice as often and killstreaks come early",
		{"mode": "hp", "allies": 5, "enemies": 6, "map": "outpost", "capture": 2.0,
			"streak_cost": -1, "respawn": 1.5, "score": 100, "difficulty": "mixed"}],
]


static func rules(index: int) -> CustomRules:
	return build(PRESETS[index][3])


## 이름 -> 값 사전으로 규칙을 만든다. 적힌 것 말고는 기본값이다.
static func build(values: Dictionary) -> CustomRules:
	var made := CustomRules.new()
	made.custom = true
	for key: String in values:
		made.set_value(key, values[key])
	return made


## 화면에 보일 이름: 미리 만든 규칙이면 그 이름, 아니면 방식과 CUSTOM.
static func title_of(wanted: CustomRules) -> String:
	var found := find(wanted)
	return str(PRESETS[found][0]) if found >= 0 else "CUSTOM %s" % wanted.label("mode").to_upper()


## 같은 규칙인 미리 만든 규칙의 번호. 없으면 -1(직접 바꾼 규칙).
static func find(wanted: CustomRules) -> int:
	var code := CustomCode.encode(wanted)
	for index in PRESETS.size():
		if CustomCode.encode(rules(index)) == code:
			return index
	return -1
