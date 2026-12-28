extends RefCounted
## 서버 쪽의 통신: 접속을 받고 돌려보내기, 입력 받기, 스냅샷과 점수판 보내기.
## 경기 자체는 game_session.gd가 진행한다(혼자 하는 경기와 같은 코드). RPC도 그 노드에 있고 여기로 넘긴다.

const Protocol := preload("res://game/net/net_protocol.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Authority := preload("res://game/net/authority.gd")
const ServerDoor := preload("res://game/net/server_door.gd")
const SnapshotCodec := preload("res://game/net/snapshot_codec.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const Names := preload("res://game/core/names.gd")
## 돌려보내는 이유가 먼저 닿도록 이만큼 기다렸다 끊는다(초).
const FAREWELL := 0.5

var _session: Node
var _door := ServerDoor.new()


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
	var refusal := _door.hello(id, version, Protocol.VERSION, _humans().size())
	if not refusal.is_empty():
		_turn_away(id, refusal)
		return
	_session.flow.fill_with_bots(1)
	var peers: Dictionary = _session.peers()
	var entry: Dictionary = _session.add_participant(id, "peer")
	entry["joined"] = _now()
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
	_session.flow.next.proposal.leave(id)
	if _session.remove_participant(id):
		_session.flow.fill_with_bots()
		send_scores()
		print("peer %d left (%d players)" % [id, _session.peers().size()])


## 클라이언트가 보낸 입력. 형식이 틀렸거나 순서가 뒤섞였거나 너무 많이 밀렸으면 버린다.
func take_input(id: int, data: Array) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if entry.is_empty() or str(entry["kind"]) != "peer":
		return
	var cmd: InputCmd = InputCmd.from_array(data)
	var queue: Array = entry["queue"]
	if cmd == null or cmd.seq <= int(entry["queued_seq"]) or queue.size() >= Protocol.MAX_QUEUE:
		_session.stats["rejected_inputs"] += 1
		return
	entry["queued_seq"] = cmd.seq
	ServerDoor.note_input(entry, cmd)
	queue.append(cmd)


func take_loadout(id: int, code: int, now: float) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if not entry.is_empty() and ServerDoor.may_ask(entry, "loadout", now):
		Authority.choose_primary(entry, code, _session.rules())


## 다음 판 투표. 후보에 없는 번호는 next_vote.gd가 버린다.
func take_vote(id: int, choice: int) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if entry.is_empty() or not ServerDoor.may_ask(entry, "vote", _now()):
		return
	var next = _session.flow.next
	next.vote.cast(entry, choice, next.proposal.rules != null)


## 규칙 제안. 코드를 믿지 않고 읽어 보고 낮추는 일은 rules_proposal.gd가 한다.
func take_proposal(id: int, code: String) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if entry.is_empty() or not ServerDoor.may_ask(entry, "propose", _now()):
		return
	_session.flow.next.propose(_session.peers(), id, code, _now())
	print("peer %d proposed rules: %s" % [id, "accepted" if str(entry["told"]).is_empty()
		else str(entry["told"])])


## 서버를 켠 뒤의 시각(초).
func _now() -> float:
	return float(_session.tick_number()) / Protocol.TICK_RATE


## 입력이 도착한 만큼만 시뮬레이션한다. 그래야 서버 상태가 항상 "last_seq까지 적용한 결과"가 되어
## 클라이언트가 자기 예측과 정확히 비교할 수 있다. 처리할 수는 문지기(ServerDoor)가 정한다.
func simulate(entry: Dictionary, delta: float, frozen: bool, combat) -> void:
	var now := float(_session.tick_number())
	for step in ServerDoor.take_steps(entry):
		var cmd: InputCmd = (entry["queue"] as Array).pop_front()
		entry["last_seq"] = cmd.seq
		combat.view_tick = ServerDoor.fair_view_tick(entry, cmd.view_tick, now)
		entry["ready"] = frozen and cmd.has(InputCmd.READY)
		if frozen:
			cmd.move = Vector2.ZERO
			cmd.buttons = 0
		entry["player"].simulate(cmd, delta)


## 틱 끝: 내보낼 사람을 내보내고, 차례가 되면 스냅샷을 보낸다.
func tick(delta: float) -> void:
	for row: Array in _door.tick(_session.peers(), delta):
		_turn_away(row[0], row[1])
	var now: int = _session.tick_number()
	if now % Protocol.SNAPSHOT_INTERVAL != 0:
		return
	if now % Protocol.SCORE_INTERVAL == 0:
		send_scores()
	var rows := Authority.snapshot_rows(_session.peers())
	for id: int in _humans():
		var entry: Dictionary = _session.peers()[id]
		var others := rows.filter(func(row: Array) -> bool: return int(row[0]) != id)
		var status: Array = _session.status_of(entry)
		var whole := now % Protocol.FULL_STATUS_INTERVAL == 0
		var changes := MatchStatus.diff([] if whole else entry.get("sent", []), status)
		entry["sent"] = status.duplicate(true)
		_session.send_to(id, &"_rpc_snapshot", [SnapshotCodec.pack(
			now, entry["last_seq"], entry["player"].capture_state(), others), changes])


## 점수판은 킬과 함께, 들어오고 나갈 때, 새 판에, 그리고 1초마다(목표 점수) 보낸다.
func send_scores() -> void:
	to_all(&"_rpc_scores", [Authority.score_rows(_session.peers())])


## 맵을 알린다. 커스텀 게임이면 규칙 코드를 붙여, 클라이언트도 같은 규칙으로 예측하고 그리게 한다.
func send_map(id: int, map_name: String) -> void:
	_session.send_to(id, &"_rpc_map",
		[CustomCode.map_with_rules(map_name, _session.rules().custom)])


## 새 판이 시작됐다.
func announce_match(map_name: String) -> void:
	for id: int in _humans():
		send_map(id, map_name)
	send_scores()


## 접속한 사람 모두에게 보낸다.
func to_all(method: StringName, arguments: Array) -> void:
	for id: int in _humans():
		_session.send_to(id, method, arguments)


func _humans() -> Array:
	var peers: Dictionary = _session.peers()
	return peers.keys().filter(func(id: int) -> bool: return str(peers[id]["kind"]) == "peer")
