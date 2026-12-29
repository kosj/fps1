extends RefCounted
## 서버의 문지기(노드와 무관한 계산이라 단위 테스트한다).
## - 들어올 때: 첫 인사(hello)로 버전과 내용 지문(content_print.gd)을 확인하고, 자리가 찼으면 돌려보낸다.
##   인사가 없으면 끊고, 인사하지 않은 접속이 너무 많으면 새 접속을 받지 않는다(MAX_WAITING).
## - 나갈 때: 말이 없거나, 자리를 비웠거나, 입력으로 속이는 사람을 내보낸다(이유는 peer_link.gd가 정한다).
##   나가라고 한 사람에게 두 번 말하지 않는다.
## - 요청: 이름과 로드아웃 바꾸기는 ASK_GAP마다 한 번.

const PeerLink := preload("res://game/net/peer_link.gd")
const Participant := preload("res://game/net/participant.gd")
const MAX_HUMANS := 12
## 접속하자마자 맵을 짓는 느린 휴대폰은 첫 인사가 몇 초 늦는다.
const HELLO_TIME := 20.0
const ASK_GAP := 0.4
## 인사를 기다리거나 돌려보내는 중인 접속의 최대 수. 판에 들지 않은 소켓으로 서버를 채우지 못하게 한다.
const MAX_WAITING := 24
const FULL := "The server is full (%d players). Try again later."
## 서버가 웹 페이지보다 20분쯤 먼저 바뀌므로(docs/server.md), 새로 고쳐도 아직 옛 페이지일 수 있다. 이 글은 서버가
## 보내므로 옛 클라이언트도 그대로 보여 준다.
const OLD_CLIENT := "The game was updated and this page is out of date. Reload it. " \
	+ "If you still see this, the new page is on its way: try again in 20 minutes."
const OLD_SERVER := "The server is still being updated. Try again in a few minutes."
const NO_HELLO := "The server did not understand this client. Reload the page."

## 받을 사람 수. 약한 서버는 --max-people로 줄인다(docs/server.md의 표).
var seats := MAX_HUMANS

## 접속했지만 아직 인사하지 않은 사람(id -> 남은 시간).
var _waiting := {}
## 나가라고 했지만 아직 끊기지 않은 사람.
var _leaving := {}


## 접속했다. 판에 들지 않은 접속이 이미 너무 많으면 false(바로 끊는다).
func arrive(id: int) -> bool:
	if _waiting.size() + _leaving.size() >= MAX_WAITING:
		return false
	_waiting[id] = HELLO_TIME
	return true


func leave(id: int) -> void:
	_waiting.erase(id)
	_leaving.erase(id)


func is_leaving(id: int) -> bool:
	return _leaving.has(id)


## 첫 인사를 받는다. 들어와도 되면 빈 글자, 아니면 돌려보내는 이유. same_content는 총, 이동, 맵이 서버와
## 같은지(content_print.gd), humans는 이미 있는 사람(잠깐 끊긴 사람의 비워 둔 자리까지).
func hello(
	id: int, version: int, wanted_version: int, humans: int, same_content := true
) -> String:
	var reason := ""
	if not _waiting.has(id):
		reason = NO_HELLO
	elif version > wanted_version:
		reason = OLD_SERVER
	elif version != wanted_version or not same_content:
		reason = OLD_CLIENT
	elif humans >= seats:
		reason = FULL % seats
	_waiting.erase(id)
	if not reason.is_empty():
		_leaving[id] = true
	return reason


## 한 틱. seconds는 지난 시간. 이번에 내보낼 사람의 [id, 이유] 목록(한 사람은 한 번만 나온다).
func tick(peers: Dictionary[int, Participant], seconds: float) -> Array:
	var gone: Array = []
	for id: int in _waiting.keys():
		_waiting[id] = float(_waiting[id]) - seconds
		if float(_waiting[id]) <= 0.0:
			_waiting.erase(id)
			gone.append([id, NO_HELLO])
	for id: int in peers:
		var link: PeerLink = peers[id].link
		if link == null or _leaving.has(id):
			continue
		var reason := link.tick(seconds)
		if not reason.is_empty():
			gone.append([id, reason])
	for row: Array in gone:
		_leaving[row[0]] = true
	return gone


## 접속한 사람이 모두 결과 화면에서 "계속"을 눌렀는지. 사람이 없으면 아니다.
static func everyone_ready(peers: Dictionary[int, Participant]) -> bool:
	var links: Array = []
	for id: int in peers:
		var link: PeerLink = peers[id].link
		if link != null:
			links.append(link)
	return not links.is_empty() and links.all(func(link: PeerLink) -> bool: return link.ready)


## 이름, 로드아웃 같은 요청을 지금 받아도 되는지.
static func may_ask(entry: Participant, what: String, now: float) -> bool:
	if now - float(entry.asked.get(what, -ASK_GAP)) < ASK_GAP:
		return false
	entry.asked[what] = now
	return true
