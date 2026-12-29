extends RefCounted
## 감염(Call of Duty의 Infected). 모두 생존자(0팀)로 시작하고, OUTBREAK초 뒤 몇 명이 감염자(1팀)가 된다.
## - 생존자가 쓰러지면(자폭과 추락도) 감염자로 다시 나온다. 감염자는 칼만 들고 끝없이 나온다.
## - 첫 감염자는 산탄총을 든다. 한 명이라도 감염시키면 다음 목숨부터 칼로 바뀐다(원작과 같다). 둘 이상이면
##   CARRIER_GAP초씩 사이를 두고 나와, 같은 곳을 한꺼번에 덮치지 않는다.
## - 감염자의 체력은 좁은 폭에서만 달라진다: 혼자일 때는 조금 질기고(ALPHA_HEALTH) 떼로 오면 조금 약하다
##   (SWARM_HEALTH). 똑같이 생긴 적이 몇 발에 쓰러질지 짐작할 수 있어야 한다.
## - 끝까지 누가 이길지 모르게 하는 일은 다시 나올 때까지의 시간이 맡는다(rest): 감염이 시간보다 빨리 퍼지면
##   늦게, 느리면 일찍 돌아온다. 쓰러진 사람의 화면에 남은 시간이 그대로 보인다. 맵의 넓이, 사람 수, 실력이
##   달라도 듣는다. 한동안 아무도 감염되지 않아도 일찍 나온다(HUNGER). 숨어만 있을 수 없다.
## - 시간이 다 될 때까지 생존자가 한 명이라도 남으면 생존자가, 모두 감염되면 감염자가 이긴다.
## - 마지막 생존자는 체력이 늘고 탄이 가득 찬다(혼자 남은 사람의 마지막 싸움).
## - 늦게 들어온 사람은 감염자로 시작한다.
## 점수판의 왼쪽은 남은 생존자, 오른쪽은 감염자 수다. 판정 권한이 있는 쪽에서만 돈다.

