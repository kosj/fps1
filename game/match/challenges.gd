extends RefCounted
## 도전 과제: 날마다 셋(DAILY), 주마다 셋(WEEKLY), 평생 이어지는 것(FEATS).
## 계정이 없으므로 날짜로 정한 씨앗으로 고른다: 같은 날에는 누구나 같은 과제를 받는다(아직 풀리지 않은
## 총의 과제만 빠진다). 세는 것은 전적의 셈(game/match/career.gd의 count)과 같은 이름이다.
## 자정과 주의 시작(월요일)은 UTC 기준. 상태는 사전 하나이고 전적과 함께 저장된다.

const Progression := preload("res://game/core/progression.gd")
const DAY := 86400
## 날마다의 과제: [이름, 문구(%d는 목표), 세는 것, 목표, 경험치, 묶음]. 묶음마다 하나씩 나온다.
const DAILY := [
	["d_kills", "Get %d kills", "kills", 25, 500, 0],
	["d_wins", "Win %d matches", "wins", 2, 700, 0],
	["d_matches", "Finish %d matches", "matches", 3, 500, 0],
	["d_medals", "Earn %d medals", "medals", 12, 600, 0],
	["d_rifle", "Get %d kills with the assault rifle", "gun:0", 12, 500, 1],
	["d_smg", "Get %d kills with the submachine gun", "gun:1", 12, 500, 1],
	["d_shotgun", "Get %d kills with the shotgun", "gun:2", 8, 600, 1],
	["d_sniper", "Get %d kills with the sniper rifle", "gun:3", 8, 600, 1],
	["d_dmr", "Get %d kills with the marksman rifle", "gun:6", 10, 600, 1],
	["d_lmg", "Get %d kills with the machine gun", "gun:7", 12, 500, 1],
	["d_pistol", "Get %d kills with the pistol", "gun:4", 4, 600, 1],
	["d_heads", "Get %d headshots", "headshots", 6, 600, 2],
	["d_melee", "Get %d melee kills", "melee", 3, 600, 2],
	["d_frag", "Get %d grenade kills", "explosive", 3, 600, 2],
	["d_long", "Get %d kills beyond 30 m", "longshots", 5, 600, 2],
	["d_double", "Get %d double kills", "DOUBLE KILL", 3, 600, 2],
	["d_streak", "Get 5 kills in one life, %d times", "BLOODTHIRSTY", 2, 700, 2],
	["d_zones", "Capture %d zones in Domination", "captures", 4, 700, 2],
	["d_tags", "Collect %d dog tags in Kill Confirmed", "tags", 10, 700, 2],
	["d_hill", "Hold hardpoints for %d seconds", "hill", 60, 700, 2],
	["d_bombs", "Plant or defuse %d bombs in Search & Destroy", "bombs", 2, 700, 2],
	["d_waves", "Clear %d waves in Survival", "waves", 6, 700, 2],
]
const WEEKLY := [
	["w_kills", "Get %d kills", "kills", 200, 2500, 0],
	["w_wins", "Win %d matches", "wins", 10, 3000, 0],
	["w_medals", "Earn %d medals", "medals", 80, 2500, 0],
	["w_heads", "Get %d headshots", "headshots", 40, 2500, 1],
	["w_long", "Get %d kills beyond 30 m", "longshots", 30, 2500, 1],
	["w_streak", "Get 5 kills in one life, %d times", "BLOODTHIRSTY", 10, 3000, 1],
	["w_triple", "Get %d triple kills", "TRIPLE KILL", 5, 3000, 1],
	["w_pistol", "Get %d kills with the pistol", "gun:4", 20, 2500, 1],
	["w_zones", "Capture %d zones in Domination", "captures", 25, 3000, 2],
	["w_tags", "Collect %d dog tags in Kill Confirmed", "tags", 50, 3000, 2],
	["w_hill", "Hold hardpoints for %d seconds", "hill", 400, 3000, 2],
	["w_bombs", "Plant or defuse %d bombs in Search & Destroy", "bombs", 12, 3000, 2],
	["w_waves", "Clear %d waves in Survival", "waves", 30, 3000, 2],
	["w_solo", "Win %d matches of Free-for-All or Gun Game", "solo_wins", 4, 3000, 2],
]
## 평생의 과제: [이름, 제목, 문구, 세는 것, 단계마다의 목표, 단계마다의 경험치].
const FEATS := [
	["kills", "SOLDIER", "Get %d kills", "kills", [50, 250, 1000, 3000], [500, 1000, 2500, 5000]],
	["wins", "WINNER", "Win %d matches", "wins", [5, 25, 100], [500, 1500, 4000]],
	["heads", "MARKSMAN", "Get %d headshots", "headshots", [25, 150, 500], [500, 1500, 4000]],
	["long", "LONG ARM", "Get %d kills beyond 30 m", "longshots", [20, 100, 400], [500, 1500, 4000]],
	["melee", "UP CLOSE", "Get %d melee kills", "melee", [10, 50, 200], [500, 1500, 4000]],
	["frag", "DEMOLITION", "Get %d grenade kills", "explosive", [10, 50, 200], [500, 1500, 4000]],
	["zones", "FLAG BEARER", "Capture %d zones", "captures", [10, 60, 250], [500, 1500, 4000]],
	["tags", "COLLECTOR", "Collect %d dog tags", "tags", [25, 150, 600], [500, 1500, 4000]],
	["hill", "KING OF THE HILL", "Hold hardpoints for %d seconds", "hill",
		[120, 900, 3600], [500, 1500, 4000]],
	["bombs", "SAPPER", "Plant or defuse %d bombs", "bombs", [5, 30, 120], [500, 1500, 4000]],
	["waves", "LAST LINE", "Clear %d survival waves", "waves", [10, 60, 250], [500, 1500, 4000]],
	["medals", "DECORATED", "Earn %d medals", "medals", [50, 300, 1500], [500, 1500, 4000]],
	["triple", "TRIPLE THREAT", "Get %d triple kills", "TRIPLE KILL", [3, 15, 60], [500, 1500, 4000]],
	["streak", "UNTOUCHABLE", "Get 10 kills in one life, %d times", "MERCILESS",
		[1, 5, 25], [500, 1500, 4000]],
	["solo", "LONE WOLF", "Win %d matches of Free-for-All or Gun Game", "solo_wins",
		[1, 10, 40], [500, 1500, 4000]],
]


