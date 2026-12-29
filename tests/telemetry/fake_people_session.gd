extends "res://game/net/game_session.gd"
## 접속 없이 사람을 흉내 내는 서버의 판(tests/telemetry/server_cost.gd). 입력은 그물(rpc)을 거치지 않고 바로 넣고,
## 보낼 것은 바이트로만 만들어 크기를 센다.

var people := 0
var bytes := 0
## 부분 이름 -> 쓴 시간(마이크로초).
var parts := {}

var _drivers := {}


func join(index: int) -> void:
	var id := 5000 + index
	flow.fill_with_bots(1)
	var entry := add_participant(id, "peer")
	entry["link"] = NetServer.PeerLink.new(_tick)
	var bot := ScriptBot.new(["hunter", "runner", "hunter", "thrower"][index % 4])
	bot.sees = _director.clear
	bot.way = func(from: Vector3) -> Array: return _director.stroll(from, _map)
	_drivers[id] = [bot, 0]
	people += 1


func send_to(_id: int, method: StringName, arguments: Array) -> void:
	var from := Time.get_ticks_usec()
	bytes += var_to_bytes(arguments).size() + 8
	_note("send", from)
	if method == &"_rpc_1_refused":
		push_error("a fake player was turned away: %s" % [arguments])


func status_of(entry: Dictionary) -> Array:
	var from := Time.get_ticks_usec()
	var status := super(entry)
	_note("status", from)
	return status


func _physics_process(delta: float) -> void:
	var from := Time.get_ticks_usec()
	for id: int in _drivers:
		var driver: Array = _drivers[id]
		var player = _peers[id]["player"]
		driver[1] += 1
		var targets: Array = []
		for other: int in _peers:
			if int(_peers[other]["team"]) != int(_peers[id]["team"]) and _peers[other]["player"].alive:
				targets.append(_peers[other]["player"].global_position)
		var cmd: InputCmd = driver[0].make_cmd(delta, player.eye_position(), targets)
		cmd.seq = driver[1]
		cmd.seen = maxi(_tick - 4, 0)
		cmd.view_tick = maxf(_tick - 10.0, 0.0)
		_server.take_input(id, cmd.to_array())
		# 실제 시간보다 빨리 돌리므로 "시계를 빨리 돌리는 사람"으로 보이지 않게 한다.
		_peers[id]["link"].set("_lead", 0.0)
	_note("people", from)
	from = Time.get_ticks_usec()
	super(delta)
	_note("tick", from)


func _note(part: String, from: int) -> void:
	parts[part] = int(parts.get(part, 0)) + Time.get_ticks_usec() - from
