extends RefCounted
## 팀의 할 일을 봇마다 나눈다. 모두가 한 점으로 몰려가지 않고 공격, 수비, 돌아다니기를 맡는다.
## - 점령전: 우리 거점마다 한 명이 지키고, 나머지는 둘셋씩 남의 거점을 친다. 거점 안에서도 흩어져 선다.
## - 하드포인트: 두셋이 안에, 나머지는 둘레의 엄폐물에. 옮기기 전에 바깥 사람이 먼저 다음 자리로 간다.
## - 킬 컨펌드: 군번줄 하나에 봇 하나, 쓰러뜨린 봇이 먼저. 사람이 바로 옆에 있으면 사람에게 남겨 둔다.
## - 팀 데스매치, 개인전: 통로를 나눠 돌아다닌다(bot_roam.gd). 봇이 둘 이상이면 사람마다
##   한 명은 곁을 따른다.
## - 생존: 우리 편은 사람 둘레를 지키고, 적은 맡은 몫대로 몰려온다.
## - 감염: 생존자는 함께 버티고, 감염자는 가장 가까운 생존자를 쫓는다.
## - 폭탄전: 이 스크립트를 잇는 bomb_orders.gd가 나눈다.
## 거점을 두고 싸우는 방식에서 크게 뒤진 팀(MatchRules.behind)은 한 명을 더 공격에 보낸다.
## 자리만 정한다. 싸우고 숨는 것은 봇이 스스로 판단한다(combat_bot.gd).

