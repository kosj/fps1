extends RefCounted
## 서버에 접속한 쪽의 한 판: 내 입력을 먼저 적용해 보이고(예측), 서버 결과와 다르면 되돌려 다시
## 계산하고(보정), 다른 참가자는 조금 과거 시점으로 보간해 그린다. 경기 중에 끊기면(connector.gd) 멈춰 있다가,
## 다시 붙으면 번호부터 새로 시작한다. 그때 서버가 준 표(token)를 내밀어 자리와 점수를 돌려받는다.
## RPC는 game_session.gd가 받아 여기로 넘긴다(RPC는 양쪽에 같은 노드가 있어야 한다).

const Protocol := preload("res://game/net/net_protocol.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Prediction := preload("res://game/net/prediction.gd")
const SnapshotCodec := preload("res://game/net/snapshot_codec.gd")
const TestLine := preload("res://game/net/test_line.gd")
const PerfLog := preload("res://game/core/perf_log.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const AT := MatchStatus.Field
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const ContentPrint := preload("res://game/net/content_print.gd")
const SessionApi := preload("res://game/net/session_api.gd")
const PENDING_LIMIT := 240
## 새 스냅샷이 이만큼(틱) 오지 않으면 화면이 낡은 것으로 센다(200ms, 자동 테스트).
const STALE_AFTER := 12
## 렌더 시점이 이만큼(틱)보다 더 어긋나면 천천히 맞추지 않고 바로 옮긴다.
const RENDER_SNAP := 6.0
## 경기 중에 끊겨 다시 접속하는 동안인지.
var away := false
## 서버가 준 표(seats.gd). 끊겼다가 돌아올 때 내민다.
var token := ""
## id -> RemoteAvatar.
var avatars := {}
## 서버가 알려 준 내 상태(MatchStatus)와 점수판 줄.
var status: Array = []
var score_rows: Array = []
## 나쁜 회선 흉내(자동 테스트).
var line := TestLine.new()
## 한 틱에 입력을 두 번 만드는 속임수(자동 테스트가 서버의 방어를 확인한다).
var speedhack := false

var _count_bytes := false
var _print := ""
var _session: SessionApi
var _stats: Dictionary
var _seq := 0
## 아직 서버 확인을 받지 못한 입력: [번호, 입력, 적용한 뒤의 예측 상태, 장비(Prediction.kit_of)].
var _pending: Array = []
var _latest_tick := -1
var _render_tick := 0.0
var _tick := 0
## 마지막 스냅샷을 받은 틱.
var _fresh_at := 0
var _outgoing: Array = []
var _incoming: Array = []
var _ready_to_show := false
var _low := Vector3.INF
var _high := -Vector3.INF


func _init(session: SessionApi, stats: Dictionary, count_bytes := false) -> void:
	_count_bytes = count_bytes
	_session = session
	_stats = stats
	if DisplayServer.get_name() == "headless":
		# 화면 없는 클라이언트(접속 시험)가 코어 하나를 다 쓰며 헛돌지 않게, 실제 화면처럼 돈다.
		Engine.max_fps = Protocol.TICK_RATE


## 접속이 끊겼다. 서버와 주고받던 번호를 모두 잊고, 다시 붙을 때까지 쉰다.
func leave(view) -> void:
	away = true
	_seq = 0
	_latest_tick = -1
	_render_tick = 0.0
	status.clear()
	for queue: Array in [_pending, _outgoing, _incoming]:
		queue.clear()
	view.pool.put_all(avatars)


## 접속하기 전에 내용 지문을 마련한다. 데스크톱은 셈하는 데 1초쯤 걸려, 접속한 뒤에 하면 서버가 기다리다 끊을 수 있다.
func prepare(args: Dictionary) -> void:
	_print = str(args.get("print", "")) if args.has("print") else ContentPrint.value()


## 첫 인사에 붙일 것: 내용의 지문과, 있으면 자리 표.
func greeting() -> Dictionary:
	away = false
	_fresh_at = _tick
	return {"print": _print, "token": token}


## 서버가 보낸 스냅샷. data는 SnapshotCodec, changes는 MatchStatus의 달라진 칸.
func on_snapshot(data: PackedByteArray, changes: Array) -> void:
	if _count_bytes:
		PerfLog.received_bytes += data.size() + var_to_bytes(changes).size()
	_incoming.append([line.due(TestLine.Way.IN, _tick), data, changes])


## 한 틱: 도착한 스냅샷을 반영하고, 입력을 만들어 적용하고 보낸다. 화면을 다시 그려야 하면 true.
func tick(local, view, delta: float) -> bool:
	_tick += 1
	if away:
		return false
	var fresh := false
	while not _incoming.is_empty() and int(_incoming[0][0]) <= _tick:
		var packet: Array = _incoming.pop_front()
		fresh = _apply(packet[1], packet[2], local, view, delta) or fresh
	if local == null:
		return false
	_stats["ticks"] += 1
	if _latest_tick >= 0 and _tick - _fresh_at > STALE_AFTER:
		_stats["stale_ticks"] += 1
	_advance_render_tick()
	for step in 2 if speedhack else 1:
		_send_input(local, view, delta)
	while not _outgoing.is_empty() and int(_outgoing[0][0]) <= _tick:
		_session.send_to(1, &"_rpc_input", [_outgoing.pop_front()[1]])
	return fresh


## 매 화면마다 다른 참가자를 render_tick 시점의 자리에 그린다.
func draw(fraction: float) -> void:
	for id: int in avatars:
		var avatar: RemoteAvatar = avatars[id]
		avatar.sample(_render_tick + fraction)
		if avatar.alive:
			_low = _low.min(avatar.position)
			_high = _high.max(avatar.position)


## 마지막 스냅샷을 받은 뒤로 지난 시간(초). 아직 하나도 받지 못했으면 0.
func late_for() -> float:
	return (_tick - _fresh_at) / float(Protocol.TICK_RATE) if _latest_tick >= 0 else 0.0


## 화면에서 본 다른 참가자가 바닥에서 움직인 폭(자동 테스트). 본 적이 없으면 음수.
func remote_span() -> float:
	return maxf(_high.x - _low.x, _high.z - _low.z)


## 살아 있는 적의 위치(테스트용 봇이 겨눈다).
func target_positions(own_team: int) -> Array:
	var found: Array = []
	for id: int in avatars:
		var avatar: RemoteAvatar = avatars[id]
		if avatar.alive and int(avatar.get_meta("team", -1)) != own_team:
			found.append(avatar.position)
	return found


func _send_input(local, view, delta: float) -> void:
	var cmd := _session.next_cmd(delta)
	if view.is_frozen() or _session.is_loading():
		# 서버가 움직임을 막는 동안(카운트다운, 결과 화면)은 예측도 멈춘다.
		cmd.move = Vector2.ZERO
		cmd.buttons = InputCmd.READY if local.hud.wants_next else 0
	_seq += 1
	cmd.seq = _seq
	cmd.view_tick = _render_tick
	cmd.seen = maxi(_latest_tick, 0)
	local.simulate(cmd, delta)
	_pending.append([_seq, cmd, local.capture_state(), Prediction.kit_of(local)])
	if _pending.size() > PENDING_LIMIT:
		_pending.pop_front()
	_outgoing.append([line.due(TestLine.Way.OUT, _tick), cmd.to_array()])


## 다른 플레이어를 그릴 시점을 "최신 스냅샷보다 INTERP_TICKS 과거"로 부드럽게 맞춘다.
func _advance_render_tick() -> void:
	if _latest_tick < 0:
		return
	var target := float(_latest_tick - Protocol.INTERP_TICKS)
	_render_tick += 1.0
	var drift := target - _render_tick
	_render_tick = target if absf(drift) > RENDER_SNAP else _render_tick + drift * 0.1


func _apply(
	data: PackedByteArray, changes: Array, local, view, delta: float
) -> bool:
	var parts := SnapshotCodec.unpack(data)
	if parts.is_empty():
		return false
	_ready_to_show = MatchStatus.merge(status, changes)
	if not _ready_to_show:
		return false
	_stats["snapshots"] += 1
	_latest_tick = maxi(_latest_tick, int(parts[0]))
	_fresh_at = _tick
	view.own_team = int(status[AT.TEAM])
	view.update_avatars(_session, avatars, int(parts[0]), parts[4])
	if local == null:
		return false
	var life: int = local.weapon.spread_seed
	var kit := [life, local.loadout_code, local.alive]
	local.apply_net_status(
		float(status[AT.HEALTH]), bool(status[AT.ALIVE]), int(status[AT.LOADOUT]),
		int(status[AT.LIFE])
	)
	if kit != [local.weapon.spread_seed, local.loadout_code, local.alive]:
		# 새로 태어났거나 총을 바꿔 탄창이 다시 찼다: 그 전에 예측한 탄 수는 비교할 뜻이 없다.
		for item: Array in _pending:
			item[3] = Prediction.kit_of(local)
	Prediction.reconcile_kit(local, _pending, int(parts[1]), [status[AT.SLOT], status[AT.AMMO],
		status[AT.GRENADES], status[AT.FLASHES]])
	Prediction.reconcile(local, _pending, int(parts[1]), parts[3], delta, _stats, int(parts[2]),
		life != local.weapon.spread_seed)
	return true
