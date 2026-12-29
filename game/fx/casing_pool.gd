extends Node3D
## 내 총이 뱉은 탄피와 탄띠 고리, 떨어뜨린 빈 탄창. 배출구에서 튀어나와 돌면서 날아가고, 바닥에서 튀다가 누워 몇 초
## 머물고 사라진다. 자리 수가 정해져 있어 가득 차면 가장 오래된 것을 치우고, 종류마다 멀티메시 하나로 그린다
## (노드를 새로 만들지 않는다). 모두 누워 있는 동안에는 아무것도 다시 쓰지 않는다.
## 바닥과 벽은 나올 때와 튈 때만 광선 몇 개로 찾아 두고(_survey), 나는 동안에는 물리 엔진을 부르지 않는다.
## 보이기만 하는 것이라 서버와 다른 사람에게는 없다.

enum { FREE, FLYING, LYING }

const Settings := preload("res://game/core/settings.gd")
const GunLook := preload("res://game/weapons/gun_look.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
const MODEL := "res://game/fx/casings/casings.glb"
const SKIN := "res://game/fx/casings/casings.jpg"
## 놋쇠가 비추는 둘레(총과 같은 그림). 총 꾸러미와 함께 늦게 오므로 길만 적는다.
const SKY := "res://game/weapons/models/gun_sky.jpg"
const SHADER := "res://game/fx/shaders/casing.gdshader"
## 종류마다 [메시 이름, 누웠을 때의 반지름(m), 튀는 정도, 바닥에 쓸리며 남는 빠르기의 몫].
const KINDS := {
	"556": ["case_556", 0.0048, 0.42, 0.62],
	"762": ["case_762", 0.0060, 0.40, 0.60],
	"9mm": ["case_9mm", 0.0050, 0.46, 0.62],
	"357": ["case_357", 0.0056, 0.42, 0.60],
	"12g": ["case_12g", 0.0112, 0.24, 0.50],
	"link": ["link_762", 0.0070, 0.30, 0.45],
	"mag": ["", 0.014, 0.18, 0.40],
}
const MOST := 26
const LOW_MOST := 8
## 바닥에 누워 있는 시간과 사라지는 시간(초).
const REST_TIME := 6.0
const LOW_REST_TIME := 2.0
const FADE := 0.5
## 이만큼(초) 지나거나 바닥에 닿으면 더는 총 앞에 겹쳐 그리지 않는다.
const HELD_TIME := 0.24
const GRAVITY := 9.8
## 튀어 오르는 빠르기(m/s)가 이보다 작으면 눕는다.
const STILL := 0.55
## 길을 살피는 토막의 수와 길이(초), 그 뒤 곧장 아래로 살피는 깊이(m), 바닥으로 치는 기울기(법선의 y).
const LEGS := 4
const LEG_TIME := 0.16
const DROP := 7.0
const FLOOR_SLOPE := 0.6
const WORLD_MASK := 1

static var _pool: Node3D

var _most := MOST
var _rest := REST_TIME
var _next := 0
var _names := PackedStringArray()
var _state := PackedByteArray()
var _at := PackedVector3Array()
var _speed := PackedVector3Array()
var _spin := PackedVector3Array()
var _age := PackedFloat32Array()
var _turn: Array[Quaternion] = []
## 떨어질 바닥과 부딪힐 벽: 법선과 원점에서의 거리. 벽이 없으면 거리가 음의 무한대다.
var _ground := PackedVector3Array()
var _ground_at := PackedFloat32Array()
var _wall := PackedVector3Array()
var _wall_at := PackedFloat32Array()
## 탄창은 멀티메시가 아니라 제 노드로 그린다: 칸 번호 → 노드.
var _nodes := {}
var _meshes := {}
var _changed := false
var _query := PhysicsRayQueryParameters3D.new()


## parent가 있는 화면의 탄피 모음. 없으면 만든다.
static func of(parent: Node) -> Node3D:
	if not parent.is_inside_tree():
		return null
	if is_instance_valid(_pool) and _pool.is_inside_tree():
		return _pool
	var home := parent.get_tree().current_scene
	_pool = new()
	_pool.name = "Casings"
	(home if home != null else parent.get_tree().root).add_child(_pool)
	return _pool


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	add_to_group(&"casings")
	resize(LOW_MOST if Settings.low_graphics() else MOST)
	_rest = LOW_REST_TIME if Settings.low_graphics() else REST_TIME
	_query.collision_mask = WORLD_MASK


func resize(most: int) -> void:
	_most = most
	_next = 0
	_names.resize(most)
	_state.resize(most)
	_at.resize(most)
	_speed.resize(most)
	_spin.resize(most)
	_age.resize(most)
	_turn.resize(most)
	_ground.resize(most)
	_ground_at.resize(most)
	_wall.resize(most)
	_wall_at.resize(most)


## 하나를 내보낸다. from은 배출구의 자리와 방향(월드, -Z가 총구 쪽), speed는 빠르기(월드 m/s), spin은 도는
## 빠르기(월드, 라디안/초). 바닥에 닿기까지의 시간(초)을 돌려준다.
func eject(kind: String, from: Transform3D, speed: Vector3, spin: Vector3) -> float:
	var slot := _take_slot()
	_names[slot] = kind
	_state[slot] = FLYING
	_at[slot] = from.origin
	_speed[slot] = speed
	_spin[slot] = spin
	_age[slot] = 0.0
	_turn[slot] = from.basis.get_rotation_quaternion()
	_ground[slot] = Vector3.UP
	_ground_at[slot] = -INF
	_wall_at[slot] = -INF
	var landing := _survey(slot)
	_changed = true
	set_process(true)
	return landing


## 다 쓴 탄창을 떨어뜨린다. 손에 있던 것과 같은 메시와 재질로, 바닥에서는 멀리서 보는 재질로 바꾼다.
func drop_magazine(mag: MeshInstance3D, data: Resource, speed: Vector3, spin: Vector3) -> void:
	var node := Node3D.new()
	var near := mag.duplicate() as MeshInstance3D
	near.transform = Transform3D.IDENTITY
	near.visible = true
	node.add_child(near)
	add_child(node)
	eject("mag", Transform3D(mag.global_basis.orthonormalized(),
		mag.global_transform * _middle(mag)), speed, spin)
	var slot := posmod(_next - 1, _most)
	node.set_meta("middle", _middle(mag))
	node.set_meta("data", data)
	_nodes[slot] = node
	_place_node(slot)


## 새것부터 차례로, 보이는 것들의 자리(월드). 움직임을 재는 도구가 읽는다.
func places() -> Array:
	var found: Array = []
	for back in _most:
		var slot := posmod(_next - 1 - back, _most)
		if _state[slot] != FREE:
			found.append(_at[slot])
	return found


func count() -> int:
	return _most - _state.count(FREE)


func _take_slot() -> int:
	var slot := _next
	_next = (_next + 1) % _most
	_release(slot)
	return slot


func _release(slot: int) -> void:
	_state[slot] = FREE
	_changed = true
	if _nodes.has(slot):
		(_nodes[slot] as Node3D).queue_free()
		_nodes.erase(slot)


## 지금의 빠르기로 날아갈 길(포물선)을 몇 토막으로 나눠 광선을 쏘아, 부딪힐 벽과 떨어질 바닥(상자 위도 바닥이다)을
## 찾는다. 바닥에 닿는 때(초)를 돌려준다. 장면 밖(테스트)에서는 아무것도 찾지 않는다.
func _survey(slot: int) -> float:
	if not is_inside_tree():
		return 0.0
	_wall_at[slot] = -INF
	_ground_at[slot] = -INF
	var start := _at[slot]
	var speed := _speed[slot]
	var last := start
	for leg in range(1, LEGS + 1):
		var time := leg * LEG_TIME
		var to := start + speed * time + Vector3.DOWN * 0.5 * GRAVITY * time * time
		var hit := _ray(last, to)
		last = to
		if hit.is_empty():
			continue
		var point: Vector3 = hit["position"]
		if (hit["normal"] as Vector3).y > FLOOR_SLOPE:
			return _set_ground(slot, hit, speed, start)
		_wall[slot] = hit["normal"]
		_wall_at[slot] = _wall[slot].dot(point)
		last = point + _wall[slot] * 0.06
		break
	return _set_ground(slot, _ray(last, last + Vector3.DOWN * DROP), speed, start)


func _set_ground(slot: int, hit: Dictionary, speed: Vector3, start: Vector3) -> float:
	if hit.is_empty():
		return 0.0
	_ground[slot] = hit["normal"]
	_ground_at[slot] = _ground[slot].dot(hit["position"])
	return fall_time(speed.y, start.y - (hit["position"] as Vector3).y)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	_query.from = from
	_query.to = to
	return get_world_3d().direct_space_state.intersect_ray(_query)


## 위로 up(m/s) 튀어 height(m) 아래의 바닥에 닿기까지(초).
static func fall_time(up: float, height: float) -> float:
	return (up + sqrt(maxf(up * up + 2.0 * GRAVITY * height, 0.0))) / GRAVITY


func _process(delta: float) -> void:
	advance(minf(delta, 0.05))


func advance(delta: float) -> void:
	var busy := false
	for slot in _most:
		if _state[slot] == FREE:
			continue
		busy = true
		_age[slot] += delta
		if _state[slot] == FLYING:
			_fly(slot, delta)
			_changed = true
		else:
			_lie(slot, delta)
	if _changed:
		_changed = false
		_write()
	if not busy:
		set_process(false)


func _fly(slot: int, delta: float) -> void:
	var speed := _speed[slot] + Vector3.DOWN * GRAVITY * delta
	var at := _at[slot] + speed * delta
	var radius := float(KINDS[_names[slot]][1])
	var spin := _spin[slot]
	if spin.length_squared() > 0.0001:
		_turn[slot] = (Quaternion(spin.normalized(), spin.length() * delta) * _turn[slot]).normalized()
	if _wall[slot].dot(at) - _wall_at[slot] < radius and speed.dot(_wall[slot]) < 0.0:
		speed = speed.bounce(_wall[slot]) * 0.4
		at += _wall[slot] * radius
		_spin[slot] = -spin * 0.6
	var normal := _ground[slot]
	var under := normal.dot(at) - _ground_at[slot] - radius
	if under < 0.0 and speed.dot(normal) < 0.0:
		at -= normal * under
		speed = _bounce(slot, speed, normal)
	elif _age[slot] > 3.0:
		_release(slot)
		return
	_speed[slot] = speed
	_at[slot] = at
	if under < 0.0 and _state[slot] == FLYING:
		# 상자 위에서 튀어 밖으로 떨어질 수도 있다: 튈 때마다 앞길을 다시 살핀다.
		_survey(slot)


## 바닥에 닿았다: 튀는 것은 줄고, 쓸리며 느려지고, 부딪힌 끝에 따라 아무렇게나 돈다.
func _bounce(slot: int, speed: Vector3, normal: Vector3) -> Vector3:
	var kind: Array = KINDS[_names[slot]]
	var hard := -speed.dot(normal)
	var along := (speed + normal * hard) * float(kind[3])
	var up := hard * float(kind[2]) * randf_range(0.7, 1.15)
	_age[slot] = maxf(_age[slot], HELD_TIME)
	if up < STILL:
		_state[slot] = LYING
		_age[slot] = 0.0
		_speed[slot] = along
		return along
	along += normal.cross(Vector3(randf() - 0.5, 0.0, randf() - 0.5)) * hard * 0.35
	var rolls := normal.cross(along) / maxf(float(kind[1]) * 5.0, 0.01)
	_spin[slot] = (rolls + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * hard * 14.0) \
		.limit_length(38.0)
	return along + normal * up


## 누운 뒤: 조금 미끄러져 구르다 옆으로 눕고, 시간이 다 되면 사라진다.
func _lie(slot: int, delta: float) -> void:
	var age := _age[slot]
	if age < 0.45:
		var ease := 1.0 - exp(-16.0 * delta)
		_turn[slot] = _turn[slot].slerp(_flat(slot), ease)
		_speed[slot] *= exp(-9.0 * delta)
		_at[slot] += _speed[slot] * delta
		_changed = true
	elif age > _rest:
		_changed = true
		if age > _rest + FADE:
			_release(slot)


## 바닥에 옆으로 누운 자세: 탄피는 긴 축이, 탄창은 넓은 면이 바닥과 나란하다.
func _flat(slot: int) -> Quaternion:
	var now := Basis(_turn[slot])
	var normal := _ground[slot]
	var up := now.y
	var lies := normal
	if _names[slot] == "mag":
		up = now.x
		lies = normal * (1.0 if up.dot(normal) >= 0.0 else -1.0)
	else:
		# 긴 축을 바닥에 눕히는 가장 짧은 회전.
		up = now.z
		lies = (up - normal * up.dot(normal)).normalized()
		if not lies.is_normalized():
			lies = normal.cross(Vector3.RIGHT).normalized()
	return Quaternion(up, lies) * _turn[slot]


func _left(slot: int) -> float:
	return clampf(1.0 - (_age[slot] - _rest) / FADE, 0.0, 1.0) if _state[slot] == LYING else 1.0


func _write() -> void:
	for made: MultiMeshInstance3D in _meshes.values():
		made.multimesh.visible_instance_count = 0
	for slot in _most:
		if _state[slot] == FREE:
			continue
		if _names[slot] == "mag":
			_place_node(slot)
			continue
		var shapes := _shapes(_names[slot]).multimesh
		var index := shapes.visible_instance_count
		shapes.visible_instance_count = index + 1
		shapes.set_instance_transform(index, Transform3D(Basis(_turn[slot]), _at[slot]))
		var held := float(_state[slot] == FLYING and _age[slot] < HELD_TIME)
		shapes.set_instance_custom_data(index, Color(held, _left(slot), 0.0, 0.0))
	for made: MultiMeshInstance3D in _meshes.values():
		made.visible = made.multimesh.visible_instance_count > 0


## 종류마다 하나인 멀티메시. 그 종류를 처음 쓸 때 만든다.
func _shapes(kind: String) -> MultiMeshInstance3D:
	if _meshes.has(kind):
		return _meshes[kind]
	var model := (load(MODEL) as PackedScene).instantiate()
	var part := model.find_child(KINDS[kind][0], true, false) as MeshInstance3D
	var shapes := MultiMesh.new()
	shapes.transform_format = MultiMesh.TRANSFORM_3D
	shapes.use_custom_data = true
	shapes.mesh = part.mesh
	shapes.instance_count = _most
	shapes.visible_instance_count = 0
	# 튀는 것마다 둘레를 다시 재지 않게 넉넉한 상자를 준다.
	shapes.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	model.free()
	var made := MultiMeshInstance3D.new()
	made.multimesh = shapes
	made.material_override = _brass()
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made)
	_meshes[kind] = made
	return made


