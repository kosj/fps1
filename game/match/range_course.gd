extends Node
## 사격장에서만 붙는 노드. 플레이어가 해 본 조작을 세어 단계 카드(drill_card.gd)에 알리고, 던진 수류탄을
## 실제로 날려 과녁을 맞히며, 다 쓴 수류탄을 채워 준다. 카드의 START MATCH는 그대로 세션에 넘긴다.
## 경기의 판정(session_combat.gd)은 참가자끼리만 다루므로 과녁은 여기서 다룬다.

signal start_requested

const Grenades := preload("res://game/combat/grenades.gd")
const TargetDummy := preload("res://game/combat/target_dummy.gd")
const DrillCard := preload("res://game/ui/hud/drill_card.gd")
const OWNER := 1
## 수류탄을 다 쓴 뒤 다시 채울 때까지(초).
const REFILL_WAIT := 3.0
## 폭발이 닿는지 재는 과녁의 가슴 높이(m)와, 벽이 막는지 보는 충돌 층.
const CHEST := 1.1
const WALLS := 1
## 이만큼 정조준하면 했다고 본다.
const AIMED := 0.9

var card := DrillCard.new()

var _player
var _grenades: Grenades
var _dummies: Array = []
var _seen := {"walked": 0.0, "turned": 0.0}
var _last_look := Vector2.ZERO
var _refill := 0.0
## 폭발로 맞힌 것은 쏜 것으로 세지 않는다.
var _blasting := false


func _init(player, grenades: Grenades, map: Node) -> void:
	_player = player
	_grenades = grenades
	_dummies = map.get_children().filter(func(node: Node) -> bool: return node is TargetDummy)


func _ready() -> void:
	_player.hud.drill = card
	card.start_requested.connect(start_requested.emit)
	_player.grenade_thrown.connect(_on_thrown)
	_player.weapon.reload_started.connect(func(_seconds: float) -> void: _seen["reload"] = true)
	_grenades.exploded.connect(_on_exploded)
	for dummy: TargetDummy in _dummies:
		dummy.damaged.connect(func(_amount: float, _headshot: bool, _killed: bool) -> void:
			if not _blasting:
				_seen["fire"] = true)
	_last_look = _look()


func _physics_process(delta: float) -> void:
	if _player.input_active():
		var now := _look()
		_seen["walked"] += _player.horizontal_speed() * delta
		_seen["turned"] += absf(angle_difference(_last_look.x, now.x)) + absf(now.y - _last_look.y)
		_last_look = now
		if _player.weapon.aim_blend > AIMED:
			_seen["aim"] = true
		if _player.is_low():
			_seen["slide"] = true
	card.follow(_seen, delta)
	if _player.grenades + _player.flashes > 0:
		_refill = REFILL_WAIT
		return
	_refill -= delta
	if _refill <= 0.0:
		_player.grenades = _player.frags_per_life
		_player.flashes = _player.flashes_per_life


func _look() -> Vector2:
	return Vector2(_player.rotation.y, _player.view_pitch)


func _on_thrown(from: Vector3, to: Vector3, kind: String, cooked: float) -> void:
	_seen["throw"] = true
	_grenades.throw(OWNER, from, to, kind, cooked)


func _on_exploded(_owner: int, at: Vector3, kind: String) -> void:
	if kind == "smoke":
		# 경기에서는 서버(session_combat.gd)가 정하는 자리다.
		_grenades.add_smoke(_grenades.roomiest(at))
	if kind not in Grenades.DEADLY:
		return
	for dummy: TargetDummy in _dummies:
		var chest := dummy.global_position + Vector3.UP * CHEST
		var amount := Grenades.damage_at(at.distance_to(chest), kind)
		if amount <= 0.0 or not dummy.is_alive() or _is_blocked(dummy, at, chest):
			continue
		_blasting = true
		amount = minf(amount, dummy.health)
		_player.show_hit(false, dummy.apply_damage(amount, false), amount)
		_blasting = false


func _is_blocked(dummy: Node3D, from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.2, to, WALLS)
	return not dummy.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
