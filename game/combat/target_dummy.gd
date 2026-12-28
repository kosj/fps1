extends Node3D
## 사격 연습용 더미. 경기의 판정(hit_math.gd)과 같은 크기의 몸통과 머리를 갖고, 쓰러지면 잠시 뒤 다시 선다.

signal damaged(amount: float, headshot: bool, killed: bool)

const Hitbox := preload("res://game/combat/hitbox.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const MAX_HEALTH := 100.0
const RESPAWN_DELAY := 2.0
const BASE_COLOR := Color(0.85, 0.45, 0.2)
const HIT_COLOR := Color(1.0, 1.0, 1.0)

var health := MAX_HEALTH
var deaths := 0
var damage_taken := 0.0

var _respawn_left := 0.0
var _flash := 0.0
var _material := StandardMaterial3D.new()
var _parts: Array[StaticBody3D] = []


func _ready() -> void:
	_material.albedo_color = BASE_COLOR
	var neck := HitMath.STAND_HEIGHT - HitMath.HEAD_HEIGHT
	_add_part(0.0, neck, HitMath.BODY_RADIUS, false)
	_add_part(neck, HitMath.HEAD_HEIGHT, HitMath.HEAD_RADIUS, true)


func is_alive() -> bool:
	return health > 0.0


## 피해를 적용하고, 이 피해로 쓰러졌으면 true를 돌려준다.
func apply_damage(amount: float, headshot: bool) -> bool:
	if not is_alive():
		return false
	health = maxf(health - amount, 0.0)
	damage_taken += amount
	_flash = 1.0
	var killed := not is_alive()
	if killed:
		deaths += 1
		_respawn_left = RESPAWN_DELAY
		_set_standing(false)
	damaged.emit(amount, headshot, killed)
	return killed


func _physics_process(delta: float) -> void:
	if is_alive():
		return
	_respawn_left -= delta
	if _respawn_left <= 0.0:
		health = MAX_HEALTH
		_set_standing(true)


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 8.0, 0.0)
	_material.albedo_color = BASE_COLOR.lerp(HIT_COLOR, _flash)


func _set_standing(standing: bool) -> void:
	visible = standing
	for part in _parts:
		part.collision_layer = Hitbox.LAYER if standing else 0


## 바닥에서 bottom(m) 높이에 선 원기둥 하나.
func _add_part(bottom: float, height: float, radius: float, is_head: bool) -> void:
	var body := Hitbox.new()
	body.position = Vector3(0.0, bottom + height * 0.5, 0.0)
	body.is_head = is_head
	body.target = self
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.material = _material
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(mesh_instance)
	body.add_child(collision)
	add_child(body)
	_parts.append(body)
