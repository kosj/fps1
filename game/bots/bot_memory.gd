extends RefCounted
## 봇이 적에 대해 기억하는 것. 보인다고 곧바로 아는 것이 아니라, 멀리 가만히 있는 적은 늦게 알아보고
## 가까이서 뛰거나 쏘는 적은 바로 알아본다. 시야에서 사라진 적도 잠깐은 기억해 그 자리를 겨누거나
## 쫓아간다. 소리와 맞은 방향은 "그쯤에 적이 있다"는 어림짐작으로 남는다.

const BotView := preload("res://game/bots/bot_view.gd")
const BotSkill := preload("res://game/bots/bot_skill.gd")
## 알아보는 데 걸리는 시간(초): 코앞과 FAR_SIGHT m.
const NOTICE_NEAR := 0.04
const NOTICE_FAR := 1.3
const FAR_SIGHT := 50.0
## 사라진 적을 잊는 시간(초)과, 이보다 짧게 가려졌으면 다시 봐도 반응 시간이 들지 않는 시간.
const FORGET_TIME := 9.0
const BLINK_TIME := 0.5
## 공습을 부를 때 쓰는 기억의 길이(초)와, 함께 맞는다고 치는 거리(m).
const STRIKE_MEMORY := 3.0
const STRIKE_CROWD := 9.0
## 적이 어디로 가고 있는지(drift)를 볼 때 속도를 고르는 시간(초). 좌우로 흔드는 것은 서로 지워진다.
const DRIFT_TIME := 0.8

## 알고 있는 적: id -> 기록(_blank의 이름표들).
var known := {}
## 소리나 총알로 짐작한 곳(없으면 INF)과 그 시각, 얼마나 급한지(맞았으면 2, 소리는 1).
var hint := Vector3.INF
var hint_at := -100.0
var hint_level := 0
## 적이 서 있는 거점(다투는 중이거나 상대가 차지하는 중). 없으면 INF. 화면에도 보이는 것이라 누구나 안다.
## bot_orders.gd가 채운다.
var zone := Vector3.INF

var _rng: RandomNumberGenerator
var _skill: BotSkill
var _now := 0.0
## 마지막으로 나를 맞힌 사람과 그 시각.
var _attacker := 0
var _attacked_at := -100.0


func _init(rng: RandomNumberGenerator, skill: BotSkill) -> void:
	_rng = rng
	_skill = skill


func clear() -> void:
	known.clear()
	zone = Vector3.INF
	_attacker = 0
	drop_hint()


func drop_hint() -> void:
	hint = Vector3.INF
	hint_level = 0


## 이번 틱의 시야와 소리, 맞은 방향을 기억에 더한다.
func update(view: BotView) -> void:
	_now = view.now
	for id: int in known:
		known[id]["visible"] = false
	for row: Array in view.enemies:
		_see(view, row)
	for id: int in known.keys():
		var record: Dictionary = known[id]
		if not record["visible"]:
			record["aware"] = maxf(float(record["aware"]) - view.delta * 0.35, 0.0)
			if view.now - float(record["seen_at"]) > FORGET_TIME:
				known.erase(id)
	if view.hurt_from != Vector3.INF:
		_hurt(view)
	for noise: Array in view.noises:
		_hear(view, noise)


## 지금 보이고 알아본 적 가운데 싸울 상대의 id. 없으면 0. current는 싸우던 상대(쉽게 바꾸지 않는다).
func pick(view: BotView, current: int) -> int:
	var best := 0
	var best_cost := INF
	for id: int in known:
		var record: Dictionary = known[id]
		if not record["visible"] or float(record["aware"]) < 1.0 or record["shielded"]:
			continue
		var cost := view.feet.distance_to(record["feet"])
		if id == current:
			cost *= 0.6
		if id == _attacker and view.now - _attacked_at < 2.0:
			cost *= 0.65
		if record["facing"]:
			cost *= 0.85
		if cost < best_cost:
			best_cost = cost
			best = id
	return best


## 가장 최근에 놓친 적의 id. 없으면 0. within은 놓친 지 이만큼(초) 안.
func lost(view: BotView, within: float) -> int:
	var best := 0
	var latest := view.now - within
	for id: int in known:
		var record: Dictionary = known[id]
		if not record["visible"] and record["met"] and float(record["seen_at"]) > latest:
			latest = float(record["seen_at"])
			best = id
	return best


## 놓친 적이 지금쯤 있을 만한 곳: 사라질 때의 속도로 조금 더 간 자리.
func guess(id: int, now: float) -> Vector3:
	var record: Dictionary = known[id]
	var gone := minf(now - float(record["seen_at"]), 0.7)
	return (record["feet"] as Vector3) + (record["velocity"] as Vector3) * gone


## 공습을 부를 만한 곳: 방금(STRIKE_MEMORY초 안에) 본 적 가운데 둘레에 아는 적이 가장 많은 자리.
## 아는 적이 없으면 INF.
func strike_spot() -> Vector3:
	var best := Vector3.INF
	var most := 0
	for id: int in known:
		var record: Dictionary = known[id]
		if not record["met"] or _now - float(record["seen_at"]) > STRIKE_MEMORY:
			continue
		var crowd := 0
		for other: int in known:
			var gap: float = record["feet"].distance_to(known[other]["feet"])
			crowd += int(known[other]["met"] and gap < STRIKE_CROWD)
		if crowd > most:
			most = crowd
			best = record["feet"]
	return best


