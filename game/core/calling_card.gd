extends RefCounted
## 함께 하는 사람에게 보이는 나: 레벨, 고른 칭호, 고른 명함, 총마다 고른 위장. 점수판, 사망 카드, 결과 화면과,
## 남의 눈에 보이는 내 총(remote_avatar.gd)에 쓴다.
## 수 하나(badge)로 묶어 접속할 때 이름과 함께 보내고, 서버는 clean으로 다듬어 점수판 줄에 싣는다.
## 레벨은 기기에 쌓인 것이라 서버가 참인지 알 수 없다. 그 레벨에 얻을 수 없는 칭호와 명함,
## 없는 위장만 뺀다.

const Progression := preload("res://game/core/progression.gd")
const Settings := preload("res://game/core/settings.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Career := preload("res://game/match/career.gd")
const TITLE_KEY := "career/title"
const CARD_KEY := "career/card"
## 묶는 자리: 레벨은 아래 7비트, 칭호와 명함은 그 위로 6비트씩(1부터, 0은 없음).
const LEVEL_BITS := 7
const PART_BITS := 6
## 그 위로 무기 번호마다 위장의 차례(1부터, 0은 무늬 없음)를 4비트씩.
const CAMO_SHIFT := LEVEL_BITS + PART_BITS * 2
const CAMO_BITS := 4

static var _camos: Array = [WeaponMastery.PLAIN] + WeaponMastery.CAMOS.keys()


## kind("title", "card")의 이름들을 풀리는 차례대로.
static func names_of(kind: String) -> Array:
	return Progression.earned_rewards(kind, Progression.MAX_LEVEL)


static func pack(level: int, title: String, card: String) -> int:
	var title_at := names_of("title").find(title) + 1
	var card_at := names_of("card").find(card) + 1
	return level | title_at << LEVEL_BITS | card_at << LEVEL_BITS + PART_BITS


## {level, title, card}. 봇이나 옛 서버의 줄이면(0) 레벨이 0이다.
static func unpack(badge: int) -> Dictionary:
	var titles := names_of("title")
	var cards := names_of("card")
	var title_at := (badge >> LEVEL_BITS & (1 << PART_BITS) - 1) - 1
	var card_at := (badge >> LEVEL_BITS + PART_BITS & (1 << PART_BITS) - 1) - 1
	return {
		"level": badge & (1 << LEVEL_BITS) - 1,
		"title": titles[title_at] if title_at in range(titles.size()) else "",
		"card": cards[card_at] if card_at in range(cards.size()) else "",
	}


## badge에 무기 하나의 위장을 적는다.
static func with_camo(badge: int, weapon: int, camo: String) -> int:
	var at := CAMO_SHIFT + weapon * CAMO_BITS
	var kept := badge & ~((1 << CAMO_BITS) - 1 << at)
	return kept | maxi(_camos.find(camo), 0) << at


## badge의 주인이 이 무기에 고른 위장. 봇이면(0) 무늬 없음.
static func camo_of(badge: int, weapon: int) -> String:
	var index := badge >> CAMO_SHIFT + weapon * CAMO_BITS & (1 << CAMO_BITS) - 1
	return _camos[index] if index < _camos.size() else WeaponMastery.PLAIN


## 남이 보낸 것을 다듬는다: 레벨은 범위 안으로, 그 레벨에 얻을 수 없는 것은 뺀다.
static func clean(badge: int) -> int:
	var parts := unpack(maxi(badge, 0))
	var level := clampi(parts["level"], 1, Progression.MAX_LEVEL)
	var open := func(kind: String) -> String:
		return parts[kind] if Progression.earned_rewards(kind, level).has(parts[kind]) else ""
	var cleaned := pack(level, open.call("title"), open.call("card"))
	for weapon in Armory.WEAPONS.size():
		cleaned = with_camo(cleaned, weapon, camo_of(maxi(badge, 0), weapon))
	return cleaned


## 저장된 내 것.
static func mine() -> int:
	var badge := pack(Progression.saved_level(), str(Settings.read(TITLE_KEY, "")),
		str(Settings.read(CARD_KEY, "")))
	for weapon in Armory.WEAPONS.size():
		var level: int = Career.saved().weapon_level(weapon)
		badge = with_camo(badge, weapon, WeaponMastery.camo_of(weapon, level))
	return clean(badge)
