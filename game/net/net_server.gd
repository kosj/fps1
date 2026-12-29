extends RefCounted
## 서버 쪽의 통신: 접속을 받고 돌려보내기, 끊긴 사람의 자리 맡아 두기(seats.gd), 입력 받기, 스냅샷과 점수판
## 보내기. 스냅샷에는 그 사람이 보거나 들을 수 있는 적만 싣는다(sight.gd).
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
const ContentPrint := preload("res://game/net/content_print.gd")
const Seats := preload("res://game/net/seats.gd")
const Sight := preload("res://game/net/sight.gd")
const Participant := preload("res://game/net/participant.gd")
const MatchFlow := preload("res://game/net/match_flow.gd")
const SessionApi := preload("res://game/net/session_api.gd")
const ServerFacts := preload("res://game/net/server_facts.gd")
const StatusDesk := preload("res://game/net/status_desk.gd")
## 돌려보내는 이유가 먼저 닿도록 이만큼 기다렸다 끊는다(초).
const FAREWELL := 30.0
const PUMP_ORDER := 100
## 서버가 벅찰 때 줄일 수 있는 봇의 수.
const MAX_FEWER_BOTS := 8
## 달라진 상태 한 칸을 보내는 데 드는 바이트의 어림(기록용).
const CHANGE_BYTES := 8
## --stop-file이 생겼는지 보는 간격과, 다시 시작한다고 알린 뒤 끄기까지(초).
const STOP_CHECK := 0.5
const CLOSING := 1.0

## 지금 피어 있는 연기(game/combat/smoke_field.gd).
var smoke: SmokeField

var _session: SessionApi
var _flow: MatchFlow
var _door := ServerDoor.new()
var _load := ServerLoad.new()
var _seats := Seats.new()
var _sight := Sight.new()
## 이 서버의 내용 지문. 다른 내용의 클라이언트는 들이지 않는다.
var _print := ""
var _clock_usec := Time.get_ticks_usec()
## 이 파일이 생기면 모두에게 알리고 끈다(tools/serve.sh). 비어 있으면 보지 않는다.
var _stop_file := ""
var _stop_in := STOP_CHECK


func _init(session: SessionApi, flow: MatchFlow) -> void:
	_session = session
	_flow = flow


## 접속을 받기 시작한다. 포트를 열지 못하면 false.
func listen(port: int) -> bool:
	var peer := WebSocketMultiplayerPeer.new()
	peer.handshake_timeout = Protocol.HANDSHAKE_TIME
	var error := peer.create_server(port)
	if error != OK:
		printerr("could not listen on port %d (error %d)" % [port, error])
		return false
	var args := LaunchArgs.parse()
	_door.seats = clampi(int(args.get("max-people", str(ServerDoor.MAX_HUMANS))),
		1, ServerDoor.MAX_HUMANS)
	_flow.next.hosted = args.has("room")
	_stop_file = str(args.get("stop-file", ""))
	_print = str(args.get("print", "")) if args.has("print") else ContentPrint.value()
	var multiplayer := _session.multiplayer as SceneMultiplayer
	# 접속한 사람끼리 서버를 거쳐 직접 주고받지 못하게 한다.
	multiplayer.server_relay = false
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(_on_arrived)
	multiplayer.peer_disconnected.connect(_on_left)
	_load.peers = _session.peers()
	_load.bots_should_change.connect(_change_bots)
	_session.add_child(_load)
	_open_desk(multiplayer)
	# 화면이 없으니 프레임은 틱만큼만 돌린다. 받은 입력은 틱 바로 앞에서 읽고, 보낸 것은 틱 바로 뒤에 내보낸다.
	Engine.max_fps = Protocol.TICK_RATE
	_session.get_tree().multiplayer_poll = false
	for order: int in [-PUMP_ORDER, PUMP_ORDER]:
		var pump := Pump.new()
		pump.process_physics_priority = order
		_session.add_child(pump)
	print("server listening on port %d (content %s)" % [port, _print])
	return true


## 들어오기 전에 묻는 사람에게 답하는 창구를 연다.
func _open_desk(multiplayer: SceneMultiplayer) -> void:
	var desk := StatusDesk.new()
	desk.name = StatusDesk.NODE_NAME
	desk.answer = _facts
	multiplayer.peer_disconnected.connect(desk.forget)
	_session.get_tree().root.add_child.call_deferred(desk)


