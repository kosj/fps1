extends RefCounted
## 서버 쪽의 통신: 접속을 받고 돌려보내기, 입력 받기, 스냅샷과 점수판 보내기.
## 경기 자체는 game_session.gd가 진행한다(혼자 하는 경기와 같은 코드). RPC도 그 노드에 있고 여기로 넘긴다.

const Protocol := preload("res://game/net/net_protocol.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Authority := preload("res://game/net/authority.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const ServerDoor := preload("res://game/net/server_door.gd")
const PeerLink := preload("res://game/net/peer_link.gd")
const SnapshotCodec := preload("res://game/net/snapshot_codec.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const SmokeField := preload("res://game/combat/smoke_field.gd")
const ServerLoad := preload("res://game/net/server_load.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const Names := preload("res://game/core/names.gd")
## 돌려보내는 이유가 먼저 닿도록 이만큼 기다렸다 끊는다(초).
const FAREWELL := 0.5
const PUMP_ORDER := 100
## 서버가 벅찰 때 줄일 수 있는 봇의 수.
const MAX_FEWER_BOTS := 8
## 달라진 상태 한 칸을 보내는 데 드는 바이트의 어림(기록용).
const CHANGE_BYTES := 8

## 지금 피어 있는 연기(game/combat/smoke_field.gd).
var smoke: SmokeField

var _session: Node
var _door := ServerDoor.new()
var _load := ServerLoad.new()
var _clock_usec := Time.get_ticks_usec()


func _init(session: Node) -> void:
	_session = session


## 접속을 받기 시작한다. 포트를 열지 못하면 false.
func listen(port: int) -> bool:
	var peer := WebSocketMultiplayerPeer.new()
	peer.handshake_timeout = Protocol.HANDSHAKE_TIME
	var error := peer.create_server(port)
	if error != OK:
		printerr("could not listen on port %d (error %d)" % [port, error])
		return false
	_door.seats = clampi(int(LaunchArgs.parse().get("max-people", str(ServerDoor.MAX_HUMANS))),
		1, ServerDoor.MAX_HUMANS)
	_session.flow.next.hosted = LaunchArgs.parse().has("room")
	var multiplayer := _session.multiplayer as SceneMultiplayer
	# 접속한 사람끼리 서버를 거쳐 직접 주고받지 못하게 한다.
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_door.arrive)
	multiplayer.peer_disconnected.connect(_on_left)
	_load.peers = _session.peers()
	_load.bots_should_change.connect(_change_bots)
	_session.add_child(_load)
	# 화면이 없으니 프레임은 틱만큼만 돌린다. 받은 입력은 틱 바로 앞에서 읽고, 보낸 것은 틱 바로 뒤에 내보낸다.
	Engine.max_fps = Protocol.TICK_RATE
	_session.get_tree().multiplayer_poll = false
	for order: int in [-PUMP_ORDER, PUMP_ORDER]:
		var pump := Pump.new()
		pump.process_physics_priority = order
		_session.add_child(pump)
	print("server listening on port %d" % port)
	return true


## 서버가 벅차면 봇을 하나씩 줄이고, 한동안 넉넉하면 처음 정한 수까지 되돌린다(server_load.gd).
func _change_bots(by: int) -> void:
	var fewer := clampi(_session.fewer_bots - by, 0, MAX_FEWER_BOTS)
	if fewer == _session.fewer_bots:
		return
	_session.fewer_bots = fewer
	print("LOAD the server is %s: %d bots fewer than asked for" % [
		"busy" if by < 0 else "calm", fewer])
	_session.flow.fill_with_bots()


## 사람이 없으면 경기를 멈춰 둔다(봇끼리의 경기에 CPU를 쓰지 않는다). 문지기의 일만 한다.
func rests() -> bool:
	if not _humans().is_empty():
		return false
	_watch_door()
	return true


## 첫 인사. 버전이 맞고 자리가 있으면 판에 넣는다.
func welcome(id: int, version: int, wanted_name: String, loadout: int, badge: int) -> void:
	if _door.is_leaving(id):
		return
	var refusal := _door.hello(id, version, Protocol.VERSION, _humans().size())
	if not refusal.is_empty():
		_turn_away(id, refusal)
		return
	_session.flow.fill_with_bots(1)
	var peers: Dictionary = _session.peers()
	var entry: Dictionary = _session.add_participant(id, "peer")
	entry["joined"] = _now()
	entry["link"] = PeerLink.new(_session.tick_number())
	Names.rename(peers, id, wanted_name)
	entry["badge"] = CallingCard.clean(badge)
	Authority.choose_primary(entry, loadout, _session.rules())
	send_map(id, _session.map_name())
	_send_smoke(id)
	send_scores()
	print("peer %d joined (%d players)" % [id, peers.size()])


## 이미 피어 있는 연기를 늦게 들어온 사람에게도 알린다.
func _send_smoke(id: int) -> void:
	var rows := smoke.clouds.map(func(cloud: Array) -> Array: return [cloud[0], cloud[1]])
	if not rows.is_empty():
		_session.send_to(id, &"_rpc_smoke", [rows])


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


## 레벨이 올랐거나 칭호를 바꾼 사람이 다시 알린다.
func take_badge(id: int, badge: int, now: float) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if not entry.is_empty() and ServerDoor.may_ask(entry, "badge", now):
		entry["badge"] = CallingCard.clean(badge)


## 다음 판 투표. 후보에 없는 번호는 next_vote.gd가 버린다.
func take_vote(id: int, choice: int) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if entry.is_empty() or not ServerDoor.may_ask(entry, "vote", _now()):
		return
	var next = _session.flow.next
	next.vote.cast(entry, choice, next.proposal.rules != null)


## 규칙 제안. 코드를 믿지 않고 읽어 보고 낮추는 일은 rules_proposal.gd가 한다. 방의 주인이 정했으면
## 지금 판을 끝내고 바로 그 규칙으로 넘어간다.
func take_proposal(id: int, code: String) -> void:
	var entry: Dictionary = _session.peers().get(id, {})
	if entry.is_empty() or not ServerDoor.may_ask(entry, "propose", _now()):
		return
	var next = _session.flow.next
	next.propose(_session.peers(), id, code, _now())
	if next.hosted and next.proposal.rules != null:
		_session.flow.cut_short()
	print("peer %d proposed rules: %s" % [id, "accepted" if str(entry["told"]).is_empty()
		else str(entry["told"])])


## 서버를 켠 뒤의 시각(초).
func _now() -> float:
	return float(_session.tick_number()) / Protocol.TICK_RATE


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
	_watch_door()
	var now: int = _session.tick_number()
	if now % Protocol.SNAPSHOT_INTERVAL != 0:
		return
	if now % Protocol.SCORE_INTERVAL == 0:
		send_scores()
	var peers: Dictionary = _session.peers()
	var rows := SnapshotCodec.encode_rows(Authority.snapshot_rows(peers))
	var index := -1
	for id: int in peers:
		index += 1
		var entry: Dictionary = peers[id]
		var link: PeerLink = entry["link"]
		if link == null or not link.wants_snapshot(now):
			continue
		var status: Array = _session.status_of(entry)
		var whole := now % Protocol.FULL_STATUS_INTERVAL == 0
		var changes := MatchStatus.diff([] if whole else link.sent, status)
		link.sent = status.duplicate(true)
		var data := SnapshotCodec.pack_rows(now, link.last_seq, link.coasted,
			entry["player"].capture_state(), SnapshotCodec.without_row(rows, index), peers.size() - 1)
		_load.sent_bytes += data.size() + changes.size() * CHANGE_BYTES
		_session.send_to(id, &"_rpc_snapshot", [data, changes])


## 내보낼 사람을 내보낸다. 서버가 바빠 틱이 밀려도 시간은 실제로 지난 만큼 센다.
func _watch_door() -> void:
	var passed := Time.get_ticks_usec() - _clock_usec
	_clock_usec += passed
	for row: Array in _door.tick(_session.peers(), passed / 1000000.0):
		_turn_away(row[0], row[1])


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


## 끝날 때의 통계에 더할 값(서버가 바빴던 정도).
func totals() -> Dictionary:
	_load.report()
	return _load.totals()


## 접속한 사람 모두에게 보낸다.
func to_all(method: StringName, arguments: Array) -> void:
	for id: int in _humans():
		_session.send_to(id, method, arguments)


func _humans() -> Array:
	var peers: Dictionary = _session.peers()
	return peers.keys().filter(func(id: int) -> bool: return str(peers[id]["kind"]) == "peer")


## 물리 틱의 앞뒤에서 접속을 돌본다(받은 것을 RPC로 부르고, 쌓인 것을 내보낸다).
class Pump extends Node:
	func _physics_process(_delta: float) -> void:
		multiplayer.poll()
