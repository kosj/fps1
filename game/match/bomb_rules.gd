extends "res://game/match/elimination.gd"
## 폭탄전(SEARCH & DESTROY). 라운드마다 목숨 하나인 것은 섬멸전과 같고, 한 팀은 폭탄을 놓고 한 팀은 막는다.
## - 공격팀은 두 자리(A, B) 가운데 하나에서 PLANT_TIME초 동안 멈춰 서서 폭탄을 놓는다. 자리는 수비팀
##   진영 쪽 절반에 있어 수비팀이 먼저 닿는다. 폭탄은 공격팀 누구나 놓을 수 있다.
## - 폭탄은 FUSE초 뒤에 터진다. 수비팀은 폭탄 곁에서 DEFUSE_TIME초 동안 멈춰 서서 해체한다.
## - 놓기와 해체는 장전 키를 누르고 있는 것이다(원작의 패드와 같다. 따로 외울 키가 없고 터치 단추도 그대로
##   쓴다). 손을 떼거나 움직이거나 쏘면 처음부터 다시 한다.
## - 공격팀은 터뜨리거나 수비팀을 모두 쓰러뜨리면, 수비팀은 해체하거나 시간을 넘기거나 놓기 전에 공격팀을
##   모두 쓰러뜨리면 라운드를 딴다. 폭탄이 놓인 뒤에는 공격팀이 모두 쓰러져도 해체해야 한다.
## - SWAP_AFTER 라운드마다 공격과 수비를 바꾼다. 먼저 공격하는 팀은 판마다 다르다.
## - 라운드 시간, 폭탄의 시계, 공수를 바꾸는 간격은 커스텀 규칙이 바꾼다(use_rules).

const Domination := preload("res://game/match/domination.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const PLANT_TIME := 5.0
const DEFUSE_TIME := 7.0
const FUSE := 45.0
const SWAP_AFTER := 3
## 폭탄에서 이만큼(m) 안에서 해체한다.
const REACH := 2.2
## 이보다 빨리(m/s) 움직이면 놓거나 해체하지 못한다.
const STILL := 1.2
const NOWHERE := -1
## 라운드가 끝난 까닭.
const EXPLODED := "boom"
const DEFUSED := "defused"
const WIPED := "wiped"
const TIMED_OUT := "time"

## 이번 라운드에 공격하는 팀과, 폭탄을 놓을 두 자리 [[이름, 중심], ...].
var attackers := 0
var sites: Array = []
## 폭탄이 놓인 자리의 번호(없으면 NOWHERE), 위치, 터질 때까지 남은 시간.
var planted := NOWHERE
var bomb_at := Vector3.ZERO
var fuse_left := FUSE
## 커스텀 규칙: 놓은 뒤 터질 때까지(초)와, 공수를 바꾸는 라운드 간격(0이면 바꾸지 않는다).
var fuse := FUSE
var swap_after := SWAP_AFTER
## 지금 놓거나 해체하는 사람(없으면 0)과 끝난 정도(0~1).
var worker := 0
var progress := 0.0
## 앞 라운드가 끝난 까닭.
var how := ""
## 놓기와 해체의 빠르기(커스텀 규칙의 목표 속도).
var pace := 1.0
## 통계: 놓은 수, 해체한 수, 터진 수.
var plants := 0
var defuses := 0
var blasts := 0

var _first := 0
var _map_zones := []


func _init(map: Node) -> void:
	_map_zones = [sites_for(map, 0), sites_for(map, 1)]
	reset()


func use_rules(custom) -> void:
	super(custom)
	fuse = float(custom.value("fuse"))
	swap_after = int(custom.value("swap"))
	fuse_left = fuse


func reset() -> void:
	super()
	_first = randi() % 2
	_open_round()


## 라운드 번호에서 공격하는 팀.
func attackers_in(round_number: int) -> int:
	return _first if swap_after <= 0 else (_first + (round_number - 1) / swap_after) % 2


## 맵에서 공격팀(team)이 노릴 두 자리: 맵이 정한 폭탄 자리(maps/arena_base.gd의 bomb_sites). 정하지 않은 맵이면
## 하드포인트에서 고른다. 왼쪽(공격팀이 보기에)이 A다.
static func sites_for(map: Node, team: int) -> Array:
	var side := 1.0 if team == 0 else -1.0
	var pair: Array = map.get("bomb_sites") if map.get("bomb_sites") is Array else []
	if pair.is_empty():
		pair = _from_hills(map, side)
	else:
		# 맵은 0팀이 지키는 자리를 적는다. 0팀이 공격하면 그 짝이다.
		pair = pair.map(func(at: Vector3) -> Vector3: return map.call("mirror", at) if team == 0 else at)
	pair.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x * side < b.x * side)
	return [["A", pair[0]], ["B", pair[1]]]