func _facts() -> Dictionary:
	var rules := _session.rules()
	var clock := _flow.clock()
	return ServerFacts.build(_session.peers(), _door.seats, rules.mode, _session.map_name(),
		clock.time_left, {"over": clock.is_over(), "custom": rules.custom.custom,
			"room": _flow.next.hosted})


## 서버가 벅차면 봇을 하나씩 줄이고, 한동안 넉넉하면 처음 정한 수까지 되돌린다(server_load.gd).
func _change_bots(by: int) -> void:
	var fewer := clampi(_session.fewer_bots - by, 0, MAX_FEWER_BOTS)
	if fewer == _session.fewer_bots:
		return
	_session.fewer_bots = fewer
	print("LOAD the server is %s: %d bots fewer than asked for" % [
		"busy" if by < 0 else "calm", fewer])
	_flow.fill_with_bots()


## 사람이 없으면 경기를 멈춰 둔다(봇끼리의 경기에 CPU를 쓰지 않는다). 문지기의 일만 한다.
func rests() -> bool:
	if not _humans().is_empty():
		return false
	_watch_door()
	return true


func _on_arrived(id: int) -> void:
	if not _door.arrive(id):
		_session.multiplayer.multiplayer_peer.disconnect_peer(id)


## 첫 인사. 버전과 내용이 맞고 자리가 있으면 판에 넣는다. more의 print는 내용 지문, token은 끊기기 전에
## 받은 표, badge는 명함(calling_card.gd).
func welcome(id: int, version: int, wanted_name: String, loadout: int, more: Dictionary) -> void:
	if _door.is_leaving(id):
		return
	var token := str(more.get("token", ""))
	var ghost := _seats.holder(token)
	if ghost != 0:
		# 회선이 바뀌어 다시 들어왔다: 서버는 앞의 접속이 끊긴 줄 아직 모른다.
		_take_out(ghost)
		_session.multiplayer.multiplayer_peer.disconnect_peer(ghost)
	var kept := _seats.claim(token, _now())
	var refusal := _door.hello(id, version, Protocol.VERSION,
		_humans().size() + _seats.count(_now()), str(more.get("print", "")) == _print)
	if not refusal.is_empty():
		_turn_away(id, refusal)
		return
	_flow.fill_with_bots(1)
	var peers := _session.peers()
	var entry := _session.add_participant(id, "peer")
	entry.joined = _now()
	entry.link = PeerLink.new(_session.tick_number())
	Names.rename(peers, id, wanted_name)
	var badge: Variant = more.get("badge", 0)
	entry.badge = CallingCard.clean(badge if badge is int else 0)
	Authority.choose_primary(entry, loadout, _session.rules())
	print("peer %d joined (%d players)" % [id, peers.size()])
	if Seats.give_back(entry, kept, _session.rules().match_index):
		_seat_again(id, entry, kept)
	_session.send_to(id, &"_rpc_2_link", [{"token": _seats.issue(id)}])
	send_map(id, _session.map_name())
	_send_smoke(id)
	send_scores()


## 이미 피어 있는 연기를 늦게 들어온 사람에게도 알린다.
func _send_smoke(id: int) -> void:
	var rows := smoke.clouds.map(func(cloud: Array) -> Array: return [cloud[0], cloud[1]])
	if not rows.is_empty():
		_session.send_to(id, &"_rpc_smoke", [rows])


## 같은 판으로 돌아왔다: 팀도 되돌리고(모자란 쪽은 봇이 채운다), 개인전은 그 팀의 점수를 되돌린다.
func _seat_again(id: int, entry: Participant, kept: Dictionary) -> void:
	var rules := _session.rules()
	if rules.is_solo():
		_flow.scores[entry.team] = int(kept["score"])
	elif rules.infection == null and rules.survival == null:
		entry.team = int(kept["team"])
		_session.place(entry, id)
		_flow.fill_with_bots()
	print("peer %d is back in the same match: %d kills, %d deaths" % [
		id, entry.kills, entry.deaths])


