extends RefCounted
## 함께 하는 사람에게 보이는 나: 레벨, 고른 칭호, 고른 명함. 점수판, 사망 카드, 결과 화면에 보인다.
## 수 하나(badge)로 묶어 접속할 때 이름과 함께 보내고, 서버는 clean으로 다듬어 점수판 줄에 싣는다.
## 레벨은 기기에 쌓인 것이라 서버가 참인지 알 수 없다. 그 레벨에 얻을 수 없는 칭호와 명함만 뺀다.

const Progression := preload("res://game/core/progression.gd")
const Settings := preload("res://game/core/settings.gd")
const TITLE_KEY := "career/title"
const CARD_KEY := "career/card"
## 묶는 자리: 레벨은 아래 7비트, 칭호와 명함은 그 위로 6비트씩(1부터, 0은 없음).
const LEVEL_BITS := 7
const PART_BITS := 6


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


## 남이 보낸 것을 다듬는다: 레벨은 범위 안으로, 그 레벨에 얻을 수 없는 것은 뺀다.
static func clean(badge: int) -> int:
	var parts := unpack(maxi(badge, 0))
	var level := clampi(parts["level"], 1, Progression.MAX_LEVEL)
	var open := func(kind: String) -> String:
		return parts[kind] if Progression.earned_rewards(kind, level).has(parts[kind]) else ""
	return pack(level, open.call("title"), open.call("card"))


## 저장된 내 것.
static func mine() -> int:
	return clean(pack(Progression.saved_level(), str(Settings.read(TITLE_KEY, "")),
		str(Settings.read(CARD_KEY, ""))))
