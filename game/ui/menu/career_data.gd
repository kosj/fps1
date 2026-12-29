extends RefCounted
## 성장과 전적을 화면에 보이기 좋은 모양으로 모은다(CAREER 판, 메뉴의 이름표, 결과 화면이 쓴다).
## 전적은 game/match/career.gd, 판 내역은 XpTracker.report에서 온다.

const Progression := preload("res://game/core/progression.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Settings := preload("res://game/core/settings.gd")
const Career := preload("res://game/match/career.gd")
const CallingCard := preload("res://game/core/calling_card.gd")

## 고른 칭호(없으면 빈 글자).
const TITLE_KEY := CallingCard.TITLE_KEY

## 화면 검사(tests/ui)가 넣는 견본. 비어 있으면 저장된 전적을 읽는다.
static var sample := {}


## career.gd의 summary().
static func summary() -> Dictionary:
	return sample if not sample.is_empty() else (Career.saved() as Career).summary()


## 고른 칭호. 아직 얻지 못한 것이면 빈 글자.
static func title() -> String:
	return str(CallingCard.unpack(CallingCard.mine())["title"])


## 고른 명함. 고르지 않았으면 빈 글자.
static func card() -> String:
	return str(CallingCard.unpack(CallingCard.mine())["card"])


## 보상(Progression.REWARDS의 줄)의 이름을 보통 글로: "Red Dot", "Skull", "Sharpshooter".
static func reward_name(reward: Array) -> String:
	match str(reward[1]):
		"part":
			return Attachments.choice_name(reward[2][0], reward[2][1]).capitalize()
		"charm":
			return str(Progression.CHARMS[reward[2]][0]).capitalize()
		"title":
			return str(reward[2]).capitalize()
		"card":
			return "%s card" % str(Progression.CARDS[reward[2]][0]).capitalize()
	return Progression.reward_title(reward)


## 다음에 풀리는 것: {title, level, xp_left, kind, weapon(총이면 번호, 아니면 -1)}. 다 풀었으면 빈 사전.
static func next_unlock(xp: int) -> Dictionary:
	var next := Progression.next_unlock(Progression.level_for(xp), xp)
	if not next.is_empty():
		next["title"] = reward_name([next["level"], next["kind"], next["what"]])
		next["weapon"] = int(next["what"]) if next["kind"] == "weapon" else -1
	return next


## 이번 판의 내역. tracker는 XpTracker(없으면 빈 사전). XpTracker.report에 xp와 next의 weapon을 더한다.
static func report(tracker) -> Dictionary:
	if tracker == null:
		return {}
	var found: Dictionary = tracker.report()
	found["xp"] = int(tracker.xp)
	found["title"] = title()
	found["next"] = next_unlock(int(tracker.xp))
	return found