## 이유를 알려 주고 판에서 뺀다. 들은 쪽이 스스로 끊는다: 곧바로 끊으면 맵을 짓느라 멈춰 있던 페이지는 이유와
## 끊긴 것을 한꺼번에 받아, 이유는 읽지 못하고 버린다. 그래도 남아 있으면 FAREWELL 뒤에 끊는다.
## 회선이 죽은 사람은 듣지 못하므로 그냥 끊고, 자리를 맡아 둔다.
func _turn_away(id: int, reason: String) -> void:
	print("peer %d turned away: %s" % [id, reason])
	if reason == PeerLink.SILENT:
		_session.multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	_seats.forget(id)
	_session.send_to(id, &"_rpc_1_refused", [reason])
	if _take_out(id):
		_flow.fill_with_bots()
		send_scores()
	await _session.get_tree().create_timer(FAREWELL).timeout
	if is_instance_valid(_session) and _session.multiplayer.multiplayer_peer != null \
			and id in _session.multiplayer.get_peers():
		_session.multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_left(id: int) -> void:
	_door.leave(id)
	if _take_out(id):
		_flow.fill_with_bots()
		send_scores()
	_seats.forget(id)


## 판에서 빼고, 표가 있으면 자리를 맡아 둔다. 판에 없던 사람이면 false.
func _take_out(id: int) -> bool:
	var entry: Participant = _session.peers().get(id)
	if entry == null:
		return false
	var scores := _flow.scores
	var team := entry.team
	var held := _seats.hold(id, entry, _session.rules().match_index,
		int(scores[team]) if team < scores.size() else 0, _now())
	_flow.next.proposal.leave(id)
	_session.remove_participant(id)
	print("peer %d left (%d players)%s" % [
		id, _session.peers().size(), ", keeping the seat" if held else ""])
	return true


## 접속한 사람이 알려 온 것: 스스로 나간다(bye). 자리를 맡아 둘 일이 없다.
func take_news(id: int, news: Dictionary) -> void:
	if news.has("bye"):
		_seats.forget(id)


## 클라이언트가 보낸 입력. 받아 줄지는 PeerLink가 정한다.
func take_input(id: int, data: Array) -> void:
	var entry: Participant = _session.peers().get(id)
	var link := entry.link if entry != null else null
	if link == null:
		return
	var before := link.rejected
	link.receive(InputCmd.from_array(data), _session.tick_number())
	_session.stats["rejected_inputs"] += link.rejected - before


func take_loadout(id: int, code: int, now: float) -> void:
	var entry: Participant = _session.peers().get(id)
	if entry != null and ServerDoor.may_ask(entry, "loadout", now):
		Authority.choose_primary(entry, code, _session.rules())


## 레벨이 올랐거나 칭호를 바꾼 사람이 다시 알린다.
func take_badge(id: int, badge: int, now: float) -> void:
	var entry: Participant = _session.peers().get(id)
	if entry != null and ServerDoor.may_ask(entry, "badge", now):
		entry.badge = CallingCard.clean(badge)


## 다음 판 투표. 후보에 없는 번호는 next_vote.gd가 버린다.
func take_vote(id: int, choice: int) -> void:
	var entry: Participant = _session.peers().get(id)
	if entry == null or not ServerDoor.may_ask(entry, "vote", _now()):
		return
	var next := _flow.next
	next.vote.cast(entry, choice, next.proposal.rules != null)


## 규칙 제안. 코드를 믿지 않고 읽어 보고 낮추는 일은 rules_proposal.gd가 한다. 방의 주인이 정했으면
## 지금 판을 끝내고 바로 그 규칙으로 넘어간다.
func take_proposal(id: int, code: String) -> void:
	var entry: Participant = _session.peers().get(id)
	if entry == null or not ServerDoor.may_ask(entry, "propose", _now()):
		return
	var next := _flow.next
	next.propose(_session.peers(), id, code, _now())
	if next.hosted and next.proposal.rules != null:
		_flow.cut_short()
	print("peer %d proposed rules: %s" % [
		id, "accepted" if entry.told.is_empty() else entry.told])


## 서버를 켠 뒤의 시각(초).
func _now() -> float:
	return float(_session.tick_number()) / Protocol.TICK_RATE


