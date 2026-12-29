extends RefCounted
## 커스텀 게임 규칙(Call of Duty의 사설 경기 규칙). 규칙마다 고를 수 있는 값의 목록이 있고,
## 고른 번호만 들고 있는 순수 데이터다. 화면, 서버, 클라이언트 예측, 봇이 모두 이것을 읽는다.
## 아무것도 바꾸지 않으면(기본값) 원래 경기와 똑같다.
## 규칙을 글자로 줄인 공유 코드는 game/match/custom_code.gd가 만들고 읽는다. 코드에는 값의 번호가
## 들어가므로 값 목록의 순서를 바꾸면 예전 코드가 다른 뜻이 된다. 새 값은 뒤에만 붙인다.
## A~Z를 다 써서, 더한 규칙은 숫자 글자(0~9)를 쓴다. 그것도 다 썼으므로 다음 규칙은 코드의 형식을 바꿔야 한다.
## 뒤에 붙인 값이 크기 차례가 아닌 규칙(SORTED)은 화면에서 넘길 때 크기 차례로 넘긴다.

const BotSkill := preload("res://game/bots/bot_skill.gd")
const GROUPS := ["MATCH", "PLAYERS", "COMBAT", "WEAPONS"]
## 무제한 수류탄으로 보는 수.
const ENDLESS := 99
## 한 판의 최대 인원(나 포함). 넘치면 적 봇을 줄인다.
const MAX_PARTICIPANTS := 12