const Armory := preload("res://game/weapons/armory.gd")
const Participant := preload("res://game/net/participant.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const SURVIVORS := 0
const INFECTED := 1
const OUTBREAK := 12.0
## 참가자 이만큼마다 첫 감염자 한 명. 열둘이면 둘이다: 혼자서는 모여 있는 생존자를 뚫지 못했다.
const PER_CARRIER := 6
## 첫 감염자가 여럿이면 다음 사람이 나오기까지의 시간(초).
const CARRIER_GAP := 18.0
## 체력 배율: 감염자가 거의 없을 때와 거의 다 감염됐을 때. 절반이면 그 가운데다.
const ALPHA_HEALTH := 1.2
const SWARM_HEALTH := 0.55
## 감염이 알맞은 빠르기보다 앞선 만큼(ahead) 깎는 체력 배율과, 그 아래위 끝.
const PACE := 0.8
const LEAST_PACE := 0.85
const MOST_PACE := 1.2
## 판이 끝날 때 감염되어 있으면 알맞은 비율. 열둘이면 두셋이 남아 버틴다.
const LAST_SHARE := 0.6
## 앞선 만큼 다시 나올 때까지 더 기다리는 시간(초)과 그 아래위 끝. 뒤처지면 그만큼 일찍 나온다.
const REST := 50.0
const LEAST_REST := -2.0
const MOST_REST := 14.0
## 마지막 감염 뒤 1초마다 앞선 정도(ahead)에서 빼는 값과 그 끝.
const HUNGER := 1.0 / 200.0
const MAX_HUNGER := 0.2
const CARRIER_WEAPON := 2
const LAST_STAND_HEALTH := 200.0

## 판의 길이(초). 0이면 끝이 없는 판이라 pace를 따지지 않는다.
var length := 0.0
## 첫 감염자의 수(커스텀 규칙). 0이면 참가자 수로 정한다.
var first := 0
## 첫 감염까지 남은 시간(초). 0이면 이미 퍼졌다.
var outbreak_left := OUTBREAK
## 지금까지 감염된 수(첫 감염자 포함).
var turned := 0
var _carriers := 0
## 아직 나오지 않은 첫 감염자의 수와 다음 사람까지 남은 시간(초).
var _more := 0
var _gap := 0.0
var _last_stand := false
var _share := 0.0
var _quiet := 0.0
## 첫 감염 뒤로 흐른 시간(초).
var _spread := 0.0
var _rng := RandomNumberGenerator.new()


## 씨앗을 정해 둔 자동 검사에서는 늘 같은 사람이 감염된다.
func _init() -> void:
	_rng.seed = randi()


## 커스텀 규칙을 읽는다. 판을 시작할 때 부른다.
func use_rules(custom) -> void:
	length = float(custom.value("time"))
	first = int(custom.value("carriers"))


func reset() -> void:
	outbreak_left = OUTBREAK
	turned = 0
	_carriers = 0
	_more = 0
	_gap = 0.0
	_last_stand = false
	_share = 0.0
	_quiet = 0.0
	_spread = 0.0


func spreading() -> bool:
	return outbreak_left <= 0.0


## 새로 들어온 참가자의 팀.
func team_for_new() -> int:
	return INFECTED if spreading() else SURVIVORS


## 한 틱. 첫 감염자를 고르고, 남은 사람 수를 점수판에 적는다. 팀이 바뀐 사람이 있으면 true.
func tick(peers: Dictionary[int, Participant], delta: float, team_scores: Array) -> bool:
	var changed := false
	if outbreak_left > 0.0:
		outbreak_left = maxf(outbreak_left - delta, 0.0)
		if outbreak_left <= 0.0:
			_more = clampi(first if first > 0 else roundi(float(peers.size()) / PER_CARRIER),
				1, maxi(peers.size() - 1, 1))
			changed = _infect_one(peers)
	else:
		_quiet += delta
		_spread += delta
		_gap -= delta
		if _more > 0 and _gap <= 0.0:
			changed = _infect_one(peers)
	var alive := survivors(peers)
	for id: int in peers:
		var entry: Participant = peers[id]
		if entry.team == INFECTED:
			# 감염자는 수류탄을 던지지 못한다. 섬광탄 하나로 버티는 곳을 연다.
			entry.player.grenades = 0
		elif entry.player.alive and spreading():
			entry.held += delta
	if spreading() and alive.size() == 1 and not _last_stand:
		_last_stand = true
		_brace(peers[alive[0]])
	_share = 1.0 - float(alive.size()) / maxf(peers.size(), 1.0)
	team_scores[SURVIVORS] = alive.size()
	team_scores[INFECTED] = peers.size() - alive.size()
	return changed


## 아직 감염되지 않고 살아 있는 사람들의 id.
func survivors(peers: Dictionary[int, Participant]) -> Array:
	var found: Array = []
	for id: int in peers:
		if peers[id].team == SURVIVORS and peers[id].player.alive:
			found.append(id)
	return found


func is_over(peers: Dictionary[int, Participant]) -> bool:
	return spreading() and peers.size() > 1 and survivors(peers).is_empty()


func winner(peers: Dictionary[int, Participant]) -> int:
	return INFECTED if survivors(peers).is_empty() else SURVIVORS


## 쓰러진 사람이 다시 나올 때: 생존자였으면 감염자가 된다. 무기를 정한다.
func turn(entry: Participant) -> void:
	if not spreading():
		return
	if entry.team == SURVIVORS:
		entry.team = INFECTED
		turned += 1
		_quiet = 0.0
	entry.look = Protocol.Look.INFECTED
	entry.max_health = infected_health(entry.player.max_health * pace(ahead()), _share)
	var armed: bool = entry.carrier and turned <= _carriers
	entry.primary = CARRIER_WEAPON if armed else Armory.KNIFE


## 감염자의 체력. share는 지금 감염된 비율.
static func infected_health(base: float, share: float) -> float:
	return base * lerpf(ALPHA_HEALTH, SWARM_HEALTH, clampf(share, 0.0, 1.0))


## 감염이 알맞은 빠르기보다 얼마나 앞섰는지(1이면 전부, 늦으면 음수). 감염은 처음에 느리고 뒤로 갈수록
## 걷잡을 수 없이 빨라지므로, 알맞은 비율은 지난 시간의 비율을 제곱한 것에 LAST_SHARE를 곱해 본다.
func ahead() -> float:
	var whole := length - OUTBREAK
	if whole <= 0.0 or not spreading():
		return 0.0
	var spent := minf(_spread / whole, 1.0)
	return _share - LAST_SHARE * spent * spent - minf(_quiet * HUNGER, MAX_HUNGER)


## 앞선 만큼에 따른 감염자의 체력 배율.
static func pace(lead: float) -> float:
	return clampf(1.0 - lead * PACE, LEAST_PACE, MOST_PACE)


## 지금 쓰러지면 다시 나올 때까지 더 기다릴 시간(초, 뒤처졌으면 음수). 좁은 맵에서는 약해도 금방 다시
## 몰려오고, 넓은 맵에서는 다시 오는 데 오래 걸린다.
func rest() -> float:
	return clampf(ahead() * REST, LEAST_REST, MOST_REST)


## 마지막 한 명이 남았는지(화면과 봇이 읽는다).
func last_stand() -> bool:
	return _last_stand


## 첫 감염자 한 명: 봇이 있으면 봇 가운데서 고른다(혼자 하는 사람이 시작하자마자 감염되면 심심하다).
## 고를 사람이 없으면 false.
func _infect_one(peers: Dictionary[int, Participant]) -> bool:
	_more -= 1
	_gap = CARRIER_GAP
	var pool := survivors(peers)
	var bots := pool.filter(func(id: int) -> bool: return peers[id].kind == "bot")
	if not bots.is_empty():
		pool = bots
	if pool.is_empty() or survivors(peers).size() < 2:
		_more = 0
		return false
	var entry: Participant = peers[pool[_rng.randi_range(0, pool.size() - 1)]]
	_carriers += 1
	entry.carrier = true
	entry.team = INFECTED
	turned += 1
	entry.primary = CARRIER_WEAPON
	entry.player.alive = false
	entry.respawn = 0.0
	return true


func _brace(entry: Participant) -> void:
	entry.max_health = LAST_STAND_HEALTH
	entry.player.health = LAST_STAND_HEALTH
	entry.player.weapon.reset()
	entry.player.grenades = maxi(entry.player.grenades, 1)