## 싸우다 처음 쏠 때 멈칫하지 않게 미리 만든다.
func warm_up(kind: String) -> void:
	if KINDS.has(kind) and kind != "mag":
		_shapes(kind)


func _brass() -> ShaderMaterial:
	for made: MultiMeshInstance3D in _meshes.values():
		return made.material_override
	var material := ShaderMaterial.new()
	material.shader = load(SHADER)
	material.set_shader_parameter("skin", load(SKIN))
	material.set_shader_parameter("sky_map", load(SKY))
	return material


func _place_node(slot: int) -> void:
	var node: Node3D = _nodes.get(slot)
	if node == null:
		return
	var turned := Basis(_turn[slot])
	var middle: Vector3 = node.get_meta("middle")
	node.global_transform = Transform3D(turned, _at[slot] - turned * middle)
	var left := _left(slot)
	node.visible = left > 0.5
	if node.has_meta("data") and (_age[slot] >= HELD_TIME or _state[slot] == LYING):
		# 손에서 멀어졌다: 총 앞에 겹쳐 그리던 재질을 세상에 놓인 재질로 바꾼다.
		var data: Resource = node.get_meta("data")
		node.remove_meta("data")
		var shape := node.get_child(0) as MeshInstance3D
		for surface in shape.mesh.get_surface_count():
			shape.set_surface_override_material(surface, null)
		GunLook.dress(node, data, false, WeaponMastery.PLAIN)


static func _middle(mag: MeshInstance3D) -> Vector3:
	return mag.mesh.get_aabb().get_center()
