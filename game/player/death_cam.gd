extends Camera3D
## 데스캠: 내가 죽으면 쓰러지는 눈높이에서 나를 죽인 사람 쪽으로 천천히 돌아,
## 리스폰할 때까지(Protocol.RESPAWN_TIME) 그 사람을 따라가며 당겨 본다.
## TF2의 데스캠(죽인 사람을 당겨 비추고 이름과 남은 체력을 보인다)과
## Battlefield V의 킬러 카메라(죽인 사람을 따라가며 당겨 보고, 이름을 월드에 띄운다)를 따랐다.
## 벽 뒤에 있어도 보이게 머리 위에 해골과 이름을 띄우지만 MARK_TIME초뿐이다. 그 뒤로는 벽 뒤로 간 사람을
## 따라가지도 않는다: 오래 죽어 있는 사람이 적이 있는 곳을 계속 알 수 있으면 안 된다.
## 앞을 지나는 다른 병사의 다리가 화면을 채우면 그 병사를 지나쳐 앞으로(막혔으면 옆으로) 비켜선다.
## 아래 static 함수는 계산만 하므로 테스트에서 바로 부른다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const WorldLabel := preload("res://game/ui/hud/world_label.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const Participant := preload("res://game/net/participant.gd")
## 쓰러지는 데 걸리는 시간(초)과 쓰러진 눈높이(발에서 m), 그때 기우는 각도(도).
const DROP_TIME := 0.45
const DROP_EYE := 0.55
const ROLL_DEGREES := 9.0
## 죽은 뒤 잠깐 멈췄다가(초) 죽인 사람 쪽으로 도는 데 걸리는 시간(초).
const TURN_DELAY := 0.12
const TURN_TIME := 0.6
## 돈 뒤 따라가는 빠르기(1/초, 클수록 바로 따라간다).
const FOLLOW_RATE := 7.0
## 당겨 볼 때 죽인 사람 둘레로 보이는 세로 높이(m)의 절반과 가장 좁은 세로 시야(도).
const FRAME_HALF_HEIGHT := 4.0
const MIN_FOV := 26.0
## 당기기 시작하는 때와 다 당길 때까지 걸리는 시간(초).
const ZOOM_DELAY := 0.35
const ZOOM_TIME := 0.8
## 죽인 사람의 어디를 볼지(발에서 m, 서 있을 때와 앉았을 때).
const AIM_HEIGHT := 1.2
const LOW_AIM_HEIGHT := 0.75
## 앞으로 이 거리(m) 안의 병사는 화면을 채운다. 그때 옆으로 벌어진 정도: 몸의 폭과, 1m 앞마다 넓어지는 폭.
const NEAR_BODY := 3.0
const BODY_WIDTH := 0.4
const VIEW_SLOPE := 0.5
## 병사를 지나쳐 더 나아가는 거리와 옆으로 비켜서는 거리, 다 합쳐 비켜설 수 있는 거리(m).
const PASS_BY := 0.6
const SIDESTEP := 1.3
const MAX_SHIFT := 4.5
## 벽과 죽인 사람에게서 떨어져 있을 거리(m), 비켜서는 빠르기(1/초).
const WALL_GAP := 0.35
const KEEP_AWAY := 2.0
const SHIFT_RATE := 9.0
## 벽을 뚫고 보이는 이름표와 따라 보기가 이어지는 시간(초).
const MARK_TIME := 3.0
const WORLD_MASK := 1

## 죽고 나서 지난 시간(초).
var elapsed := 0.0
## 이 판의 사람들(match_view가 준다. 번호 → 아바타, 또는 Participant).
var others := {}

## 죽인 사람(global_position이 있는 것: 플레이어나 원격 아바타).
var _target: Object
var _aim := Vector3.ZERO
var _start_position := Vector3.ZERO
var _start_rotation := Quaternion.IDENTITY
var _follow := Quaternion.IDENTITY
var _feet := Vector3.ZERO
## 앞을 막은 병사를 피해 옮긴 거리: 가려는 곳과 지금.
var _shift_to := Vector3.ZERO
var _shift := Vector3.ZERO
var _base_fov := 75.0
var _mark: WorldLabel


