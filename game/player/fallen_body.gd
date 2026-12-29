extends RefCounted
## 쓰러지는 몸이 땅과 벽을 지키게 한다. 동작(death_clips.gd)에는 몸이 밀려 나아가는 거리와 흔들림이 들어 있으므로
## 여기서는 그 길만 고친다: 맞은 쪽으로 돌리고, 벽이 가까우면 트인 쪽으로 틀거나 나아가는 거리를 줄이고, 끝나는
## 자리의 땅(머리, 골반, 발 밑의 광선 셋)에 맞춰 몸을 기울여 비탈과 계단에 눕힌다. 발밑이 비었으면 떨어진다.
## 노드를 모른다: 자리와 회전만 돌려주고, 놓는 일은 remote_avatar.gd가 한다. 광선은 쓰러질 때 한 번에 쏜다(최대 13개).

const DeathClips := preload("res://game/player/death_clips.gd")
## 몸을 돌리는 데 걸리는 시간(초)과 가장 크게 도는 각도(라디안).
const TURN_TIME := 0.32
const TURN_LIMIT := 1.05
## 골반이 멎은 자리에서 나아가는 쪽으로 더 뻗는 몸의 길이(m)와, 벽과 몸 사이에 남기는 틈.
const REACH := 0.82
const GAP := 0.12
## 벽이 있을 때 틀어 보는 각도(라디안).
const DETOURS := [0.0, 0.6, -0.6, 1.15, -1.15]
## 땅을 재는 자리: 골반에서 머리 쪽과 발 쪽(m). 광선이 위아래로 닿는 거리.
const SPAN := 0.62
const PROBE_UP := 0.7
const PROBE_DOWN := 6.0
## 비탈에 눕는 가장 큰 각도(라디안)와, 눕기 시작해 다 누울 때까지(쓰러진 뒤의 초).
const MAX_TILT := 0.62
const LIE_FROM := 0.30
const LIE_TIME := 0.55
const GRAVITY := 9.8

var clip := "back"
## 동작에 든 옮김에 곱하는 값. 벽 앞에서는 1보다 작다.
var stretch := 1.0
var turn := 0.0

var _tilt := Basis.IDENTITY
var _drop := 0.0
var _dropped := 0.0
var _drop_speed := 0.0
var _push := Vector3.ZERO


## place는 발의 자리와 방향(월드), push와 velocity는 아바타 기준, travel은 동작이 나아가는 거리(m, 1.8 m 키).
## probe가 없으면(테스트, 장면 밖) 평평한 땅으로 본다.
func start(
	place: Transform3D, hit: Array, low: bool, velocity: Vector3, travel: float,
	probe := Callable()
) -> void:
	var push: Vector3 = hit[0]
	clip = DeathClips.choose(push, hit[1], low, velocity)
	turn = DeathClips.turn_to(clip, push, TURN_LIMIT)
	stretch = 1.0
	_tilt = Basis.IDENTITY
	_drop = 0.0
	_dropped = 0.0
	_drop_speed = 0.0
	_push = Vector3.ZERO
	if not probe.is_valid():
		return
	_clear_walls(place, travel, probe)
	_find_ground(place, travel, probe)


## 나아가는 쪽(월드, 수평).
func _way(place: Transform3D, angle: float) -> Vector3:
	var way: Vector3 = DeathClips.WAYS[clip]
	return (place.basis.orthonormalized() * way.rotated(Vector3.UP, angle)).normalized()


## 몸이 쓰러질 자리에 벽이 있으면 가장 트인 쪽으로 틀고, 그래도 모자라면 덜 나아가고 벽에서 물러난다.
func _clear_walls(place: Transform3D, travel: float, probe: Callable) -> void:
	var need := travel + REACH + GAP
	var best := -1.0
	var wanted := turn
	for detour: float in DETOURS:
		var way := _way(place, wanted + detour)
		var room := need
		for height: float in [0.35, 1.0]:
			var from := place.origin + Vector3.UP * height
			var wall: Dictionary = probe.call(from, from + way * need)
			if not wall.is_empty() and (wall["normal"] as Vector3).y < 0.7:
				room = minf(room, from.distance_to(wall["position"]))
		if room > best + 0.05:
			best = room
			turn = wanted + detour
		if best >= need - 0.01:
			break
	var free := best - REACH - GAP
	stretch = clampf(free / maxf(travel, 0.01), 0.0, 1.0)
	if free < 0.0:
		# 벽에 붙어 섰다: 몸 길이만큼 반대쪽으로 밀려난다.
		_push = -_way(place, turn) * minf(-free, 0.55)


## 끝나는 자리의 땅에 몸을 맞춘다.
func _find_ground(place: Transform3D, travel: float, probe: Callable) -> void:
	var way := _way(place, turn)
	var hips := place.origin + way * travel * stretch + _push
	var heights: Array[float] = []
	for along: float in [0.0, SPAN, -SPAN]:
		var spot := hips + way * along
		var ground: Dictionary = probe.call(
			spot + Vector3.UP * PROBE_UP, spot + Vector3.DOWN * PROBE_DOWN)
		heights.append(
			NAN if ground.is_empty() else (ground["position"] as Vector3).y - place.origin.y)
	if is_nan(heights[0]):
		return
	var ahead := heights[1] if not is_nan(heights[1]) else heights[0]
	var behind := heights[2] if not is_nan(heights[2]) else heights[0]
	# 난간 너머의 빈 곳까지 몸을 꺾지 않는다: 골반의 땅에서 한 걸음보다 낮은 쪽은 허공에 걸친 것으로 둔다.
	ahead = heights[0] + clampf(ahead - heights[0], -0.45, 0.45)
	behind = heights[0] + clampf(behind - heights[0], -0.45, 0.45)
	var slope := clampf(atan2(ahead - behind, SPAN * 2.0), -MAX_TILT, MAX_TILT)
	_tilt = Basis(Vector3.UP.cross(way).normalized(), -slope)
	# 두 끝을 잇는 선 위에 눕는다. 가운데 땅이 더 높으면(계단의 모서리) 그 위로 올린다.
	_drop = maxf((ahead + behind) * 0.5, heights[0])


## 시간을 흘리고 [도는 각도, 옮길 거리(월드, 동작의 옮김은 빼고), 기울기(월드)]를 돌려준다.
func advance(since: float, delta: float) -> Array:
	var laid := smoothstep(LIE_FROM, LIE_FROM + LIE_TIME, since)
	var target := _drop * laid
	if _drop < -0.35:
		# 턱 아래로 떨어진다.
		_drop_speed += GRAVITY * delta if since > LIE_FROM else 0.0
		_dropped = maxf(_dropped - _drop_speed * delta, _drop)
	else:
		_dropped = target
	var moved := _push * smoothstep(0.0, 0.5, since) + Vector3.UP * _dropped
	return [turn * smoothstep(0.0, TURN_TIME, since), moved, Basis.IDENTITY.slerp(_tilt, laid)]
