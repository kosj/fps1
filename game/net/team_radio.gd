extends Node
## 팀 신호(핑과 정해진 말, game/match/team_calls.gd)를 주고받는 노드. 세션 아래에 서버와 클라이언트가 같은
## 이름으로 하나씩 둔다. 혼자 하는 경기에서는 서버의 일과 화면의 일을 한 노드가 한다.
## - 보내는 쪽은 번호 하나만 보낸다(ask). 무엇을 가리키는지는 서버가 그 사람의 눈과 시선으로 정하고, 같은 팀의
##   사람에게만 돌려준다(tell). 그래서 벽 너머를 물을 수도, 글자를 실어 보낼 수도 없다.
## - 잇달아 보내면 버린다(Throttle). 누가 내 말을 듣지 않겠다고 했으면(mute) 서버가 그 사람에게는 보내지 않는다.
## - 신호를 들은 봇은 bot_calls.gd가 움직이고, 대답 한 줄(ON MY WAY)을 부른 사람에게 돌려준다.
## game_session.gd의 RPC와 노드가 달라 옛 서버에서는 아무 일도 일어나지 않을 뿐이다(내용 지문이 달라 어차피
## 들어가지 못한다).

const Participant := preload("res://game/net/participant.gd")
const Playlist := preload("res://game/match/playlist.gd")
const SessionApi := preload("res://game/net/session_api.gd")
const TeamCalls := preload("res://game/match/team_calls.gd")
const NODE_NAME := "TeamRadio"
const WORLD_MASK := 1
## 하늘을 가리켰을 때 앞의 이만큼(m) 떨어진 땅을 본다.
const AHEAD := 35.0
const DROP := 30.0
## 봇이 대답하기까지(초).
const ANSWER_TIME := 0.7

var _session: SessionApi
## 보낸 사람 -> 보낸 양(Throttle). 듣는 사람 -> {듣지 않을 사람: true}.
var _throttles := {}
var _muted := {}
## 쓰러진 사람 -> 그때 쓰러뜨린 적이 서 있던 자리. 살아 있는 사람은 없다.
var _killer_spots := {}
var _query := PhysicsRayQueryParameters3D.new()
## 조작과 화면을 이어 둔 내 몸.
var _wired


func _init() -> void:
	name = NODE_NAME
	_query.collision_mask = WORLD_MASK


func _ready() -> void:
	_session = get_parent() as SessionApi


## 화면 쪽: 핑이나 말을 골랐다.
func say(what: int) -> void:
	if _session.mode == SessionApi.Mode.CLIENT:
		ask.rpc_id(1, what)
	elif _session.mode == SessionApi.Mode.LOCAL_MATCH:
		_take(multiplayer.get_unique_id(), what)


## 화면 쪽: 이 사람의 신호를 듣지 않거나 다시 듣는다.
func hush(id: int, on: bool) -> void:
	if _session.mode == SessionApi.Mode.CLIENT:
		mute.rpc_id(1, id, on)


@rpc("any_peer", "call_remote", "reliable")
func ask(what: int) -> void:
	if _session.mode == SessionApi.Mode.SERVER:
		_take(multiplayer.get_remote_sender_id(), what)


@rpc("any_peer", "call_remote", "reliable")
func mute(id: int, on: bool) -> void:
	var listener := multiplayer.get_remote_sender_id()
	if _session.mode != SessionApi.Mode.SERVER or not _session.peers().has(listener):
		return
	if on and _session.peers().has(id):
		_muted.get_or_add(listener, {})[id] = true
	elif _muted.has(listener):
		_muted[listener].erase(id)


## call은 [부른 사람의 번호, 뜻(Kind), 이름, 거점의 글자, 자리].
@rpc("authority", "call_remote", "reliable")
func tell(call: Array) -> void:
	_session.stats["calls"] += 1
	var player = _session.local_player()
	if player != null:
		player.hud.calls.add(call, int(call[0]) == multiplayer.get_unique_id())


func _physics_process(_delta: float) -> void:
	_wire(_session.local_player())
	for id: int in _session.peers():
		var entry: Participant = _session.peers()[id]
		if entry.kind == "bot":
			continue
		if entry.player.alive:
			_killer_spots.erase(id)
		elif not _killer_spots.has(id):
			var killer: Participant = _session.peers().get(
				int(entry.death[0]) if not entry.death.is_empty() else 0)
			_killer_spots[id] = Vector3.INF if killer == null or killer.team == entry.team \
				else killer.player.global_position


