extends RefCounted
## 사람의 팀 신호(game/match/team_calls.gd)를 들은 봇이 할 일. 가까운 봇 한둘이 하던 일을 놓고 잠깐 따른다.
## - ENEMY HERE: 하나가 그리로 간다. / GO HERE, DEFEND: 하나가 그 자리를 지킨다. / ATTACK: 둘이 들어간다.
## - GET THE TAG: 하나가 주우러 간다. / FOLLOW ME: 둘이 따라다닌다. / NEED BACKUP, HOLD HERE: 둘이 곁에 온다.
## 한 사람의 새 신호는 앞의 신호를 대신한다. 폭탄을 놓거나 해체하는 봇과 싸우는 봇은 부르지 않는다.
## 봇은 신호가 말한 자리만 안다: 벽 너머의 적을 알게 되지 않는다.

const BotView := preload("res://game/bots/bot_view.gd")
const Participant := preload("res://game/net/participant.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
## 뜻 -> [몇이 듣는지, 얼마 동안(초)].
const ANSWERS := {
	TeamCalls.Kind.ENEMY: [1, 9.0], TeamCalls.Kind.GO: [1, 14.0],
	TeamCalls.Kind.ATTACK: [2, 20.0], TeamCalls.Kind.DEFEND: [1, 20.0],
	TeamCalls.Kind.TAG: [1, 10.0], TeamCalls.Kind.FOLLOW: [2, 20.0],
	TeamCalls.Kind.BACKUP: [2, 14.0], TeamCalls.Kind.HOLD: [2, 20.0],
}
## 이보다 먼(m) 봇은 듣지 않는다.
const REACH := 45.0
## 자리를 지킬 때 벗어나도 되는 거리와, 나란히 설 때의 간격(m).
const LEASH := 4.0
const APART := 1.8
const FOLLOW_LEASH := 7.0

## 봇 id -> [뜻, 자리, 부른 사람, 끝나는 때, 몇 번째로 들었는지].
var _tasks := {}


func reset() -> void:
	_tasks.clear()


func finish(id: int) -> void:
	_tasks.erase(id)


func is_busy(id: int, now: float) -> bool:
	return _tasks.has(id) and now < float(_tasks[id][3])


## 신호를 들을 봇을 고른다. call은 [부른 사람, 뜻, 이름, 글자, 자리]. 가장 가까운 봇의 번호, 아무도 없으면 0.
func hear(
	peers: Dictionary[int, Participant], views: Dictionary, team: int, call: Array, now: float
) -> int:
	var caller := int(call[0])
	var kind := int(call[1])
	if not ANSWERS.has(kind):
		return 0
	for id: int in _tasks.keys():
		if int(_tasks[id][2]) == caller:
			finish(id)
	var at: Vector3 = call[4]
	var near: Array = []
	for id: int in views:
		if not peers.has(id) or peers[id].team != team or not peers[id].player.alive:
			continue
		var gap := (peers[id].player.global_position as Vector3).distance_to(at)
		var works: bool = views[id].order == BotView.Order.USE or peers[id].bot.target != 0
		if gap <= REACH and not works and not is_busy(id, now):
			near.append([gap, id])
	near.sort()
	near = near.slice(0, ANSWERS[kind][0])
	for rank in near.size():
		_tasks[near[rank][1]] = [kind, at, caller, now + float(ANSWERS[kind][1]), rank]
	return int(near[0][1]) if not near.is_empty() else 0


## 지금 할 일: [종류(BotView.Order), 자리, 벗어나도 되는 거리]. 다 했거나 부른 사람이 쓰러졌으면 빈 목록.
func task(peers: Dictionary[int, Participant], id: int, now: float) -> Array:
	if not is_busy(id, now):
		finish(id)
		return []
	var row: Array = _tasks[id]
	var kind := int(row[0])
	if kind == TeamCalls.Kind.ENEMY or kind == TeamCalls.Kind.TAG:
		return [BotView.Order.GO, row[1], 0.0]
	if kind == TeamCalls.Kind.FOLLOW:
		var leader: Participant = peers.get(row[2])
		if leader == null or not leader.player.alive:
			finish(id)
			return []
		return [BotView.Order.ESCORT, leader.player.global_position, FOLLOW_LEASH]
	# 부른 사람이 서 있는 자리면 옆에, 가리킨 자리면 바로 거기에 선다. 둘째는 다른 쪽에.
	var side := APART if kind in [TeamCalls.Kind.BACKUP, TeamCalls.Kind.HOLD] else 0.0
	side = side if int(row[4]) == 0 else -APART
	return [BotView.Order.HOLD, row[1] + Vector3(side, 0.0, 0.0), LEASH]


## 봇이 하던 것을 마쳤다. 가 보라는 곳에 닿았으면 신호의 일도 끝나 false, 지키거나 따르는 중이면 true.
func arrived(id: int, order: BotView.Order) -> bool:
	if order == BotView.Order.GO:
		finish(id)
		return false
	return true