const BotCalls := preload("res://game/bots/bot_calls.gd")
const BotRoam := preload("res://game/bots/bot_roam.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const CoverMap := preload("res://game/bots/cover_map.gd")
const Infection := preload("res://game/match/infection.gd")
const WeaponSense := preload("res://game/bots/weapon_sense.gd")
const Participant := preload("res://game/net/participant.gd")
## 거점 안에서 서는 자리(가운데에서의 거리)와, 둘레를 지키는 자리의 거리.
const RING := 2.2
const POST_NEAR := 4.5
const POST_FAR := 12.0
const POST_TRIES := 7
## 적의 군번줄과 우리 군번줄을 주우러 가는 가장 먼 거리. 우리 것은 바로 곁의 것만 줍는다: 멀리까지 막으러
## 다니면 군번줄의 절반이 점수가 되지 못해 판이 10분을 넘긴다.
const TAG_REACH := 50.0
const DENY_REACH := 5.0
## 하드포인트가 옮기기 이만큼(초) 전에 바깥 사람이 다음 자리로 간다.
const ROTATE_EARLY := 13.0
## 몰려가는 쪽의 저격수: 이만큼(초)마다 한 번, 앞의 PERCH_TIME초만 자리를 잡고 나머지는 함께 밀고 간다.
const PERCH_TURN := 26.0
const PERCH_TIME := 11.0

## 칼을 든 적을 기다리는 자리에서 살피는 둘레(m).
const FIELD := 18.0

var roam := BotRoam.new()
## 사람의 팀 신호를 듣고 맡은 일. 다른 일보다 먼저 한다.
var calls := BotCalls.new()

var _cover: CoverMap
## 봇 id -> [맡은 일(글자), 거점이나 군번줄 번호]. 일을 자꾸 바꾸지 않게 기억한다.
var _jobs := {}
## 조마다 버티기로 고른 자리.
var _forts: Array = []


func use_map(map: Node3D, cover: CoverMap) -> void:
	_cover = cover
	_forts.clear()
	roam.use_map(map, cover)
	_jobs.clear()


func reset() -> void:
	calls.reset()
	_jobs.clear()
	_forts.clear()
	roam.reset()


## 다시 태어난 봇은 하던 일을 잊는다.
func drop(id: int) -> void:
	calls.finish(id)
	_jobs.erase(id)


## 사람이 팀에 신호를 보냈다(team_calls.gd). 들은 봇의 번호를 돌려준다(없으면 0).
func hear(
	peers: Dictionary[int, Participant], views: Dictionary, _rules, team: int, call: Array,
	now: float
) -> int:
	return calls.hear(peers, views, team, call, now)


## 신호를 듣고 맡은 일이 있으면 그 일을 시킨다.
func _answer(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, now: float
) -> bool:
	var task := calls.task(peers, id, now)
	if task.is_empty():
		return false
	_job(id, "call", 0)
	_give(peers, views, id, task[0], task[1], task[2], true)
	return true


func spotted(team: int, _enemy: int, at: Vector3, now: float) -> void:
	roam.spotted(team, at, now)


## 일을 다시 나눈다. 팀마다 1초에 두세 번이면 되므로, turns번에 나눠 부르면 이번 차례(turn)의 팀만 한다.
func update(
	peers: Dictionary[int, Participant], views: Dictionary, rules, now: float, turn := 0, turns := 1
) -> void:
	var teams := {}
	for id: int in views:
		if peers.has(id) and peers[id].player.alive:
			var team := peers[id].team
			if posmod(team, turns) != turn or _answer(peers, views, id, now):
				continue
			if not teams.has(team):
				teams[team] = []
			teams[team].append(id)
	for team: int in teams:
		_assign(peers, views, rules, team, teams[team], now)
		var zone := _enemy_zone(rules, team)
		for id: int in teams[team]:
			peers[id].bot.memory.zone = zone


## 상대가 서 있는 거점의 가운데: 다투는 곳, 없으면 상대가 차지하는 곳. 없으면 INF.
static func _enemy_zone(rules, team: int) -> Vector3:
	if rules.hardpoint != null:
		var hill = rules.hardpoint
		var theirs: bool = hill.active >= 0 and (hill.contested or hill.holder == 1 - team)
		return hill.centers[hill.active] if theirs else Vector3.INF
	var found := Vector3.INF
	if rules.domination != null:
		for index in rules.domination.centers.size():
			if rules.domination.contested.has(index):
				return rules.domination.centers[index]
			if int(rules.domination.capturing[index]) == 1 - team:
				found = rules.domination.centers[index]
	return found


## 일을 마친 봇 하나에게 다음 일을.
func next(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, rules, now: float
) -> void:
	var job: Array = _jobs.get(id, ["roam", 0])
	if calls.is_busy(id, now) and calls.arrived(id, views[id].order):
		peers[id].bot.done = false
	elif str(job[0]) == "roam":
		_roam(peers, views, id, now)
	else:
		var view: BotView = views[id]
		if view.order != BotView.Order.HOLD:
			_assign(peers, views, rules, peers[id].team, [id], now)
		peers[id].bot.done = false


func _assign(
	peers: Dictionary[int, Participant], views: Dictionary, rules, team: int, ids: Array, now: float
) -> void:
	match rules.mode:
		"dom":
			_domination(peers, views, rules.domination, team, ids, now, rules.behind == team)
		"hp":
			_hardpoint(peers, views, rules.hardpoint, team, ids, now, rules.behind == team)
		"kc":
			_tags(peers, views, rules.tags, team, ids, now)
		"surv":
			if team == 0:
				_guard_people(peers, views, team, ids, 6)
			else:
				_attack_wave(peers, views, ids, now)
		"inf":
			if team == Infection.SURVIVORS:
				_guard_people(peers, views, team, ids, 4, true)
			else:
				_attack_wave(peers, views, ids, now)
		"elim":
			if rules.elimination.hunting():
				_attack_wave(peers, views, ids, now)
			else:
				_team_fight(peers, views, team, ids, now)
		_:
			_team_fight(peers, views, team, ids, now)


# ---------------------------------------------------------------- 방식마다


func _domination(
	peers: Dictionary[int, Participant], views: Dictionary, zones, team: int, ids: Array, now: float,
	behind := false
) -> void:
	var held: Array = []
	var wanted: Array = []
	var threatened: Array = []
	for index in zones.centers.size():
		if int(zones.owners[index]) != team:
			wanted.append(index)
		elif int(zones.capturing[index]) >= 0 and int(zones.capturing[index]) != team:
			threatened.append(index)
		else:
			held.append(index)
	# 할 일을 급한 차례로 늘어놓는다: [맡은 일, 거점].
	var slots: Array = []
	for index: int in threatened:
		slots.append(["retake", index])
	_by_distance(wanted, zones.centers, _middle_of(peers, ids))
	var held_all := wanted.is_empty()
	for index: int in wanted:
		slots.append(["attack", index])
	if held.size() + threatened.size() <= 1:
		for index: int in wanted:
			slots.append(["attack", index])
	elif behind and not held_all:
		slots.append(["attack", wanted[0]])
	if ids.size() >= 4 or held_all:
		for index: int in held:
			slots.append(["defend", index])
	for index: int in threatened + wanted:
		slots.append(["attack" if wanted.has(index) else "retake", index])
	while slots.size() < ids.size():
		slots.append(["roam", 0])
	var given := _match_slots(peers, ids, slots.slice(0, ids.size()), zones.centers)
	var inside := {}
	for id: int in ids:
		var slot: Array = given[id]
		var index := int(slot[1])
		inside[index] = int(inside.get(index, 0)) + 1
		match str(slot[0]):
			"roam":
				_job(id, "roam", 0)
				_keep_roaming(peers, views, id, now)
			"defend":
				_post(peers, views, id, "defend", index, zones.centers[index])
			_:
				var hot := int(zones.owners[index]) == 1 - team
				_stand(peers, views, id, str(slot[0]), index, zones.centers[index],
					int(inside[index]), hot)


func _hardpoint(
	peers: Dictionary[int, Participant], views: Dictionary, hill, team: int, ids: Array, now: float,
	behind := false
) -> void:
	if hill.centers.is_empty():
		return
	var place: int = hill.active if hill.active >= 0 else hill.next_zone()
	var moving: bool = hill.active >= 0 and hill.time_left <= ROTATE_EARLY
	var holding: bool = hill.holder == team
	var center: Vector3 = hill.centers[place]
	var order := ids.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool:
		return _gap(peers, a, center) < _gap(peers, b, center))
	# 크게 뒤진 팀은 빼앗아야 할 때 한 명을 더 넣고, 옮길 때가 되면 바깥 사람이 모두 다음 자리를 먼저 잡으러 간다.
	var push := int(behind and not holding and not moving)
	var within := maxi(ceili(ids.size() * (0.5 if holding else 0.67)) + push, 1)
	var early := 0
	for rank in order.size():
		var id: int = order[rank]
		if rank < within:
			_stand(peers, views, id, "hill", place, center, rank, not holding)
		elif moving and (behind or early * 2 < ids.size()):
			early += 1
			_post(peers, views, id, "rotate", hill.next_zone(), hill.centers[hill.next_zone()])
		elif rank - within < 2:
			_post(peers, views, id, "outside", place, center)
		else:
			_job(id, "roam", 0)
			_keep_roaming(peers, views, id, now)


