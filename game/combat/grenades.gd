extends Node3D
## 던지는 장비 네 가지(game/match/field_kit.gd). 던진 순간의 위치와 방향만 주고받고, 서버와 각 클라이언트가
## 같은 규칙으로 궤적을 계산한다. 피해는 판정 권한이 있는 쪽만 계산한다(exploded 신호를 받아 처리).
## - frag: 튀고 구르다 터진다. 손에서 신관을 태울 수 있다.
## - sticky: 처음 닿은 벽이나 적에게 붙는다. 사람에게 붙는 것은 서버만 정하고(stuck 신호) 모두에게 알린다.
## - flash: 눈을 멀게 한다. smoke: 연기를 피운다(연기의 자리도 서버가 알려 준다, add_smoke).

## 터졌을 때. owner_id는 던진 사람, at은 터진 자리, kind는 위의 이름.
signal exploded(owner_id: int, at: Vector3, kind: String)
## 점착 폭탄이 사람(id)에게 붙었다. number는 던진 것의 번호, offset은 그 사람의 몸에서 본 자리.
signal stuck(number: int, id: int, offset: Vector3)

const Effects := preload("res://game/fx/effects.gd")
const GrenadeThrow := preload("res://game/combat/grenade_throw.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const SmokeField := preload("res://game/combat/smoke_field.gd")
const SmokeCloud := preload("res://game/fx/smoke_cloud.gd")
## 땅이나 벽에 튈 때 나는 쇳소리. 이 속도(m/s)보다 느리게 부딪히면 내지 않는다.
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
## 이 거리(m) 안에서는 피해가 줄지 않는다. 체력 100인 사람은 가슴에서 3.5 m 안이면 한 번에 쓰러진다. 신관을 태워
## 발밑에 던진 것은 맞고, 그냥 던진 것은 경고를 보고 달아날 수 있는 만큼이다(docs/decisions.md).
const FULL_DAMAGE_RADIUS := 2.0
const BODY_RADIUS := 0.07
const PER_LIFE := 2
## 섬광탄: 목숨당 개수, 더 짧은 신관, 효과가 미치는 거리, 완전히 맞았을 때 눈이 머는 시간(초).
const FLASH_PER_LIFE := 1
const FLASH_FUSE := 1.8
const FLASH_RADIUS := 22.0
const FLASH_TIME := 4.0
## 점착 폭탄: 늘 같은 신관(초), 좁은 폭발, 던진 직후 자기 몸이나 옆 사람에게 붙지 않는 시간(초).
const STICKY_FUSE := 2.0
const STICKY_RADIUS := 5.0
const STICKY_FULL_RADIUS := 1.2
const STICKY_ARM := 0.06
const SMOKE_FUSE := 1.3
## 벽 곁에서 터진 연기를 트인 쪽으로 옮기는 한도(m).
const SMOKE_PUSH := 2.0
## 다치게 하는 것들.
const DEADLY := ["frag", "sticky"]
## 이 거리(m) 안의 위험한 수류탄은 화면에 방향을 알려 준다.
const WARN_RANGE := 7.0

## 화면 주인의 팀과 번호. 같은 팀이 던진 수류탄은 다치지 않으므로 알리지 않는다.
static var viewer_team := -1
static var viewer_id := 0

## 연기 덩이들(봇의 눈과 조준 보조가 묻는다).
var smoke := SmokeField.new()
## 점착 폭탄이 붙을 수 있는 몸: 판정하는 쪽만 넣는다. 부르면 [[id, 발 위치, 낮은 자세인지, 팀], ...].
var bodies: Callable
## 붙은 사람의 몸(id를 주면 노드, 없거나 쓰러졌으면 null). 어느 쪽 화면에서나 쓴다.
var body_of: Callable

var _live: Array[Thrown] = []
var _meshes := {}


## 날아가거나 붙어 있는 것 하나.
class Thrown:
	extends RefCounted
	var number := 0
	var owner := 0
	var team := -1
	var kind := ""
	var node: MeshInstance3D
	var velocity := Vector3.ZERO
	var fuse := 0.0
	var age := 0.0
	## 벽에 붙었는지와, 붙은 사람의 id(없으면 0), 그 사람의 몸에서 본 자리.
	var fixed := false
	var carrier := 0
	var offset := Vector3.ZERO


func _init() -> void:
	add_to_group(&"grenades")


## 거리(m)에 따른 폭발 피해. 가까우면 최대, 반경 끝에서 0. 점착 폭탄은 반경이 좁다(공습은 수류탄과 같다).
static func damage_at(distance: float, kind := "frag") -> float:
	var reach := STICKY_RADIUS if kind == "sticky" else RADIUS
	var full := STICKY_FULL_RADIUS if kind == "sticky" else FULL_DAMAGE_RADIUS
	if distance >= reach:
		return 0.0
	return MAX_DAMAGE * inverse_lerp(reach, full, maxf(distance, full))


## 던진 뒤 터질 때까지(초). cooked는 손에서 탄 신관.
static func fuse_of(kind: String, cooked := 0.0) -> float:
	match kind:
		"flash":
			return FLASH_FUSE
		"smoke":
			return SMOKE_FUSE
		"sticky":
			return STICKY_FUSE
	return FUSE - cooked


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


## 같은 던지기가 처음 땅에 닿을 때까지의 시간(초). 닿지 못하면 0.
static func flight_time(pitch: float, height: float) -> float:
	var rise := THROW_SPEED * sin(pitch) + THROW_LIFT
	var root := rise * rise - 2.0 * GRAVITY * (height - HAND_REACH * sin(pitch))
	return (rise + sqrt(root)) / GRAVITY if root >= 0.0 else 0.0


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
## number는 던진 것의 번호(붙은 것을 알릴 때 쓴다. 서버가 정한다).
func throw(
	owner_id: int, origin: Vector3, direction: Vector3, kind := "frag", cooked := 0.0, team := -1,
	number := 0
) -> void:
	var item := Thrown.new()
	item.number = number
	item.owner = owner_id
	item.team = team
	item.kind = kind
	item.fuse = fuse_of(kind, cooked)
	item.velocity = direction * THROW_SPEED + Vector3.UP * THROW_LIFT
	item.node = MeshInstance3D.new()
	item.node.mesh = _mesh_for(kind)
	# 이 노드는 늘 원점에 있다.
	item.node.position = origin + direction * HAND_REACH
	add_child(item.node)
	_live.append(item)
	if owner_id != viewer_id:
		WorldSound.at(self, "throw", origin)


## 서버가 알려 온 것: number번 점착 폭탄이 그 사람에게 붙었다.
func stick(number: int, id: int, offset: Vector3) -> void:
	for item: Thrown in _live:
		if item.number == number:
			_attach(item, id, offset)


## 연기를 피운다. age는 이미 지난 시간(늦게 들어온 사람).
func add_smoke(at: Vector3, age := 0.0) -> void:
	var number := smoke.add(at, age)
	if DisplayServer.get_name() == "headless":
		return
	var cloud := SmokeCloud.new()
	cloud.setup(smoke, number, at, age)
	add_child(cloud)
	if age <= 0.0:
		WorldSound.at(self, "smoke_pop", at)


## 연기가 벽을 덜 뚫도록 at에서 트인 쪽으로 조금 옮긴 자리. 연기의 자리를 정하는 쪽만 부른다.
func roomiest(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := SmokeField.center_of(at)
	var push := Vector3.ZERO
	for turn in 8:
		var way := Vector3.RIGHT.rotated(Vector3.UP, turn * TAU / 8.0)
		var query := PhysicsRayQueryParameters3D.create(from, from + way * SmokeField.RADIUS, 1)
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			push -= way * (SmokeField.RADIUS - from.distance_to(hit["position"])) * 0.4
	push = push.limit_length(SMOKE_PUSH)
	var query := PhysicsRayQueryParameters3D.create(from, from + push, 1)
	return at if push.length() < 0.1 or not space.intersect_ray(query).is_empty() else at + push


## at에 있는 화면 주인을 다치게 할 수 있는 가까운 것: [[위치, 터지기까지 남은 시간], ...].
func threats(at: Vector3) -> Array:
	var found: Array = []
	for item: Thrown in _live:
		var ally := item.team == viewer_team and viewer_team >= 0 and item.owner != viewer_id
		if item.kind in DEADLY and not ally and item.node.position.distance_to(at) < WARN_RANGE:
			found.append([item.node.position, item.fuse])
	return found


## 수류탄은 짙은 녹색 공, 섬광탄은 밝은 회색 원통, 연막탄은 짙은 녹색 원통, 점착 폭탄은 벽에 붙은 것이
## 눈에 띄게 붉은 불이 켜진 검은 공.
func _mesh_for(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var material := StandardMaterial3D.new()
	material.roughness = 0.6
	var mesh: PrimitiveMesh
	if kind in ["flash", "smoke"]:
		var can := CylinderMesh.new()
		can.top_radius = BODY_RADIUS * 0.75
		can.bottom_radius = BODY_RADIUS * 0.75
		can.height = BODY_RADIUS * 2.6
		material.albedo_color = Color(0.72, 0.74, 0.76) if kind == "flash" else Color(0.3, 0.36, 0.28)
		material.metallic = 0.6
		mesh = can
	else:
		var ball := SphereMesh.new()
		ball.radius = BODY_RADIUS
		ball.height = BODY_RADIUS * 2.4
		material.albedo_color = Color(0.16, 0.2, 0.13)
		if kind == "sticky":
			ball.height = BODY_RADIUS * 2.0
			material.albedo_texture = _sticky_skin()
			material.albedo_color = Color.WHITE
			material.emission_enabled = true
			material.emission_texture = material.albedo_texture
			material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			material.emission = Color(1.0, 0.12, 0.05)
		mesh = ball
	mesh.material = material
	_meshes[kind] = mesh
	return mesh


## 점착 폭탄의 겉: 거친 검은 천에, 둘레를 따라 붉은 불 넷.
static func _sticky_skin() -> Texture2D:
	var image := Image.create(32, 16, false, Image.FORMAT_RGB8)
	for x in 32:
		for y in 16:
			var weave := 0.07 + 0.05 * float((x + y) % 2)
			var lamp := x % 8 in [3, 4] and y in [7, 8]
			image.set_pixel(x, y, Color(1.0, 0.16, 0.06) if lamp else Color(weave, weave, weave * 0.9))
	return ImageTexture.create_from_image(image)


func count() -> int:
	return _live.size()


## 날아가던 것과 연기를 치운다(판이나 맵이 바뀔 때).
func clear() -> void:
	for item: Thrown in _live:
		item.node.queue_free()
	_live.clear()
	smoke.clear()


## 다치게 하는 것들의 위치와 던진 사람: [[위치, id], ...]. 봇이 피하는 데 쓴다.
func live() -> Array:
	var found: Array = []
	for item: Thrown in _live:
		if item.kind in DEADLY:
			found.append([item.node.position, item.owner])
	return found


## 한 틱 진행한다. 세션이 물리 틱마다 부른다(일시 정지 중에는 부르지 않는다).
func tick(delta: float) -> void:
	smoke.tick(delta)
	if _live.is_empty():
		return
	for item: Thrown in _live:
		item.age += delta
		item.fuse -= delta
		if item.carrier != 0:
			_ride(item)
		elif not item.fixed:
			_fly(item, delta)
	var burst := _live.filter(func(item: Thrown) -> bool: return item.fuse <= 0.0)
	_live = _live.filter(func(item: Thrown) -> bool: return item.fuse > 0.0)
	for item: Thrown in burst:
		var at := item.node.position
		item.node.queue_free()
		_explode(at, item.kind)
		exploded.emit(item.owner, at, item.kind)


func _fly(item: Thrown, delta: float) -> void:
	var velocity := item.velocity
	velocity.y -= GRAVITY * delta
	var from := item.node.position
	var to := from + velocity * delta
	if item.kind == "sticky" and bodies.is_valid() and item.age > STICKY_ARM:
		var caught := _caught(item, from, to)
		if not caught.is_empty():
			var body: Node3D = body_of.call(caught[0])
			if body != null:
				_attach(item, caught[0], body.global_transform.affine_inverse() * (caught[1] as Vector3))
				stuck.emit(item.number, item.carrier, item.offset)
				return
	# 맵 구조물(충돌 층 1)에만 부딪힌다. 사람은 통과한다.
	var reach := to + velocity.normalized() * BODY_RADIUS
	var query := PhysicsRayQueryParameters3D.create(from, reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and not (hit["collider"] is CharacterBody3D):
		var normal: Vector3 = hit["normal"]
		to = (hit["position"] as Vector3) + normal * BODY_RADIUS
		item.fixed = item.kind == "sticky"
		if item.fixed:
			WorldSound.at(self, "sticky", to)
		else:
			_clink(to, absf(velocity.dot(normal)))
		velocity = velocity.bounce(normal) * BOUNCE
		# 바닥에서 거의 멈췄으면 굴러다니지 않게 세운다.
		if item.fixed or (normal.y > 0.7 and velocity.length() < 1.2):
			velocity = Vector3.ZERO
	item.node.position = to
	item.velocity = velocity


## 점착 폭탄이 이번 틱에 지나는 길에 처음 닿는 적: [id, 닿은 자리]. 없으면 빈 목록.
func _caught(item: Thrown, from: Vector3, to: Vector3) -> Array:
	var best: Array = []
	var nearest := from.distance_to(to) + BODY_RADIUS
	var way := (to - from).normalized()
	for body: Array in bodies.call():
		if int(body[0]) == item.owner or (item.team >= 0 and int(body[3]) == item.team):
			continue
		var distance: float = HitMath.player_hit(from, way, body[1], body[2])[0]
		if distance >= 0.0 and distance < nearest:
			nearest = distance
			best = [int(body[0]), from + way * distance]
	return best


func _attach(item: Thrown, id: int, offset: Vector3) -> void:
	item.carrier = id
	item.offset = offset
	item.velocity = Vector3.ZERO
	_ride(item)
	WorldSound.at(self, "sticky", item.node.position)


## 붙은 사람을 따라간다. 그 사람이 쓰러졌거나 나갔으면 마지막 자리에 남는다.
func _ride(item: Thrown) -> void:
	var body: Node3D = body_of.call(item.carrier) if body_of.is_valid() else null
	if body == null:
		item.carrier = 0
		item.fixed = true
		return
	item.node.position = body.global_transform * item.offset


func _explode(at: Vector3, kind: String) -> void:
	# 연기는 여기서 피우지 않는다. 자리를 정하는 쪽(서버)이 add_smoke를 부른다.
	if DisplayServer.get_name() == "headless" or kind == "smoke":
		return
	if kind == "flash":
		# 섬광탄: 하얀 섬광과 날카로운 파열음.
		Effects.flash_burst(self, at)
	else:
		Effects.explosion(self, at)
		get_tree().call_group(&"blast_feel", &"feel_blast", at)
	WorldSound.at(self, "flashbang" if kind == "flash" else "explosion", at)


## 튈 때의 쇳소리. 세게 부딪힐수록 크다(speed는 면에 수직인 속도, m/s).
func _clink(at: Vector3, speed: float) -> void:
	if speed >= BOUNCE_SOUND_SPEED:
		WorldSound.at(self, "bounce", at, clampf(linear_to_db(speed / 10.0), -18.0, 0.0))
