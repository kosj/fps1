extends RefCounted
## 하드포인트 규칙(Call of Duty). 맵이 정한 자리(hill_zones, 다섯 곳) 가운데 한 곳만 "하드포인트"로 열리고
## 정해진 순서로 옮겨 간다. 자리를 따로 정하지 않은 맵은 거점 A·B·C를 쓴다.
## - 가운데에서 시작한 뒤 어느 팀 쪽 자리가 먼저 열리는지는 판마다 다르다(turned). 늘 같으면 한 팀이
##   두 번째 자리를 집 앞에서 받는 이득을 매 판 가져간다.
## - 판이 시작하고 START_DELAY(5초) 뒤 첫 하드포인트가 열린다.
## - 하드포인트는 HILL_TIME(45초) 동안 열려 있다가 다음 자리로 옮긴다. 옮기기 REVEAL_TIME(10초) 전에
##   다음 자리를 미리 알린다(원작의 "10초 전 예고").
## - 한 팀만 안에 있으면 그 팀이 초당 1점(인원 수와 무관, 한 명이면 된다).
##   두 팀이 함께 있으면 경합: 아무도 점수를 얻지 못한다.
## - 원작은 250점이지만 이 게임은 한 판을 4~6분으로 잡아 SCORE_LIMIT. 봇 경기에서 경합과 이동을 빼면
##   한 팀이라도 점수를 얻는 시간이 전체의 절반을 조금 넘는다(3대3 62 %, 5대5 56 %).
## 노드와 무관한 순수 계산이라 서버와 로컬 대전이 함께 쓰고 단위 테스트할 수 있다.

const Participant := preload("res://game/net/participant.gd")

const RADIUS := 4.0
const HEIGHT_TOLERANCE := 3.0
## 다섯 자리를 모두 여는 데 230초. 한 판(4~6분) 안에 적어도 한 바퀴를 돈다.
const HILL_TIME := 45.0
const START_DELAY := 5.0
const REVEAL_TIME := 10.0
const SCORE_LIMIT := 100
const NEUTRAL := -1
## 거점 세 곳을 쓸 때 열리는 순서(번호): 가운데 B에서 시작해 A, C를 번갈아 간다. 자리가 그보다 많으면
## 맵이 적은 차례대로 연다. 순서는 뒤집히기만 하므로 미리 움직일 수 있다.
const ORDER := [1, 0, 2]

var names: Array = []
var centers: Array = []
## 지금 열린 하드포인트(거점 번호, 아직 없으면 -1)와 남은 시간(첫 하드포인트 전에는 열리기까지).
var active := -1
var time_left := START_DELAY
## 지금 점수를 얻는 팀(NEUTRAL이면 아무도)과 경합 여부.
var holder := NEUTRAL
var contested := false
var scores := [0.0, 0.0]
## 열린 하드포인트 수와 양 팀이 점수를 얻은 시간의 합(자동 테스트 통계).
var activations := 0
var held_time := 0.0
## 옮겨 가는 속도의 배율(커스텀 규칙). 2면 22.5초마다 옮긴다.
var pace := 1.0
## 이 판의 순서를 상대 쪽 자리부터 도는지. 판을 시작할 때마다 새로 정한다.
var turned := false
var _step := -1


## zones의 각 항목은 [이름, 중심 위치].
func _init(zones: Array) -> void:
	for zone: Array in zones:
		names.append(zone[0])
		centers.append(zone[1])
	reset()


func reset() -> void:
	active = -1
	_step = -1
	time_left = START_DELAY
	holder = NEUTRAL
	contested = false
	scores = [0.0, 0.0]
	turned = randf() < 0.5


## 다음에 열릴 하드포인트 번호.
func next_zone() -> int:
	return next_zone_at(_step + 1)


## 다음 자리를 알릴 때인지(옮기기 REVEAL_TIME 전부터, 첫 하드포인트 전에도).
func revealing() -> bool:
	return active < 0 or time_left <= REVEAL_TIME


func inside(position: Vector3) -> bool:
	if active < 0:
		return false
	var center: Vector3 = centers[active]
	var flat := Vector2(position.x - center.x, position.z - center.z).length()
	return flat <= RADIUS and absf(position.y - center.y) <= HEIGHT_TOLERANCE


## 한 틱: 시간이 다 되면 다음 자리로 옮기고, 안에 있는 사람을 세어 점수를 준다.
## 점수를 얻는 동안 안에 있던 사람의 기록(hill_time, 초)을 늘린다. team_scores를 그 자리에서 고친다.
func tick(peers: Dictionary[int, Participant], delta: float, team_scores: Array) -> void:
	time_left -= delta
	if time_left <= 0.0:
		_step += 1
		active = next_zone_at(_step)
		time_left += HILL_TIME / pace
		activations += 1
		holder = NEUTRAL
	if active < 0:
		return
	var present := [[], []]
	for id: int in peers:
		var entry: Participant = peers[id]
		var player = entry.player
		if player.alive and inside(player.global_position):
			present[entry.team].append(entry)
	contested = not present[0].is_empty() and not present[1].is_empty()
	holder = NEUTRAL
	if contested or (present[0].is_empty() and present[1].is_empty()):
		return
	holder = 0 if not present[0].is_empty() else 1
	scores[holder] += delta
	held_time += delta
	team_scores[holder] = int(scores[holder])
	for entry: Participant in present[holder]:
		entry.hill_time += delta


func next_zone_at(step: int) -> int:
	var index := step % centers.size()
	if centers.size() <= ORDER.size():
		index = int(ORDER[step % ORDER.size()]) % centers.size()
	return twin_of(index) if turned else index


## 맵 반대편의 같은 자리(두 팀에게 서로 바뀐 자리). 짝이 없으면 자기 자신.
func twin_of(index: int) -> int:
	var at: Vector3 = centers[index]
	for other in centers.size():
		var spot: Vector3 = centers[other]
		if is_equal_approx(spot.z, -at.z) and is_equal_approx(absf(spot.x), absf(at.x)):
			return other
	return index


## 맵의 하드포인트 자리 [이름, 중심] 목록.
static func zones_of(map: Node) -> Array:
	return map.call("hill_zones" if map.has_method("hill_zones") else "capture_zones")


## 클라이언트에 보낼 상태: [열린 거점(-1), 다음 거점, 남은 시간, 점수 얻는 팀, 경합인지, 내 점령 시간(초)].
func status_for(entry: Participant) -> Array:
	return [
		active, next_zone(), snappedf(time_left, 0.1), holder, contested,
		int(entry.hill_time),
	]