## 가까운 군번줄부터 봇 하나씩. 쓰러뜨린 봇이 먼저 줍고(가장 가깝고, 그 자리를 보고 있다), 적의
## 군번줄(점수)을 우리 것(막기)보다 멀리까지 주우러 간다. 하나를 맡으면 되도록 끝까지 간다.
func _tags(
	peers: Dictionary[int, Participant], views: Dictionary, tags, team: int, ids: Array, now: float
) -> void:
	var bids: Array = []
	for tag: Array in tags.tags:
		var at: Vector3 = tag[1]
		if _person_near(peers, team, at, 7.0):
			continue
		var enemy := int(tag[2]) != team
		for id: int in ids:
			var gap := _gap(peers, id, at)
			if gap > (TAG_REACH if enemy else DENY_REACH):
				continue
			if _jobs.get(id, ["", 0]) == ["tag", tag[0]]:
				gap *= 0.6
			if enemy and is_same(peers[id], tag[4]):
				gap *= 0.5
			bids.append([gap, id, tag])
	bids.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var free := ids.duplicate()
	var taken := {}
	for bid: Array in bids:
		var id: int = bid[1]
		var tag: Array = bid[2]
		if taken.has(tag[0]) or not free.has(id):
			continue
		taken[tag[0]] = true
		free.erase(id)
		_job(id, "tag", tag[0])
		_give(peers, views, id, BotView.Order.GO, tag[1], 0.0, true)
	_team_fight(peers, views, team, free, now)


