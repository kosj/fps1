extends RefCounted
## 한 사람의 전적: 평생의 셈, 방식마다의 승리, 무기마다의 킬과 경험치, 기록, 도전 과제의 진행.
## 경기 중에는 메모리에만 쌓고 판이 끝나거나 나갈 때 한 번 저장한다(XpTracker가 부른다).
## 메뉴는 saved().summary()로 읽는다. 셈의 이름(count의 key)은 challenges.gd와 함께 쓴다.

const Armory := preload("res://game/weapons/armory.gd")
const Challenges := preload("res://game/match/challenges.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Progression := preload("res://game/core/progression.gd")
const Settings := preload("res://game/core/settings.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const KEY := "progress/career"
## 저장하는 기록(가장 큰 값만 남긴다).
const BEST := ["best_streak", "best_kills", "best_wave", "longest_kill"]

static var _shared: RefCounted

## 셈: 이름 -> 수(kills, deaths, wins, matches, seconds, 메달 이름, gun:번호 ...).
var totals := {}
## 기록: BEST의 이름 -> 값.
var best := {}
## 방식 -> [판 수, 이긴 판 수].
var modes := {}
## 무기 번호 -> [킬, 헤드샷, 가장 먼 킬(m), 무기 경험치].
var weapons := {}
var challenges := {}


func _init(data := {}) -> void:
	totals = (data.get("totals", {}) as Dictionary).duplicate(true)
	best = (data.get("best", {}) as Dictionary).duplicate(true)
	modes = (data.get("modes", {}) as Dictionary).duplicate(true)
	weapons = (data.get("weapons", {}) as Dictionary).duplicate(true)
	challenges = (data.get("challenges", {}) as Dictionary).duplicate(true)


## 저장된 전적. 한 번 읽은 것을 메뉴와 경기가 함께 쓴다.
static func saved() -> RefCounted:
	if _shared == null:
		var data: Variant = Settings.read(KEY, {})
		var script: GDScript = load("res://game/match/career.gd")
		_shared = script.new(data if data is Dictionary else {})
	Challenges.refresh(_shared.challenges, Challenges.today(), Progression.saved_level())
	return _shared


## 저장된 것이 바뀌었으니(save_code.gd) 다음에 새로 읽는다.
static func forget_saved() -> void:
	_shared = null


func save() -> void:
	Settings.write(KEY, to_data())


func to_data() -> Dictionary:
	return {"totals": totals, "best": best, "modes": modes, "weapons": weapons,
		"challenges": challenges}


## 어떤 일이 amount번 일어났다. 이 일로 끝낸 도전 과제들을 [문구, 경험치]로 돌려준다.
func count(key: String, amount := 1) -> Array:
	var before := int(totals.get(key, 0))
	totals[key] = before + amount
	var finished := Challenges.count(challenges, key, amount)
	finished.append_array(Challenges.feats_reached(key, before, before + amount))
	return finished


## 기록을 새로 세웠으면 true.
func record(key: String, amount: int) -> bool:
	if amount <= int(best.get(key, 0)):
		return false
	best[key] = amount
	return true


## 무기로 낸 킬. 무기 레벨이 올랐으면 [무기 번호, 새 레벨, 새로 풀린 위장들], 아니면 빈 목록.
func weapon_kill(weapon: int, headshot: bool, distance: int, factor := 1.0) -> Array:
	var row: Array = weapons.get(weapon, [0, 0, 0, 0])
	var before := WeaponMastery.level_for(row[3])
	row[0] = int(row[0]) + 1
	row[1] = int(row[1]) + (1 if headshot else 0)
	row[2] = maxi(row[2], distance)
	row[3] = int(row[3]) + roundi(WeaponMastery.kill_xp(headshot) * factor)
	weapons[weapon] = row
	var after := WeaponMastery.level_for(row[3])
	return [weapon, after, WeaponMastery.gained(before, after)] if after > before else []


func finish_match(mode: String, won: bool) -> void:
	var row: Array = modes.get(mode, [0, 0])
	modes[mode] = [int(row[0]) + 1, int(row[1]) + (1 if won else 0)]


func weapon_level(weapon: int) -> int:
	return WeaponMastery.level_for((weapons.get(weapon, [0, 0, 0, 0]) as Array)[3])


## 가장 많이 킬을 낸 무기 번호. 아직 없으면 -1.
func favorite_weapon() -> int:
	var found := -1
	for weapon: int in weapons:
		if found < 0 or int(weapons[weapon][0]) > int(weapons[found][0]):
			found = weapon
	return found


## 화면에 보일 전적. 비율은 0~1, 시간은 초.
func summary() -> Dictionary:
	var kills := int(totals.get("kills", 0))
	var matches := int(totals.get("matches", 0))
	var favorite := favorite_weapon()
	return {
		"kills": kills, "deaths": int(totals.get("deaths", 0)),
		"kd": snappedf(kills / maxf(float(totals.get("deaths", 0)), 1.0), 0.01),
		"headshot_rate": int(totals.get("headshots", 0)) / maxf(kills, 1.0),
		"matches": matches, "wins": int(totals.get("wins", 0)),
		"win_rate": int(totals.get("wins", 0)) / maxf(matches, 1.0),
		"seconds": int(totals.get("seconds", 0)), "medals": int(totals.get("medals", 0)),
		"best_streak": int(best.get("best_streak", 0)), "best_kills": int(best.get("best_kills", 0)),
		"best_wave": int(best.get("best_wave", 0)),
		"longest_kill": int(best.get("longest_kill", 0)),
		"favorite": favorite, "favorite_title": Armory.title(favorite) if favorite >= 0 else "",
		"modes": _mode_rows(), "weapons": _weapon_rows(),
		"daily": Challenges.rows(challenges), "weekly": Challenges.rows(challenges, true),
		"feats": Challenges.feat_rows(totals),
	}


## 방식마다: {mode, title, matches, wins}. 많이 한 차례.
func _mode_rows() -> Array:
	var rows: Array = []
	for mode: String in modes:
		rows.append({"mode": mode, "title": ModeLine.title(mode), "matches": int(modes[mode][0]),
			"wins": int(modes[mode][1])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["matches"] > b["matches"])
	return rows


## 무기마다: {id, title, kills, headshots, longest, level, progress, next}. 많이 쓴 차례.
func _weapon_rows() -> Array:
	var rows: Array = []
	for weapon: int in weapons:
		var row: Array = weapons[weapon]
		if weapon < 0 or weapon >= Armory.WEAPONS.size():
			continue
		rows.append({"id": weapon, "title": Armory.title(weapon), "kills": int(row[0]),
			"headshots": int(row[1]), "longest": int(row[2]),
			"level": WeaponMastery.level_for(row[3]), "progress": WeaponMastery.progress(row[3]),
			"next": WeaponMastery.next_camo(row[3])})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["kills"] > b["kills"])
	return rows
