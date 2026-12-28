extends Node3D
## 수류탄. 던진 순간의 위치와 방향만 주고받고, 서버와 각 클라이언트가 같은 규칙으로 궤적을 계산한다.
## 피해는 판정 권한이 있는 쪽만 계산한다(exploded 신호를 받아 처리).

## 터졌을 때. owner_id는 던진 사람, at은 터진 자리, kind는 "frag" 또는 "flash".
signal exploded(owner_id: int, at: Vector3, kind: String)

const Effects := preload("res://game/fx/effects.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const SOUND := preload("res://game/audio/sfx/explosion.ogg")
const FLASH_SOUND := preload("res://game/audio/sfx/flashbang.ogg")
## 땅이나 벽에 튈 때 나는 쇳소리. 이 속도(m/s)보다 느리게 부딪히면 내지 않는다.
const BOUNCE_SOUND := preload("res://game/audio/sfx/bounce.ogg")
const BOUNCE_SOUND_SPEED := 1.5
## 던지는 힘. 눈높이에서 정면으로 던지면 17 m쯤, 20도 위로 32 m쯤, 가장 멀리(40도쯤) 39 m쯤
## 날아가 처음 땅에 닿는다(Warzone 수류탄이 약 30 m, 튀어서 50 m까지 가는 것을 맵 크기에 맞춰 줄였다).
const THROW_SPEED := 20.0
## 조준 방향보다 조금 위로 던져 포물선을 만든다.
const THROW_LIFT := 4.0
const GRAVITY := 14.0
## 손을 놓은 뒤 터질 때까지. 가장 멀리 던져도(약 2.5초) 땅에 닿은 뒤 터진다.
## 버튼을 누르고 있던 만큼(GrenadeThrow.cooked) 짧아진다.
const FUSE := GrenadeThrow.FUSE
## 던진 자리: 눈에서 시선 방향으로 이만큼 앞.
const HAND_REACH := 0.4
## 가장 멀리 날아가는 던지기 각도(라디안, 약 40도). 이보다 위로 던지면 오히려 덜 간다.
const BEST_PITCH := 0.7
## 벽과 바닥에 튈 때 남는 속도 비율.
const BOUNCE := 0.38
const RADIUS := 6.5
const MAX_DAMAGE := 150.0
## 이 거리 안에서는 피해가 줄지 않는다.
const FULL_DAMAGE_RADIUS := 1.2
const BODY_RADIUS := 0.07
const PER_LIFE := 2
## 섬광탄: 목숨당 개수, 더 짧은 신관, 효과가 미치는 거리, 완전히 맞았을 때 눈이 머는 시간(초).
const FLASH_PER_LIFE := 1
const FLASH_FUSE := 1.8
const FLASH_RADIUS := 22.0
const FLASH_TIME := 4.0
## 이 거리(m) 안의 위험한 수류탄은 화면에 방향을 알려 준다.
const WARN_RANGE := 7.0

## 화면 주인의 팀과 번호. 같은 팀이 던진 수류탄은 다치지 않으므로 알리지 않는다.
static var viewer_team := -1
static var viewer_id := 0

## 날아가는 수류탄. 각 항목은 [던진 사람, 노드, 속도, 남은 시간, 종류, 던진 팀].
var _live: Array = []
var _meshes := {}


func _init() -> void:
	add_to_group(&"grenades")


## 거리(m)에 따른 폭발 피해. 가까우면 최대, 반경 끝에서 0.
static func damage_at(distance: float) -> float:
	if distance >= RADIUS:
		return 0.0
	var falloff := inverse_lerp(RADIUS, FULL_DAMAGE_RADIUS, maxf(distance, FULL_DAMAGE_RADIUS))
	return MAX_DAMAGE * falloff


## 눈높이에서 pitch(라디안, 위가 +) 방향으로 던졌을 때, 눈보다 height(m)만큼 높은 곳(아래면 음수)에
## 처음 닿을 때까지의 수평 거리. 닿지 못하면(너무 높은 곳) 0.
static func carry(pitch: float, height: float) -> float:
	var forward := THROW_SPEED * cos(pitch)
	var rise := THROW_SPEED * sin(pitch) + THROW_LIFT
	var drop := height - HAND_REACH * sin(pitch)
	var root := rise * rise - 2.0 * GRAVITY * drop
	if root < 0.0:
		return 0.0
	return HAND_REACH * cos(pitch) + forward * (rise + sqrt(root)) / GRAVITY


## 수평 distance(m), 높이 차 height(m, 눈 기준) 떨어진 곳에 떨어뜨리려면 조준할 각도(낮은 쪽 해).
## 너무 멀면 가장 멀리 가는 각도. 봇이 수류탄을 겨눌 때 쓴다.
static func launch_pitch(distance: float, height: float) -> float:
	var low := -1.2
	var high := BEST_PITCH
	if carry(high, height) <= distance:
		return high
	for step in 30:
		var middle := (low + high) * 0.5
		if carry(middle, height) < distance:
			low = middle
		else:
			high = middle
	return (low + high) * 0.5


## cooked는 손에서 탄 신관(초). team은 던진 사람의 팀(모르면 -1, 누구에게나 위험하다고 본다).
func throw(
	owner_id: int, origin: Vector3, direction: Vector3, kind := "frag", cooked := 0.0, team := -1
) -> void:
	var body := MeshInstance3D.new()
	body.mesh = _mesh_for(kind)
	# 이 노드는 늘 원점에 있다.
	body.position = origin + direction * HAND_REACH
	add_child(body)
	var fuse := FLASH_FUSE if kind == "flash" else FUSE - cooked
	var velocity := direction * THROW_SPEED + Vector3.UP * THROW_LIFT
	_live.append([owner_id, body, velocity, fuse, kind, team])


## at에 있는 화면 주인을 다치게 할 수 있는 가까운 세열 수류탄: [[위치, 터지기까지 남은 시간], ...].
func threats(at: Vector3) -> Array:
	var found: Array = []
	for item: Array in _live:
		var where: Vector3 = (item[1] as Node3D).position
		var ally := int(item[5]) == viewer_team and viewer_team >= 0 and int(item[0]) != viewer_id
		if str(item[4]) == "frag" and not ally and where.distance_to(at) < WARN_RANGE:
			found.append([where, float(item[3])])
	return found


## 수류탄은 짙은 녹색 공, 섬광탄은 밝은 회색 원통.
func _mesh_for(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var material := StandardMaterial3D.new()
	material.roughness = 0.6
	var mesh: PrimitiveMesh
	if kind == "flash":
		var can := CylinderMesh.new()
		can.top_radius = BODY_RADIUS * 0.75
		can.bottom_radius = BODY_RADIUS * 0.75
		can.height = BODY_RADIUS * 2.6
		material.albedo_color = Color(0.72, 0.74, 0.76)
		material.metallic = 0.6
		mesh = can
	else:
		var ball := SphereMesh.new()
		ball.radius = BODY_RADIUS
		ball.height = BODY_RADIUS * 2.4
		material.albedo_color = Color(0.16, 0.2, 0.13)
		mesh = ball
	mesh.material = material
	_meshes[kind] = mesh
	return mesh


func count() -> int:
	return _live.size()


## 날아가던 것을 터뜨리지 않고 치운다(판이나 맵이 바뀔 때).
func clear() -> void:
	for item: Array in _live:
		(item[1] as Node).queue_free()
	_live.clear()


## 날아가거나 구르는 세열 수류탄의 위치와 던진 사람: [[위치, id], ...]. 봇이 피하는 데 쓴다.
func live() -> Array:
	var frags := _live.filter(func(item: Array) -> bool: return str(item[4]) == "frag")
	return frags.map(func(item: Array) -> Array: return [item[1].global_position, item[0]])


## 한 틱 진행한다. 세션이 물리 틱마다 부른다(일시 정지 중에는 부르지 않는다).
func tick(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for item: Array in _live:
		var body: MeshInstance3D = item[1]
		var velocity: Vector3 = item[2]
		velocity.y -= GRAVITY * delta
		var from := body.global_position
		var to := from + velocity * delta
		# 맵 구조물(충돌 층 1)에만 부딪힌다. 사람은 통과한다.
		var reach := to + velocity.normalized() * BODY_RADIUS
		var query := PhysicsRayQueryParameters3D.create(from, reach, 1)
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and not (hit["collider"] is CharacterBody3D):
			var normal: Vector3 = hit["normal"]
			to = (hit["position"] as Vector3) + normal * BODY_RADIUS
			_clink(to, absf(velocity.dot(normal)))
			velocity = velocity.bounce(normal) * BOUNCE
			# 바닥에서 거의 멈췄으면 굴러다니지 않게 세운다.
			if normal.y > 0.7 and velocity.length() < 1.2:
				velocity = Vector3.ZERO
		body.global_position = to
		item[2] = velocity
		item[3] = float(item[3]) - delta
	for item: Array in _live.filter(func(entry: Array) -> bool: return float(entry[3]) <= 0.0):
		var body: MeshInstance3D = item[1]
		var at := body.global_position
		body.queue_free()
		_explode(at, str(item[4]))
		exploded.emit(int(item[0]), at, str(item[4]))
	_live = _live.filter(func(entry: Array) -> bool: return float(entry[3]) > 0.0)


func _explode(at: Vector3, kind: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = SOUND
	if kind == "flash":
		# 섬광탄: 하얀 섬광과 날카로운 파열음.
		Effects.flash_burst(self, at)
		audio.stream = FLASH_SOUND
	else:
		Effects.explosion(self, at)
		get_tree().call_group(&"blast_feel", &"feel_blast", at)
	audio.unit_size = 22.0
	audio.max_distance = 120.0
	audio.volume_db = 2.0
	add_child(audio)
	audio.global_position = at
	audio.play()
	audio.finished.connect(audio.queue_free)


## 튈 때의 쇳소리. 세게 부딪힐수록 크다(speed는 면에 수직인 속도, m/s).
func _clink(at: Vector3, speed: float) -> void:
	if speed < BOUNCE_SOUND_SPEED or DisplayServer.get_name() == "headless":
		return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = BOUNCE_SOUND
	audio.unit_size = 5.0
	audio.max_distance = 40.0
	audio.volume_db = clampf(linear_to_db(speed / 10.0), -18.0, 0.0)
	audio.pitch_scale = randf_range(0.92, 1.1)
	add_child(audio)
	audio.global_position = at
	audio.play()
	audio.finished.connect(audio.queue_free)
