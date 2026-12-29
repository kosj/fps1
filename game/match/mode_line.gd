extends RefCounted
## 점수 막대 아래의 한 줄(경기 방식, 목표, 물결, 건 게임 단계, 남은 목숨)과, 그것이 바뀌는 순간의 알림.
## extra는 서버가 보내는 Roster.extra_status다. 웹 글꼴에 한글이 없어 문구는 영문이다.

const GunGame := preload("res://game/match/gun_game.gd")
const TITLES := {
	"tdm": "TEAM DEATHMATCH", "dom": "DOMINATION", "kc": "KILL CONFIRMED", "hp": "HARDPOINT",
	"ffa": "FREE-FOR-ALL", "gun": "GUN GAME", "surv": "SURVIVAL",
	"inf": "INFECTED", "elim": "ELIMINATION", "bomb": "SEARCH & DESTROY",
}
## 이기는 방법(카운트다운에 보인다). %d는 목표 점수.
const GOALS := {
	"tdm": "FIRST TEAM TO %d KILLS", "dom": "HOLD A, B AND C  ·  FIRST TO %d",
	"kc": "PICK UP ENEMY TAGS  ·  FIRST TO %d", "hp": "HOLD THE MARKED ZONE  ·  FIRST TO %d",
	"ffa": "EVERYONE FOR THEMSELVES  ·  FIRST TO %d KILLS",
	"gun": "A NEW WEAPON EVERY KILL  ·  FINISH ALL %d",
	"surv": "HOLD OUT FOR %d WAVES",
	"elim": "ONE LIFE PER ROUND  ·  FIRST TO %d ROUNDS",
	"inf": "SURVIVE UNTIL TIME RUNS OUT",
	"bomb": "PLANT THE BOMB OR STOP IT  ·  FIRST TO %d ROUNDS",
}


static func title(mode: String) -> String:
	return str(TITLES.get(mode, mode.to_upper()))


static func goal(mode: String, limit: int) -> String:
	var line := str(GOALS.get(mode, "FIRST TO %d"))
	return line % limit if line.contains("%d") else line


static func text(mode: String, limit: int, extra: Dictionary) -> String:
	var parts: Array = [title(mode)]
	if extra.has("wave"):
		parts.append_array(_wave_parts(extra["wave"], limit))
	elif extra.has("round"):
		parts.append("ROUND %d" % int(extra["round"][0]))
		parts.append("FIRST TO %d" % limit)
		# 폭탄전의 시계는 점수 막대 아래 칸에 있다(놓인 뒤에는 폭탄의 시계다).
		if not bool(extra["round"][3]) and not extra.has("bomb"):
			parts.append("%d S" % int(extra["round"][1]))
	elif extra.has("outbreak"):
		parts.append(_outbreak_part(extra))
	elif extra.has("tier"):
		var tier := mini(int(extra["tier"]), GunGame.size() - 1)
		parts.append("TIER %d / %d" % [tier + 1, GunGame.size()])
		parts.append(GunGame.title(tier))
	elif bool(extra.get("overtime", false)):
		parts.append("OVERTIME, NEXT POINT WINS")
	else:
		parts.append("FIRST TO %d" % limit)
	var lives := int(extra.get("lives", -1))
	if lives >= 0 and not extra.has("round"):
		parts.append("LAST LIFE" if lives == 0 else "%d LIVES LEFT" % (lives + 1))
	return "  ·  ".join(PackedStringArray(parts))


## 지난 상태에서 지금 상태로 오며 생긴 일. 알릴 것이 없으면 빈 글자.
static func event(before: Dictionary, now: Dictionary) -> String:
	for key: String in ["wave", "round", "outbreak", "tier"]:
		# 폭탄전의 라운드는 공격과 수비까지 함께 bomb_view.gd가 알린다.
		if key == "round" and now.has("bomb"):
			continue
		if now.has(key) and before.has(key):
			var line := _mode_event(key, before, now)
			if not line.is_empty():
				return line
	if int(now.get("lives", -1)) == 0 and int(before.get("lives", -1)) > 0:
		return "LAST LIFE"
	return ""


static func _mode_event(key: String, before: Dictionary, now: Dictionary) -> String:
	match key:
		"wave":
			return _wave_event(before["wave"], now["wave"])
		"round":
			return _round_event(before["round"], now["round"])
		"outbreak":
			if int(before["outbreak"]) > 0 and int(now["outbreak"]) <= 0:
				return "THE INFECTION HAS STARTED"
			return "ONE SURVIVOR LEFT" if bool(now["last"]) and not bool(before["last"]) else ""
	return _tier_event(int(before["tier"]), int(now["tier"]))


static func _tier_event(before: int, tier: int) -> String:
	if tier < before:
		return "DEMOTED: %s" % GunGame.title(tier)
	if tier == before or tier >= GunGame.size():
		return ""
	return ("FINAL TIER: %s" if tier == GunGame.size() - 1 else "NEXT WEAPON: %s") \
		% GunGame.title(tier)


static func _outbreak_part(extra: Dictionary) -> String:
	if int(extra["outbreak"]) > 0:
		return "INFECTION IN %d" % int(extra["outbreak"])
	return "LAST SURVIVOR" if bool(extra["last"]) else "SURVIVE UNTIL TIME RUNS OUT"


## 섬멸전의 라운드가 끝나거나 시작한 순간. 이긴 쪽은 점수판이 보여 주므로 번호만 알린다.
static func _round_event(before: Array, now: Array) -> String:
	if int(now[0]) > int(before[0]):
		return "ROUND %d" % int(now[0])
	return "ROUND OVER" if bool(now[3]) and not bool(before[3]) else ""


## wave는 Survival.status: [물결, 쉬는 시간, 남은 적, 저거넛이 있는지, 물결 이름].
static func _wave_parts(wave: Array, limit: int) -> Array:
	var parts: Array = ["WAVE %d OF %d" % [mini(int(wave[0]), limit), limit]]
	parts.append(str(wave[4]))
	if float(wave[1]) > 0.0:
		parts.append("STARTS IN %d" % ceili(float(wave[1])))
	else:
		parts.append("%d LEFT" % int(wave[2]))
	return parts


static func _wave_event(before: Array, now: Array) -> String:
	if float(before[1]) > 0.0 and float(now[1]) <= 0.0:
		var title := "JUGGERNAUT INCOMING" if bool(now[3]) else str(now[4])
		return "WAVE %d  ·  %s" % [int(now[0]), title]
	if int(now[0]) > int(before[0]):
		return "WAVE %d CLEARED" % int(before[0])
	return ""
