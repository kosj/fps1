extends Node
## 서버의 안내 창구. 판에 들지 않은 접속이 "지금 무엇을 하고 있나"를 묻고(ask) 답을 듣는다(tell).
## 웹 페이지가 쓸 수 있는 길은 웹소켓뿐이라, HTTP 대신 경기와 같은 문으로 들어와 묻고 곧 나간다.
## - 서버에는 /root/StatusDesk, 묻는 쪽에는 따로 만든 통신(server_probe.gd) 아래에 같은 이름으로 있다.
## - 경기의 RPC(game_session.gd)와 노드가 달라 옛 서버와 옛 클라이언트에는 아무 영향이 없다. 옛 서버는 답하지
##   않을 뿐이다. 그래서 이 창구가 생겼다고 net_protocol.gd의 VERSION을 올리지 않는다.
## - 인사(hello)하기 전의 접속이므로 문지기(server_door.gd)의 수와 시간 제한을 그대로 받는다.

signal told(number: int, answer: Dictionary)

const NODE_NAME := "StatusDesk"
## 한 접속이 물을 수 있는 횟수.
const MOST_ASKS := 8

## 답을 만드는 함수. 서버에만 있다.
var answer := Callable()

var _asked := {}


## 묻는 쪽이 부른다. number는 그대로 돌려주어, 어느 물음의 답인지(왕복 시간을 재려고) 알게 한다.
@rpc("any_peer", "call_remote", "reliable")
func ask(number: int) -> void:
	if not answer.is_valid():
		return
	var id := multiplayer.get_remote_sender_id()
	if may_ask(id):
		tell.rpc_id(id, number, answer.call())


@rpc("authority", "call_remote", "reliable")
func tell(number: int, facts: Dictionary) -> void:
	told.emit(number, facts)


## 더 물어도 되는지. 물은 것으로 센다.
func may_ask(id: int) -> bool:
	_asked[id] = int(_asked.get(id, 0)) + 1
	return _asked[id] <= MOST_ASKS


func forget(id: int) -> void:
	_asked.erase(id)
