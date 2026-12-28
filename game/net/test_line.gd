extends RefCounted
## 자동 테스트용: 나쁜 회선을 흉내 낸다. WebSocket은 TCP라 패킷이 사라지거나 뒤바뀌지 않고, 대신 늦거나 막혔다가
## 한꺼번에 온다. 그래서 도착 시각만 늦춘다(net_client.gd가 보내고 받는 것마다 due를 묻는다).
##   --net-delay-ms=50     늘 이만큼 늦는다(한쪽 방향)
##   --net-jitter-ms=40    여기에 0~이만큼이 아무렇게나 더해진다
##   --net-stall-ms=400    --net-stall-every초(기본 4)마다 이만큼 막혔다가 한꺼번에 온다(잃은 패킷을 다시 보내는 동안)

enum Way { OUT, IN }

const Protocol := preload("res://game/net/net_protocol.gd")

var _delay := 0
var _jitter := 0.0
var _stall := 0
var _every := 0
var _last := [0, 0]


func _init(args := {}) -> void:
	_delay = _ticks(float(args.get("net-delay-ms", "0")))
	_jitter = float(args.get("net-jitter-ms", "0")) * Protocol.TICK_RATE / 1000.0
	_stall = _ticks(float(args.get("net-stall-ms", "0")))
	_every = maxi(roundi(float(args.get("net-stall-every", "4")) * Protocol.TICK_RATE), 1)


## tick에 보낸 것이 도착하는 틱. 먼저 보낸 것보다 먼저 오지 않는다.
func due(way: Way, tick: int) -> int:
	var at := tick + _delay
	if _jitter > 0.0:
		at += roundi(randf() * _jitter)
	if _stall > 0 and at >= _every and at % _every < _stall:
		at += _stall - at % _every
	_last[way] = maxi(at, _last[way])
	return _last[way]


static func _ticks(milliseconds: float) -> int:
	return roundi(milliseconds * Protocol.TICK_RATE / 1000.0)