## 규칙 목록. 각 항목은 [이름, 공유 코드 글자, 묶음, 화면 이름, 값, 보일 글자, 기본 번호].
const FIELDS := [
	["mode", "A", "MATCH", "Game mode",
		["tdm", "dom", "kc", "hp", "ffa", "gun", "surv", "inf", "elim", "bomb"],
		["TEAM DEATHMATCH", "DOMINATION", "KILL CONFIRMED", "HARDPOINT", "FREE-FOR-ALL",
			"GUN GAME", "SURVIVAL", "INFECTED", "ELIMINATION", "SEARCH & DESTROY"], 0],
	["map", "B", "MATCH", "Map",
		["depot", "compound", "outpost", "harbor", "refinery"],
		["DEPOT", "COMPOUND", "OUTPOST", "HARBOR", "REFINERY"], 0],
	["score", "C", "MATCH", "Score limit",
		[0, 5, 10, 15, 20, 25, 30, 40, 50, 75, 100, 150, 200, 250, 1, 2, 3, 4, 6],
		["DEFAULT", "5", "10", "15", "20", "25", "30", "40", "50", "75", "100", "150", "200",
			"250", "1", "2", "3", "4", "6"], 0],
	["time", "D", "MATCH", "Time limit",
		[120, 180, 300, 600, 900, 1200],
		["2 MIN", "3 MIN", "5 MIN", "10 MIN", "15 MIN", "20 MIN"], 3],
	["rotate", "K", "MATCH", "Next match map", [true, false], ["NEXT IN LIST", "SAME MAP"], 0],
	["allies", "E", "PLAYERS", "Friendly bots",
		[0, 1, 2, 3, 4, 5], ["0", "1", "2", "3", "4", "5"], 2],
	["enemies", "F", "PLAYERS", "Enemy bots",
		[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11],
		["1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11"], 2],
	["difficulty", "G", "PLAYERS", "Bot difficulty",
		["easy", "normal", "hard", "veteran", "mixed"],
		["EASY", "NORMAL", "HARD", "VETERAN", "MIXED"], 1],
	["respawn", "I", "PLAYERS", "Respawn delay",
		[0.5, 1.5, 3.0, 5.0, 8.0], ["INSTANT", "1.5 S", "3 S", "5 S", "8 S"], 2],
	["lives", "J", "PLAYERS", "Lives",
		[0, 1, 2, 3, 5, 10, 15], ["UNLIMITED", "1", "2", "3", "5", "10", "15"], 0],
	["speed", "O", "PLAYERS", "Move speed",
		[0.75, 1.0, 1.25, 1.5], ["75 %", "100 %", "125 %", "150 %"], 1],
	["gravity", "P", "PLAYERS", "Gravity",
		[1.0, 0.65, 0.4], ["NORMAL", "LOW", "MOON"], 0],
	["health", "L", "COMBAT", "Health",
		[30, 50, 100, 150, 200, 300], ["30", "50", "100", "150", "200", "300"], 2],
	["regen", "M", "COMBAT", "Health regeneration",
		["off", "slow", "normal", "fast"], ["OFF", "SLOW", "NORMAL", "FAST"], 2],
	["heal", "N", "COMBAT", "Heal on kill",
		[0, 25, 50, 1000], ["OFF", "+25", "+50", "FULL"], 0],
	["damage", "R", "COMBAT", "Weapon damage",
		[0.5, 0.75, 1.0, 1.5, 2.0, 100.0], ["50 %", "75 %", "100 %", "150 %", "200 %",
			"ONE SHOT"], 2],
	["headshots", "S", "COMBAT", "Headshots only", [false, true], ["OFF", "ON"], 0],
	["friendly", "H", "COMBAT", "Friendly fire", [false, true], ["OFF", "ON"], 0],
	["protection", "Q", "COMBAT", "Spawn protection",
		[0.0, 1.5, 3.0, 5.0], ["OFF", "1.5 S", "3 S", "5 S"], 1],
	["hud", "Z", "COMBAT", "HUD", ["full", "hardcore"], ["FULL", "HARDCORE"], 0],
	["weapons", "T", "WEAPONS", "Weapons",
		["all", "rifle", "smg", "shotgun", "sniper", "pistol", "knife", "random", "dmr", "lmg"],
		["YOUR LOADOUT", "RIFLES ONLY", "SMGS ONLY", "SHOTGUNS ONLY", "SNIPERS ONLY",
			"PISTOLS ONLY", "KNIVES ONLY", "RANDOM EACH LIFE", "MARKSMAN RIFLES ONLY",
			"MACHINE GUNS ONLY"], 0],
	["ammo", "U", "WEAPONS", "Ammunition",
		["normal", "bottomless", "one"], ["NORMAL", "NO RELOAD", "ONE IN THE CHAMBER"], 0],
	["recoil", "V", "WEAPONS", "Recoil", [0.0, 0.5, 1.0], ["NONE", "HALF", "NORMAL"], 2],
	["frags", "W", "WEAPONS", "Frag grenades",
		[0, 1, 2, 4, ENDLESS], ["0", "1", "2", "4", "UNLIMITED"], 2],
	["flashes", "X", "WEAPONS", "Flashbangs",
		[0, 1, 2, 4, ENDLESS], ["0", "1", "2", "4", "UNLIMITED"], 1],
	["streaks", "Y", "WEAPONS", "Killstreaks", [false, true], ["OFF", "ON"], 1],
	["capture", "0", "MATCH", "Objective pace",
		[1.0, 0.5, 2.0], ["NORMAL", "SLOW", "FAST"], 0],
	["ally_skill", "1", "PLAYERS", "Friendly bot difficulty",
		["same", "easy", "normal", "hard", "veteran"],
		["SAME AS ENEMIES", "EASY", "NORMAL", "HARD", "VETERAN"], 0],
	["radar", "2", "COMBAT", "Enemies on minimap",
		["uav", "always", "never"], ["WITH UAV", "ALWAYS", "NEVER"], 0],
	["drain", "3", "COMBAT", "Life steal",
		[0.0, 0.25, 0.5, 1.0], ["OFF", "25 % OF DAMAGE", "50 % OF DAMAGE", "ALL DAMAGE"], 0],
	["refill", "4", "WEAPONS", "Grenade refill",
		[0.0, 30.0, 15.0, 8.0], ["OFF", "EVERY 30 S", "EVERY 15 S", "EVERY 8 S"], 0],
	["streak_cost", "5", "WEAPONS", "Killstreak cost",
		[0, -1, 2], ["NORMAL", "ONE KILL LESS", "TWO KILLS MORE"], 0],
	["round_time", "6", "MATCH", "Round time",
		[45, 60, 90, 120, 180], ["45 S", "60 S", "90 S", "2 MIN", "3 MIN"], 2],
	["fuse", "7", "MATCH", "Bomb timer",
		[20, 30, 45, 60], ["20 S", "30 S", "45 S", "60 S"], 2],
	["swap", "8", "MATCH", "Swap sides",
		[1, 2, 3, 0], ["EVERY ROUND", "EVERY 2 ROUNDS", "EVERY 3 ROUNDS", "NEVER"], 2],
	["carriers", "9", "PLAYERS", "First infected",
		[0, 1, 2, 3, 4], ["BY PLAYER COUNT", "1", "2", "3", "4"], 0],
]
## 값이 크기 차례로 적혀 있지 않은 규칙.
const SORTED := ["score"]
## 방식마다 뜻이 없는 규칙.
const IDLE := {
	"ffa": ["allies", "ally_skill", "friendly"],
	"gun": ["allies", "ally_skill", "friendly", "score", "weapons", "ammo"],
	"surv": ["rotate"],
	"inf": ["allies", "ally_skill", "friendly", "score", "lives"],
	"elim": ["lives", "respawn"],
	"bomb": ["lives", "respawn"],
}
## 몇 방식에서만 뜻이 있는 규칙.
const ONLY := {
	"capture": ["dom", "hp", "bomb"], "round_time": ["elim", "bomb"], "fuse": ["bomb"],
	"swap": ["bomb"], "carriers": ["inf"],
}
## 체력 회복: [맞은 뒤 기다리는 시간(초), 초당 회복량].
const REGEN := {
	"off": [1.0e9, 0.0], "slow": [8.0, 15.0], "normal": [5.0, 25.0], "fast": [2.0, 50.0],
}

