extends RefCounted
## 두 다리를 땅에 붙인다(두 마디 역기구학). 동작이 디딘 발은 월드의 그 자리에 묶고, 든 발은 보폭의 배율만큼 멀리
## 내딛게 하고, 서 있을 때 몸이 돌거나 멈추며 자세가 바뀌면 발을 하나씩 들어 옮긴다. 그래서 발이 얼음 위처럼
## 미끄러지지 않는다. 가까운 병사에게만 쓴다(remote_avatar.gd). 좌표: 따로 적지 않으면 뼈대 기준(모델 키 1.0).

const SIDES := ["Left", "Right"]
## 발목이 이 높이(모델 키 1 기준)보다 낮으면 디딘 것이다.
const STANCE := 0.093
## 묶은 자리와 동작의 자리가 이보다 벌어지면(m) 놓아준다.
const GIVE_UP := 0.24
## 든 발이 묶였던 자리에서 동작의 자리로 돌아오는 빠르기(1/초).
const RETURN := 13.0
## 서 있을 때: 이만큼 어긋나면(m) 발을 옮기고, 한 걸음에 걸리는 시간(초)과 드는 높이(m).
const STEP_AT := 0.075
const STEP_TIME := 0.24
const STEP_LIFT := 0.055
## 다리가 모자랄 때 골반이 내려앉는 가장 큰 양(모델 키 1 기준).
const MAX_SAG := 0.045


class Foot:
	var upper := -1
	var lower := -1
	var ankle := -1
	var planted := false
	## 묶은 자리(월드)와, 동작의 자리에서 벗어난 양(월드 m).
	var lock := Vector3.ZERO
	var off := Vector3.ZERO
	var step := -1.0
	var from := Vector3.ZERO

	func _init(skeleton: Skeleton3D, side: String) -> void:
		upper = skeleton.find_bone(side + "UpLeg")
		lower = skeleton.find_bone(side + "Leg")
		ankle = skeleton.find_bone(side + "Foot")

	func is_whole() -> bool:
		return mini(upper, mini(lower, ankle)) >= 0

	## want는 동작의 발목 자리(월드). 실제로 놓을 자리를 돌려준다. moving은 걷는 중, down은 디딘 때,
	## free는 다른 발이 땅에 있는지.
	func place(want: Vector3, moving: bool, down: bool, free: bool, delta: float) -> Vector3:
		if moving:
			step = -1.0
			if down and not planted:
				lock = want + off
				lock.y = want.y
			planted = down
			if planted:
				off = lock - want
				off.y = 0.0
				if off.length() > GIVE_UP:
					planted = false
			else:
				off *= exp(-RETURN * delta)
			return want + off
		if not planted:
			planted = true
			lock = want + off
		off = lock - want
		off.y = 0.0
		if step < 0.0 and free and off.length() > STEP_AT:
			step = 0.0
			from = off
		if step < 0.0:
			return want + off
		step += delta / STEP_TIME
		var share := smoothstep(0.0, 1.0, minf(step, 1.0))
		off = from * (1.0 - share)
		lock = want + off
		var lift := sin(minf(step, 1.0) * PI) * STEP_LIFT
		if step >= 1.0:
			step = -1.0
		return want + off + Vector3.UP * lift


var _feet: Array[Foot] = []
var _hips := -1


func _init(skeleton: Skeleton3D) -> void:
	_hips = skeleton.find_bone("Hips")
	for side: String in SIDES:
		_feet.append(Foot.new(skeleton, side))


func is_ready() -> bool:
	return _hips >= 0 and _feet.all(func(foot: Foot) -> bool: return foot.is_whole())


## 떠 있거나 쓰러지거나 멀어서 쉬는 동안. 다음에 쓸 때는 그 자리에서 새로 묶는다.
func rest() -> void:
	for foot in _feet:
		foot.planted = false
		foot.off = Vector3.ZERO
		foot.step = -1.0


func is_stepping() -> bool:
	return _feet.any(func(foot: Foot) -> bool: return foot.step >= 0.0)


