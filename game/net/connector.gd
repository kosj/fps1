extends Node
## 서버 접속을 맡는다: 접속 중 안내(game/ui/connect_screen.gd), 실패했을 때 다시 시도, 끊겼을 때 다시 붙기.
## - 처음: 무료 호스팅의 서버는 쉬고 있다가 첫 접속 때 깨어나는 데 1분쯤 걸리므로, 바로 포기하지 않고 기다린다.
## - 경기 중에 끊겼을 때: 곧바로 다시 붙어 본다. 서버가 자리와 점수를 맡아 두므로(seats.gd) 하던 판을 잇는다.
##   서버가 새 버전으로 바뀌느라 꺼졌으면(expect_restart) 새 서버가 뜰 때까지 기다린다. 기다리는 동안 언제든 BACK으로
##   나갈 수 있다.

signal connected
## 경기 중에 끊겼다. 다시 붙으면 connected가 또 온다.
signal dropped
## 끝내 접속하지 못했거나 사용자가 그만두었을 때. reason은 보여 줄 영어 문구(그만두었으면 빈 글자).
signal failed(reason: String)

const ConnectScreen := preload("res://game/ui/connect_screen.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const RETRY_DELAY := 3.0
## 끊긴 뒤 다시 해 보는 간격. 잠깐 끊긴 회선은 몇 초면 돌아온다.
const RETURN_DELAY := 1.0
const MAX_WAIT := 150.0
## 접속은 됐는데 이 시간 동안 스냅샷이 하나도 오지 않으면 서버와 게임의 버전이 다른 것으로 본다.
## (새 버전을 올린 직후 몇 분간 서버와 웹 빌드가 엇갈린다.)
const SILENT_LIMIT := 8.0
## 오던 스냅샷이 이만큼 끊기면 회선이 죽은 것으로 본다. 브라우저는 1분이 지나도록 모를 수 있다.
const LOST_AFTER := 6.0
## 화면이 멈췄던 시간(탭 전환, 맵 짓기)은 끊긴 시간으로 세지 않는다: 한 프레임은 길어야 이만큼이다.
const LONGEST_FRAME := 0.25

## 마지막으로 접속한 서버의 주소(친구를 부르는 링크가 쓴다)와, 경기에서 나가자마자 접속할 서버(세션이 한 번 쓰고
## 지운다). 화면을 다시 불러와도 남는다.
static var last := ""
static var next := ""

var _url := ""
var _waiting := 0.0
var _retry_in := -1.0
var _online := false
## 한 번이라도 경기에 들어갔는지, 서버가 다시 시작한다고 알렸는지, 끝났는지.
var _played := false
var _restarting := false
var _over := false
## 이번 접속에서 스냅샷을 받았는지, 지금까지 센 스냅샷, 마지막으로 받은 뒤의 시간.
var _alive := false
var _seen := 0
var _silent := 0.0
var _screen: ConnectScreen


func _ready() -> void:
	# 서버가 깨어나길 기다리는 동안에도 시작 화면으로 돌아갈 수 있어야 한다.
	_screen = ConnectScreen.new()
	_screen.cancelled.connect(_give_up.bind(""))
	add_child(_screen)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_attempt_failed)
	multiplayer.server_disconnected.connect(drop)


## address는 "호스트:포트" 또는 "wss://주소". https 페이지에서는 브라우저가 wss://만 허용한다.
func start(address: String) -> void:
	last = address
	_url = address if address.contains("://") else "ws://" + address
	_waiting = 0.0
	print("connecting to %s" % address)
	_attempt()


## 서버가 돌려보냈다. 이유를 들었으므로 다시 시도하지 않는다.
func stop() -> void:
	_over = true


## 서버가 곧 다시 시작한다. 곧 끊기지만 새 서버가 뜰 때까지 기다리면 된다.
func expect_restart() -> void:
	_restarting = true


## 경기 중에 끊겼다(또는 끊긴 것으로 보인다).
func drop() -> void:
	if _over or not _online:
		return
	_online = false
	_waiting = 0.0
	_retry_in = RETURN_DELAY * randf_range(0.3, 1.0)
	multiplayer.multiplayer_peer = null
	print("connection lost, trying again")
	dropped.emit()


func _process(delta: float) -> void:
	if _over:
		return
	if _online:
		_watch_for_silence(minf(delta, LONGEST_FRAME))
		return
	_waiting += delta
	if _played:
		_screen.show_return(_waiting, _restarting)
	else:
		_screen.show_wait(_waiting)
	if _retry_in >= 0.0:
		_retry_in -= delta
		if _retry_in < 0.0:
			_attempt()


func _watch_for_silence(delta: float) -> void:
	var snapshots := int(get_parent().get("stats")["snapshots"])
	if snapshots != _seen:
		_seen = snapshots
		_silent = 0.0
		_alive = true
		_played = true
		return
	_silent += delta
	if _alive and _silent > LOST_AFTER:
		drop()
	elif not _alive and _silent > SILENT_LIMIT:
		_give_up("The server is updating. Reload and try again in a few minutes.")


func _attempt() -> void:
	_retry_in = -1.0
	var peer := WebSocketMultiplayerPeer.new()
	# 화면이 잠깐 멈추면(탭 전환 등) 그사이 온 스냅샷이 쌓인다. 기본 64KB로는 몇 초 만에 넘쳐
	# 킬 알림 같은 신뢰 전송까지 버려지므로 넉넉히 잡는다.
	peer.inbound_buffer_size = 1 << 20
	peer.max_queued_packets = 8192
	peer.handshake_timeout = Protocol.HANDSHAKE_TIME
	var error := peer.create_client(_url)
	if error != OK:
		_give_up("Could not connect: bad address")
		return
	multiplayer.multiplayer_peer = peer


func _on_connected() -> void:
	_online = true
	_alive = false
	_silent = 0.0
	_restarting = false
	_screen.done()
	connected.emit()


func _on_attempt_failed() -> void:
	if _waiting < MAX_WAIT:
		_retry_in = (RETURN_DELAY if _played else RETRY_DELAY) * randf_range(0.8, 1.2)
	else:
		_give_up("Lost the connection to the server" if _played else "Could not reach the server")


func _give_up(reason: String) -> void:
	if not _over:
		_over = true
		failed.emit(reason)