## 팀 데스매치, 개인전, 건 게임, 섬멸전, 감염.
func _team_fight(
	peers: Dictionary[int, Participant], views: Dictionary, team: int, ids: Array, now: float
) -> void:
	var people: Array = []
	for id: int in peers:
		if not views.has(id) and peers[id].team == team and peers[id].player.alive:
			people.append(id)
	var buddies := {}
	for id: int in ids:
		# 봇이 둘 이상이면 사람마다 한 명이 곁을 따른다. 하나뿐인 봇은 붙지 않고 돌아다닌다.
		if buddies.size() < people.size() and ids.size() >= 2:
			var person: int = people[buddies.size()]
			buddies[person] = id
			_job(id, "buddy", person)
			_give(peers, views, id, BotView.Order.ESCORT,
				peers[person].player.global_position, 16.0)
			continue
		_job(id, "roam", 0)
		_keep_roaming(peers, views, id, now)


## 생존의 우리 편과 감염의 생존자: squad명씩 나뉘어 버틴다. 앞의 조부터 사람 한 명씩의 둘레를 지키고,
## 남은 조는 저마다 맵의 한 자리를 골라 지킨다. 혼자 남은 봇은 다른 조로 간다: 흩어진 사람은 하나씩
## 쓰러진다. leads는 사람 흉내를 내는 봇의 기록에 켠다(tests/telemetry/bot_lab.gd): 다른 봇이 사람처럼 따른다.
## blades는 적이 칼을 들고 달려드는 방식(감염)인지: 다가오는 적이 보이는 자리에서 버틴다.
func _guard_people(
	peers: Dictionary[int, Participant], views: Dictionary, team: int, ids: Array, squad: int,
	blades := false
) -> void:
	var people: Array = []
	for id: int in peers:
		var leads: bool = not views.has(id) or peers[id].leads
		if leads and peers[id].team == team and peers[id].player.alive:
			people.append(peers[id].player.global_position)
	var counts := {}
	for id: int in peers:
		if views.has(id) and peers[id].team == team and peers[id].player.alive:
			counts[_squad_of(id, squad)] = int(counts.get(_squad_of(id, squad), 0)) + 1
	for id: int in ids:
		var group := _company(_squad_of(id, squad), counts, people.size())
		var follows: bool = group < people.size() and not peers[id].leads
		var center: Vector3 = people[group] if follows else _stronghold(
			maxi(group - people.size(), 0), peers[id].player.global_position, blades)
		var view: BotView = views[id]
		var job: Array = _jobs.get(id, ["", 0])
		# 사람이나 조가 자리를 옮겼을 때만 따라 옮긴다.
		if str(job[0]) == "guard" and view.spot.distance_to(center) < 13.0:
			continue
		_job(id, "guard", 0)
		_give(peers, views, id, BotView.Order.HOLD, _free_post(views, id, center, 3.0, 10.0), 9.0)


static func _squad_of(id: int, squad: int) -> int:
	return floori(float(id % 1000) / squad)


## 혼자 남은 조는 사람이 가장 많은 다른 조를 따른다(같으면 앞의 조). 사람을 따르는 조(앞의 people개)는
## 혼자여도 그대로 둔다.
static func _company(group: int, counts: Dictionary, people: int) -> int:
	if int(counts.get(group, 0)) > 1 or group < people:
		return group
	var best := group
	for other: int in counts:
		var gap := int(counts[other]) - int(counts.get(best, 0))
		if gap > 0 or gap == 0 and other < best:
			best = other
	return best


## 조가 버틸 자리: 숨을 곳이 많고 멀리서 보이지 않으며 다른 조와 떨어진 지점. 칼을 든 적을 기다릴 때는
## (blades) 숨는 것보다 가까운 둘레가 트인 것이 먼저다. 한 번 고르면 끝까지 쓴다.
func _stronghold(group: int, near: Vector3, blades := false) -> Vector3:
	if _cover == null or not _cover.is_ready() or _cover.points.is_empty():
		return near
	while _forts.size() <= group:
		var best := -INF
		var chosen := near
		for index in _cover.points.size():
			var at: Vector3 = _cover.points[index]
			var value := mini(_cover.posts(at, 0.0, 8.0).size(), 12) * 2.0 \
				- near.distance_to(at) * 0.25 + randf() * 10.0
			value += _clear_ground(index) if blades else -_cover.exposure(index)
			for other: Vector3 in _forts:
				value -= maxf(24.0 - at.distance_to(other), 0.0) * 2.0
			if value > best:
				best = value
				chosen = at
		_forts.append(chosen)
	return _forts[group]


