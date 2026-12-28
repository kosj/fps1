extends RefCounted
## 서버가 한 사람에게 어느 적을 알려 줄지 정한다. 스냅샷에 모든 적의 자리를 실으면 고친 클라이언트가 벽을 뚫고
## 본다. 그래서 그 사람이 곧 볼 수 있거나, 소리가 들리거나, 미니맵에 뜨는 적만 싣는다(net_server.gd).
## - 보임: 두 사람 사이에 벽이 없다. 화면에서 갑자기 나타나지 않게 앞질러 본다: 지금 눈의 자리만이 아니라
##   LEAD초 뒤에 가 있을 자리와 거기까지의 가운데, 모퉁이에서 옆으로 한 걸음(SIDE) 나선 자리에서도 본다. 좁은 틈으로
##   어깨만 보일 때도 있어 차례마다 다른 쪽 어깨를 본다. 한 번 보이면 HOLD 동안 보낸다.
##   광선은 마주 보는 두 사람에게 똑같이 쓰이므로 짝마다 한 번만 재고, ROUND틱에 나눠 잰다.
## - 들림: 클라이언트가 소리를 내는 거리(game/audio/sound_table.gd) 안에서 소리가 나는 일을 하고 있다. 뛰고, 미끄러지고,
##   떨어지고, 장전하고, 소음기로 쏜다. 소음기 없는 총소리는 맵 어디서나 들리고 미니맵에도 뜬다.
## - UAV가 떠 있으면 모두.
## 아군은 늘 보낸다. 죽은 사람에게는 쓰러진 자리에서 보이는 적에 더해, 자기를 죽인 사람(데스캠)과 우리 편이 보는
## 적을 보낸다. 목숨을 다 써 구경만 하는데 볼 우리 편도 없으면 모두 보낸다.
## 숨은 적이 쓰러진 것은 알리지 않지만, 보이던 적이 쓰러지면 HOLD 안이라 알게 된다.
## 봇에게는 보낼 것이 없으므로 사람이 낀 짝만 잰다. 사람이 죽어 있으면 그 편의 봇이 보는 것도 잰다.
## 얼마나 가리고 얼마나 늦는지는 tests/telemetry/sight_check.tscn이, 값은 server_cost.tscn이 잰다.

const Table := preload("res://game/audio/sound_table.gd")
const WORLD_MASK := 1
## 짝마다 이만큼의 틱에 한 번 잰다(0.1초). 보이는 짝은 HOLD가 끝나 갈 때만 다시 잰다.
const ROUND := 6
const HOLD := 30
## 총을 쏜 뒤 이만큼(틱) 모두에게 알린다(예광탄, 총소리, 미니맵의 점). 다른 소리는 HEARD만큼.
const LOUD := 45
const HEARD := 18
## 앞질러 볼 시간(초)과 거리의 끝(m). 왕복 200ms인 사람까지 덮는다(왕복 + 한 차례 0.1초).
const LEAD := 0.35
const LEAD_MAX := 3.0
## 모퉁이에서 옆으로 나선 자리(m).
const SIDE := 1.1
## 서 있는 눈높이와, 몸의 아래쪽(낮은 틈으로 다리만 보일 때).
const EYE := 1.6
const SHIN := 0.45
## 어깨: 가운데에서 옆으로, 눈에서 아래로(m).
const SHOULDER := Vector2(0.28, 0.35)
## 이보다 천천히 움직이면(m/s) 발소리가 나지 않는다(game/player/remote_audio.gd).
const QUIET_SPEED := 2.0
const SLIDE_SPEED := 5.5

## 쏜 광선의 수(재는 도구가 읽는다).
var rays := 0
## 봇도 사람처럼 보낼 것을 정한다(재는 도구가 봇끼리의 경기에서 켠다).
var watch_bots := false

## 두 사람의 짝(작은 번호, 큰 번호) -> 이 틱까지 서로 보인다.
var _until := {}
## 사람 -> [자리, 눈, 앞질러 본 눈, 이것을 셈한 틱].
var _spots := {}
## 사람 -> [소리가 들리는 거리(m), 이 틱까지].
var _noise := {}
var _pairs: Array = []
var _query := PhysicsRayQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D


func _init() -> void:
	_query.collision_mask = WORLD_MASK


