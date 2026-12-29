extends RefCounted
## 점수판 점수와 방식별 목표 기록. 경험치(game/core/progression.gd)와 같은 값을 써서,
## 화면에 뜨는 "+100 KILL" 같은 알림과 점수판 점수가 어긋나지 않게 한다.
## - 킬 100, 거점 점령 200(그 순간 거점 안에 있던 사람 모두), 군번줄 확인 75·거부 50,
##   하드포인트 위에서 점수를 얻은 시간 1초에 5, 도움은 준 피해에 따라 25~75(assists.gd).
## - 목표 칸: 점령전은 점령 수(CAPS), 킬 컨펌드는 주운 군번줄 수(TAGS), 하드포인트는 초(TIME),
##   감염은 생존자로 버틴 초(ALIVE), 폭탄전은 놓거나 해체한 폭탄 수(BOMBS, 점령과 같은 200점).
## 판이 바뀌면 모두 0부터 센다(reset).

const Progression := preload("res://game/core/progression.gd")
const HILL_SCORE_PER_SECOND := 5
## 판마다 0으로 되돌리는 참가자 기록.
const MATCH_STATS := [
	"kills", "deaths", "captures", "confirms", "denies", "assists", "assist_xp",
]
const OBJECTIVE_TITLES := {"dom": "CAPS", "kc": "TAGS", "hp": "TIME", "inf": "ALIVE",
	"bomb": "BOMBS"}
## 감염에서 생존자로 버틴 시간 1초의 점수.
const HELD_SCORE_PER_SECOND := 4
## 결과 화면에 보여 줄 상위 인원.
const PODIUM_SIZE := 3

## 점수판 줄의 칸 번호: [id, 팀, 킬, 데스, 봇 여부, 이름, 점수, 목표, 도움, 도움 점수, 핑,
## 레벨과 칭호와 명함(calling_card.gd)].
## 핑은 접속한 사람의 왕복 지연(밀리초)이고, 봇과 혼자 하는 판에서는 -1이다.
const ROW_SCORE := 6
const ROW_OBJECTIVE := 7
const ROW_ASSISTS := 8
const ROW_ASSIST_XP := 9
const ROW_PING := 10
const ROW_BADGE := 11


static func score_of(entry: Dictionary) -> int:
	return (
		int(entry.get("kills", 0)) * Progression.KILL_XP
		+ int(entry.get("captures", 0)) * Progression.CAPTURE_XP
		+ int(entry.get("confirms", 0)) * Progression.CONFIRM_XP
		+ int(entry.get("denies", 0)) * Progression.DENY_XP
		+ int(entry.get("assist_xp", 0))
		+ int(float(entry.get("hill_time", 0.0)) * HILL_SCORE_PER_SECOND)
		+ int(float(entry.get("held", 0.0)) * HELD_SCORE_PER_SECOND)
	)


## 지금 방식의 목표 기록. 판마다 0부터 세고 한 판에는 한 방식뿐이라 모두 더해도 된다.
static func objective_of(entry: Dictionary) -> int:
	return (
		int(entry.get("captures", 0)) + int(entry.get("confirms", 0))
		+ int(entry.get("denies", 0)) + int(float(entry.get("hill_time", 0.0)))
		+ int(float(entry.get("held", 0.0)))
	)


static func reset(entry: Dictionary) -> void:
	for key: String in MATCH_STATS:
		entry[key] = 0
	entry["hill_time"] = 0.0
	entry["held"] = 0.0


## 점수판의 목표 칸 머리글. 팀 데스매치는 칸이 없다(빈 글자).
static func objective_title(game_mode: String) -> String:
	return str(OBJECTIVE_TITLES.get(game_mode, ""))


## 점수가 높은 순(같으면 킬, 그다음 적게 죽은 순). 예전 서버의 6칸 줄은 킬로 점수를 셈한다.
static func sort_rows(rows: Array) -> void:
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var score_a := row_score(a)
		var score_b := row_score(b)
		if score_a != score_b:
			return score_a > score_b
		if int(a[2]) != int(b[2]):
			return int(a[2]) > int(b[2])
		return int(a[3]) < int(b[3]))


static func row_score(row: Array) -> int:
	if row.size() > ROW_SCORE:
		return int(row[ROW_SCORE])
	return int(row[2]) * Progression.KILL_XP


static func row_objective(row: Array) -> int:
	return int(row[ROW_OBJECTIVE]) if row.size() > ROW_OBJECTIVE else 0


static func row_assists(row: Array) -> int:
	return int(row[ROW_ASSISTS]) if row.size() > ROW_ASSISTS else 0


static func row_assist_xp(row: Array) -> int:
	return int(row[ROW_ASSIST_XP]) if row.size() > ROW_ASSIST_XP else 0


static func row_ping(row: Array) -> int:
	return int(row[ROW_PING]) if row.size() > ROW_PING else -1


static func row_badge(row: Array) -> int:
	return int(row[ROW_BADGE]) if row.size() > ROW_BADGE else 0


## 결과 화면의 상위 인원: [[이름, 팀, 점수, 킬, 데스, 나인지, 명함], ...]. 점수 0인 사람은 넣지 않는다.
## rows는 점수판 줄, names는 id -> 이름(없으면 줄의 이름).
static func podium(rows: Array, names: Dictionary, own_id: int) -> Array:
	var sorted := rows.duplicate()
	sort_rows(sorted)
	var top: Array = []
	for row: Array in sorted:
		if top.size() >= PODIUM_SIZE or row_score(row) <= 0:
			break
		var id := int(row[0])
		var fallback := str(row[5]) if row.size() > 5 else "PLAYER %d" % id
		top.append([str(names.get(id, fallback)), int(row[1]), row_score(row), int(row[2]),
			int(row[3]), id == own_id, row_badge(row)])
	return top
