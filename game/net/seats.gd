extends RefCounted
## 잠깐 끊긴 사람의 자리(서버). 들어온 사람에게 아무도 짐작할 수 없는 표(token)를 주고, 끊기면 그 사람의 판
## 기록을 KEEP초 동안 맡아 둔다. 표를 들고 다시 들어오면 같은 판의 점수와 팀, 목숨을 돌려받는다. 맡아 둔 자리도
## 정원에 든다. 스스로 나갔거나 내보낸 사람의 자리는 두지 않는다(forget).
## 노드와 무관해 단위 테스트한다. 들이고 내보내는 일은 net_server.gd가 한다.

const MatchScore := preload("res://game/match/match_score.gd")
const Participant := preload("res://game/net/participant.gd")
## 다시 시도하는 쪽(connector.gd)이 표를 쓸 수 있는 시간(초).
const KEEP := 60.0
const TOKEN_BYTES := 16
## 같은 판으로 돌아왔을 때 돌려주는 기록(participant.gd의 칸 이름). 점수판의 것(MatchScore.MATCH_STATS)에 더한다.
const SAME_MATCH := ["hill_time", "held", "lives", "tier", "streak", "streaks"]
## 판이 바뀌었어도 남는 것: 규칙 제안을 얼마나 자주 하는지 세는 기록.
const ALWAYS := ["joined", "proposed"]

## 지금 있는 사람의 번호 -> 표.
var _tokens := {}
## 표 -> {match, until, team, score, alive, respawn, stats, always}.
var _held := {}


## 들어온 사람에게 줄 새 표.
func issue(id: int) -> String:
	var token := Crypto.new().generate_random_bytes(TOKEN_BYTES).hex_encode()
	_tokens[id] = token
	return token


## 이 표를 가지고 지금 들어와 있는 사람. 없으면 0. 표를 가진 사람이 또 들어온다면 앞의 접속은 끊긴 것이다
## (회선이 바뀌면 서버는 한참 뒤에야 안다).
func holder(token: String) -> int:
	var id: Variant = _tokens.find_key(token) if not token.is_empty() else null
	return int(id) if id != null else 0


## 끊긴 사람의 기록을 맡는다. match_index는 지금 몇 번째 판인지, score는 그 팀의 점수(개인전). 맡았으면 true.
func hold(id: int, entry: Participant, match_index: int, score: int, now: float) -> bool:
	if not _tokens.has(id):
		return false
	_held[_tokens[id]] = {
		"match": match_index, "until": now + KEEP, "team": entry.team, "score": score,
		"alive": bool(entry.player.alive), "respawn": entry.respawn,
		"stats": _copy(entry, MatchScore.MATCH_STATS + SAME_MATCH), "always": _copy(entry, ALWAYS),
	}
	_tokens.erase(id)
	return true


## 자리를 두지 않는다.
func forget(id: int) -> void:
	_tokens.erase(id)


## 표를 받고 맡아 둔 기록을 내준다. 모르는 표이거나 늦었으면 빈 사전.
func claim(token: String, now: float) -> Dictionary:
	_drop_old(now)
	var kept: Dictionary = _held.get(token, {})
	_held.erase(token)
	return kept


## 맡아 둔 자리의 수.
func count(now: float) -> int:
	_drop_old(now)
	return _held.size()


## 맡아 둔 기록을 새 참가자 기록에 되돌린다. 같은 판이면 true: 팀과 자리는 부른 쪽이 정한다.
static func give_back(entry: Participant, kept: Dictionary, match_index: int) -> bool:
	if kept.is_empty():
		return false
	_put(entry, kept["always"])
	if int(kept["match"]) != match_index:
		return false
	_put(entry, kept["stats"])
	# 죽어서 기다리다가 끊었다 들어와 바로 살아나지 못하게 한다.
	entry.player.alive = kept["alive"]
	entry.respawn = kept["respawn"]
	return true


func _drop_old(now: float) -> void:
	for token: String in _held.keys():
		if now > float(_held[token]["until"]):
			_held.erase(token)


static func _copy(entry: Participant, keys: Array) -> Dictionary:
	var copy := {}
	for key: String in keys:
		var value: Variant = entry.get(key)
		copy[key] = (value as Array).duplicate() if value is Array else value
	return copy


static func _put(entry: Participant, copy: Dictionary) -> void:
	for key: String in copy:
		entry.set(key, copy[key])