## 하드포인트 자리 가운데 수비팀 진영에 가장 깊은 곳과, 그와 가장 떨어진 다른 자리(맵 가운데보다 수비팀 쪽이거나
## 가운데 선). 공격팀이 먼저 닿을 수도 있어 시험용 맵에서만 쓴다.
static func _from_hills(map: Node, side: float) -> Array:
	var spots: Array = []
	for zone: Array in map.call("hill_zones" if map.has_method("hill_zones") else "capture_zones"):
		if (zone[1] as Vector3).z * side < 1.0:
			spots.append(zone[1])
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z * side < b.z * side)
	var deep: Vector3 = spots.pop_front()
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return absf(a.x - deep.x) > absf(b.x - deep.x))
	return [deep, spots[0]]


## 한 틱. 새 라운드를 시작하는 순간이면 true.
func tick(peers: Dictionary[int, Participant], delta: float, team_scores: Array) -> bool:
	if not fighting():
		var fresh := _rest(peers, delta)
		if fresh:
			_open_round()
		return fresh
	var count := _count(peers)
	stalled = (count[2] as Array).has(0)
	if stalled:
		return false
	if planted == NOWHERE:
		time_left -= delta
	else:
		fuse_left -= delta
	_work(peers, delta)
	_decide(count[0], team_scores)
	return false


func status() -> Array:
	var shown := super()
	if planted != NOWHERE:
		shown[1] = ceili(maxf(fuse_left, 0.0))
	return shown


## 화면에 보낼 폭탄의 상태: [공격팀, 놓인 자리(-1이면 아직), 폭탄 위치, 놓거나 해체한 정도(0~1),
## 누가 하는지(0 아무도, 1 나, 2 우리 편), 라운드가 끝난 까닭]. 상대가 하는 것은 알려 주지 않는다.
func status_for(entry: Participant, peers: Dictionary[int, Participant]) -> Array:
	var who := 0
	if peers.has(worker) and peers[worker].team == entry.team:
		who = 1 if is_same(peers[worker], entry) else 2
	return [attackers, planted, bomb_at, snappedf(progress, 0.05) if who > 0 else 0.0, who,
		how if not fighting() else ""]


## 이 사람이 지금 자리에서 할 수 있는 일: "plant", "defuse", 없으면 빈 글자.
func job_at(team: int, at: Vector3) -> String:
	if planted != NOWHERE:
		return "defuse" if team != attackers and _near(at, bomb_at, REACH) else ""
	return "plant" if team == attackers and site_at(at) != NOWHERE else ""


## at이 들어 있는 자리의 번호.
func site_at(at: Vector3) -> int:
	return inside(sites, at)


static func inside(places: Array, at: Vector3) -> int:
	for index in places.size():
		if _near(at, places[index][1], Domination.RADIUS):
			return index
	return NOWHERE


func _open_round() -> void:
	attackers = attackers_in(number)
	sites = _map_zones[attackers]
	planted = NOWHERE
	fuse_left = fuse
	worker = 0
	progress = 0.0
	how = ""


## 놓거나 해체하는 사람 하나의 진행. 하던 사람이 그만두면 다른 사람이 처음부터 한다.
func _work(peers: Dictionary[int, Participant], delta: float) -> void:
	if not peers.has(worker) or not _works(peers[worker]):
		worker = 0
		progress = 0.0
		for id: int in peers:
			if _works(peers[id]):
				worker = id
				break
	if worker == 0:
		return
	var entry: Participant = peers[worker]
	progress += delta * pace / (PLANT_TIME if planted == NOWHERE else DEFUSE_TIME)
	if progress < 1.0:
		return
	entry.captures += 1
	progress = 0.0
	worker = 0
	if planted == NOWHERE:
		planted = site_at(entry.player.global_position)
		bomb_at = entry.player.global_position
		plants += 1
	else:
		how = DEFUSED
		defuses += 1


func _works(entry: Participant) -> bool:
	var player = entry.player
	var held: int = player.held_buttons & (InputCmd.RELOAD | InputCmd.FIRE)
	return player.alive and held == InputCmd.RELOAD \
		and Vector2(player.velocity.x, player.velocity.z).length() < STILL \
		and not job_at(entry.team, player.global_position).is_empty()


## 라운드가 끝났으면 이긴 팀을 정한다.
func _decide(standing: Array, team_scores: Array) -> void:
	var defenders := 1 - attackers
	if how == DEFUSED:
		_finish(defenders, team_scores)
	elif planted != NOWHERE and fuse_left <= 0.0:
		how = EXPLODED
		blasts += 1
		_finish(attackers, team_scores)
	elif int(standing[defenders]) == 0:
		how = WIPED
		_finish(attackers, team_scores)
	elif planted == NOWHERE and int(standing[attackers]) == 0:
		how = WIPED
		_finish(defenders, team_scores)
	elif planted == NOWHERE and time_left <= 0.0:
		how = TIMED_OUT
		_finish(defenders, team_scores)


static func _near(at: Vector3, center: Vector3, reach: float) -> bool:
	return Vector2(at.x - center.x, at.z - center.z).length() <= reach \
		and absf(at.y - center.y) <= Domination.HEIGHT_TOLERANCE
