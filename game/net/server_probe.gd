extends Node
## 공용 서버를 두드려 깨우고, 깨어나면 무엇을 하고 있는지와 응답 시간(ping)을 알아 온다(status_desk.gd).
## - 무료 호스팅의 서버는 쉬고 있으면 첫 접속 때 깨어나는 데 1분쯤 걸린다. 접속이 될 때까지 되풀이한다.
## - 경기의 접속과 섞이지 않게 통신을 따로 만들고(SceneMultiplayer), /root에 붙어 있어 시작 화면에서 봇 경기로
##   넘어가도 이어진다. 그래서 기다리는 동안 봇과 놀다가 준비되면 알릴 수 있다(pause_menu.gd).
## - 창구가 없는 옛 서버는 접속만 되고 답이 없다: 준비된 것으로 보되 아는 것(facts)은 비어 있다.

signal changed

const Protocol := preload("res://game/net/net_protocol.gd")
const StatusDesk := preload("res://game/net/status_desk.gd")
const ServerFacts := preload("res://game/net/server_facts.gd")
const NODE_NAME := "ServerProbe"
const ASKING := "asking"
const WAKING := "waking"
const READY := "ready"
const DOWN := "down"
## 이보다 늦으면 자다가 깨어나는 중이다(초). 포기하는 때는 접속 화면(connector.gd)과 같다.
const SLOW := 4.0
const GIVE_UP := 150.0
const RETRY := 3.0
const ANSWER_TIME := 3.0
## 응답 시간은 여러 번 물어 가장 짧은 것으로 한다(받는 쪽의 프레임만큼 늦게 잰 것을 버린다).
const ASKS := 4
## 보고 있는 동안 다시 묻는 간격과 횟수. 판을 열어 둔 채 자리를 비운 사람이 서버를 계속 깨워 두지 않게 그친다.
const REFRESH := 12.0
const MOST_REFRESHES := 25
## 맵을 짓느라 멈춘 시간은 기다린 시간으로 세지 않는다.
const LONGEST_FRAME := 0.25

var address := Protocol.PUBLIC_SERVER
## ASKING, WAKING, READY(접속이 됐다), DOWN.
var state := ASKING
## 서버의 답(server_facts.gd)과 응답 시간(ms). 모르면 비어 있고 -1.
var facts := {}
var ping := -1
## 깨어나길 기다린 시간과, 마지막 답을 받은 뒤의 시간(초).
var waited := 0.0
var age := 0.0
## ONLINE 판이 보고 있는지. 보는 동안만 새로 묻는다.
var watched := false
## 봇과 놀며 기다리겠다고 했는지. 준비되면 경기 화면이 알리고, 들어갈 단추를 보인다.
var promised := false

var _api: SceneMultiplayer
var _desk: StatusDesk
var _talking := false
var _next := 0.0
var _asked_at := 0
var _number := 0
var _best := -1
var _heard := {}
var _refreshes := 0


## 이미 두드리는 중이면 그것을, 아니면 없음(null).
static func find(tree: SceneTree) -> Node:
	return tree.root.get_node_or_null(NODE_NAME)


func _init(server := Protocol.PUBLIC_SERVER) -> void:
	name = NODE_NAME
	address = server
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_api = SceneMultiplayer.new()
	get_tree().set_multiplayer(_api, get_path())
	_api.connected_to_server.connect(_on_connected)
	_api.connection_failed.connect(_on_lost)
	_api.server_disconnected.connect(_on_lost)
	_desk = StatusDesk.new()
	_desk.name = StatusDesk.NODE_NAME
	_desk.told.connect(_on_told)
	add_child(_desk)
	_knock()


func _exit_tree() -> void:
	_hang_up()
	get_tree().set_multiplayer(null, get_path())


func _process(delta: float) -> void:
	var passed := minf(delta, LONGEST_FRAME)
	age += passed
	if state in [ASKING, WAKING]:
		waited += passed
		if waited > GIVE_UP:
			_hang_up()
			_settle(DOWN)
		elif waited > SLOW and state == ASKING:
			_settle(WAKING)
	if state == DOWN or _next <= 0.0:
		return
	_next -= passed
	if _next > 0.0:
		return
	if _talking:
		# 접속은 됐는데 답이 없다: 창구가 없는 옛 서버다.
		_finish()
	elif state != READY:
		_knock()
	elif watched and _refreshes < MOST_REFRESHES:
		_refreshes += 1
		_knock()
	else:
		_next = 1.0


## 답이 없던 서버에 처음부터 다시 물어본다.
func ask_again() -> void:
	waited = 0.0
	_refreshes = 0
	_settle(ASKING)
	_knock()


## 더 두드리지 않는다(경기에 접속한다).
func stop() -> void:
	queue_free()


func _knock() -> void:
	_next = 0.0
	var peer := WebSocketMultiplayerPeer.new()
	peer.handshake_timeout = Protocol.HANDSHAKE_TIME
	var url := address if address.contains("://") else "ws://" + address
	if peer.create_client(url) == OK:
		_api.multiplayer_peer = peer
	else:
		_settle(DOWN)


func _on_connected() -> void:
	_talking = true
	_number = 0
	_best = -1
	_heard = {}
	_ask()


func _ask() -> void:
	_number += 1
	_next = ANSWER_TIME
	_asked_at = Time.get_ticks_usec()
	_desk.ask.rpc_id(1, _number)


func _on_told(number: int, answer: Dictionary) -> void:
	if not _talking or number != _number:
		return
	var took := roundi((Time.get_ticks_usec() - _asked_at) / 1000.0)
	_best = took if _best < 0 else mini(_best, took)
	_heard = ServerFacts.read(answer)
	if _number < ASKS and not _heard.is_empty():
		_ask()
	else:
		_finish()


## 들은 것을 적어 두고 끊는다.
func _finish() -> void:
	facts = _heard
	ping = _best
	age = 0.0
	_hang_up()
	_next = REFRESH
	_settle(READY)


## 접속하지 못했거나 답을 다 듣기 전에 끊겼다. 준비됐던 서버가 답하지 않으면 다시 깨우는 것부터 한다.
func _on_lost() -> void:
	_talking = false
	_next = RETRY
	if state == READY:
		waited = 0.0
		_settle(ASKING)


func _hang_up() -> void:
	_talking = false
	if _api.multiplayer_peer != null:
		_api.multiplayer_peer.close()
		_api.multiplayer_peer = null


func _settle(to: String) -> void:
	state = to
	changed.emit()