## 이 지점에서 달려오는 적을 얼마나 일찍 볼 수 있는지: 둘레(FIELD m 안)의 지점 가운데 보이는 것의 비율(0~40).
func _clear_ground(index: int) -> float:
	var at: Vector3 = _cover.points[index]
	var around := 0
	for other: Vector3 in _cover.points:
		around += int(at.distance_to(other) < FIELD)
	var seen := 0
	for other: int in _cover.vistas[index]:
		seen += int(at.distance_to(_cover.points[other]) < FIELD)
	return 40.0 * seen / maxf(around, 1.0)


## 생존의 적: 가장 가까운 사람에게 몰려간다. 멀리 보는 총은 전망 좋은 자리에서 쏘지만, 거기 눌러앉지는
## 않는다(마지막 사람도 숨어 있으면 물결이 끝나지 않는다).
func _attack_wave(
	peers: Dictionary[int, Participant], views: Dictionary, ids: Array, now: float
) -> void:
	for id: int in ids:
		var prey := _nearest_enemy(peers, id)
		if prey == Vector3.INF:
			continue
		var view: BotView = views[id]
		var sense: WeaponSense = WeaponSense.of(view.primary) if view.primary != null else null
		if sense != null and sense.style == WeaponSense.Style.SCOPE and _perches(id, now):
			_job(id, "perch", 0)
			if view.order != BotView.Order.HOLD or peers[id].bot.done:
				_give(peers, views, id, BotView.Order.HOLD, roam.perch(id, prey), 7.0)
			continue
		_job(id, "assault", 0)
		var via := Vector3.INF
		if view.order != BotView.Order.GO:
			via = roam.lane_point(id, view.feet, prey)
		_give(peers, views, id, BotView.Order.GO, prey, 0.0, now > 0.0, via)


## 저격수가 지금 자리를 잡을 차례인지. 저마다 때가 달라 한꺼번에 움직이지 않는다.
static func _perches(id: int, now: float) -> bool:
	return fposmod(now + id * 7.0, PERCH_TURN) < PERCH_TIME


# ---------------------------------------------------------------- 자리


func _keep_roaming(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, now: float
) -> void:
	if peers[id].bot.done or views[id].order in [BotView.Order.HOLD, BotView.Order.ESCORT] \
			and not roam.settled(id, now):
		_roam(peers, views, id, now)


func _roam(peers: Dictionary[int, Participant], views: Dictionary, id: int, now: float) -> void:
	var view: BotView = views[id]
	var bot: CombatBot = peers[id].bot
	if roam.settled(id, now):
		bot.done = false
		return
	var plan := roam.plan(id, peers[id].team, view, bot.skill.courage, now)
	var order: BotView.Order = BotView.Order.HOLD if plan["hold"] else BotView.Order.ROAM
	_give(peers, views, id, order, plan["spot"], 9.0 if plan["hold"] else 0.0, false, plan["via"])


## 거점 안에 선다. rank가 다르면 서로 다른 자리.
func _stand(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, job: String, index: int,
	center: Vector3,
	rank: int, hot: bool
) -> void:
	var fresh: bool = _jobs.get(id, ["", 0]) != [job, index]
	_job(id, job, index)
	if fresh or peers[id].bot.done and views[id].spot.distance_to(center) > RING + 0.5:
		var angle := rank * 2.4 + (id % 7) * 0.3
		var spot := center + Vector3(cos(angle), 0.0, sin(angle)) * RING
		if _cover != null and not views[id].clear(center + Vector3.UP * 0.6, spot + Vector3.UP * 0.6):
			spot = center
		_give(peers, views, id, BotView.Order.HOLD, spot, 3.2, true)
	views[id].hot = hot