## 한 틱. 소리를 새로 듣고, 이번 차례의 짝을 잰다. 스냅샷을 만들기(발사 표시를 지우기) 전에 부른다.
func tick(peers: Dictionary, now: int, space: PhysicsDirectSpaceState3D) -> void:
	_space = space
	for id: int in peers:
		_listen(id, peers[id], now)
	var turn := now % ROUND
	if turn == 0 or _pairs.is_empty():
		_list_pairs(peers, now)
	for index in range(turn, _pairs.size(), ROUND):
		var pair: Vector2i = _pairs[index]
		if peers.has(pair.x) and peers.has(pair.y) and _meet(peers[pair.x], peers[pair.y], pair, now):
			_until[pair] = now + HOLD


## 새 판이나 맵이 바뀐 뒤.
func reset() -> void:
	_until.clear()
	_spots.clear()
	_noise.clear()
	_pairs.clear()


## viewer에게 보낼 참가자의 차례(peers의 순서) 목록. sees_all(팀)은 미니맵에 적이 모두 보이는 때인지.
func shown_to(viewer: int, peers: Dictionary, now: int, sees_all: Callable) -> PackedInt32Array:
	var shown := PackedInt32Array()
	var entry: Dictionary = peers[viewer]
	var team := int(entry["team"])
	var everyone: bool = sees_all.call(team)
	var eyes: Array = [viewer]
	var killer := 0
	if not entry["player"].alive:
		var death: Array = entry.get("death", [])
		killer = int(death[0]) if not death.is_empty() else 0
		eyes.append_array(_living_friends(peers, team))
		everyone = everyone or (eyes.size() == 1 and int(entry.get("lives", -1)) == 0)
	var index := -1
	for id: int in peers:
		index += 1
		if id == viewer:
			continue
		if everyone or id == killer or int(peers[id]["team"]) == team:
			shown.append(index)
			continue
		for eye: int in eyes:
			if _until.get(_pair(eye, id), 0) >= now or _hears(peers[eye], peers[id], id, now):
				shown.append(index)
				break
	return shown


func _living_friends(peers: Dictionary, team: int) -> Array:
	var friends: Array = []
	for id: int in peers:
		if int(peers[id]["team"]) == team and peers[id]["player"].alive:
			friends.append(id)
	return friends


static func _pair(one: int, other: int) -> Vector2i:
	return Vector2i(mini(one, other), maxi(one, other))


## 그 눈으로 보는 것을 누군가에게 보내야 하는 참가자들.
func _watchers(peers: Dictionary) -> Dictionary:
	var watchers := {}
	for id: int in peers:
		if peers[id]["link"] == null and not watch_bots:
			continue
		watchers[id] = true
		if not peers[id]["player"].alive:
			for friend: int in _living_friends(peers, int(peers[id]["team"])):
				watchers[friend] = true
	return watchers


## 잴 짝: 서로 적이고, 다음 차례 전에 HOLD가 끝나는 것. 이미 서로 들리면 재지 않는다.
func _list_pairs(peers: Dictionary, now: int) -> void:
	_pairs.clear()
	var watchers := _watchers(peers)
	var ids := peers.keys()
	for first in ids.size():
		var one: Dictionary = peers[ids[first]]
		for second in range(first + 1, ids.size()):
			var other: Dictionary = peers[ids[second]]
			if int(one["team"]) == int(other["team"]) \
					or not (watchers.has(ids[first]) or watchers.has(ids[second])) \
					or not (one["player"].alive or other["player"].alive):
				continue
			var pair := _pair(ids[first], ids[second])
			if int(_until.get(pair, 0)) - now > ROUND + 2:
				continue
			if _hears(one, other, ids[second], now + ROUND) and _hears(other, one, ids[first], now + ROUND):
				continue
			_pairs.append(pair)


## 이 틱에 id가 내는 소리가 들리는 거리를 적는다. 소리가 그친 뒤에도 잠깐은 그대로 둔다.
func _listen(id: int, entry: Dictionary, now: int) -> void:
	var player = entry["player"]
	var reach := 0.0
	var lasts := HEARD
	if entry["fired"]:
		var quiet: bool = player.weapon.data.suppressed
		reach = float(Table.QUIET_RANGE["max"]) if quiet else INF
		lasts = HEARD if quiet else LOUD
	elif player.alive:
		reach = _steps(player)
	var last: Array = _noise.get(id, [0.0, 0])
	if reach <= 0.0 or (reach < float(last[0]) and int(last[1]) >= now + 1):
		return
	_noise[id] = [reach, now + lasts]


