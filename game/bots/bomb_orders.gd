extends "res://game/bots/bot_orders.gd"
## 폭탄전의 할 일을 나눈다. 다른 방식은 bot_orders.gd 그대로다. 봇 감독은 늘 이것을 쓴다.
## - 공격팀은 라운드마다 한 자리를 골라 함께 간다(사람이 다른 자리에 가 있으면 그리로 바꾼다). 절반이
##   모이거나 시간이 얼마 없으면 가장 가까운 봇이 폭탄을 놓고, 나머지는 둘레의 엄폐물에서 지킨다.
## - 폭탄이 놓이면 공격팀은 둘레에서 해체하러 오는 사람을 기다린다. 한 명은 늘 폭탄이 보이는 자리에서
##   폭탄을 본다. 혼자 남은 공격자는 시간이 제 편이다: 폭탄이 보이지 않는 곳에 숨었다가, 해체하는 데
##   걸리는 시간보다 자주 나와서 본다(상대가 해체하는 것은 아무도 알려 주지 않는다).
## - 수비팀은 두 자리에 나눠 선다. 놓이면 모두 그리로 가고, 가장 가까운 봇이 해체한다.
## - 사람이 자리에 서 있으면 놓기와 해체는 사람에게 맡긴다. 시간이 없을 때만 봇이 나선다.

const BombRules := preload("res://game/match/bomb_rules.gd")
## 이 안에 있으면 자리에 모인 것으로 친다(m).
const GATHER := 20.0
## 라운드가 이만큼(초) 남으면 모이기를 기다리지 않고, 사람에게 맡기지도 않는다.
## 라운드를 짧게 정했으면 그 HURRY_SHARE만큼.
const HURRY := 35.0
const HURRY_SHARE := 0.4
## 사람이 이 안에 있으면 맡긴다(m).
const YIELD := 5.0
const POST_ROOM := 6.0
const WORK_LEASH := 2.5
## 폭탄을 보는 자리와 숨는 자리의 거리(m), 폭탄 가방과 웅크린 눈의 높이(m).
const SIGHT_NEAR := 6.0
const SIGHT_FAR := 20.0
const BAG_HEIGHT := 0.7
const EYE_HEIGHT := 1.0
const SIGHT_TRIES := 14
## 혼자 남은 공격자: PEEK_TURN초마다 PEEK_TIME초 동안 나와서 본다. 해체(7초)를 놓치지 않는다.
const PEEK_TURN := 6.0
const PEEK_TIME := 2.2

## 이번 라운드에 노리는 자리와, 그것을 고른 라운드.
var _site := 0
var _picked_round := -1
## 폭탄이 보이는 자리와 보이지 않는 자리를 찾아 둔 것: 봇 id -> [보는 자리, 숨는 자리].
var _lairs := {}


func reset() -> void:
	super()
	_picked_round = -1
	_lairs.clear()


## 사람이 자리를 가리켰으면 이번 라운드는 모두 그리로 간다.
func hear(
	peers: Dictionary[int, Participant], views: Dictionary, rules, team: int, call: Array,
	now: float
) -> int:
	var bomb: BombRules = rules.bomb
	if bomb != null and team == bomb.attackers and bomb.planted == BombRules.NOWHERE:
		for index in bomb.sites.size():
			if str(bomb.sites[index][0]) == str(call[3]):
				_site = index
				_picked_round = bomb.number
	return super(peers, views, rules, team, call, now)


func _assign(
	peers: Dictionary[int, Participant], views: Dictionary, rules, team: int, ids: Array, now: float
) -> void:
	var bomb: BombRules = rules.bomb
	if bomb == null:
		super(peers, views, rules, team, ids, now)
		return
	var mine: Array = views.keys().filter(func(id: int) -> bool:
		return peers.has(id) and peers[id].team == team and peers[id].player.alive \
			and not calls.is_busy(id, now))
	if bomb.planted != BombRules.NOWHERE:
		_after_plant(peers, views, bomb, team, mine, now)
	elif team == bomb.attackers:
		_attack(peers, views, bomb, team, mine)
	else:
		_defend(peers, views, bomb, mine)


func _attack(
	peers: Dictionary[int, Participant], views: Dictionary, bomb: BombRules, team: int, ids: Array
) -> void:
	if _picked_round != bomb.number:
		_picked_round = bomb.number
		_lairs.clear()
		_site = randi() % bomb.sites.size()
	for index in bomb.sites.size():
		if index != _site and _person_near(peers, team, bomb.sites[index][1], 14.0) \
				and not _person_near(peers, team, bomb.sites[_site][1], 14.0):
			_site = index
	var center: Vector3 = bomb.sites[_site][1]
	var near := ids.filter(func(id: int) -> bool: return _gap(peers, id, center) < GATHER).size()
	var late := bomb.time_left < minf(HURRY, bomb.round_time * HURRY_SHARE)
	var planter := 0
	if (near * 2 >= ids.size() or late) and (late or not _person_near(peers, team, center, YIELD)):
		planter = _closest(peers, ids, center, ["plant", _site])
	for id: int in ids:
		if id == planter:
			_use(peers, views, id, "plant", _site, center)
		else:
			_guard_spot(peers, views, id, "cover", _site, center)