## 계산: 죽인 사람(발 위치 feet)의 어디를 볼지.
static func aim_point(feet: Vector3, low: bool) -> Vector3:
	return feet + Vector3.UP * (LOW_AIM_HEIGHT if low else AIM_HEIGHT)


## 계산: from에서 to를 보는 회전(카메라는 -Z를 본다). roll은 앞 방향을 축으로 기우는 각(라디안).
## 바로 위나 아래를 보거나 두 점이 같아도 망가지지 않는다.
static func look_rotation(from: Vector3, to: Vector3, roll := 0.0) -> Quaternion:
	var forward := to - from
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.999 else Vector3.BACK
	var basis := Basis.looking_at(forward, up)
	return (basis * Basis(Vector3.BACK, roll)).get_rotation_quaternion()


## 계산: 거리(m)에 맞춰 죽인 사람을 당겨 보는 세로 시야(도). 가까우면 원래 시야(base) 그대로다.
static func zoom_fov(distance: float, base: float) -> float:
	var framed := rad_to_deg(2.0 * atan(FRAME_HALF_HEIGHT / maxf(distance, 0.1)))
	return clampf(framed, minf(MIN_FOV, base), base)


## 계산: 0에서 1로 부드럽게 오르는 진행도. 시작(delay) 전엔 0, 시작에서 length만큼 지나면 1.
static func ramp(time: float, delay: float, length: float) -> float:
	return smoothstep(0.0, 1.0, clampf((time - delay) / length, 0.0, 1.0))


## 계산: 쓰러지는 눈 위치. eye는 죽은 순간의 눈, feet는 발. weight는 0(서 있음)~1(쓰러짐).
static func drop_position(eye: Vector3, feet: Vector3, weight: float) -> Vector3:
	var down := Vector3(eye.x, minf(eye.y, feet.y + DROP_EYE), eye.z)
	return eye.lerp(down, weight)


## 계산: from에서 to를 볼 때 화면을 채우는 병사(발 위치들) 가운데 가장 가까운 것까지의 앞쪽 거리(m).
## 없으면 -1.
static func blocked_at(from: Vector3, to: Vector3, bodies: Array[Vector3]) -> float:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var reach := minf(NEAR_BODY, way.length() - KEEP_AWAY * 0.5)
	way = way.normalized()
	var nearest := -1.0
	for feet in bodies:
		var offset := Vector3(feet.x - from.x, 0.0, feet.z - from.z)
		var ahead := offset.dot(way)
		var aside := (offset - way * ahead).length()
		var near_by := ahead > -BODY_WIDTH and ahead < reach and absf(feet.y - from.y) < 2.2
		if near_by and aside < BODY_WIDTH + VIEW_SLOPE * maxf(ahead, 0.0):
			if nearest < 0.0 or ahead < nearest:
				nearest = maxf(ahead, 0.0)
	return nearest


## 계산: 화면을 채우는 병사를 피해 옮길 거리. 그 병사를 지나쳐 앞으로 가고, 앞이 막혔으면 왼쪽이나 오른쪽으로
## 비켜선다. 갈 곳이 없으면 그대로다. room(옮길 거리)은 벽에 막히지 않고 그만큼 갈 수 있는지.
static func step_clear(
	from: Vector3, to: Vector3, bodies: Array[Vector3], room: Callable
) -> Vector3:
	var ahead := blocked_at(from, to, bodies)
	if ahead < 0.0:
		return Vector3.ZERO
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var past := ahead + PASS_BY
	var side := way.normalized().cross(Vector3.UP) * SIDESTEP
	var tries: Array[Vector3] = [side, -side]
	if way.length() - past > KEEP_AWAY:
		tries.push_front(way.normalized() * past)
	for offset in tries:
		if blocked_at(from + offset, to, bodies) < 0.0 and room.call(offset):
			return offset
	return Vector3.ZERO


