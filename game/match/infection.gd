extends RefCounted
## 감염(Call of Duty의 Infected). 모두 생존자(0팀)로 시작하고, OUTBREAK초 뒤 몇 명이 감염자(1팀)가 된다.
## - 생존자가 쓰러지면(자폭과 추락도) 감염자로 다시 나온다. 감염자는 칼만 들고 끝없이 나온다.
## - 첫 감염자는 산탄총을 든다. 한 명이라도 감염시키면 다음 목숨부터 칼로 바뀐다(원작과 같다).
## - 감염자가 적을수록 체력이 많다(ALPHA_HEALTH). 수가 늘면 보통 사람과 같아져 균형이 맞는다.
## - 한동안 아무도 감염되지 않으면 감염자가 점점 질겨진다(HUNGER). 끝까지 숨어만 있을 수 없다.
## - 시간이 다 될 때까지 생존자가 한 명이라도 남으면 생존자가, 모두 감염되면 감염자가 이긴다.
## - 마지막 생존자는 체력이 늘고 탄이 가득 찬다(혼자 남은 사람의 마지막 싸움).
## - 늦게 들어온 사람은 감염자로 시작한다.
## 점수판의 왼쪽은 남은 생존자, 오른쪽은 감염자 수다. 판정 권한이 있는 쪽에서만 돈다.

const Armory := preload("res://game/weapons/armory.gd")
const SURVIVORS := 0
const INFECTED := 1
const OUTBREAK := 12.0
## 참가자 이만큼마다 첫 감염자 한 명.
const PER_CARRIER := 6
## 감염자가 거의 없을 때의 체력 배율. 절반이 감염되면 1이 된다.
const ALPHA_HEALTH := 2.8
## 마지막 감염 뒤 1초마다 더해지는 체력 배율과 그 끝.
const HUNGER := 1.0 / 30.0
const MAX_HUNGER := 2.5
## 감염자의 발. 접속한 사람은 자기 화면에서 이동을 미리 셈하므로(예측) 칼의 이동 배율만 받는다.
const RUN_SPEED := 1.14
const CARRIER_WEAPON := 2
const LAST_STAND_HEALTH := 200.0

## 첫 감염까지 남은 시간(초). 0이면 이미 퍼졌다.
var outbreak_left := OUTBREAK
## 지금까지 감염된 수(첫 감염자 포함).
var turned := 0
var _carriers := 0
var _last_stand := false
var _share := 0.0
var _quiet := 0.0
var _rng := RandomNumberGenerator.new()


func reset() -> void:
	outbreak_left = OUTBREAK
	turned = 0
	_carriers = 0
	_last_stand = false
	_share = 0.0
	_quiet = 0.0


func spreading() -> bool:
	return outbreak_left <= 0.0


## 새로 들어온 참가자의 팀.
func team_for_new() -> int:
	return INFECTED if spreading() else SURVIVORS


## 한 틱. 첫 감염자를 고르고, 남은 사람 수를 점수판에 적는다. 팀이 바뀐 사람이 있으면 true.
func tick(peers: Dictionary, delta: float, team_scores: Array) -> bool:
	var changed := false
	if outbreak_left > 0.0:
		outbreak_left = maxf(outbreak_left - delta, 0.0)
		if outbreak_left <= 0.0:
			_break_out(peers)
			changed = true
	else:
		_quiet += delta
	var alive := survivors(peers)
	for id: int in peers:
		var entry: Dictionary = peers[id]
		if int(entry["team"]) == INFECTED:
			# 감염자는 수류탄을 던지지 못한다. 섬광탄 하나로 버티는 곳을 연다.
			entry["player"].grenades = 0
		elif entry["player"].alive and spreading():
			entry["held"] = float(entry.get("held", 0.0)) + delta
	if spreading() and alive.size() == 1 and not _last_stand:
		_last_stand = true
		_brace(peers[alive[0]])
	_share = 1.0 - float(alive.size()) / maxf(peers.size(), 1.0)
	team_scores[SURVIVORS] = alive.size()
	team_scores[INFECTED] = peers.size() - alive.size()
	return changed


## 아직 감염되지 않고 살아 있는 사람들의 id.
func survivors(peers: Dictionary) -> Array:
	var found: Array = []
	for id: int in peers:
		if int(peers[id]["team"]) == SURVIVORS and peers[id]["player"].alive:
			found.append(id)
	return found


func is_over(peers: Dictionary) -> bool:
	return spreading() and peers.size() > 1 and survivors(peers).is_empty()


func winner(peers: Dictionary) -> int:
	return INFECTED if survivors(peers).is_empty() else SURVIVORS


## 쓰러진 사람이 다시 나올 때: 생존자였으면 감염자가 된다. 무기를 정한다.
func turn(entry: Dictionary) -> void:
	if not spreading():
		return
	if int(entry["team"]) == SURVIVORS:
		entry["team"] = INFECTED
		turned += 1
		_quiet = 0.0
	entry["max_health"] = infected_health(entry["player"].max_health, _share, _quiet)
	if entry["bot"] != null or str(entry["kind"]) == "local":
		if not entry.has("base_speed"):
			entry["base_speed"] = entry["player"].speed_scale
		entry["player"].speed_scale = float(entry["base_speed"]) * RUN_SPEED
	var armed: bool = entry.get("carrier", false) and turned <= _carriers
	entry["primary"] = CARRIER_WEAPON if armed else Armory.KNIFE


## 감염자의 체력. share는 지금 감염된 비율, quiet는 마지막 감염 뒤 흐른 시간(초).
static func infected_health(base: float, share: float, quiet := 0.0) -> float:
	var alpha := lerpf(ALPHA_HEALTH, 1.0, clampf(share * 2.0, 0.0, 1.0))
	return base * (alpha + minf(quiet * HUNGER, MAX_HUNGER))


## 마지막 한 명이 남았는지(화면과 봇이 읽는다).
func last_stand() -> bool:
	return _last_stand


## 첫 감염자: 봇이 있으면 봇 가운데서 고른다(혼자 하는 사람이 시작하자마자 감염되면 심심하다).
func _break_out(peers: Dictionary) -> void:
	var pool := peers.keys().filter(
		func(id: int) -> bool: return str(peers[id]["kind"]) == "bot")
	if pool.is_empty():
		pool = peers.keys()
	for number in clampi(roundi(float(peers.size()) / PER_CARRIER), 1, pool.size()):
		var id: int = pool[_rng.randi_range(0, pool.size() - 1)]
		pool.erase(id)
		var entry: Dictionary = peers[id]
		_carriers += 1
		entry["carrier"] = true
		entry["team"] = INFECTED
		turned += 1
		entry["primary"] = CARRIER_WEAPON
		entry["player"].alive = false
		entry["respawn"] = 0.0


func _brace(entry: Dictionary) -> void:
	entry["max_health"] = LAST_STAND_HEALTH
	entry["player"].health = LAST_STAND_HEALTH
	entry["player"].weapon.reset()
	entry["player"].grenades = maxi(entry["player"].grenades, 1)