## 입력이 도착한 만큼만 시뮬레이션한다. 그래야 서버 상태가 항상 "last_seq까지 적용한 결과"가 되어
## 클라이언트가 자기 예측과 정확히 비교할 수 있다. 처리할 수는 PeerLink가 정한다. 입력이 끊긴 동안에는
## 마지막 이동을 잇고(무기와 장비는 그대로), 이은 만큼을 스냅샷에 적어 보낸다.
func simulate(entry: Participant, delta: float, frozen: bool, combat) -> void:
	var link := entry.link
	var now := _session.tick_number()
	for cmd: InputCmd in link.take():
		combat.view_tick = link.view_tick(cmd, now)
		link.ready = frozen and cmd.has(InputCmd.READY)
		if frozen:
			cmd.move = Vector2.ZERO
			cmd.buttons = 0
		entry.player.simulate(cmd, delta)
	var stand_in := link.coast()
	if stand_in != null:
		if frozen:
			stand_in.move = Vector2.ZERO
		entry.player.simulate(stand_in, delta, true)


## 틱 끝: 내보낼 사람을 내보내고, 차례가 되면 스냅샷을 보낸다.
func tick(_delta: float) -> void:
	_watch_door()
	var now := _session.tick_number()
	_sight.tick(_session.peers(), now, _session.get_viewport().world_3d.direct_space_state)
	if now % Protocol.SNAPSHOT_INTERVAL != 0:
		return
	if now % Protocol.SCORE_INTERVAL == 0:
		send_scores()
	var peers := _session.peers()
	var sees_all: Callable = _session.streaks().sees_all
	_sight.look(peers, now)
	var rows := SnapshotCodec.encode_rows(Authority.snapshot_rows(peers))
	for id: int in peers:
		var entry: Participant = peers[id]
		var link := entry.link
		if link == null or not link.wants_snapshot(now):
			continue
		var status := _session.status_of(entry)
		var whole := now % Protocol.FULL_STATUS_INTERVAL == 0
		var changes := MatchStatus.diff([] if whole else link.sent, status)
		link.sent = status.duplicate(true)
		var shown := _sight.shown_to(id, peers, sees_all)
		var data := SnapshotCodec.pack_rows(now, link.last_seq, link.coasted,
			entry.player.capture_state(), SnapshotCodec.pick_rows(rows, shown), shown.size())
		_load.sent_bytes += data.size() + changes.size() * CHANGE_BYTES
		_session.send_to(id, &"_rpc_snapshot", [data, changes])


## 내보낼 사람을 내보낸다. 서버가 바빠 틱이 밀려도 시간은 실제로 지난 만큼 센다.
func _watch_door() -> void:
	var passed := Time.get_ticks_usec() - _clock_usec
	_clock_usec += passed
	for row: Array in _door.tick(_session.peers(), passed / 1000000.0):
		_turn_away(row[0], row[1])
	_stop_in -= passed / 1000000.0
	if _stop_in <= 0.0 and not _stop_file.is_empty():
		_stop_in = STOP_CHECK
		if FileAccess.file_exists(_stop_file):
			_close_down()


## 새 버전을 올리느라 꺼진다. 모두에게 알려, 끊긴 것으로 여기지 않고 새 서버를 기다리게 한다.
func _close_down() -> void:
	_stop_file = ""
	print("stopping: telling %d players that the server restarts" % _humans().size())
	to_all(&"_rpc_2_link", [{"restart": true}])
	await _session.get_tree().create_timer(CLOSING).timeout
	_session.get_tree().quit()


## 점수판은 킬과 함께, 들어오고 나갈 때, 새 판에, 그리고 1초마다(목표 점수) 보낸다.
func send_scores() -> void:
	to_all(&"_rpc_scores", [Authority.score_rows(_session.peers())])


## 맵을 알린다. 커스텀 게임이면 규칙 코드를 붙여, 클라이언트도 같은 규칙으로 예측하고 그리게 한다.
func send_map(id: int, map_name: String) -> void:
	_session.send_to(id, &"_rpc_map",
		[CustomCode.map_with_rules(map_name, _session.rules().custom)])


## 새 판이 시작됐다.
func announce_match(map_name: String) -> void:
	_sight.reset()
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
	var peers := _session.peers()
	return peers.keys().filter(func(id: int) -> bool: return peers[id].kind == "peer")


## 물리 틱의 앞뒤에서 접속을 돌본다(받은 것을 RPC로 부르고, 쌓인 것을 내보낸다).
class Pump extends Node:
	func _physics_process(_delta: float) -> void:
		multiplayer.poll()