## 거점 둘레의 엄폐물에서 지킨다.
func _post(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, job: String, index: int,
	center: Vector3
) -> void:
	if _jobs.get(id, ["", 0]) == [job, index]:
		return
	_job(id, job, index)
	_give(peers, views, id, BotView.Order.HOLD,
		_free_post(views, id, center, POST_NEAR, POST_FAR), 7.0)


## 다른 봇이 맡지 않은 둘레 자리. 없으면 가운데 근처.
func _free_post(
	views: Dictionary, id: int, center: Vector3, inner: float, outer: float
) -> Vector3:
	if _cover == null:
		return center
	var rated: Array = []
	for at: Vector3 in _cover.posts(center, inner, outer):
		var cost: float = views[id].feet.distance_to(at) * 0.4 + randf() * 8.0
		for other: int in views:
			if other != id and views[other].spot.distance_to(at) < 3.5:
				cost += 20.0
		rated.append([cost, at])
	rated.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# 가운데가 보이는 자리를 고르되, 좋은 차례로 몇 곳만 광선으로 확인한다.
	for row: Array in rated.slice(0, POST_TRIES):
		if views[id].clear(center + Vector3.UP * 1.4, (row[1] as Vector3) + Vector3.UP * 1.4):
			return row[1]
	return rated[0][1] if not rated.is_empty() else center


func _give(
	peers: Dictionary[int, Participant], views: Dictionary, id: int, order: BotView.Order,
	spot: Vector3,
	leash := 0.0, urgent := false, via := Vector3.INF
) -> void:
	var view: BotView = views[id]
	var same := view.order == order and view.spot.distance_to(spot) < 0.5
	view.order = order
	view.spot = spot
	view.leash = leash
	view.urgent = urgent
	view.hot = false
	if not same:
		view.watch = []
	if same and not peers[id].bot.done:
		return
	view.via = via
	peers[id].bot.take_order()


func _job(id: int, job: String, index: int) -> void:
	if str(_jobs.get(id, ["", 0])[0]) == "roam" and job != "roam":
		roam.leave(id)
	_jobs[id] = [job, index]


# ---------------------------------------------------------------- 셈


## 할 일과 봇을 가까운 짝끼리 묶는다. 하던 일이면 더 가깝게 쳐서 자꾸 바꾸지 않는다.
func _match_slots(
	peers: Dictionary[int, Participant], ids: Array, slots: Array, centers: Array
) -> Dictionary:
	var given := {}
	var free := ids.duplicate()
	for slot: Array in slots:
		var best := 0
		var best_cost := INF
		for id: int in free:
			var cost := 30.0
			if str(slot[0]) != "roam":
				cost = _gap(peers, id, centers[slot[1]])
			if _jobs.get(id, ["", 0]) == slot:
				cost = cost * 0.5 - 6.0
			if cost < best_cost:
				best = id
				best_cost = cost
		given[best] = slot
		free.erase(best)
	return given


func _gap(peers: Dictionary[int, Participant], id: int, at: Vector3) -> float:
	return (peers[id].player.global_position as Vector3).distance_to(at)


func _by_distance(indices: Array, centers: Array, from: Vector3) -> void:
	indices.sort_custom(func(a: int, b: int) -> bool:
		return from.distance_to(centers[a]) < from.distance_to(centers[b]))


func _middle_of(peers: Dictionary[int, Participant], ids: Array) -> Vector3:
	var sum := Vector3.ZERO
	for id: int in ids:
		sum += peers[id].player.global_position
	return sum / maxf(ids.size(), 1.0)


func _nearest_enemy(peers: Dictionary[int, Participant], id: int) -> Vector3:
	var best := Vector3.INF
	var best_gap := INF
	for other: int in peers:
		if peers[other].team == peers[id].team or not peers[other].player.alive:
			continue
		var at: Vector3 = peers[other].player.global_position
		if _gap(peers, id, at) < best_gap:
			best = at
			best_gap = _gap(peers, id, at)
	return best


## 우리 편 사람이 at 가까이에 있는지.
func _person_near(
	peers: Dictionary[int, Participant], team: int, at: Vector3, reach: float
) -> bool:
	for id: int in peers:
		if peers[id].kind != "bot" and peers[id].team == team \
				and peers[id].player.alive and _gap(peers, id, at) < reach:
			return true
	return false
