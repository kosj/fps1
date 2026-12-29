extends SceneTree
## 접속하지 않고 서버에 "지금 무엇을 하나"를 묻는다. ONLINE 판이 쓰는 server_probe.gd를 그대로 쓴다.
##   godot --headless --script res://tests/net/ask_status.gd -- --connect=127.0.0.1:7777
##   ... -- --old=7801     창구가 없는 옛 서버를 6초 뒤에 이 프로세스 안에서 띄워, 깨어나길 기다렸다가 답 없이도
##                         "준비됨"이 되는지 본다
## 알아낸 것을 "status: ..." 한 줄로 찍는다. 끝내 답이 없으면 실패로 끝난다.

const LaunchArgs := preload("res://game/core/launch_args.gd")
const ServerProbe := preload("res://game/net/server_probe.gd")
const ServerFacts := preload("res://game/net/server_facts.gd")
const LATE := 6.0
const LIMIT := 40.0

var _probe: ServerProbe
var _old_port := 0
var _passed := 0.0
var _seen: PackedStringArray = []


func _initialize() -> void:
	var args := LaunchArgs.parse()
	_old_port = int(args.get("old", "0"))
	_probe = ServerProbe.new(
		str(args.get("connect", "")) if _old_port == 0 else "127.0.0.1:%d" % _old_port)
	_probe.changed.connect(_on_changed)
	root.add_child(_probe)


func _process(delta: float) -> bool:
	_passed += delta
	if _old_port > 0 and _passed > LATE:
		_open_old_server(_old_port)
		_old_port = 0
	if _passed > LIMIT:
		printerr("status: no answer, went through %s" % " ".join(_seen))
		quit(1)
	return false


func _on_changed() -> void:
	_seen.append(_probe.state)
	if _probe.state != ServerProbe.READY:
		return
	var said := "nothing" if _probe.facts.is_empty() else ServerFacts.line(_probe.facts, _probe.ping)
	print("status: %s (%s)" % [said, " ".join(_seen)])
	quit(0)


func _open_old_server(port: int) -> void:
	var node := Node.new()
	node.name = "OldServer"
	root.add_child(node)
	var api := SceneMultiplayer.new()
	set_multiplayer(api, node.get_path())
	var peer := WebSocketMultiplayerPeer.new()
	if peer.create_server(port) != OK:
		quit(1)
	api.multiplayer_peer = peer