func _defend(
	peers: Dictionary[int, Participant], views: Dictionary, bomb: BombRules, ids: Array
) -> void:
	# 자리가 정해진 봇은 그대로 두고, 나머지를 적은 쪽부터 채운다.
	var counts := [0, 0]
	var free: Array = []
	for id: int in ids:
		var job: Array = _jobs.get(id, ["", 0])
		if str(job[0]) == "watch" and int(counts[job[1]]) * 2 < ids.size() + 1:
			counts[job[1]] += 1
		else:
			free.append(id)
	for id: int in free:
		var index := 0 if counts[0] < counts[1] else 1
		if counts[0] == counts[1]:
			index = 0 if _gap(peers, id, bomb.sites[0][1]) < _gap(peers, id, bomb.sites[1][1]) else 1
		counts[index] += 1
		_guard_spot(peers, views, id, "watch", index, bomb.sites[index][1])


func _after_plant(
	peers: Dictionary[int, Participant], views: Dictionary, bomb: BombRules, team: int, ids: Array,
	now: float
) -> void:
	if team == bomb.attackers:
		_hold_bomb(peers, views, bomb, team, ids, now)
		return
	var worker := 0
	var needed: float = BombRules.DEFUSE_TIME / maxf(bomb.pace, 0.1)
	# 다 해체할 시간이 남지 않았으면 매달리지 않는다.
	var hopeless := bomb.fuse_left < needed * (1.0 - bomb.progress)
	var left_to_bots := bomb.fuse_left < needed + 5.0 \
		or not _person_near(peers, team, bomb.bomb_at, YIELD)
	if left_to_bots and not hopeless:
		worker = _closest(peers, ids, bomb.bomb_at, ["defuse", bomb.planted])
	for id: int in ids:
		if id == worker:
			_use(peers, views, id, "defuse", bomb.planted, bomb.bomb_at)
		else:
			_guard_spot(peers, views, id, "bomb", bomb.planted, bomb.bomb_at)


## 놓인 폭탄을 지킨다: 한 명은 폭탄을 보고, 나머지는 둘레를 지킨다. 우리 편이 나뿐이면 숨었다 나왔다 한다.
func _hold_bomb(
	peers: Dictionary[int, Participant], views: Dictionary, bomb: BombRules, team: int, ids: Array,
	now: float
) -> void:
	var left := 0
	for id: int in peers:
		left += int(peers[id].team == team and peers[id].player.alive)
	if left == 1 and ids.size() == 1:
		var peeks := fposmod(now, PEEK_TURN) < PEEK_TIME
		_lurk(peers, views, ids[0], bomb, "peek" if peeks else "hide")
		return
	var eye := _closest(peers, ids, bomb.bomb_at, ["peek", bomb.planted])
	for id: int in ids:
		if id == eye:
			_lurk(peers, views, id, bomb, "peek")
		else:
			_guard_spot(peers, views, id, "bomb", bomb.planted, bomb.bomb_at)


## 폭탄이 보이는 자리(peek)나 보이지 않는 자리(hide)에 선다. 마땅한 곳이 없으면 둘레를 지킨다.
func _lurk(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, bomb: BombRules, job: String
) -> void:
	if _jobs.get(id, ["", 0]) == [job, bomb.planted]:
		return
	if not _lairs.has(id):
		var sight := _sight_post(views, id, bomb.bomb_at, views[id].feet, true)
		_lairs[id] = [sight, _sight_post(views, id, bomb.bomb_at, sight, false)]
	var spot: Vector3 = _lairs[id][0 if job == "peek" else 1]
	if spot == Vector3.INF:
		_guard_spot(peers, views, id, "bomb", bomb.planted, bomb.bomb_at)
		return
	_job(id, job, bomb.planted)
	_give(peers, views, id, BotView.Order.HOLD, spot, POST_ROOM, true)
	if job == "peek":
		views[id].watch = [bomb.bomb_at]


## 폭탄이 보이는(seen) 또는 보이지 않는 엄폐물 가운데 near에서 가까운 곳. 없으면 INF.
func _sight_post(
	views: Dictionary, id: int, at: Vector3, near: Vector3, seen: bool
) -> Vector3:
	if _cover == null or near == Vector3.INF:
		return Vector3.INF
	var posts := _cover.posts(at, SIGHT_NEAR, SIGHT_FAR)
	posts.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return near.distance_squared_to(a) < near.distance_squared_to(b))
	for post: Vector3 in posts.slice(0, SIGHT_TRIES):
		var sees: bool = views[id].clear(post + Vector3.UP * EYE_HEIGHT, at + Vector3.UP * BAG_HEIGHT)
		if sees == seen:
			return post
	return Vector3.INF


## 멈춰 서서 놓거나 해체한다. 가는 동안에도 싸우고 숨는 것은 봇이 정한다.
func _use(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, job: String, index: int,
	at: Vector3
) -> void:
	_job(id, job, index)
	_give(peers, views, id, BotView.Order.USE, at, WORK_LEASH, true)


## 자리 둘레의 엄폐물을 하나 골라 지킨다. 같은 일을 하고 있으면 자리를 바꾸지 않는다.
func _guard_spot(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, job: String, index: int,
	center: Vector3
) -> void:
	if _jobs.get(id, ["", 0]) == [job, index]:
		return
	_job(id, job, index)
	_give(peers, views, id, BotView.Order.HOLD,
		_free_post(views, id, center, POST_NEAR, POST_FAR), POST_ROOM)


## 가장 가까운 봇. 이미 그 일을 하고 있으면 웬만해서는 바꾸지 않는다.
func _closest(peers: Dictionary[int, Participant], ids: Array, at: Vector3, job: Array) -> int:
	var best := 0
	var best_gap := INF
	for id: int in ids:
		var gap := _gap(peers, id, at) * (0.5 if _jobs.get(id, ["", 0]) == job else 1.0)
		if gap < best_gap:
			best = id
			best_gap = gap
	return best