## 움직이고 장전하는 소리의 거리. 앉아 걷거나 서 있으면 나지 않는다.
static func _steps(player) -> float:
	var speed: Vector3 = player.velocity
	var along := Vector2(speed.x, speed.z).length()
	if absf(speed.y) > 1.0 or along > (SLIDE_SPEED if player.is_low() else QUIET_SPEED):
		return float(Table.STEP_RANGE["max"])
	var gun = player.weapon.get("state")
	if gun != null and gun.reload_left > 0.0:
		return float(Table.WORLD["reload"]["max"])
	return 0.0


func _hears(listener: Dictionary, source: Dictionary, id: int, now: int) -> bool:
	var noise: Array = _noise.get(id, [0.0, 0])
	if int(noise[1]) < now:
		return false
	var reach := float(noise[0])
	return reach == INF or (listener["player"].global_position as Vector3).distance_squared_to(
		source["player"].global_position) < reach * reach


## 두 사람이 서로 보거나, 곧 볼 수 있는지. 값이 싼 것과 흔한 것부터 잰다.
func _meet(one: Dictionary, other: Dictionary, pair: Vector2i, now: int) -> bool:
	var a := _spot(pair.x, one["player"], now)
	var b := _spot(pair.y, other["player"], now)
	return _clear(a[1], b[1]) or _meet_ahead(a, b) or _meet_parts(a[1], b[1], now)


## 움직이는 사람이 가 있을 자리와, 거기까지의 가운데(그 사이의 좁은 틈)에서.
func _meet_ahead(a: Array, b: Array) -> bool:
	var a_moves: bool = a[2] != a[1]
	var b_moves: bool = b[2] != b[1]
	return a_moves and (_clear(a[2], b[1]) or _clear((a[1] + a[2]) * 0.5, b[1])) \
		or b_moves and (_clear(a[1], b[2]) or _clear(a[1], (b[1] + b[2]) * 0.5)) \
		or a_moves and b_moves and _clear(a[2], b[2])


## 서로의 다리와 어깨가 보이는지, 한쪽이 모퉁이에서 옆으로 나서면 보이는지.
func _meet_parts(a: Vector3, b: Vector3, now: int) -> bool:
	var shin := Vector3.UP * (EYE - SHIN)
	var way := b - a
	var across := Vector3(-way.z, 0.0, way.x).normalized()
	var shoulder := across * (SHOULDER.x if (now / ROUND) % 2 == 0 else -SHOULDER.x)
	shoulder.y = -SHOULDER.y
	var side := across * SIDE
	return _clear(a, b - shin) or _clear(b, a - shin) \
		or _clear(a, b + shoulder) or _clear(b, a + shoulder) \
		or _peek(a, b, side) or _peek(a, b, -side) or _peek(b, a, side) or _peek(b, a, -side)


## 옆으로 나선 자리까지 벽이 없어야 한다.
func _peek(from: Vector3, to: Vector3, step: Vector3) -> bool:
	return _clear(from + step, to) and _clear(from, from + step)


## 이 틱의 눈과, 앞질러 본 눈(벽에 막히면 그 앞까지).
func _spot(id: int, player, now: int) -> Array:
	var spot: Array = _spots.get(id, [])
	if not spot.is_empty() and int(spot[3]) == now:
		return spot
	var at: Vector3 = player.global_position
	var eye := at + Vector3.UP * EYE
	var speed: Vector3 = player.velocity
	var ahead := (speed * LEAD).limit_length(LEAD_MAX)
	var lead := eye
	if ahead.length_squared() > 0.09:
		lead = eye + ahead
		_query.from = eye
		_query.to = lead
		rays += 1
		var wall := _space.intersect_ray(_query)
		if not wall.is_empty():
			lead = eye.lerp(wall["position"], 0.9)
	spot = [at, eye, lead, now]
	_spots[id] = spot
	return spot


func _clear(from: Vector3, to: Vector3) -> bool:
	_query.from = from
	_query.to = to
	rays += 1
	return _space.intersect_ray(_query).is_empty()
