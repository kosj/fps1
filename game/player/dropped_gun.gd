extends RefCounted
## 쓰러지는 병사가 놓친 총. 잠깐 오른손에 끌려가다가 손의 빠르기를 안고 떨어져, 돌면서 바닥에 부딪혀 튀고 눕는다.
## 물리 몸을 만들지 않는다: 총구와 개머리판 두 점과 가운데로 바닥을 재고, 부딪히면 빠르기와 도는 방향을 바꾼다.
## 바닥과 벽은 probe(from, to) -> {"position", "normal"}(없으면 빈 사전)로 묻는다. 월드 좌표(m)다.

const GRAVITY := 9.8
## 바닥에서 튀는 정도, 미끄러지며 남는 빠르기, 부딪힐 때마다 남는 회전.
const BOUNCE := 0.30
const SLIDE := 0.55
const SPIN_LEFT := 0.45
## 누운 총의 두께의 절반(m)과, 멎었다고 보는 빠르기(m/s).
const HALF_THICK := 0.030
const STILL := 0.45
## 손을 떠날 때의 가장 큰 빠르기(m/s)와 도는 빠르기(라디안/초).
const MAX_SPEED := 3.6
const MAX_SPIN := 9.0
## 누운 뒤 앞뒤로 까딱이며 잦아드는 시간(초)과 각도(라디안).
const ROCK_TIME := 0.32
const ROCK := 0.10
const LAY_RATE := 11.0

var at := Transform3D.IDENTITY
var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var resting := false
## 바닥에 부딪힌 횟수(소리를 낼 때 쓴다).
var hits := 0

var _muzzle := -0.45
var _butt := 0.35
var _normal := Vector3.UP
## 마지막으로 닿은 바닥의 자리.
var _floor := Vector3.ZERO
var _rested := 0.0
var _flat := Basis.IDENTITY


## muzzle, butt은 총 좌표에서 앞끝(음수)과 뒤끝의 z.
func start(from: Transform3D, moving: Vector3, muzzle: float, butt: float) -> void:
	at = Transform3D(from.basis.orthonormalized(), from.origin)
	velocity = moving.limit_length(MAX_SPEED)
	_muzzle = muzzle
	_butt = butt
	# 총은 앞이 무거워 총구부터 숙고, 손이 움직이던 쪽으로 구른다.
	spin = at.basis.x * -2.6 + Vector3.UP.cross(velocity) * 1.1 + at.basis.z * 1.8
	spin = spin.limit_length(MAX_SPIN)
	resting = false
	hits = 0
	_rested = 0.0


func step(delta: float, probe: Callable) -> void:
	if resting:
		_settle(delta)
		return
	velocity.y -= GRAVITY * delta
	var move := velocity * delta
	var wall: Dictionary = probe.call(at.origin, at.origin + move + velocity.normalized() * 0.10)
	if not wall.is_empty() and absf((wall["normal"] as Vector3).y) < 0.5:
		velocity = velocity.bounce(wall["normal"]) * 0.35
		move = velocity * delta
	at.origin += move
	var turn := spin.length()
	if turn > 0.001:
		at.basis = (Basis(spin / turn, turn * delta) * at.basis).orthonormalized()
	_land(probe)


## 가장 낮은 끝이 바닥에 닿았으면 튀거나 눕는다.
func _land(probe: Callable) -> void:
	var tip := at * Vector3(0.0, 0.0, _muzzle)
	var tail := at * Vector3(0.0, 0.0, _butt)
	var low := tip if tip.y < tail.y else tail
	var ground: Dictionary = probe.call(
		Vector3(low.x, at.origin.y + 0.35, low.z), Vector3(low.x, low.y - 0.25, low.z))
	if ground.is_empty():
		return
	var under := (ground["position"] as Vector3).y + HALF_THICK - low.y
	if under < 0.0:
		return
	at.origin.y += under
	_normal = ground["normal"]
	_floor = ground["position"]
	if velocity.y > 0.0:
		return
	hits += 1
	var arm := low - at.origin
	var speed := -velocity.y
	velocity = Vector3(velocity.x * SLIDE, speed * BOUNCE, velocity.z * SLIDE)
	# 닿은 끝이 되밀려 반대로 구른다: 누우려는 쪽으로 돈다.
	spin = spin * SPIN_LEFT + arm.cross(Vector3.UP) * speed * 1.3
	spin = spin.limit_length(MAX_SPIN)
	if speed < STILL or hits > 3:
		_lay_down()


## 옆으로 누운 자세를 정한다. 총열은 가던 쪽을 그대로 가리킨다.
func _lay_down() -> void:
	resting = true
	var along := -at.basis.z
	along = along.slide(_normal)
	along = along.normalized() if along.length_squared() > 0.001 else Vector3.FORWARD.slide(_normal)
	var up := _normal if at.basis.x.dot(_normal) >= 0.0 else -_normal
	_flat = Basis(up, (-along).cross(up), -along).orthonormalized()


func _settle(delta: float) -> void:
	_rested += delta
	at.basis = at.basis.slerp(_flat, 1.0 - exp(-LAY_RATE * delta)).orthonormalized()
	var fade := maxf(1.0 - _rested / ROCK_TIME, 0.0)
	if fade > 0.0:
		var rock := sin(_rested * 34.0) * ROCK * fade * delta * 20.0
		at.basis = (Basis(at.basis.z.normalized(), rock) * at.basis).orthonormalized()
	velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * delta))
	velocity.y = 0.0
	at.origin += velocity * delta
	# 들려 있던 끝이 내려앉으며 가운데도 바닥의 면까지 내려온다.
	var off := at.origin - _floor
	var lying := _floor.y - (_normal.x * off.x + _normal.z * off.z) / _normal.y + HALF_THICK
	at.origin.y = lerpf(at.origin.y, lying, 1.0 - exp(-LAY_RATE * 1.6 * delta))


## 다 누웠는지. 이때부터는 옮길 것이 없다.
func is_done() -> bool:
	return resting and _rested > 0.8