## 이름 -> FIELDS의 줄. 규칙은 틱마다 여러 번 읽으므로 목록을 훑지 않는다.
static var _rows := {}

## 이 규칙이 커스텀 게임에서 왔는지. 공개 경기(기본값)는 꺼져 있고, 서버는 켜진 것만 알린다.
var custom := false
var _index := {}
## 이름 -> 지금 값. 규칙은 틱마다 여러 번 읽으므로 한 번 찾은 값을 기억한다.
var _values := {}


func _init() -> void:
	for item: Array in FIELDS:
		_index[item[0]] = int(item[6])


static func field(key: String) -> Array:
	if _rows.is_empty():
		for item: Array in FIELDS:
			_rows[item[0]] = item
	return _rows.get(key, [])


static func fields_in(group: String) -> Array:
	return FIELDS.filter(func(item: Array) -> bool: return item[2] == group)


func value(key: String) -> Variant:
	var known: Variant = _values.get(key)
	if known == null:
		known = field(key)[4][index_of(key)]
		_values[key] = known
	return known


func label(key: String) -> String:
	return str(field(key)[5][index_of(key)])


func index_of(key: String) -> int:
	return int(_index[key])


func is_default(key: String) -> bool:
	return index_of(key) == int(field(key)[6])


func set_index(key: String, index: int) -> void:
	_index[key] = clampi(index, 0, (field(key)[4] as Array).size() - 1)
	_values.clear()
	_fit_players()


## 값으로 정한다. 목록에 없는 값이면 그대로 둔다. 바꿨으면 true.
func set_value(key: String, wanted: Variant) -> bool:
	var found := (field(key)[4] as Array).find(wanted)
	if found >= 0:
		set_index(key, found)
	return found >= 0


## 다음(step 1) 또는 이전(-1) 값으로. 끝에서는 처음으로 돌아간다.
func step(key: String, by: int) -> void:
	var order := order_of(key)
	set_index(key, order[posmod(order.find(index_of(key)) + by, order.size())])


## 화면에서 넘기는 차례(값의 번호들).
static func order_of(key: String) -> Array:
	var values: Array = field(key)[4]
	var order := range(values.size())
	if key in SORTED:
		order.sort_custom(func(a: int, b: int) -> bool: return values[a] < values[b])
	return order


## 이 방식에서 뜻이 있는 규칙인지(없으면 화면에서 흐리게 하고 눌리지 않게 한다).
func applies(key: String) -> bool:
	if key == "streak_cost":
		return bool(value("streaks"))
	var mode := str(value("mode"))
	if ONLY.has(key):
		return mode in ONLY[key]
	return not (IDLE.get(mode, []) as Array).has(key)


## 모두가 적인 방식(개인전, 건 게임).
func is_solo() -> bool:
	return str(value("mode")) in ["ffa", "gun"]


func friendly_fire() -> bool:
	return bool(value("friendly")) and applies("friendly")


func max_health() -> float:
	return float(value("health"))


func regen() -> Array:
	return REGEN[str(value("regen"))]


## 죽은 뒤 다시 살아날 수 있는 횟수. 음수면 제한이 없다.
func spare_lives() -> int:
	var lives := int(value("lives")) if applies("lives") else 0
	return lives - 1 if lives > 0 else -1


## 봇의 난이도. 섞기(mixed)면 번호마다 다르고, 우리 편 봇은 따로 정할 수 있다.
func bot_difficulty(index: int, ally := false) -> String:
	var level := str(value("ally_skill")) if ally and applies("ally_skill") else "same"
	if level == "same":
		level = str(value("difficulty"))
	return BotSkill.mixed(index) if level == "mixed" else level


func bot_total() -> int:
	return int(value("enemies")) + (int(value("allies")) if applies("allies") else 0)


func copy() -> RefCounted:
	var made: RefCounted = get_script().new()
	made.set("custom", custom)
	made.set("_index", _index.duplicate())
	return made


## 기본값과 다른 규칙의 [화면 이름, 고른 값] 목록(규칙 요약).
func changes() -> Array:
	var rows: Array = []
	for item: Array in FIELDS:
		if not item[0] in ["mode", "map"] and not is_default(item[0]) and applies(item[0]):
			rows.append([str(item[3]), label(item[0])])
	return rows


## 나까지 세어 MAX_PARTICIPANTS를 넘지 않게 적 봇을 줄인다.
func _fit_players() -> void:
	var room := MAX_PARTICIPANTS - 1 - (int(value("allies")) if applies("allies") else 0)
	_index["enemies"] = mini(index_of("enemies"), room - 1)
	_values.clear()
