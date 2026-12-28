extends RefCounted
## 섬멸전(한 라운드에 목숨 하나). 쓰러지면 라운드가 끝날 때까지 기다리고, 상대를 모두 쓰러뜨리면 한 점.
## - 먼저 WIN_ROUNDS 라운드를 따면 이긴다. 라운드가 끝나면 잠깐 쉬고 모두 처음 자리에서 다시 시작한다.
## - 라운드 시간(ROUND_TIME)이 다 되면 더 많이 남은 팀이, 수가 같으면 남은 체력이 많은 팀이 딴다.
##   그것도 같으면 점수 없이 다음 라운드로 간다.
## - 늦게 들어온 사람은 다음 라운드부터 뛴다.
## 판정 권한이 있는 쪽에서만 돌고, 노드와 무관해 단위 테스트할 수 있다.

const WIN_ROUNDS := 4
const ROUND_TIME := 90.0
## 라운드가 끝나고 다음 라운드의 준비까지, 그리고 준비 시간(움직이지 못한다).
const BREAK := 3.5
const READY := 3.0
const NOBODY := -1
## 이만큼 남으면 봇이 숨어 있는 상대를 찾아 나선다(초).
const HUNT_FROM := 45.0

## 지금 라운드(1부터)와 남은 시간. 쉬는 중이면 break_left가 0보다 크다.
var number := 1
var time_left := ROUND_TIME
var break_left := 0.0
## 앞 라운드를 딴 팀.
var last_winner := NOBODY


func reset() -> void:
	number = 1
	time_left = ROUND_TIME
	break_left = 0.0
	last_winner = NOBODY


func fighting() -> bool:
	return break_left <= 0.0


## 한 틱. 새 라운드를 시작하는 순간이면 true(세션이 READY초 동안 모두를 세워 둔다).
func tick(peers: Dictionary, delta: float, team_scores: Array) -> bool:
	if break_left > 0.0:
		break_left -= delta
		if break_left > 0.0:
			return false
		break_left = 0.0
		number += 1
		time_left = ROUND_TIME
		_recall(peers)
		return true
	time_left -= delta
	var standing := [0, 0]
	var health := [0.0, 0.0]
	var members := [0, 0]
	for id: int in peers:
		var team := int(peers[id]["team"])
		var player = peers[id]["player"]
		members[team] += 1
		if player.alive:
			standing[team] += 1
			health[team] += float(player.health)
	if members[0] == 0 or members[1] == 0:
		time_left = maxf(time_left, 1.0)
		return false
	if time_left <= 0.0 or standing[0] == 0 or standing[1] == 0:
		last_winner = _judge(standing, health)
		if last_winner != NOBODY:
			team_scores[last_winner] = int(team_scores[last_winner]) + 1
		break_left = BREAK
	return false


## 이번 라운드에 아직 나오지 않은 사람만 나온다.
func admit(entry: Dictionary) -> bool:
	if not fighting() or int(entry.get("round", 0)) == number:
		return false
	entry["round"] = number
	return true


## 판이 시작할 때 이미 서 있는 사람들은 1라운드에 나온 것으로 센다.
func begin(peers: Dictionary) -> void:
	for id: int in peers:
		peers[id]["round"] = number


## 봇이 숨은 상대를 찾아 나설 때인지.
func hunting() -> bool:
	return fighting() and time_left < HUNT_FROM


static func _judge(standing: Array, health: Array) -> int:
	if standing[0] != standing[1]:
		return 0 if standing[0] > standing[1] else 1
	if absf(health[0] - health[1]) < 1.0:
		return NOBODY
	return 0 if health[0] > health[1] else 1


## 모두 처음 자리로: 서 있던 사람도 다시 나온다(죽은 것으로 세지 않는다).
func _recall(peers: Dictionary) -> void:
	for id: int in peers:
		peers[id]["player"].alive = false
		peers[id]["respawn"] = 0.0


## 화면에 보낼 상태: [라운드, 남은 시간, 앞 라운드를 딴 팀, 쉬는 중인지].
func status() -> Array:
	return [number, ceili(maxf(time_left, 0.0)), last_winner, break_left > 0.0]
