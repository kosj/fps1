extends RefCounted
## 아나운서가 말할 일을 찾는다. 판의 상태를 앞의 것과 비교해 새로 생긴 일의 이름을 돌려준다.
## 노드나 화면을 모르는 순수 계산이라 단위 테스트한다(tests/test_callouts.gd).
## 시작, 1분 남음, 결과, 거점 하나하나의 주인은 match_view.gd가 직접 알린다.

const GunGame := preload("res://game/match/gun_game.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const Hardpoint := preload("res://game/match/hardpoint.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
## 남은 시간(초)이 이 선을 지날 때 하는 말.
const TIME_LINES := [[30.0, "thirty_seconds"], [10.0, "ten_seconds"]]
## 앞선 팀이 바뀐 것은 점수가 목표의 이 비율을 넘은 뒤, 이 간격(초)보다 드물게만 말한다.
const LEAD_SHARE := 0.1
const LEAD_GAP := 15.0
## 목표까지 이만큼 남으면 매치 포인트. 거점에서 점수가 흐르는 방식은 더 일찍 말한다.
const POINT_LEFT := 1
const FLOW_POINT_LEFT := 10
## 효과가 새로 켜진 것으로 보는, 남은 시간이 늘어난 양(초).
const EFFECT_JUMP := 1.0
## 킬스트릭을 얻었을 때의 말. 보급은 녹음해 둔 말이 없고, 융단 폭격은 공습의 말을 쓴다.
const READY_LINES := {
	"uav": "uav_ready", "counter_uav": "counter_uav_ready", "airstrike": "airstrike_ready",
	"carpet": "airstrike_ready",
}
## 킬스트릭 효과: [상태 칸(Killstreaks.status_for), 말].
const EFFECTS := [
	[2, "uav_friendly"], [3, "uav_enemy"], [5, "counter_uav_friendly"], [4, "counter_uav_enemy"],
]
## 물결이 시작하기 이만큼(초) 전에 준비하라고 말한다.
const READY_TIME := 5.0
## 적이 뛰어드는 물결(Survival.WAVES의 이름).
const RUSHES := ["RUSH", "BLADES"]

var _last := {}
var _leader := 0
var _lead_time := -1000.0
var _pointed := {}
var _strikes := {}


## 화면이 받은 상태(match_status.gd)에서 follow에 넘길 것을 고른다.
static func gather(status: Array, extra: Dictionary, mode: String) -> Dictionary:
	var at := MatchStatus.Field
	var team := int(status[at.TEAM])
	var first := int(status[at.SCORE_A])
	var second := int(status[at.SCORE_B])
	return {
		"own": first if team == 0 else second, "other": second if team == 0 else first,
		"team": team, "time": float(status[at.TIME]), "over": bool(status[at.OVER]),
		"limit": int(extra.get("limit", 0)), "mode": mode, "extra": extra,
		"streaks": status[at.STREAKS], "tags": status[at.TAGS], "hill": status[at.HILL],
		"zones": status[at.ZONES],
	}


## now: own, other(점수), team(내 팀), time(남은 초), over, limit, mode, extra(Roster.extra_status),
## streaks(Killstreaks.status_for), tags(DogTags.status_for), hill(Hardpoint.status_for),
## zones(거점 줄 [주인, ...]). 처음 받은 상태는 기준으로만 삼는다.
func follow(now: Dictionary) -> Array:
	var before := _last
	_last = now.duplicate()
	var counting := float(now["extra"].get("start", 0.0)) > 0.0
	var fresh: bool = before.is_empty() or float(now["time"]) > float(before["time"]) + 5.0
	if fresh or now["over"] or counting:
		_leader = 0
		_lead_time = float(now["time"]) + LEAD_GAP
		_pointed.clear()
		_see_strikes(now, [])
		return []
	var said: Array = []
	for row: Array in TIME_LINES:
		if float(before["time"]) > row[0] and float(now["time"]) <= row[0]:
			said.append(row[1])
	_check_score(now, said)
	_check_rules(before, now, said)
	_check_streaks(before["streaks"], now["streaks"], said)
	_see_strikes(now, said)
	_check_tags(before["tags"], now["tags"], said)
	_check_hill(before["hill"], now["hill"], int(now["team"]), said)
	_check_zones(before["zones"], now["zones"], int(now["team"]), said)
	return said


func _check_score(now: Dictionary, said: Array) -> void:
	var own := int(now["own"])
	var other := int(now["other"])
	var limit := int(now["limit"])
	if limit <= 0 or now["mode"] in ["gun", "surv", "inf"]:
		return
	var left := FLOW_POINT_LEFT if now["mode"] in ["dom", "hp"] else POINT_LEFT
	for row: Array in [[own, "match_point"], [other, "enemy_match_point"]]:
		if limit - int(row[0]) <= left and int(row[0]) < limit and not _pointed.has(row[1]):
			_pointed[row[1]] = true
			said.append(row[1])
	var leader := signi(own - other)
	if leader == 0 or leader == _leader or maxi(own, other) < limit * LEAD_SHARE:
		return
	var first := _leader == 0
	if first or _lead_time - float(now["time"]) >= LEAD_GAP:
		_leader = leader
		_lead_time = float(now["time"])
		# 처음 앞선 것은 말하지 않는다. 뒤집힌 것만 알릴 일이다.
		if not first:
			said.append("lead_taken" if leader > 0 else "lead_lost")


## 연장전, 건 게임의 단계, 남은 목숨, 생존의 물결.
func _check_rules(before: Dictionary, now: Dictionary, said: Array) -> void:
	var was: Dictionary = before["extra"]
	var extra: Dictionary = now["extra"]
	if bool(extra.get("overtime", false)) and not bool(was.get("overtime", false)):
		said.append("overtime")
	if int(extra.get("lives", -1)) == 0 and int(was.get("lives", -1)) > 0:
		said.append("last_life")
	if extra.has("tier") and was.has("tier"):
		var tier := int(extra["tier"])
		if tier < int(was["tier"]):
			said.append("demoted")
		elif tier > int(was["tier"]) and tier == GunGame.size() - 1:
			said.append("final_weapon")
	if extra.has("round") and was.has("round"):
		_check_round(was["round"], extra["round"], int(now["team"]), said)
	if extra.has("outbreak") and was.has("outbreak"):
		_check_infection(before, now, said)
	if extra.has("wave") and was.has("wave"):
		var line := wave_line(was["wave"], extra["wave"], int(now["limit"]))
		if not line.is_empty():
			said.append(line)


## 섬멸전의 라운드(Elimination.status: [라운드, 남은 시간, 앞 라운드를 딴 팀, 쉬는 중인지]).
static func _check_round(before: Array, now: Array, team: int, said: Array) -> void:
	if bool(now[3]) and not bool(before[3]):
		if int(now[2]) < 0:
			said.append("round_draw")
		else:
			said.append("round_won" if int(now[2]) == team else "round_lost")
	elif int(now[0]) > int(before[0]):
		said.append("round_next")


static func _check_infection(before: Dictionary, now: Dictionary, said: Array) -> void:
	if int(now["team"]) != int(before["team"]):
		said.append("infected")
	elif int(before["extra"]["outbreak"]) > 0 and int(now["extra"]["outbreak"]) <= 0:
		said.append("outbreak")
	if bool(now["extra"]["last"]) and not bool(before["extra"]["last"]):
		said.append("last_survivor")


## 물결 상태(Survival.status: [물결, 쉬는 시간, 남은 적, 저거넛이 있는지, 물결 이름])가 바뀌며 할 말.
static func wave_line(before: Array, now: Array, limit: int) -> String:
	var rest := float(now[1])
	if float(before[1]) > 0.0 and rest <= 0.0:
		if int(now[0]) >= limit:
			return "wave_final"
		if bool(now[3]):
			return "wave_boss"
		return "wave_rush" if str(now[4]) in RUSHES else "wave_start"
	if int(now[0]) > int(before[0]):
		return "wave_cleared"
	return "get_ready" if float(before[1]) > READY_TIME and rest <= READY_TIME and rest > 0.0 else ""


func _check_streaks(before: Array, now: Array, said: Array) -> void:
	if before.size() < 6 or now.size() < 6:
		return
	var gained := int(now[1]) & ~int(before[1])
	for index in Killstreaks.KINDS.size():
		var kind: String = Killstreaks.KINDS[index]
		if (gained & (1 << index)) != 0 and READY_LINES.has(kind):
			said.append(READY_LINES[kind])
	for row: Array in EFFECTS:
		if float(now[row[0]]) > float(before[row[0]]) + EFFECT_JUMP:
			said.append(row[1])


## 처음 보는 공습(줄: [번호, 팀, 자리, 남은 시간]).
func _see_strikes(now: Dictionary, said: Array) -> void:
	var streaks: Array = now["streaks"]
	for row: Array in (streaks[6] if streaks.size() > 6 else []):
		if not _strikes.has(int(row[0])):
			_strikes[int(row[0])] = true
			said.append("airstrike_friendly" if int(row[1]) == int(now["team"]) else "airstrike_enemy")


static func _check_tags(before: Array, now: Array, said: Array) -> void:
	if before.size() < 3 or now.size() < 3:
		return
	if int(now[1]) > int(before[1]):
		said.append("tag_confirmed")
	if int(now[2]) > int(before[2]):
		said.append("tag_denied")


static func _check_hill(before: Array, now: Array, team: int, said: Array) -> void:
	if before.size() < 6 or now.size() < 6 or int(now[0]) < 0:
		return
	if int(now[0]) != int(before[0]):
		said.append("hill_online")
	elif float(before[2]) > Hardpoint.REVEAL_TIME and float(now[2]) <= Hardpoint.REVEAL_TIME:
		said.append("hill_moving")
	var holder := int(now[3])
	if bool(now[4]):
		if not bool(before[4]):
			said.append("hill_contested")
	elif holder == team and int(before[3]) != team:
		said.append("hill_taken")
	elif holder >= 0 and holder != team and int(before[3]) != holder:
		said.append("hill_lost")


## 거점을 모두 차지한 순간.
static func _check_zones(before: Array, now: Array, team: int, said: Array) -> void:
	var all := func(rows: Array) -> bool:
		return rows.size() > 1 and rows.all(func(row: Array) -> bool: return int(row[0]) == team)
	if all.call(now) and not all.call(before) and not before.is_empty():
		said.append("zone_all")
