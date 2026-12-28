extends RefCounted
## 공개 서버의 봇 채우기와 팀 맞추기. 사람이 들어오면 봇이 하나 빠지고, 나가면 하나 돌아온다.
## 서버가 사람이 드나들 때와 1초마다 next_change를 부르고, 받은 일을 하나씩 한다(빈 목록이면 끝).
## 한 번에 하나씩만 바꾸므로 싸우던 봇들이 한꺼번에 사라지지 않는다. 노드와 무관한 계산이다.

## 봇을 하나 더 넣는다: [ADD, 팀].
const ADD := "add"
## 봇을 뺀다: [REMOVE, 참가자 id].
const REMOVE := "remove"
## 팀을 옮긴다: [MOVE, 참가자 id, 새 팀]. 사람은 판 사이에만 옮긴다.
const MOVE := "move"


## 다음에 할 일 하나. target은 봇까지 세어 채울 인원, between은 판 사이(결과 화면)인지.
## 두 팀으로 나뉜 방식에서만 쓴다(solo면 팀은 보지 않는다).
static func next_change(peers: Dictionary, target: int, between := false, solo := false) -> Array:
	var bots: Array = []
	var counts := [0, 0]
	for id: int in peers:
		if str(peers[id]["kind"]) == "bot":
			bots.append(id)
		if not solo:
			counts[int(peers[id]["team"])] += 1
	var bigger := 0 if counts[0] >= counts[1] else 1
	if peers.size() > target and not bots.is_empty():
		return [REMOVE, _least_missed(peers, bots, -1 if solo or counts[0] == counts[1] else bigger)]
	if peers.size() < target:
		return [ADD, 1 - bigger if counts[0] != counts[1] else _fewer_people(peers)]
	if solo or absi(counts[0] - counts[1]) < 2:
		return []
	var moved := _mover(peers, bigger, between)
	return [MOVE, moved, 1 - bigger] if moved != 0 else []


## 다음 봇의 id. 1000번부터 비어 있는 가장 작은 번호.
static func free_bot_id(peers: Dictionary) -> int:
	var id := 1000
	while peers.has(id):
		id += 1
	return id


## 빠져도 가장 덜 아쉬운 봇: 죽어 있는 봇, 그다음 킬이 적은 봇. team이 음수면 모두 가운데서.
static func _least_missed(peers: Dictionary, bots: Array, team: int) -> int:
	var pool := bots.filter(
		func(id: int) -> bool: return team < 0 or int(peers[id]["team"]) == team)
	if pool.is_empty():
		pool = bots
	var best: int = pool[0]
	for id: int in pool:
		if _worth(peers[id]) < _worth(peers[best]):
			best = id
	return best


static func _worth(entry: Dictionary) -> int:
	return int(entry.get("kills", 0)) + (1000 if entry["player"].alive else 0)


## 팀 수가 같을 때 봇을 넣을 팀: 사람이 적은 쪽.
static func _fewer_people(peers: Dictionary) -> int:
	var people := [0, 0]
	for id: int in peers:
		if str(peers[id]["kind"]) != "bot":
			people[int(peers[id]["team"]) % 2] += 1
	return 0 if people[0] <= people[1] else 1


## 많은 팀에서 옮길 참가자. 봇이 먼저고, 사람은 판 사이에 가장 늦게 들어온 사람만. 없으면 0.
static func _mover(peers: Dictionary, team: int, between: bool) -> int:
	var bots: Array = []
	var last := 0
	for id: int in peers:
		if int(peers[id]["team"]) != team:
			continue
		if str(peers[id]["kind"]) == "bot":
			bots.append(id)
		else:
			last = id
	if not bots.is_empty():
		return _least_missed(peers, bots, team)
	return last if between else 0