## 뼈 자세를 고친다. world는 뼈대에서 월드로 옮기는 변환, way는 나아가는 쪽(뼈대 기준, 서 있으면 0), stride는
## 보폭의 배율, sag은 골반을 더 낮추는 양(착지와 반동).
func apply(
	skeleton: Skeleton3D, world: Transform3D, way: Vector3, stride: float, sag: float, delta: float
) -> void:
	# 골반의 부모(Root)는 뼈대에 바로 달려 있다. 엔진에 물으면 뼈대 전체를 다시 셈한다.
	var root := skeleton.get_bone_parent(_hips)
	var above := skeleton.get_bone_pose(root) if root >= 0 else Transform3D.IDENTITY
	var hips := above * skeleton.get_bone_pose(_hips)
	var back := world.affine_inverse()
	var moving := way.length_squared() > 0.0
	var targets: Array[Vector3] = []
	var chains: Array[Array] = []
	var short := 0.0
	for index in _feet.size():
		var foot := _feet[index]
		var chain := _chain(skeleton, hips, foot)
		var want: Vector3 = chain[2]
		if moving:
			want += way * (want - (chain[0] as Vector3)).dot(way) * (stride - 1.0)
		var other := _feet[1 - index]
		var free := other.step < 0.0
		var at := back * foot.place(world * want, moving, want.y < STANCE, free, delta)
		targets.append(at)
		chains.append(chain)
		var reach := ((chain[1] as Vector3) - (chain[0] as Vector3)).length() \
			+ ((chain[2] as Vector3) - (chain[1] as Vector3)).length()
		# 발이 멀면 골반이 그만큼 내려앉아야 다리가 닿는다.
		var flat := Vector2(at.x - chain[0].x, at.z - chain[0].z).length()
		var tall := sqrt(maxf(reach * reach * 0.985 - flat * flat, 0.0))
		short = maxf(short, (chain[0].y - at.y) - tall)
	var lower := clampf(short + sag, 0.0, MAX_SAG + sag)
	if lower > 0.0005:
		hips.origin.y -= lower
		for chain in chains:
			for joint in 3:
				chain[joint] -= Vector3(0.0, lower, 0.0)
		skeleton.set_bone_pose_position(_hips, above.affine_inverse() * hips.origin)
	for index in _feet.size():
		_solve(skeleton, hips, _feet[index], chains[index], targets[index])


## 고관절, 무릎, 발목의 자리와 발의 방향.
func _chain(skeleton: Skeleton3D, hips: Transform3D, foot: Foot) -> Array:
	var upper := hips * skeleton.get_bone_pose(foot.upper)
	var lower := upper * skeleton.get_bone_pose(foot.lower)
	var ankle := lower * skeleton.get_bone_pose(foot.ankle)
	return [upper.origin, lower.origin, ankle.origin, ankle.basis, upper.basis, lower.basis]


func _solve(
	skeleton: Skeleton3D, hips: Transform3D, foot: Foot, chain: Array, target: Vector3
) -> void:
	var hip: Vector3 = chain[0]
	var knee: Vector3 = chain[1]
	var ankle: Vector3 = chain[2]
	if ankle.distance_squared_to(target) < 0.0000004:
		return
	var first := hip.distance_to(knee)
	var second := knee.distance_to(ankle)
	var line := target - hip
	var span := clampf(line.length(), absf(first - second) + 0.002, (first + second) * 0.9995)
	line = line.normalized()
	# 무릎은 지금 동작이 굽힌 쪽으로 굽힌다. 곧게 펴져 있으면 앞이다.
	var bend := (knee - hip) - line * (knee - hip).dot(line)
	if bend.length_squared() < 0.00002:
		bend = Vector3.BACK - line * line.z
	bend = bend.normalized()
	var lean := (first * first + span * span - second * second) / (2.0 * first * span)
	var joint := hip + (line * lean + bend * sqrt(maxf(1.0 - lean * lean, 0.0))) * first
	var upper: Basis = Basis(Quaternion((knee - hip).normalized(), (joint - hip).normalized())) \
		* (chain[4] as Basis)
	var middle := upper * Basis(skeleton.get_bone_pose_rotation(foot.lower))
	var shin := (middle * skeleton.get_bone_pose_position(foot.ankle)).normalized()
	var lower := Basis(Quaternion(shin, (hip + line * span - joint).normalized())) * middle
	skeleton.set_bone_pose_rotation(
		foot.upper, (hips.basis.inverse() * upper).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(foot.lower, (upper.inverse() * lower).get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(
		foot.ankle, (lower.inverse() * (chain[3] as Basis)).get_rotation_quaternion())