## 죽은 순간의 눈(eye: 플레이어 카메라의 전역 변환), 발 위치, 원래 시야, 죽인 사람과 그 이름·색으로 시작한다.
func start(
	eye: Transform3D, feet: Vector3, base_fov: float, target: Object, title: String, color: Color
) -> void:
	_start_position = eye.origin
	_start_rotation = eye.basis.get_rotation_quaternion()
	_feet = feet
	_base_fov = base_fov
	_target = target
	_aim = _target_point()
	_follow = look_rotation(_start_position, _aim)
	fov = base_fov
	near = 0.05
	global_transform = eye
	# 죽인 사람 머리 위의 해골과 이름. 벽에 가려지지 않고 HUD가 그린다.
	_mark = WorldLabel.new()
	_mark.top_level = true
	_mark.through = true
	_mark.icon = "skull"
	_mark.text = title.to_upper()
	_mark.color = color
	add_child(_mark)
	_place_markers()


func _process(delta: float) -> void:
	elapsed += delta
	# 죽인 사람이 나갔거나(아바타가 사라짐) 하면 마지막으로 본 자리를 계속 본다.
	if is_instance_valid(_target) and (not _target is Node or (_target as Node).is_inside_tree()):
		var to := _target_point()
		if elapsed < MARK_TIME or not _is_hidden(to):
			_aim = to
	_mark.visible = elapsed < MARK_TIME
	var drop := ramp(elapsed, 0.0, DROP_TIME)
	var position_now := drop_position(_start_position, _feet, drop)
	_step_aside(position_now)
	_shift = _shift.lerp(_shift_to, 1.0 - exp(-SHIFT_RATE * delta))
	position_now += _shift
	var wanted := look_rotation(position_now, _aim, deg_to_rad(ROLL_DEGREES) * drop)
	_follow = _follow.slerp(wanted, 1.0 - exp(-FOLLOW_RATE * delta))
	var turn := ramp(elapsed, TURN_DELAY, TURN_TIME)
	global_transform = Transform3D(Basis(_start_rotation.slerp(_follow, turn)), position_now)
	var zoom := zoom_fov(position_now.distance_to(_aim), _base_fov)
	fov = lerpf(_base_fov, zoom, ramp(elapsed, ZOOM_DELAY, ZOOM_TIME))
	_place_markers()


## 화면을 채우는 병사가 있으면 비켜설 곳(_shift_to)을 고친다. 한 번 비켜선 뒤에는 되돌아가지 않는다.
func _step_aside(base: Vector3) -> void:
	var from := base + _shift_to
	var room := func(offset: Vector3) -> bool: return _has_room(from, offset)
	var more := step_clear(from, _aim, _bodies(), room)
	if (_shift_to + more).length() <= MAX_SHIFT:
		_shift_to += more


## 살아 있는 다른 병사들의 발 위치(죽인 사람과 나는 뺀다).
func _bodies() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for entry in others.values():
		var body = entry.player if entry is Participant else entry
		if is_instance_valid(body) and body != _target and body.alive:
			found.append(body.global_position)
	return found


func _has_room(from: Vector3, offset: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var reach := from + offset + offset.normalized() * WALL_GAP
	var query := PhysicsRayQueryParameters3D.create(from, reach, WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## 죽인 사람을 볼 점. 앉아 있으면(아바타의 low, 플레이어의 is_low) 낮춘다.
func _target_point() -> Vector3:
	var low := false
	if _target.has_method("is_low"):
		low = bool(_target.call("is_low"))
	elif _target.get("low") != null:
		low = bool(_target.get("low"))
	return aim_point(_target.global_position, low)


## 카메라와 이 점 사이를 벽이 가리는지.
func _is_hidden(to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var query := PhysicsRayQueryParameters3D.create(global_position, to, WORLD_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _place_markers() -> void:
	var head := _aim + Vector3.UP * (HitMath.STAND_HEIGHT - AIM_HEIGHT + 0.55)
	# 표시는 top_level이라 position이 곧 월드 위치다(트리 밖 테스트에서도 경고 없이 돈다).
	_mark.position = head
