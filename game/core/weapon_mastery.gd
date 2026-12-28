extends RefCounted
## 무기 레벨과 위장 무늬. 무기마다 그 무기로 낸 킬이 쌓여 레벨이 오르고, 레벨마다 위장이 풀린다.
## 여기에는 규칙과 색(데이터)만 있다. 총에 입히는 일은 그리는 쪽이 camo_of와 CAMOS의 색으로 한다.
## 쌓인 경험치는 전적(game/match/career.gd)에 무기마다 저장한다.

const Settings := preload("res://game/core/settings.gd")
## 금색(25)까지가 한 총을 익힌 것이고(약 200킬), 그 위의 둘은 그 총만 오래 쓴 사람의 것이다(약 350킬).
const MAX_LEVEL := 35
const KILL_XP := 100
const HEADSHOT_XP := 50
const FIRST_SPAN := 300
const SPAN_STEP := 60
## 고른 위장의 이름(무기 번호마다).
const CAMO_KEY := "loadout/camo_%d"
const PLAIN := "none"
## 위장: 이름 -> [화면 이름, 풀리는 무기 레벨, 무늬, 색 셋(바탕, 둘째, 강조), 금속 느낌, 거칠기].
## 무늬: solid(한 색), splinter(각진 조각), stripes(줄), digital(네모 점), waves(물결), hex(육각형).
const CAMOS := {
	"desert": ["DESERT", 2, "waves",
		[Color(0.72, 0.6, 0.42), Color(0.55, 0.43, 0.28), Color(0.84, 0.74, 0.57)], 0.0, 0.85],
	"woodland": ["WOODLAND", 4, "waves",
		[Color(0.24, 0.3, 0.17), Color(0.32, 0.23, 0.14), Color(0.1, 0.12, 0.08)], 0.0, 0.85],
	"arctic": ["ARCTIC", 6, "splinter",
		[Color(0.86, 0.89, 0.92), Color(0.6, 0.67, 0.74), Color(0.36, 0.43, 0.5)], 0.0, 0.7],
	"urban": ["URBAN", 8, "digital",
		[Color(0.42, 0.44, 0.47), Color(0.24, 0.25, 0.28), Color(0.66, 0.68, 0.7)], 0.0, 0.75],
	"tiger": ["TIGER", 10, "stripes",
		[Color(0.85, 0.45, 0.1), Color(0.09, 0.07, 0.06), Color(0.95, 0.72, 0.35)], 0.0, 0.6],
	"ocean": ["OCEAN", 12, "waves",
		[Color(0.06, 0.24, 0.38), Color(0.1, 0.48, 0.6), Color(0.62, 0.86, 0.88)], 0.1, 0.5],
	"crimson": ["CRIMSON", 14, "splinter",
		[Color(0.45, 0.04, 0.06), Color(0.12, 0.02, 0.03), Color(0.85, 0.2, 0.16)], 0.2, 0.45],
	"toxic": ["TOXIC", 16, "hex",
		[Color(0.1, 0.13, 0.1), Color(0.45, 0.9, 0.15), Color(0.8, 1.0, 0.4)], 0.2, 0.4],
	"midnight": ["MIDNIGHT", 18, "hex",
		[Color(0.05, 0.05, 0.12), Color(0.2, 0.14, 0.42), Color(0.55, 0.42, 0.95)], 0.4, 0.35],
	"chrome": ["CHROME", 21, "solid",
		[Color(0.82, 0.84, 0.87), Color(0.82, 0.84, 0.87), Color(1.0, 1.0, 1.0)], 1.0, 0.15],
	"gold": ["GOLD", 25, "solid",
		[Color(1.0, 0.74, 0.28), Color(1.0, 0.74, 0.28), Color(1.0, 0.9, 0.6)], 1.0, 0.22],
	"obsidian": ["OBSIDIAN", 30, "splinter",
		[Color(0.03, 0.03, 0.04), Color(0.1, 0.1, 0.13), Color(1.0, 0.45, 0.1)], 0.7, 0.18],
	"aurora": ["AURORA", 35, "waves",
		[Color(0.05, 0.1, 0.25), Color(0.1, 0.85, 0.6), Color(0.75, 0.35, 1.0)], 0.8, 0.2],
}


static func kill_xp(headshot: bool) -> int:
	return KILL_XP + (HEADSHOT_XP if headshot else 0)


## level에 처음 도달하는 누적 무기 경험치.
static func level_start(level: int) -> int:
	var steps := clampi(level, 1, MAX_LEVEL) - 1
	return FIRST_SPAN * steps + SPAN_STEP * steps * (steps - 1) / 2


static func level_for(xp: int) -> int:
	var level := 1
	while level < MAX_LEVEL and xp >= level_start(level + 1):
		level += 1
	return level


## 지금 레벨 안에서의 진행: [쌓은 양, 필요한 양]. 최고 레벨이면 [0, 0].
static func progress(xp: int) -> Array:
	var level := level_for(xp)
	if level >= MAX_LEVEL:
		return [0, 0]
	return [xp - level_start(level), level_start(level + 1) - level_start(level)]


## 이 레벨까지 풀린 위장의 이름들(풀리는 차례대로).
static func unlocked_camos(level: int) -> Array:
	return CAMOS.keys().filter(func(id: String) -> bool: return int(CAMOS[id][1]) <= level)


## before 레벨에서 after 레벨로 오르며 새로 풀린 위장들.
static func gained(before: int, after: int) -> Array:
	return CAMOS.keys().filter(func(id: String) -> bool:
		return int(CAMOS[id][1]) > before and int(CAMOS[id][1]) <= after)


## 다음에 풀릴 위장: {id, title, level, xp_left}. 다 풀었으면 빈 사전.
static func next_camo(xp: int) -> Dictionary:
	var level := level_for(xp)
	for id: String in CAMOS:
		var needed := int(CAMOS[id][1])
		if needed > level:
			return {"id": id, "title": CAMOS[id][0], "level": needed,
				"xp_left": level_start(needed) - xp}
	return {}


## 고른 위장의 이름. 고르지 않았거나 level이 모자라면 PLAIN.
static func camo_of(weapon_id: int, level: int) -> String:
	var chosen := str(Settings.read(CAMO_KEY % weapon_id, PLAIN))
	return chosen if unlocked_camos(level).has(chosen) else PLAIN


static func choose_camo(weapon_id: int, camo: String) -> void:
	Settings.write(CAMO_KEY % weapon_id, camo)