## 공습을 부를 만한 곳들, 좋은 차례로: 모여 있는 적, 적이 선 거점(떨어질 때까지 머무를 사람들이다), 혼자인 적.
func strike_spots() -> Array:
	var seen := strike_spot()
	var spots := [] if zone == Vector3.INF else [zone]
	if seen != Vector3.INF:
		var crowd := 0
		for id: int in known:
			crowd += int(known[id]["met"] and seen.distance_to(known[id]["feet"]) < STRIKE_CROWD)
		spots.insert(0 if crowd > 1 else spots.size(), seen)
	return spots


## 이 적이 time초 뒤에 있을 만한 곳. 벽 너머는 아니다: 막혀 있으면 지금 자리.
func ahead(view: BotView, id: int, time: float) -> Vector3:
	var record: Dictionary = known[id]
	var feet: Vector3 = record["feet"]
	var there: Vector3 = feet + record["drift"] * time
	var free := view.clear(feet + Vector3.UP * 0.9, there + Vector3.UP * 0.9)
	return there if free else feet


## 죽인 적이나 죽은 적은 잊는다.
func forget(id: int) -> void:
	known.erase(id)


func _see(view: BotView, row: Array) -> void:
	var id: int = row[0]
	var fresh := not known.has(id)
	if fresh:
		known[id] = _blank()
	var record: Dictionary = known[id]
	var gap := view.now - float(record["seen_at"])
	record["visible"] = true
	record["feet"] = row[1]
	record["velocity"] = row[2]
	record["drift"] = (record["drift"] as Vector3).lerp(
		row[2], clampf(view.delta / DRIFT_TIME, 0.0, 1.0))
	record["height"] = row[3]
	record["facing"] = row[4]
	record["shielded"] = row[6]
	record["blade"] = row[7]
	record["seen_at"] = view.now
	if float(record["aware"]) >= 1.0:
		# 엄폐물 뒤에서 다시 나온 적에게는 짧게 다시 반응한다.
		if gap > BLINK_TIME:
			record["act_at"] = view.now + _skill.reaction * 0.55
		return
	record["aware"] = float(record["aware"]) + view.delta / _notice_time(view, row)
	if float(record["aware"]) >= 1.0:
		record["met"] = true
		record["act_at"] = view.now + _skill.reaction * _rng.randf_range(0.85, 1.2)


## 이 적을 알아보는 데 걸리는 시간. 멀수록, 가만히 앉아 있을수록 길고 쏘거나 뛰면 짧다.
func _notice_time(view: BotView, row: Array) -> float:
	var distance := view.feet.distance_to(row[1])
	var far := pow(clampf((distance - 6.0) / FAR_SIGHT, 0.0, 1.0), 1.5)
	var time := lerpf(NOTICE_NEAR, NOTICE_FAR, far)
	var speed := (row[2] as Vector3).length()
	if speed > 6.0:
		time *= 0.6
	elif speed < 0.6:
		time *= 1.6
	if row[5]:
		time *= 0.3
	if hint_level > 0 and view.now - hint_at < 3.0:
		time *= 0.6
	return maxf(time * (1.7 - _skill.hearing), 0.02)


func _hurt(view: BotView) -> void:
	_attacker = view.hurt_by
	_attacked_at = view.now
	# 보이는 사람에게 맞았으면 거의 바로 알아본다.
	if known.has(_attacker) and known[_attacker]["visible"]:
		known[_attacker]["aware"] = maxf(float(known[_attacker]["aware"]), 0.8)
	# 맞은 쪽은 알지만 정확한 자리는 모른다.
	var distance := view.feet.distance_to(view.hurt_from)
	_note(view, view.hurt_from, distance * 0.12, 2)


func _hear(view: BotView, noise: Array) -> void:
	var at: Vector3 = noise[0]
	var distance := view.feet.distance_to(at)
	var reach := float(noise[1]) * _skill.hearing
	if distance > reach or hint_level >= 2 and view.now - hint_at < 2.0:
		return
	# 먼저 들은 소리보다 가까운 소리만 새로 신경 쓴다.
	if hint_level == 1 and view.now - hint_at < 1.5 \
			and distance > view.feet.distance_to(hint) * 0.8:
		return
	_note(view, at, 1.0 + distance * 0.14, 1)


func _note(view: BotView, at: Vector3, error: float, level: int) -> void:
	hint = at + Vector3(_rng.randf_range(-error, error), 0.0, _rng.randf_range(-error, error))
	hint_at = view.now
	hint_level = level


static func _blank() -> Dictionary:
	return {
		"visible": false, "aware": 0.0, "met": false, "feet": Vector3.ZERO,
		"velocity": Vector3.ZERO, "drift": Vector3.ZERO, "height": 1.1, "facing": false,
		"shielded": false, "blade": false, "seen_at": -100.0, "act_at": 0.0,
	}
