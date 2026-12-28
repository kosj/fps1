extends RefCounted
## 성장과 전적을 화면에 보이기 좋은 모양으로 모은다(CAREER 판, 메뉴의 이름표, 결과 화면이 쓴다).
## 전적(game/match/career.gd)과 판 내역(XpTracker.report)이 있으면 그것을, 없으면 경험치만으로 채운다.

const Progression := preload("res://game/core/progression.gd")
const Armory := preload("res://game/weapons/armory.gd")
const CAREER := "res://game/match/career.gd"

## 화면 검사(tests/ui)가 넣는 견본. 비어 있으면 저장된 전적을 읽는다.
static var sample := {}


## career.gd의 summary(). 전적이 없는 빌드에서는 빈 사전.
static func summary() -> Dictionary:
	if not sample.is_empty():
		return sample
	if not ResourceLoader.exists(CAREER):
		return {}
	var script: GDScript = load(CAREER)
	return script.call("saved").call("summary")


## 다음에 풀리는 것: {title, level, xp_left, weapon(총이면 번호, 아니면 -1)}. 다 풀었으면 빈 사전.
static func next_unlock(xp: int) -> Dictionary:
	var level := Progression.level_for(xp)
	for ahead in range(level + 1, Progression.MAX_LEVEL + 1):
		var left := maxi(Progression.level_start(ahead) - xp, 0)
		if (Progression as GDScript).has_method("rewards_at"):
			var rewards: Array = (Progression as GDScript).call("rewards_at", ahead)
			if not rewards.is_empty():
				return {"title": (Progression as GDScript).call("reward_title", rewards[0]),
					"level": ahead, "xp_left": left,
					"weapon": int(rewards[0][2]) if rewards[0][1] == "weapon" else -1}
			continue
		var weapons := Progression.unlocked_at(ahead)
		if not weapons.is_empty():
			return {"title": Armory.title(weapons[0]).to_upper(), "level": ahead, "xp_left": left,
				"weapon": int(weapons[0])}
	return {}


## 이번 판의 내역. tracker는 XpTracker(없으면 빈 사전):
## {xp, earned, level, progress([쌓은 양, 필요한 양]), next, challenges([[문구, 경험치]])}.
static func report(tracker) -> Dictionary:
	if tracker == null:
		return {}
	var xp := int(tracker.xp)
	var found := {
		"xp": xp, "earned": int(tracker.earned_this_match), "level": Progression.level_for(xp),
		"progress": Progression.progress_in_level(xp), "next": next_unlock(xp), "challenges": [],
	}
	if tracker.has_method("report"):
		found["challenges"] = tracker.call("report").get("challenges", [])
	return found
