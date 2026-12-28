extends RefCounted
## 서버의 문지기. 클라이언트를 믿지 않는 부분을 한곳에 모은다(노드와 무관한 계산이라 단위 테스트한다).
## - 들어올 때: 첫 인사(hello)로 버전을 확인하고, 자리가 찼으면 돌려보낸다. 인사가 없으면 끊는다.
## - 입력: 참가자마다 시간 예산을 둔다. 서버의 한 틱에 입력 하나 몫이 생기고, 지연으로 밀린 만큼
##   (BUDGET_CAP)만 모아 쓸 수 있다. 입력을 두 배로 보내도 두 배로 빨라지지 않는다.
## - 시점: 지연 보상에 쓰는 view_tick은 그 사람의 평소 지연에서 크게 벗어나지 못한다.
## - 요청: 이름과 로드아웃 바꾸기는 ASK_GAP마다 한 번.
## - 자리 비움: 입력이 끊기거나(연결이 죽음) 오래 아무것도 하지 않으면 내보낸다.

const Protocol := preload("res://game/net/net_protocol.gd")
const MAX_HUMANS := 12
const HELLO_TIME := 10.0
const BUDGET_CAP := 12.0
## 클라이언트의 시계가 조금 빠른 정도(2%)는 봐준다.
const BUDGET_RATE := 1.02
const ASK_GAP := 0.4
const SILENT_TIME := 12.0
const IDLE_TIME := 120.0
const VIEW_SLACK := 6.0
const FULL := "The server is full (%d players). Try again later."
const OLD_CLIENT := "This page is out of date. Reload to get the new version."
const NO_HELLO := "The server did not understand this client. Reload the page."
const IDLE := "You were away for too long."

## 접속했지만 아직 인사하지 않은 사람(id -> 남은 시간).
var _waiting := {}


func arrive(id: int) -> void:
	_waiting[id] = HELLO_TIME


func leave(id: int) -> void:
	_waiting.erase(id)


## 첫 인사를 받는다. 들어와도 되면 빈 글자, 아니면 돌려보내는 이유.
func hello(id: int, version: int, wanted_version: int, humans: int) -> String:
	if not _waiting.has(id):
		return NO_HELLO
	_waiting.erase(id)
	if version != wanted_version:
		return OLD_CLIENT
	return FULL % MAX_HUMANS if humans >= MAX_HUMANS else ""


## 한 틱. 내보낼 사람의 [id, 이유] 목록.
func tick(peers: Dictionary, delta: float) -> Array:
	var gone: Array = []
	for id: int in _waiting.keys():
		_waiting[id] = float(_waiting[id]) - delta
		if float(_waiting[id]) <= 0.0:
			_waiting.erase(id)
			gone.append([id, NO_HELLO])
	for id: int in peers:
		var entry: Dictionary = peers[id]
		if str(entry["kind"]) != "peer":
			continue
		entry["budget"] = minf(float(entry.get("budget", BUDGET_CAP)) + BUDGET_RATE, BUDGET_CAP)
		entry["silent"] = float(entry.get("silent", 0.0)) + delta
		entry["still"] = float(entry.get("still", 0.0)) + delta
		if float(entry["silent"]) > SILENT_TIME or float(entry["still"]) > IDLE_TIME:
			gone.append([id, IDLE])
	return gone


## 입력을 받았을 때: 연결이 살아 있고, 지난 입력과 다르면 자리에 있는 것이다.
static func note_input(entry: Dictionary, cmd) -> void:
	entry["silent"] = 0.0
	var mark := [cmd.move, cmd.yaw, cmd.pitch, cmd.buttons]
	if entry.get("input_mark") != mark:
		entry["input_mark"] = mark
		entry["still"] = 0.0


## 이번 틱에 처리할 입력 수. 밀렸으면 두 개까지 따라잡되 시간 예산 안에서만.
static func take_steps(entry: Dictionary) -> int:
	var waiting: int = (entry["queue"] as Array).size()
	var steps := mini(waiting, 2 if waiting > 2 else 1)
	steps = mini(steps, int(float(entry.get("budget", BUDGET_CAP))))
	entry["budget"] = float(entry.get("budget", BUDGET_CAP)) - steps
	return steps


## 입력에 적힌 시점을 그 사람의 평소 지연 근처로 묶는다.
static func fair_view_tick(entry: Dictionary, view_tick: float, now: float) -> float:
	var lag := clampf(now - view_tick, 0.0, float(Protocol.MAX_REWIND_TICKS))
	var usual := float(entry.get("view_lag", lag))
	lag = clampf(lag, usual - VIEW_SLACK, usual + VIEW_SLACK)
	entry["view_lag"] = lerpf(usual, lag, 0.1)
	return now - lag


## 접속한 사람이 모두 결과 화면에서 "계속"을 눌렀는지. 사람이 없으면 아니다.
static func everyone_ready(peers: Dictionary) -> bool:
	var people: Array = peers.values().filter(
		func(entry: Dictionary) -> bool: return str(entry["kind"]) == "peer")
	return not people.is_empty() and people.all(
		func(entry: Dictionary) -> bool: return bool(entry.get("ready", false)))


## 이름, 로드아웃 같은 요청을 지금 받아도 되는지.
static func may_ask(entry: Dictionary, what: String, now: float) -> bool:
	var asked: Dictionary = entry.get_or_add("asked", {})
	if now - float(asked.get(what, -ASK_GAP)) < ASK_GAP:
		return false
	asked[what] = now
	return true
