extends RefCounted
## 서버가 한 사람에게 어느 적을 알려 줄지 정한다. 스냅샷에 모든 적의 자리를 실으면 고친 클라이언트가 벽을 뚫고
## 본다. 그래서 그 사람이 곧 볼 수 있거나, 소리가 들리거나, 미니맵에 뜨는 적만 싣는다(net_server.gd).
## - 보임: 두 사람 사이에 벽이 없다. 화면에서 갑자기 나타나지 않게 앞질러 본다: 지금 눈의 자리만이 아니라
##   LEAD초 뒤에 가 있을 자리와 거기까지의 가운데, 모퉁이에서 옆으로 한 걸음(SIDE) 나선 자리에서도 본다. 좁은 틈으로
##   어깨만 보일 때도 있어 차례마다 다른 쪽 어깨를 본다. 한 번 보이면 HOLD 동안 보낸다.
##   광선은 마주 보는 두 사람에게 똑같이 쓰이므로 짝마다 한 번만 재고, ROUND틱에 나눠 잰다. 앞 차례에 둘 사이를
##   막은 상자는 대개 이번에도 막으므로, 광선을 쏘기 전에 그 상자부터 셈해 본다(물리 엔진을 부르는 것보다 훨씬 싸다).
## - 들림: 클라이언트가 소리를 내는 거리(game/audio/sound_table.gd) 안에서 소리가 나는 일을 하고 있다. 뛰고, 미끄러지고,
##   떨어지고, 장전하고, 소음기로 쏜다. 소음기 없는 총소리는 맵 어디서나 들리고 미니맵에도 뜬다.
## - UAV가 떠 있으면 모두.
## 아군은 늘 보낸다. 죽은 사람에게는 쓰러진 자리에서 보이는 적에 더해, 자기를 죽인 사람(데스캠)과 우리 편이 보는
## 적을 보낸다. 목숨을 다 써 구경만 하는데 볼 우리 편도 없으면 모두 보낸다.
## 숨은 적이 쓰러진 것은 알리지 않지만, 보이던 적이 쓰러지면 HOLD 안이라 알게 된다.
## 봇에게는 보낼 것이 없으므로 사람이 낀 짝만 잰다. 사람이 죽어 있으면 그 편의 봇이 보는 것도 잰다.
## 얼마나 가리고 얼마나 늦는지는 tests/telemetry/sight_check.tscn이, 값은 server_cost.tscn이 잰다.