static func today() -> int:
	return floori(Time.get_unix_time_from_system() / DAY)


## 주 번호. 1970년 1월 1일이 목요일이라 사흘을 더하면 월요일마다 바뀐다.
static func week_of(day: int) -> int:
	return floori((day + 3) / 7.0)


## 다음 과제가 나올 때까지 남은 시간(초).
static func seconds_left(weekly := false) -> int:
	var now := int(Time.get_unix_time_from_system())
	if not weekly:
		return DAY - now % DAY
	return (week_of(today()) + 1) * 7 * DAY - 3 * DAY - now


## 날이나 주가 바뀌었으면 새 과제를 뽑는다. state는 고쳐 쓰는 사전. 바뀌었으면 true.
static func refresh(state: Dictionary, day: int, level: int) -> bool:
	var changed := false
	if int(state.get("day", -1)) != day:
		state["day"] = day
		state["daily"] = _draw(DAILY, day * 31 + 7, level)
		changed = true
	if int(state.get("week", -1)) != week_of(day):
		state["week"] = week_of(day)
		state["weekly"] = _draw(WEEKLY, week_of(day) * 17 + 3, level)
		changed = true
	return changed


## 과제가 세는 일이 amount만큼 생겼다. 방금 끝낸 과제들을 [문구, 경험치]로 돌려준다.
static func count(state: Dictionary, key: String, amount: int) -> Array:
	var finished: Array = []
	for list: Array in [[DAILY, "daily"], [WEEKLY, "weekly"]]:
		var active: Dictionary = state.get(list[1], {})
		for item: Array in list[0]:
			if item[2] != key or not active.has(item[0]):
				continue
			var before := int(active[item[0]])
			active[item[0]] = mini(before + amount, int(item[3]))
			if before < int(item[3]) and before + amount >= int(item[3]):
				finished.append([str(item[1]) % item[3], int(item[4])])
	return finished


## 평생의 셈이 before에서 after로 올랐을 때 끝낸 단계들: [제목, 경험치].
static func feats_reached(key: String, before: int, after: int) -> Array:
	var reached: Array = []
	for feat: Array in FEATS:
		if feat[3] != key:
			continue
		for tier in (feat[4] as Array).size():
			if before < int(feat[4][tier]) and after >= int(feat[4][tier]):
				reached.append(["%s %s" % [feat[1], "I".repeat(tier + 1) if tier < 3 else "IV"],
					int(feat[5][tier])])
	return reached


## 화면에 보일 목록: {id, text, have, need, xp, done}.
static func rows(state: Dictionary, weekly := false) -> Array:
	var active: Dictionary = state.get("weekly" if weekly else "daily", {})
	var found: Array = []
	for item: Array in WEEKLY if weekly else DAILY:
		if active.has(item[0]):
			found.append(_row(item[0], str(item[1]) % item[3], int(active[item[0]]), item[3], item[4]))
	return found


## 평생의 과제: 지금 노리는 단계(다 했으면 마지막 단계). totals는 전적의 셈.
static func feat_rows(totals: Dictionary) -> Array:
	var found: Array = []
	for feat: Array in FEATS:
		var have := int(totals.get(feat[3], 0))
		var tier := 0
		while tier < (feat[4] as Array).size() - 1 and have >= int(feat[4][tier]):
			tier += 1
		var row := _row(feat[0], str(feat[2]) % feat[4][tier], have, feat[4][tier], feat[5][tier])
		row["title"] = feat[1]
		row["tier"] = tier + 1
		row["tiers"] = (feat[4] as Array).size()
		found.append(row)
	return found


static func _row(id: String, text: String, have: int, need: int, xp: int) -> Dictionary:
	return {"id": id, "text": text, "have": mini(have, need), "need": need, "xp": xp,
		"done": have >= need}


## 묶음마다 하나씩 뽑는다: {과제 이름: 센 수}.
static func _draw(pool: Array, p_seed: int, level: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	var active := {}
	for group in 3:
		var open := pool.filter(func(item: Array) -> bool:
			return int(item[5]) == group and _may_do(str(item[2]), level))
		active[open[rng.randi_range(0, open.size() - 1)][0]] = 0
	return active


## 아직 풀리지 않았거나 없는 총의 과제는 주지 않는다.
static func _may_do(key: String, level: int) -> bool:
	if not key.begins_with("gun:"):
		return true
	var weapon := int(key.trim_prefix("gun:"))
	return weapon < Progression.Armory.WEAPONS.size() and Progression.is_unlocked(weapon, level)
