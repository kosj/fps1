extends RefCounted
## 서버 쪽의 통신: 접속을 받고 돌려보내기, 입력 받기, 스냅샷과 점수판 보내기.
## 경기 자체는 game_session.gd가 진행한다(혼자 하는 경기와 같은 코드). RPC도 그 노드에 있고 여기로 넘긴다.

const Protocol := preload("res://game/net/net_protocol.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Authority := preload("res://game/net/authority.gd")
const ServerDoor := preload("res://game/net/server_door.gd")
const PeerLink := preload("res://game/net/peer_link.gd")
const SnapshotCodec := preload("res://game/net/snapshot_codec.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const Names := preload("res://game/core/names.gd")
## 돌려보내는 이유가 먼저 닿도록 이만큼 기다렸다 끊는다(초).
const FAREWELL := 0.5

var _session: Node
var _door := ServerDoor.new()
var _clock_usec := Time.get_ticks_usec()


func _init(session: Node) -> void:
	_session = session


## 접속을 받기 시작한다. 포트를 열지 못하면 false.
func listen(port: int) -> bool:
	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_server(port)
	if error != OK:
		printerr("could not listen on port %d (error %d)" % [port, error])
		return false
	var multiplayer := _session.multiplayer as SceneMultiplayer
	# 접속한 사람끼리 서버를 거쳐 직접 주고받지 못하게 한다.
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_door.arrive)
	multiplayer.peer_disconnected.connect(_on_left)
	print("server listening on port %d" % port)
	return true


## 첫 인사. 버전이 맞고 자리가 있으면 판에 넣는다.
func welcome(id: int, version: int, wanted_name: String, loadout: int) -> void:
	if _door.is_leaving(id):
		return
	var refusal := _door.hello(id, version, Protocol.VERSION, _humans().size())
	if not refusal.is_empty():
		_turn_away(id, refusal)
		return
	_session.fill_with_bots(1)
	var peers: Dictionary = _session.peers()
	var entry: Dictionary = _session.add_participant(id, "peer")
	entry["link"] = PeerLink.new(_session.tick_number())
	Names.rename(peers, id, wanted_name)
	Authority.choose_primary(entry, loadout, _session.rules())
	send_map(id, _session.map_name())
	send_scores()
	print("peer %d joined (%d players)" % [id, peers.size()])


## 이유를 알려 주고 끊는다.
func _turn_away(id: int, reason: String) -> void:
	print("peer %d turned away: %s" % [id, reason])
	_session.send_to(id, &"_rpc_1_refused", [reason])
	await _session.get_tree().create_timer(FAREWELL).timeout
	if is_instance_valid(_session) and _session.multiplayer.multiplayer_peer != null \
			and id in _session.multiplayer.get_peers():
		_session.multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_left(id: int) -> void:
	_door.leave(id)
	if _session.remove_participant(id):
		_session.fill_with_bots()
		send_scores()
		print("peer %d left (%d players)" % [id, _session.peers().size()])


## 클라이언트가 보낸 입력. 받아 줄지는 PeerLink가 정한다.
func take_input(id: int, data: Array) -> void:
	var link: PeerLink = _session.peers().get(id, {}).get("link")
	if link == null:
		return
	var before := link.rejected
	link.receive(InputCmd.from_array(data), _session.tick_number())
	_session.stats["rejected_inputs"] += link.rejected - before


func take_loadout(id: int, code: int, now: float) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if not entry.is_empty() and ServerDoor.may_ask(entry, "loadout", now):
		Authority.choose_primary(entry, code, _session.rules())


## 입력이 도착한 만큼만 시뮬레이션한다. 그래야 서버 상태가 항상 "last_seq까지 적용한 결과"가 되어
## 클라이언트가 자기 예측과 정확히 비교할 수 있다. 처리할 수는 PeerLink가 정한다. 입력이 끊긴 동안에는
## 마지막 이동을 잇고(무기와 장비는 그대로), 이은 만큼을 스냅샷에 적어 보낸다.
func simulate(entry: Dictionary, delta: float, frozen: bool, combat) -> void:
	var link: PeerLink = entry["link"]
	var now: int = _session.tick_number()
	for cmd: InputCmd in link.take():
		combat.view_tick = link.view_tick(cmd, now)
		link.ready = frozen and cmd.has(InputCmd.READY)
		if frozen:
			cmd.move = Vector2.ZERO
			cmd.buttons = 0
		entry["player"].simulate(cmd, delta)
	var stand_in := link.coast()
	if stand_in != null:
		if frozen:
			stand_in.move = Vector2.ZERO
		entry["player"].simulate(stand_in, delta, true)


## 틱 끝: 내보낼 사람을 내보내고, 차례가 되면 스냅샷을 보낸다.
func tick(_delta: float) -> void:
	var passed := Time.get_ticks_usec() - _clock_usec
	_clock_usec += passed
	for row: Array in _door.tick(_session.peers(), passed / 1000000.0):
		_turn_away(row[0], row[1])
	var now: int = _session.tick_number()
	if now % Protocol.SNAPSHOT_INTERVAL != 0:
		return
	if now % Protocol.SCORE_INTERVAL == 0:
		send_scores()
	var rows := Authority.snapshot_rows(_session.peers())
	for id: int in _humans():
		var entry: Dictionary = _session.peers()[id]
		var link: PeerLink = entry["link"]
		if not link.wants_snapshot(now):
			continue
		var others := rows.filter(func(row: Array) -> bool: return int(row[0]) != id)
		var status: Array = _session.status_of(entry)
		var whole := now % Protocol.FULL_STATUS_INTERVAL == 0
		var changes := MatchStatus.diff([] if whole else link.sent, status)
		link.sent = status.duplicate(true)
		_session.send_to(id, &"_rpc_snapshot", [SnapshotCodec.pack(now, link.last_seq,
			link.coasted, entry["player"].capture_state(), others), changes])


## 점수판은 킬과 함께, 들어오고 나갈 때, 새 판에, 그리고 1초마다(목표 점수) 보낸다.
func send_scores() -> void:
	to_all(&"_rpc_scores", [Authority.score_rows(_session.peers())])


## 맵을 알린다. 커스텀 게임이면 규칙 코드를 붙여, 클라이언트도 같은 규칙으로 예측하고 그리게 한다.
func send_map(id: int, map_name: String) -> void:
	_session.send_to(id, &"_rpc_map",
		[CustomCode.map_with_rules(map_name, _session.rules().custom)])


## 접속한 사람 모두에게 보낸다.
func to_all(method: StringName, arguments: Array) -> void:
	for id: int in _humans():
		_session.send_to(id, method, arguments)


func _humans() -> Array:
	var peers: Dictionary = _session.peers()
	return peers.keys().filter(func(id: int) -> bool: return str(peers[id]["kind"]) == "peer")
