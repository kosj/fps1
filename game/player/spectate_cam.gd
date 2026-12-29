extends Camera3D
## 관전 카메라: 다시 나올 수 없게 된 사람이 살아 있는 우리 편을 등 뒤에서 따라간다(game/net/death_view.gd).
## 어깨 뒤로 조금 떨어져 보고, 벽이 가로막으면 그 앞까지 당긴다. 화면에 비치는 사람은 우리 편뿐이라
## 죽은 사람이 알 수 있는 것은 우리 편이 보는 것과 거의 같다.
## 아래 static 함수는 계산만 하므로 테스트에서 바로 부른다.

const WORLD_MASK := 1
## 눈높이(발에서 m, 서 있을 때와 앉았을 때), 그 뒤로 떨어지는 자리(오른쪽, 위, 뒤), 내려다보는 각도(도).
const EYE := 1.55
const LOW_EYE := 1.05
const OFFSET := Vector3(0.45, 0.35, 2.6)
const TILT := 7.0
## 벽에서 이만큼(m) 떼어 놓고, 막혔다가 풀리면 이 빠르기(1/초)로 다시 멀어진다.
const WALL_GAP := 0.25
const EASE_RATE := 4.0
## 따라가는 빠르기(1/초): 자리와 방향.
const MOVE_RATE := 16.0
const TURN_RATE := 9.0
const FOV := 74.0

var _target: Node3D
var _pivot := Vector3.ZERO
var _yaw := 0.0
var _reach := 1.0


## 계산: 볼 수 있는 사람(ids) 가운데 지금 사람(current)의 다음(step이 1)이나 앞(-1). 끝에서는 처음으로
## 돌아간다. 지금 사람이 목록에 없으면(쓰러졌거나 나갔다) 번호가 그다음인 사람. 아무도 없으면 0.
static func next_id(ids: Array, current: int, step: int) -> int:
	if ids.is_empty():
		return 0
	var order := ids.duplicate()
	order.sort()
	var at := order.find(current)
	if at >= 0:
		return order[posmod(at + step, order.size())]
	for id: int in order:
		if id > current:
			return id
	return order[0]


## 계산: 바라보는 방향(yaw)의 등 뒤 카메라 자리. part는 뒤로 물러난 정도(벽 앞에서는 1보다 작다).
static func behind(pivot: Vector3, yaw: float, part := 1.0) -> Vector3:
	return pivot + Basis(Vector3.UP, yaw) * OFFSET * part


func _init() -> void:
	near = 0.05
	fov = FOV


## 이 사람을 보기 시작한다. 사람이 바뀌면 끌려가지 않고 바로 옮겨 간다.
func watch(target: Node3D) -> void:
	if target == _target:
		return
	_target = target
	_pivot = _head()
	_yaw = target.global_rotation.y
	_reach = 1.0
	_place(0.0)


func _process(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_inside_tree():
		return
	_pivot = _pivot.lerp(_head(), 1.0 - exp(-MOVE_RATE * delta))
	_yaw = lerp_angle(_yaw, _target.global_rotation.y, 1.0 - exp(-TURN_RATE * delta))
	_place(delta)


## 앉아 있으면(아바타의 low, 플레이어의 is_low) 낮춘다.
func _head() -> Vector3:
	var low := bool(_target.call("is_low")) if _target.has_method("is_low") \
		else bool(_target.get("low"))
	return _target.global_position + Vector3.UP * (LOW_EYE if low else EYE)


func _place(delta: float) -> void:
	var free := _free_part()
	_reach = free if free < _reach else lerpf(_reach, free, 1.0 - exp(-EASE_RATE * delta))
	global_transform = Transform3D(
		Basis.from_euler(Vector3(-deg_to_rad(TILT), _yaw, 0.0)), behind(_pivot, _yaw, _reach))


## 벽에 막히지 않고 물러날 수 있는 정도(0~1).
func _free_part() -> float:
	if not is_inside_tree():
		return 1.0
	var to := behind(_pivot, _yaw)
	var gap := _pivot.distance_to(to)
	var query := PhysicsRayQueryParameters3D.create(
		_pivot, _pivot + (to - _pivot) * (1.0 + WALL_GAP / gap), WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 1.0
	return clampf((_pivot.distance_to(hit["position"]) - WALL_GAP) / gap, 0.0, 1.0)
