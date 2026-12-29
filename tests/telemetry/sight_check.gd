extends Node
## 서버가 벽 뒤의 적을 얼마나 가리는지, 가린 적이 눈앞에 늦게 나타나지 않는지 잰다(game/net/sight.gd).
## 봇 경기를 돌리며 참가자마다 화면에서 볼 적을 광선으로 셈하고(머리, 가슴, 두 어깨, 발), 그때 서버가 그
## 적을 보내고 있었는지 견준다. 왕복 지연 RTT의 사람은 서버 시각 t의 자리에서 t - RTT에 보낸 스냅샷까지 받았고,
## 적은 거기서 INTERP_TICKS 더 과거의 자리에 그린다.
##
##   godot --headless --fixed-fps 60 res://tests/telemetry/sight_check.tscn -- --spectate \
##     --bots=12 --map=depot --mode=tdm --seed=1 --no-countdown --time=120
##
## SIGHT 줄: hidden은 살아 있는 적의 줄 가운데 보내지 않은 비율, seen은 실제로 보이는 비율. appearances는 안 보이던
## 적이 나타난 횟수, late는 그때 아직 받지 못한 것의 비율이고, 그 가운데 가장 가까운 것의 거리도 적는다: 먼 틈으로
## 스친 몇 픽셀은 눈에 띄지 않는다. --max-late(%), --min-hidden(%), --late-beyond(m, 이보다 가까이서 늦으면
## 안 된다)를 주면 판정한다. --verbose는 늦은 것을 하나씩 적는다.

const Session := preload("res://game/net/game_session.gd")
const Sight := preload("res://game/net/sight.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Participant := preload("res://game/net/participant.gd")
const RTTS := [6, 12]
const KEEP := 40
## 이만큼(틱) 보이지 않다가 보이면 새로 나타난 것이다.
const AWAY := 30
const WARM_UP := 300
## 화면을 이만큼의 틱마다 견준다(30 fps).
const LOOK_EVERY := 2

var _session: Session
var _sight := Sight.new()
var _args := {}
var _tick := 0
## 틱마다의 [사람 -> [눈, 발, 낮은지, 살아 있는지]]와 [본 사람 -> 받은 적의 목록].
var _past: Array = []
var _sent: Array = []
## RTT마다: [본 사람, 적] -> 마지막으로 보인 틱, 늦는 중인 틱 수.
var _views := {}
var _late := {}
var _nearest := INF
var _last_sent := {}
var _rows := [0, 0, 0]
var _query := PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.ZERO, 1)
var _spent := 0


func _ready() -> void:
	process_physics_priority = 1000
	_args = LaunchArgs.parse()
	_session = Session.new()
	add_child(_session)
	_sight.watch_bots = true
	for rtt: int in RTTS:
		_views[rtt] = {}
		_late[rtt] = []


func _physics_process(_delta: float) -> void:
	_tick += 1
	var peers: Dictionary[int, Participant] = _session.peers()
	var space := get_viewport().world_3d.direct_space_state
	var now := _session.tick_number()
	var from := Time.get_ticks_usec()
	_sight.tick(peers, now, space)
	# 서버처럼 스냅샷을 만드는 틱에만 정한다. 그 사이의 틱에는 앞의 스냅샷이 마지막으로 받은 것이다.
	if now % Protocol.SNAPSHOT_INTERVAL == 0:
		_last_sent = {}
		_sight.look(peers, now)
		for id: int in peers:
			_last_sent[id] = _sight.shown_to(id, peers, _session.streaks().sees_all)
	_spent += Time.get_ticks_usec() - from
	if now % Protocol.SNAPSHOT_INTERVAL == 0:
		for id: int in peers:
			peers[id].fired = false
	var sent := _last_sent
	for id: int in peers:
		if not sent.has(id):
			return
	_remember(peers, sent)
	if _tick < WARM_UP:
		_sight.rays = 0
		_spent = 0
		return
	if _tick % LOOK_EVERY == 0:
		_count(peers, sent, space)
		for rtt: int in RTTS:
			_compare(rtt, space)
	if _tick >= WARM_UP + int(float(_args.get("time", "60")) * 60.0):
		_report()


func _remember(peers: Dictionary[int, Participant], sent: Dictionary) -> void:
	var state := {}
	var seen := {}
	var ids := peers.keys()
	for id: int in peers:
		var player = peers[id].player
		state[id] = [player.eye_position(), player.global_position, player.is_low(), player.alive,
			peers[id].team]
		seen[id] = Array(sent[id]).map(func(index: int) -> int: return ids[index])
	_past.append(state)
	_sent.append(seen)
	if _past.size() > KEEP:
		_past.pop_front()
		_sent.pop_front()


