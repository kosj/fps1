extends RefCounted
## 성장 규칙: 경험치(XP)로 레벨이 오르고, 레벨마다 하나나 둘씩(REWARDS) 무기, 부착물, 장식, 칭호, 명함이
## 풀린다. 칭호와 명함은 함께 하는 사람에게도 보인다(calling_card.gd).
## 무기마다의 레벨과 위장 무늬는 weapon_mastery.gd, 도전 과제는 game/match/challenges.gd에 있다.
## 계정이 없으므로 기기마다 따로 쌓이고 설정 파일에 저장한다. 서버는 검사하지 않는다.

const Settings := preload("res://game/core/settings.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const XP_KEY := "progress/xp"
const KILL_XP := 100
const HEADSHOT_XP := 50
## 킬 컨펌드: 적 군번줄(Modern Warfare 2019 기준 75)과 아군 군번줄.
const CONFIRM_XP := 75
const DENY_XP := 50
## 점령전: 거점을 점령한 순간 그 안에 있던 사람마다.
const CAPTURE_XP := 200
## 하드포인트: 점수를 얻는 하드포인트 위에서 5초마다.
const HILL_XP := 25
const WIN_XP := 500
const DRAW_XP := 300
const LOSS_XP := 200
## 결과 경험치를 다 받는 판의 길이(분).
const FULL_MATCH_MINUTES := 3.5
const MAX_LEVEL := 99
## 무기와 부착물은 이 레벨까지 다 풀린다. 그 뒤로도 레벨은 계속 오르고(레벨마다 LATE_SPAN), 두세 레벨마다
## 칭호, 명함, 장식이 하나씩 풀린다. 처음으로 되돌리는 것은 없다.
const CORE_LEVEL := 30
const LATE_SPAN := 8000
## 레벨 1에서 2로 가는 데 드는 경험치와, 레벨마다 늘어나는 양.
const FIRST_SPAN := 800
const SPAN_STEP := 200
## 레벨마다 풀리는 것(CORE_LEVEL까지는 레벨마다 하나): [레벨, 종류, 무엇].
## - weapon: 무기 번호(game/weapons/armory.gd). part: [칸, 선택지](game/weapons/attachments.gd).
## - charm: 총에 다는 장식(CHARMS). title: 이름 옆의 칭호. card: 이름 뒤에 깔리는 명함(CARDS).
## 칭호와 명함은 이 목록의 차례로 번호를 매겨 보내므로(calling_card.gd) 차례를 바꾸면 통신 버전도 올린다.
const REWARDS := [
	[2, "weapon", 1], [3, "part", [0, 1]], [4, "weapon", 2], [5, "part", [1, 1]],
	[6, "weapon", 6], [7, "part", [4, 2]], [7, "charm", "dog_tag"], [8, "part", [2, 1]],
	[9, "weapon", 3],
	[10, "part", [0, 2]], [11, "part", [4, 1]], [11, "title", "SHARPSHOOTER"], [12, "weapon", 7],
	[13, "weapon", 8], [13, "charm", "bullet"], [14, "part", [1, 2]], [15, "title", "VETERAN"],
	[16, "charm", "dice"], [17, "charm", "anchor"], [18, "title", "BREACHER"],
	[18, "card", "stripes"], [19, "charm", "compass"], [20, "title", "ELITE"], [21, "charm", "gear"],
	[22, "charm", "flame"], [22, "card", "hazard"], [23, "title", "GHOST"], [24, "charm", "skull"],
	[25, "title", "WARLORD"], [26, "charm", "lightning"], [26, "card", "splinter"],
	[27, "charm", "crown"], [28, "title", "IMMORTAL"], [29, "charm", "diamond"],
	[30, "title", "LEGEND"],
	[32, "card", "digital"], [35, "charm", "star"], [38, "title", "NIGHTFALL"],
	[40, "title", "IRONCLAD"], [43, "card", "hex"], [46, "title", "LAST STAND"],
	[50, "title", "HALF CENTURY"], [53, "card", "ember"], [56, "title", "JUGGERNAUT"],
	[60, "charm", "trophy"], [63, "card", "frost"], [66, "title", "UNTOUCHABLE"],
	[70, "title", "UNBROKEN"], [73, "card", "toxic"], [76, "title", "APEX"],
	[80, "title", "RELENTLESS"], [83, "card", "royal"], [86, "title", "WAR MACHINE"],
	[90, "title", "MYTHIC"], [93, "card", "gold"], [96, "title", "FINAL WORD"],
	[99, "title", "IRONYARD"],
]
## 명함: 이름 -> [화면 이름, 무늬, 바탕색, 무늬색]. 그리는 것은 game/ui/card_art.gd다.
const CARDS := {
	"stripes": ["STRIPES", "stripes", Color(0.12, 0.2, 0.32), Color(0.3, 0.5, 0.78)],
	"hazard": ["HAZARD", "stripes", Color(0.1, 0.09, 0.07), Color(0.95, 0.68, 0.1)],
	"splinter": ["SPLINTER", "splinter", Color(0.17, 0.2, 0.14), Color(0.42, 0.5, 0.3)],
	"digital": ["DIGITAL", "digital", Color(0.14, 0.16, 0.19), Color(0.5, 0.56, 0.64)],
	"hex": ["HEXAGON", "hex", Color(0.09, 0.1, 0.2), Color(0.42, 0.45, 0.95)],
	"ember": ["EMBER", "rays", Color(0.24, 0.06, 0.03), Color(1.0, 0.42, 0.12)],
	"frost": ["FROST", "splinter", Color(0.1, 0.22, 0.3), Color(0.72, 0.93, 1.0)],
	"toxic": ["TOXIC", "hex", Color(0.07, 0.13, 0.06), Color(0.55, 0.95, 0.2)],
	"royal": ["ROYAL", "rays", Color(0.18, 0.06, 0.26), Color(0.78, 0.45, 1.0)],
	"gold": ["GOLD", "rays", Color(0.32, 0.22, 0.05), Color(1.0, 0.82, 0.34)],
}
## 장식: 이름 -> [화면 이름, 색]. 모양은 game/weapons/charm.gd가 만든다.
const CHARMS := {
	"dog_tag": ["DOG TAG", Color(0.75, 0.77, 0.8)],
	"bullet": ["LUCKY BULLET", Color(0.85, 0.62, 0.25)],
	"dice": ["DICE", Color(0.92, 0.92, 0.9)],
	"anchor": ["ANCHOR", Color(0.2, 0.35, 0.55)],
	"compass": ["COMPASS", Color(0.8, 0.65, 0.3)],
	"gear": ["GEAR", Color(0.45, 0.47, 0.5)],
	"flame": ["FLAME", Color(0.95, 0.4, 0.1)],
	"skull": ["SKULL", Color(0.9, 0.88, 0.8)],
	"lightning": ["LIGHTNING", Color(1.0, 0.85, 0.2)],
	"crown": ["CROWN", Color(1.0, 0.78, 0.25)],
	"diamond": ["DIAMOND", Color(0.6, 0.9, 1.0)],
	"star": ["GOLD STAR", Color(1.0, 0.76, 0.2)],
	"trophy": ["TROPHY", Color(0.95, 0.72, 0.25)],
}


## level에 처음 도달하는 누적 경험치.
static func level_start(level: int) -> int:
	var steps := clampi(level, 1, CORE_LEVEL) - 1
	var late := clampi(level, CORE_LEVEL, MAX_LEVEL) - CORE_LEVEL
	return FIRST_SPAN * steps + SPAN_STEP * steps * (steps - 1) / 2 + LATE_SPAN * late


static func level_for(xp: int) -> int:
	var level := 1
	while level < MAX_LEVEL and xp >= level_start(level + 1):
		level += 1
	return level


## 지금 레벨 안에서의 진행: [쌓은 양, 다음 레벨까지 필요한 양]. 최고 레벨이면 [0, 0].
static func progress_in_level(xp: int) -> Array:
	var level := level_for(xp)
	if level >= MAX_LEVEL:
		return [0, 0]
	return [xp - level_start(level), level_start(level + 1) - level_start(level)]


static func unlock_level(weapon_id: int) -> int:
	return _level_of("weapon", weapon_id)


static func is_unlocked(weapon_id: int, level: int) -> bool:
	return level >= unlock_level(weapon_id)


## 정확히 이 레벨에서 풀리는 무기 번호들.
static func unlocked_at(level: int) -> Array:
	var found: Array = []
	for reward: Array in rewards_at(level):
		if reward[1] == "weapon":
			found.append(int(reward[2]))
	return found


## 이 레벨에서 풀리는 것들(REWARDS의 줄). 아직 게임에 없는 무기는 뺀다.
static func rewards_at(level: int) -> Array:
	return REWARDS.filter(func(reward: Array) -> bool:
		return int(reward[0]) == level \
			and (reward[1] != "weapon" or int(reward[2]) < Armory.WEAPONS.size()))


## 부착물(칸, 선택지)이 풀리는 레벨. 목록에 없으면 1. 보조 무기는 그 무기가 풀리는 레벨이다.
static func part_level(slot: int, choice: int) -> int:
	if slot == Attachments.SIDEARM_SLOT:
		return unlock_level(Armory.SIDEARMS[choice])
	return _level_of("part", [slot, choice])


static func reward_title(reward: Array) -> String:
	match str(reward[1]):
		"weapon":
			return Armory.title(reward[2])
		"part":
			return Attachments.SHORT.get(_part_name(reward[2]), _part_name(reward[2]))
		"charm":
			return "%s CHARM" % CHARMS[reward[2]][0]
		"card":
			return "%s CARD" % CARDS[reward[2]][0]
	return "\"%s\" TITLE" % reward[2]


## level보다 높은 레벨 가운데 가장 먼저 풀리는 것:
## {level, kind, what, title, xp_left(level의 시작에서가 아니라 xp에서 남은 양)}. 다 풀었으면 빈 사전.
static func next_unlock(level: int, xp := -1) -> Dictionary:
	for ahead in range(level + 1, MAX_LEVEL + 1):
		var found := rewards_at(ahead)
		if found.is_empty():
			continue
		var from := xp if xp >= 0 else level_start(level)
		return {"level": ahead, "kind": found[0][1], "what": found[0][2],
			"title": reward_title(found[0]), "xp_left": maxi(level_start(ahead) - from, 0)}
	return {}


## 이 레벨까지 풀린 장식, 칭호, 명함(kind는 "charm", "title", "card").
static func earned_rewards(kind: String, level: int) -> Array:
	var found: Array = []
	for reward: Array in REWARDS:
		if reward[1] == kind and int(reward[0]) <= level:
			found.append(reward[2])
	return found


## 잠긴 부착물을 뺀 빌드 코드.
static func allowed_build(build: int, level: int) -> int:
	var chosen := Attachments.parts(build)
	for slot in chosen.size():
		if level < part_level(slot, int(chosen[slot])):
			chosen[slot] = 0
	return Attachments.code_of(chosen)


static func _part_name(part: Array) -> String:
	return Attachments.choice_name(part[0], part[1])


static func _level_of(kind: String, what: Variant) -> int:
	for reward: Array in REWARDS:
		if reward[1] == kind and reward[2] == what:
			return int(reward[0])
	return 1


## 판 결과(victory, draw, defeat)에 따른 경험치. 판이 짧았으면(minutes) 그만큼 줄인다: 1분짜리 판을
## 되풀이해 쌓지 못하게 한다.
static func match_xp(outcome: String, minutes := FULL_MATCH_MINUTES) -> int:
	var reward: int = {"victory": WIN_XP, "draw": DRAW_XP}.get(outcome, LOSS_XP)
	return roundi(reward * clampf(minutes / FULL_MATCH_MINUTES, 0.1, 1.0))


static func saved_xp() -> int:
	return maxi(int(Settings.read(XP_KEY, 0)), 0)


static func saved_level() -> int:
	return level_for(saved_xp())


## 저장된 주무기가 아직 잠겨 있으면 처음부터 쓸 수 있는 총으로 바꾼다.
static func allowed_primary(weapon_id: int, fallback: int) -> int:
	return weapon_id if is_unlocked(weapon_id, saved_level()) else fallback


## 저장된 로드아웃 코드에서 아직 잠긴 총과 부착물을 뺀 코드.
static func allowed_code(code: int, fallback: int) -> int:
	var level := saved_level()
	var primary := Attachments.primary_of(code)
	var kit := Attachments.kit_of(code)
	if not is_unlocked(primary, level):
		return Attachments.pack(fallback, 0, kit)
	return Attachments.pack(primary, allowed_build(Attachments.build_of(code), level), kit)