const Table := preload("res://game/audio/sound_table.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const Participant := preload("res://game/net/participant.gd")
const WORLD_MASK := 1
## 짝마다 이만큼의 틱에 한 번 잰다(0.1초). 보이는 짝은 HOLD가 끝나 갈 때만 다시 잰다.
const ROUND := 6
const HOLD := 30
## 총을 쏜 뒤 이만큼(틱) 모두에게 알린다(예광탄, 총소리, 미니맵의 점). 다른 소리는 HEARD만큼.
const LOUD := 45
const HEARD := 18
## 발소리는 스냅샷 이만큼에 한 번 듣는다.
const LISTEN_EVERY := 3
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
## 두 사람의 짝 -> 둘 사이를 막던 상자. 지금 재는 짝의 것은 _wall.
var _walls := {}
var _wall := AABB()
## 물체 -> {모양의 차례: 상자}. 축에 나란한 상자가 아니면 빈 AABB라 광선으로만 잰다.
var _boxes := {}
## 사람 -> [자리, 눈, 앞질러 본 눈, 이것을 셈한 틱].
var _spots := {}
## 사람 -> [소리가 들리는 거리(m), 이 틱까지].
var _noise := {}
var _pairs: Array = []
## look이 적어 둔 것, 참가자의 차례대로: 번호, 팀, 자리, 소리가 들리는 거리의 제곱(조용하면 0).
var _ids := PackedInt64Array()
var _teams := PackedInt32Array()
var _places := PackedVector3Array()
var _reaches := PackedFloat32Array()
## 번호 -> 차례. 그리고 비트로 적은 것: 차례 -> 그 눈에 보이는 사람들, 그 귀에 들리는 적들, 팀 -> 그 팀의 사람들.
var _order := {}
var _seen := {}
var _heard := {}
var _friends := {}
var _query := PhysicsRayQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D


func _init() -> void:
	_query.collision_mask = WORLD_MASK


## 한 틱. 소리를 새로 듣고(스냅샷을 만드는 틱에만. 쏘았다는 표시는 그 뒤에 지워진다), 이번 차례의 짝을 잰다.
func tick(peers: Dictionary[int, Participant], now: int, space: PhysicsDirectSpaceState3D) -> void:
	_space = space
	if now % Protocol.SNAPSHOT_INTERVAL == 0:
		# 걷고 뛰는 소리는 차례마다 한 번이면 된다(HEARD 동안 남는다). 쏜 것은 놓치지 않는다.
		var order := now / Protocol.SNAPSHOT_INTERVAL
		for id: int in peers:
			order += 1
			if peers[id].fired or order % LISTEN_EVERY == 0:
				_listen(id, peers[id], now)
	var turn := now % ROUND
	if turn == 0 or _pairs.is_empty():
		_list_pairs(peers, now)
	for index in range(turn, _pairs.size(), ROUND):
		var pair: Vector2i = _pairs[index]
		if not (peers.has(pair.x) and peers.has(pair.y)):
			continue
		_wall = _walls.get(pair, AABB())
		if _meet(peers[pair.x], peers[pair.y], pair, now):
			_until[pair] = now + HOLD
		_walls[pair] = _wall


## 새 판이나 맵이 바뀐 뒤.
func reset() -> void:
	_until.clear()
	_walls.clear()
	_boxes.clear()
	_spots.clear()
	_noise.clear()
	_pairs.clear()


## 이번 스냅샷에 쓸 자리와 소리를 적어 둔다. shown_to보다 먼저 한 번 부른다.
func look(peers: Dictionary[int, Participant], now: int) -> void:
	_ids = PackedInt64Array(peers.keys())
	var count := _ids.size()
	_teams.resize(count)
	_places.resize(count)
	_reaches.resize(count)
	_order.clear()
	_seen.clear()
	_heard.clear()
	_friends.clear()
	for index in count:
		var entry: Participant = peers[_ids[index]]
		var team := entry.team
		var noise: Array = _noise.get(_ids[index], [0.0, 0])
		_teams[index] = team
		_places[index] = entry.player.global_position
		_reaches[index] = float(noise[0]) * float(noise[0]) if int(noise[1]) >= now else 0.0
		_friends[team] = int(_friends.get(team, 0)) | 1 << index
		_order[_ids[index]] = index
	for pair: Vector2i in _until:
		if int(_until[pair]) >= now and _order.has(pair.x) and _order.has(pair.y):
			var one := int(_order[pair.x])
			var other := int(_order[pair.y])
			_seen[one] = int(_seen.get(one, 0)) | 1 << other
			_seen[other] = int(_seen.get(other, 0)) | 1 << one


## viewer에게 보낼 참가자의 차례(peers의 순서) 목록. sees_all(팀)은 미니맵에 적이 모두 보이는 때인지.
func shown_to(
	viewer: int, peers: Dictionary[int, Participant], sees_all: Callable
) -> PackedInt32Array:
	var entry: Participant = peers[viewer]
	var me := int(_order[viewer])
	var team := _teams[me]
	var bits := int(_friends[team])
	if sees_all.call(team):
		bits = -1
	elif entry.player.alive:
		bits |= _enemies_of(me)
	else:
		bits |= _seen_by_the_dead(me, peers)
	bits &= ~(1 << me)
	var shown := PackedInt32Array()
	for index in _ids.size():
		if bits >> index & 1:
			shown.append(index)
	return shown


## 죽은 사람: 쓰러진 자리와 살아 있는 우리 편이 보는 적, 자기를 죽인 사람. 볼 눈이 더 없으면 모두.
func _seen_by_the_dead(me: int, peers: Dictionary[int, Participant]) -> int:
	var entry: Participant = peers[_ids[me]]
	var living := _living_friends(peers, _teams[me])
	if living.is_empty() and entry.lives == 0:
		return -1
	var bits := _enemies_of(me)
	for friend: int in living:
		bits |= _enemies_of(int(_order[friend]))
	var death: Array = entry.death
	var killer := int(_order.get(int(death[0]), -1)) if not death.is_empty() else -1
	return bits | 1 << killer if killer >= 0 else bits


## eye(차례)가 보거나 듣는 사람들(비트). 듣는 것은 한 스냅샷에 한 번만 셈한다.
func _enemies_of(eye: int) -> int:
	if not _heard.has(eye):
		var bits := 0
		var at := _places[eye]
		for index in _reaches.size():
			if _reaches[index] > 0.0 and at.distance_squared_to(_places[index]) < _reaches[index]:
				bits |= 1 << index
		_heard[eye] = bits
	return int(_heard[eye]) | int(_seen.get(eye, 0))


func _living_friends(peers: Dictionary[int, Participant], team: int) -> Array:
	var friends: Array = []
	for id: int in peers:
		if peers[id].team == team and peers[id].player.alive:
			friends.append(id)
	return friends


static func _pair(one: int, other: int) -> Vector2i:
	return Vector2i(mini(one, other), maxi(one, other))


## 그 눈으로 보는 것을 누군가에게 보내야 하는 참가자들.
func _watchers(peers: Dictionary[int, Participant]) -> Dictionary:
	var watchers := {}
	for id: int in peers:
		if peers[id].link == null and not watch_bots:
			continue
		watchers[id] = true
		if not peers[id].player.alive:
			for friend: int in _living_friends(peers, peers[id].team):
				watchers[friend] = true
	return watchers


## 잴 짝: 서로 적이고, 다음 차례 전에 HOLD가 끝나는 것. 이미 서로 들리면 재지 않는다.
func _list_pairs(peers: Dictionary[int, Participant], now: int) -> void:
	_pairs.clear()
	var watchers := _watchers(peers)
	var rows: Array = []
	for id: int in peers:
		var body = peers[id].player
		var noise: Array = _noise.get(id, [0.0, 0])
		var reach := float(noise[0]) if int(noise[1]) >= now + ROUND else 0.0
		rows.append([id, peers[id].team, watchers.has(id), body.alive, body.global_position,
			reach * reach])
	for first in rows.size():
		var one: Array = rows[first]
		for second in range(first + 1, rows.size()):
			var other: Array = rows[second]
			if one[1] == other[1] or not (one[2] or other[2]) or not (one[3] or other[3]):
				continue
			var pair := _pair(one[0], other[0])
			if int(_until.get(pair, 0)) - now > ROUND + 2:
				continue
			var far := (one[4] as Vector3).distance_squared_to(other[4])
			if far >= one[5] or far >= other[5]:
				_pairs.append(pair)


## 이 틱에 id가 내는 소리가 들리는 거리를 적는다. 소리가 그친 뒤에도 잠깐은 그대로 둔다.
func _listen(id: int, entry: Participant, now: int) -> void:
	var player = entry.player
	var reach := 0.0
	var lasts := HEARD
	if entry.fired:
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


## 두 사람이 서로 보거나, 곧 볼 수 있는지. 값이 싼 것과 흔한 것부터 잰다.
func _meet(one: Participant, other: Participant, pair: Vector2i, now: int) -> bool:
	var a := _spot(pair.x, one.player, now)
	var b := _spot(pair.y, other.player, now)
	return _clear(a[1], b[1]) or _meet_ahead(a, b) or _meet_parts(a[1], b[1], now)


## 움직이는 사람이 가 있을 자리와, 거기까지의 가운데(그 사이의 좁은 틈)에서.
func _meet_ahead(a: Array, b: Array) -> bool:
	var a_moves: bool = a[2] != a[1]
	var b_moves: bool = b[2] != b[1]
	return a_moves and (_clear(a[2], b[1]) or _clear((a[1] + a[2]) * 0.5, b[1])) \
		or b_moves and (_clear(a[1], b[2]) or _clear(a[1], (b[1] + b[2]) * 0.5)) \
		or a_moves and b_moves and _clear(a[2], b[2])


## 서로의 어깨나 다리가 보이는지, 한쪽이 모퉁이에서 옆으로 나서면 보이는지. 차례마다 다른 쪽을 번갈아 본다.
func _meet_parts(a: Vector3, b: Vector3, now: int) -> bool:
	var even := now / ROUND % 2 == 0
	var way := b - a
	var across := Vector3(-way.z, 0.0, way.x).normalized() * (1.0 if even else -1.0)
	var shoulder := across * SHOULDER.x + Vector3.DOWN * SHOULDER.y
	if _clear(a, b + shoulder) or _clear(b, a + shoulder):
		return true
	var shin := Vector3.DOWN * (EYE - SHIN)
	if even and (_clear(a, b + shin) or _clear(b, a + shin)):
		return true
	return _peek(a, b, across * SIDE) or _peek(b, a, across * SIDE)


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
	if _wall.has_volume() and _wall.intersects_segment(from, to) != null:
		return false
	_query.from = from
	_query.to = to
	rays += 1
	var hit := _space.intersect_ray(_query)
	if hit.is_empty():
		return true
	var box := _box_of(hit["rid"], hit["shape"])
	if box.has_volume():
		_wall = box
	return false


## 광선을 막은 모양이 축에 나란한 상자면 그 상자. 맵의 구조물은 거의 다 그렇고 움직이지 않는다.
func _box_of(body: RID, shape: int) -> AABB:
	var known: Dictionary = _boxes.get_or_add(body, {})
	if known.has(shape):
		return known[shape]
	var box := AABB()
	var solid := PhysicsServer3D.body_get_shape(body, shape)
	if PhysicsServer3D.shape_get_type(solid) == PhysicsServer3D.SHAPE_BOX:
		var half: Vector3 = PhysicsServer3D.shape_get_data(solid)
		var place: Transform3D = PhysicsServer3D.body_get_state(
			body, PhysicsServer3D.BODY_STATE_TRANSFORM
		) * PhysicsServer3D.body_get_shape_transform(body, shape)
		if _along_an_axis(place.basis.x) and _along_an_axis(place.basis.y):
			box = place * AABB(-half, half * 2.0)
	known[shape] = box
	return box


static func _along_an_axis(side: Vector3) -> bool:
	var long := side.abs()
	return long[long.max_axis_index()] > 0.9999
