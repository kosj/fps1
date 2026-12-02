extends RefCounted
## 킬 컨펌드(Call of Duty: Modern Warfare 3 이후의 모드). 적을 쓰러뜨리면 그 자리에 군번줄이 떨어진다.
## 적의 군번줄을 주우면 우리 팀 1점(킬 확인), 아군의 군번줄을 주우면 상대 점수를 막는다(킬 거부).
## 줍지 않은 군번줄은 LIFETIME 뒤 사라진다. 원작은 10분에 65점이지만 이 게임의 판은 5분이라 25점.
## 판정 권한이 있는 쪽에서만 돌고, 클라이언트는 status_for 결과로 군번줄을 그린다.

const SCORE_LIMIT := 25
const PICKUP_RADIUS := 1.5
const PICKUP_HEIGHT := 2.2
const LIFETIME := 30.0
## 봇은 이 거리 안의 군번줄을 주우러 간다(m).
const BOT_REACH := 18.0

## 바닥의 군번줄. 각 항목은 [번호, 위치, 쓰러진 사람의 팀, 남은 시간].
var tags: Array = []
## 지금까지 확인(적 군번줄)·거부(아군 군번줄)한 수(자동 테스트 통계).
var confirmed := 0
var denied := 0
var _next := 1


## 쓰러진 자리에 군번줄을 떨어뜨린다.
func drop(at: Vector3, victim_team: int) -> void:
	tags.append([_next, at, victim_team, LIFETIME])
	_next += 1


## 한 틱: 시간이 다 된 군번줄을 지우고, 살아 있는 사람이 닿은 군번줄을 줍는다.
## 적 군번줄이면 그 팀 점수(team_scores)를 올리고, 주운 사람의 기록(confirms, denies)을 늘린다.
func tick(peers: Dictionary, delta: float, team_scores: Array) -> void:
	var kept: Array = []
	for tag: Array in tags:
		tag[3] = float(tag[3]) - delta
		if float(tag[3]) <= 0.0:
			continue
		var taker := _taker(peers, tag[1])
		if taker.is_empty():
			kept.append(tag)
			continue
		var team := int(taker["team"])
		if team != int(tag[2]):
			team_scores[team] = int(team_scores[team]) + 1
			taker["confirms"] = int(taker.get("confirms", 0)) + 1
			confirmed += 1
		else:
			taker["denies"] = int(taker.get("denies", 0)) + 1
			denied += 1
	tags = kept


## 봇의 목표: BOT_REACH 안에 군번줄이 있으면 가장 가까운 것, 없으면 빈 목록(평소처럼 돌아다닌다).
## 점령전의 Domination과 같은 모양이라 Authority.bot_cmd가 함께 쓴다.
func objectives_for(_team: int, position: Vector3) -> Array:
	var best: Array = []
	var best_distance := BOT_REACH
	for tag: Array in tags:
		var at: Vector3 = tag[1]
		var distance := Vector2(at.x - position.x, at.z - position.z).length()
		if distance < best_distance:
			best = [at]
			best_distance = distance
	return best


func hold_zone_for(_team: int, _position: Vector3) -> int:
	return -1


## 한 참가자에게 보낼 상태: [군번줄들([번호, 위치, 쓰러진 사람의 팀]), 내 확인 수, 내 거부 수].
func status_for(entry: Dictionary) -> Array:
	var rows: Array = []
	for tag: Array in tags:
		rows.append([tag[0], tag[1], tag[2]])
	return [rows, int(entry.get("confirms", 0)), int(entry.get("denies", 0))]


## 새 판(맵이 바뀌면 다른 자리가 되므로 군번줄도 지운다).
func reset() -> void:
	tags.clear()


func _taker(peers: Dictionary, at: Vector3) -> Dictionary:
	for id: int in peers:
		var entry: Dictionary = peers[id]
		var player = entry["player"]
		if not player.alive:
			continue
		var feet: Vector3 = player.global_position
		var flat := Vector2(feet.x - at.x, feet.z - at.z).length()
		if flat <= PICKUP_RADIUS and absf(feet.y - at.y) <= PICKUP_HEIGHT:
			return entry
	return {}