func _count(
	peers: Dictionary[int, Participant], sent: Dictionary, space: PhysicsDirectSpaceState3D
) -> void:
	var state: Dictionary = _past.back()
	var ids := peers.keys()
	for id: int in peers:
		for index in ids.size():
			var other: int = ids[index]
			if state[other][4] == state[id][4] or not (state[id][3] and state[other][3]):
				continue
			_rows[0] += 1
			_rows[1] += int(not (index in sent[id]))
			_rows[2] += int(_visible(space, state[id][0], state[other]))


## rtt만큼 늦은 사람의 지금 화면: 자기는 지금 자리, 적은 그만큼과 보간만큼 과거의 자리.
func _compare(rtt: int, space: PhysicsDirectSpaceState3D) -> void:
	var here: Dictionary = _past.back()
	var there: Dictionary = _past[_past.size() - 1 - rtt - Protocol.INTERP_TICKS]
	var got: Dictionary = _sent[_sent.size() - 1 - rtt]
	var views: Dictionary = _views[rtt]
	for id: int in here:
		for other: int in there:
			if not here[id][3] or not there[other][3] or here[id][4] == there[other][4]:
				continue
			if not here.has(other) or not got.has(id):
				continue
			var key := Vector2i(id, other)
			var view: Array = views.get_or_add(key, [-1000, -1])
			if not _visible(space, here[id][0], there[other]):
				_close(rtt, view)
				continue
			if _tick - int(view[0]) > AWAY:
				view[1] = 0
			view[0] = _tick
			if int(view[1]) >= 0:
				if other in got[id]:
					_close(rtt, view)
				else:
					if int(view[1]) == 0:
						_miss(rtt, here[id], there[other], id, other)
					view[1] = int(view[1]) + LOOK_EVERY


## 늦은 것 하나하나.
func _miss(rtt: int, me: Array, them: Array, id: int, other: int) -> void:
	_nearest = minf(_nearest, (me[1] as Vector3).distance_to(them[1]))
	if _args.has("verbose"):
		var was: Dictionary = _past[_past.size() - 1 - rtt]
		print("LATE rtt %d: %d at %.1v (was %.1v) sees %d at %.1v (was %.1v), %.0f m" % [rtt, id, me[1],
			was[id][1] if was.has(id) else Vector3.ZERO, other, them[1],
			was[other][1] if was.has(other) else Vector3.ZERO, (me[1] as Vector3).distance_to(them[1])])


## 나타난 적을 받을 때까지(또는 다시 숨을 때까지) 늦은 틱 수를 적는다.
func _close(rtt: int, view: Array) -> void:
	if int(view[1]) >= 0:
		(_late[rtt] as Array).append(int(view[1]))
	view[1] = -1


func _visible(space: PhysicsDirectSpaceState3D, eye: Vector3, target: Array) -> bool:
	var feet: Vector3 = target[1]
	var height := 1.1 if target[2] else 1.8
	var way := feet - eye
	var side := Vector3(-way.z, 0.0, way.x).normalized() * 0.28
	for point: Vector3 in [feet + Vector3.UP * (height - 0.12), feet + Vector3.UP * height * 0.6,
			feet + Vector3.UP * height * 0.7 + side, feet + Vector3.UP * height * 0.7 - side,
			feet + Vector3.UP * 0.25]:
		_query.from = eye
		_query.to = point
		if space.intersect_ray(_query).is_empty():
			return true
	return false


func _report() -> void:
	var ticks := float(_tick - WARM_UP)
	var hidden: float = 100.0 * _rows[1] / maxf(_rows[0], 1.0)
	print("SIGHT hidden %.1f %% of %d enemy rows, seen %.1f %% | %.1f rays, %.0f us per tick" % [
		hidden, _rows[0], 100.0 * _rows[2] / maxf(_rows[0], 1.0), _sight.rays / ticks, _spent / ticks])
	var worst := 0.0
	for rtt: int in RTTS:
		var times: Array = _late[rtt]
		times.sort()
		var late := times.filter(func(wait: int) -> bool: return wait > 0)
		var share := 100.0 * late.size() / maxf(times.size(), 1.0)
		var most: int = late.back() if not late.is_empty() else 0
		var middle: int = late[late.size() / 2] if not late.is_empty() else 0
		worst = maxf(worst, share)
		print("SIGHT rtt %d ms: %d appearances, %.1f %% late, those by %d ms (median), at most %d ms" % [
			roundi(rtt * 1000.0 / 60.0), times.size(), share, roundi(middle * 1000.0 / 60.0),
			roundi(most * 1000.0 / 60.0)])
	print("SIGHT the nearest late one was %.0f m away" % _nearest)
	var failed: bool = hidden < float(_args.get("min-hidden", "0")) \
		or worst > float(_args.get("max-late", "100")) \
		or _nearest < float(_args.get("late-beyond", "0"))
	if failed:
		print("FAIL: the server hides too little or shows enemies too late")
	get_tree().quit(1 if failed else 0)