## 내 몸이 생기면 단추(call_input.gd)를 잇고, 우리 편이 있는 방식에서 조작할 수 있는 동안만 켠다.
func _wire(player) -> void:
	if player == null:
		return
	if not is_same(player, _wired):
		_wired = player
		player.input.calls.chosen.connect(say)
		player.hud.calls.wheel.input = player.input.calls
	var mode := str(player.hud.match_info.get("mode", ""))
	var on: bool = not mode.is_empty() and mode not in Playlist.SOLO \
		and not bool(player.hud.match_info["over"]) and player.input_active()
	if player.input.calls.enabled != on:
		player.input.calls.enabled = on


# ---------------------------------------------------------------- 서버


func _take(id: int, what: int) -> void:
	var entry: Participant = _session.peers().get(id)
	if entry == null or not TeamCalls.is_known(what) or not TeamCalls.allowed(_session.rules()):
		return
	if not _throttles.has(id):
		_forget_the_gone()
		_throttles[id] = TeamCalls.Throttle.new()
	var now := float(_session.tick_number()) / Engine.physics_ticks_per_second
	match _throttles[id].ask(now):
		TeamCalls.Throttle.Said.NO:
			return
		TeamCalls.Throttle.Said.HUSHED:
			_deliver(id, [id, TeamCalls.Kind.HUSH, "", "", Vector3.ZERO])
			return
	var call := _compose(id, entry, what)
	if call.is_empty():
		return
	for listener: int in _session.peers():
		var other: Participant = _session.peers()[listener]
		if other.team == entry.team and other.kind != "bot" \
				and not _muted.get(listener, {}).has(id):
			_deliver(listener, call)
	if not entry.player.alive:
		return
	var bot := _session.director().hear_call(_session.peers(), _session.rules(), entry.team, call)
	if bot != 0:
		var reply := [bot, TeamCalls.Kind.COMING, _session.peers()[bot].name, "", Vector3.ZERO]
		get_tree().create_timer(ANSWER_TIME, false).timeout.connect(_deliver.bind(id, reply))


## 이 사람이 지금 보고 있는 것으로 신호를 만든다. 가리킨 것이 없으면 빈 목록.
func _compose(id: int, entry: Participant, what: int) -> Array:
	var player = entry.player
	var said: Array = []
	if what != TeamCalls.PING:
		var kind: int = TeamCalls.PHRASES[what - 1]
		if player.alive or kind == TeamCalls.Kind.NICE:
			said = [player.global_position, kind, ""]
	elif not player.alive:
		var spot: Vector3 = _killer_spots.get(id, Vector3.INF)
		if spot != Vector3.INF:
			said = [spot, TeamCalls.Kind.ENEMY, ""]
	else:
		said = _read_view(entry)
	return [id, said[1], entry.name, said[2], said[0]] if not said.is_empty() else []


## 핑의 뜻: 보이는 적, 거점과 군번줄, 그 밖의 땅. [자리, 뜻, 글자].
func _read_view(entry: Participant) -> Array:
	var rules := _session.rules()
	var eye: Vector3 = entry.player.eye_position()
	var way := -Basis.from_euler(
		Vector3(entry.player.view_pitch, entry.player.rotation.y, 0.0)).z
	var director := _session.director()
	var enemy := TeamCalls.enemy_in_view(_session.peers(), entry.team, eye, way,
		func(from: Vector3, to: Vector3) -> bool:
			return director.clear(from, to) \
				and (director.smoke == null or not director.smoke.blocks(from, to)))
	if enemy != 0:
		return [_session.peers()[enemy].player.global_position, TeamCalls.Kind.ENEMY, ""]
	var goal := TeamCalls.goal_in_view(rules, entry.team, eye, way)
	if not goal.is_empty():
		return goal
	var ground := _ground(eye, way)
	return TeamCalls.meaning_of(rules, entry.team, ground) if ground != Vector3.INF else []


## 시선이 닿은 곳의 바닥. 없으면 INF.
func _ground(eye: Vector3, way: Vector3) -> Vector3:
	var hit := _ray(eye, eye + way * TeamCalls.FAR)
	var above := eye + way * AHEAD
	if not hit.is_empty():
		if (hit["normal"] as Vector3).y > 0.6:
			return hit["position"]
		above = hit["position"] + hit["normal"] * 0.4
	hit = _ray(above, above + Vector3.DOWN * DROP)
	return hit["position"] if not hit.is_empty() else Vector3.INF


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return get_viewport().world_3d.direct_space_state.intersect_ray(_query)


func _deliver(id: int, call: Array) -> void:
	var listener: Participant = _session.peers().get(id)
	if listener == null:
		return
	if listener.kind == "peer":
		tell.rpc_id(id, call)
	else:
		tell(call)


## 나간 사람의 기록을 지운다.
func _forget_the_gone() -> void:
	for table: Dictionary in [_throttles, _muted, _killer_spots]:
		for id: int in table.keys():
			if not _session.peers().has(id):
				table.erase(id)
