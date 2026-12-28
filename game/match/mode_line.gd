extends RefCounted
## 점수 막대 아래의 한 줄(경기 방식, 목표, 물결, 건 게임 단계, 남은 목숨)과, 그것이 바뀌는 순간의 알림.
## extra는 서버가 보내는 Roster.extra_status다. 웹 글꼴에 한글이 없어 문구는 영문이다.

const GunGame := preload("res://game/match/gun_game.gd")
const TITLES := {
	"tdm": "TEAM DEATHMATCH", "dom": "DOMINATION", "kc": "KILL CONFIRMED", "hp": "HARDPOINT",
	"ffa": "FREE-FOR-ALL", "gun": "GUN GAME", "surv": "SURVIVAL",
}
## 이기는 방법(카운트다운에 보인다). %d는 목표 점수.
const GOALS := {
	"tdm": "FIRST TEAM TO %d KILLS", "dom": "HOLD A, B AND C  ·  FIRST TO %d",
	"kc": "PICK UP ENEMY TAGS  ·  FIRST TO %d", "hp": "HOLD THE MARKED ZONE  ·  FIRST TO %d",
	"ffa": "EVERYONE FOR THEMSELVES  ·  FIRST TO %d KILLS",
	"gun": "A NEW WEAPON EVERY KILL  ·  FINISH ALL %d",
	"surv": "HOLD OUT FOR %d WAVES",
}


static func title(mode: String) -> String:
	return str(TITLES.get(mode, mode.to_upper()))


static func goal(mode: String, limit: int) -> String:
	return str(GOALS.get(mode, "FIRST TO %d")) % limit


static func text(mode: String, limit: int, extra: Dictionary) -> String:
	var parts: Array = [title(mode)]
	if extra.has("wave"):
		parts.append_array(_wave_parts(extra["wave"], limit))
	elif extra.has("tier"):
		var tier := mini(int(extra["tier"]), GunGame.size() - 1)
		parts.append("TIER %d / %d" % [tier + 1, GunGame.size()])
		parts.append(GunGame.title(tier))
	elif bool(extra.get("overtime", false)):
		parts.append("OVERTIME, NEXT POINT WINS")
	else:
		parts.append("FIRST TO %d" % limit)
	var lives := int(extra.get("lives", -1))
	if lives >= 0:
		parts.append("LAST LIFE" if lives == 0 else "%d LIVES LEFT" % (lives + 1))
	return "  ·  ".join(PackedStringArray(parts))


## 지난 상태에서 지금 상태로 오며 생긴 일. 알릴 것이 없으면 빈 글자.
static func event(before: Dictionary, now: Dictionary) -> String:
	if before.is_empty():
		return ""
	if now.has("wave") and before.has("wave"):
		return _wave_event(before["wave"], now["wave"])
	if now.has("tier") and before.has("tier"):
		var tier := int(now["tier"])
		if tier > int(before["tier"]) and tier < GunGame.size():
			var last := tier == GunGame.size() - 1
			return ("FINAL TIER: %s" if last else "NEXT WEAPON: %s") % GunGame.title(tier)
		if tier < int(before["tier"]):
			return "DEMOTED: %s" % GunGame.title(tier)
	if int(now.get("lives", -1)) == 0 and int(before.get("lives", -1)) > 0:
		return "LAST LIFE"
	return ""


## wave는 Survival.status: [물결, 쉬는 시간, 남은 적, 보스 물결인지, 돌격 물결인지].
static func _wave_parts(wave: Array, limit: int) -> Array:
	var parts: Array = ["WAVE %d OF %d" % [mini(int(wave[0]), limit), limit]]
	if float(wave[1]) > 0.0:
		parts.append("STARTS IN %d" % ceili(float(wave[1])))
	else:
		parts.append("%d LEFT" % int(wave[2]))
	return parts


static func _wave_event(before: Array, now: Array) -> String:
	if float(before[1]) > 0.0 and float(now[1]) <= 0.0:
		if bool(now[3]):
			return "WAVE %d  ·  JUGGERNAUT INCOMING" % int(now[0])
		return ("WAVE %d  ·  FAST ATTACK" if bool(now[4]) else "WAVE %d") % int(now[0])
	if int(now[0]) > int(before[0]):
		return "WAVE %d CLEARED" % int(before[0])
	return ""
