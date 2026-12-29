extends RefCounted
## 다음 판을 고르는 투표. 결과 화면에서 [맵, 방식] 후보 가운데 하나를 고르고, 가장 많은 표를 받은
## 것이 다음 판이다(비기면 앞의 것, 아무도 고르지 않으면 첫째). 혼자 하면 내가 고른 것이 그대로 된다.
## 누가 규칙을 제안해 두었으면(rules_proposal.gd) 그것도 함께 올라온다(PROPOSAL). 제안만은 가장 많은
## 표가 아니라 사람의 절반이 넘게 준비(READY)를 눌러야 된다: 자리에 없는 사람이 많을 때 몇 명이 모두를
## 별난 규칙으로 끌고 가지 못한다.
## 표는 참가자의 기록(entry.vote)에 둔다. 나간 사람의 표는 기록과 함께 사라진다.

const Participant := preload("res://game/net/participant.gd")

## 제안의 후보 번호. 후보 목록의 길이와 상관없이 늘 이 수다.
const PROPOSAL := 9
const NONE := Participant.NO_VOTE

## [맵, 방식]의 목록. 비어 있으면 투표가 없다.
var options: Array = []
## 지금 표를 받는지(결과 화면).
var is_open := false


func open(wanted: Array, peers: Dictionary[int, Participant]) -> void:
	options = wanted
	is_open = true
	for entry: Participant in peers.values():
		entry.vote = NONE


func close() -> void:
	options = []
	is_open = false


## 표를 던지거나 바꾼다. 없는 후보면 받지 않는다. proposed는 지금 제안이 올라와 있는지.
func cast(entry: Participant, choice: int, proposed := false) -> bool:
	var known := choice >= 0 and choice < options.size()
	if not is_open or not (known or (proposed and choice == PROPOSAL)):
		return false
	entry.vote = choice
	return true


static func count(peers: Dictionary[int, Participant], choice: int) -> int:
	return _people(peers).filter(
		func(entry: Participant) -> bool: return entry.vote == choice).size()


## 제안이 받아들여지는 데 필요한 사람 수: 절반이 넘어야 한다.
static func needed(peers: Dictionary[int, Participant]) -> int:
	return floori(_people(peers).size() / 2.0) + 1


## 지금 끝나면 하게 될 후보의 번호.
func leading(peers: Dictionary[int, Participant]) -> int:
	if count(peers, PROPOSAL) >= needed(peers):
		return PROPOSAL
	var best := 0
	for index in options.size():
		if count(peers, index) > count(peers, best):
			best = index
	return best


static func _people(peers: Dictionary[int, Participant]) -> Array:
	return peers.values().filter(
		func(entry: Participant) -> bool: return entry.kind != "bot")
