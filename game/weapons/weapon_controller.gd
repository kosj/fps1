extends Node
## 무기 처리. 입력(InputCmd)을 받아 고정 틱에서 WeaponState를 갱신하고 발사를 결정한다.
## 탄이 무엇을 맞혔는지는 resolve_shot에 맡긴다. 오프라인, 클라이언트 예측, 서버가 각자 다른 판정을 쓴다.
## 화면 연출(뷰모델, HUD, 소리)은 시그널을 받는 쪽에서 처리한다.

signal fired(kick_deg: Vector2)
## 탄이 벽에 맞았다(탄흔, 먼지, 소리).
signal impact(point: Vector3, normal: Vector3)
## 탄이 지나간 끝. 벽이 아니라 사람이나 하늘로 간 탄도 줄은 보여야 한다.
signal traced(to: Vector3)
## 한 번 쏜 탄(산탄은 여러 발)의 판정이 모두 끝났다. 산탄의 피해를 하나로 묶을 때 쓴다.
signal shot_resolved
signal hit_confirmed(headshot: bool, killed: bool, dealt: float)
signal ammo_changed(ammo: int, magazine_size: int)
signal reload_started(duration: float)
signal reload_finished
## 한 발씩 넣는 총에 한 발이 들어갔다.
signal shell_loaded
## 넣는 중에 쏴서 재장전이 끊겼다.
signal reload_stopped
signal dry_fired
signal weapon_changed(weapon: WeaponData)

const InputCmd := preload("res://game/player/input_cmd.gd")
const WeaponData := preload("res://game/weapons/weapon_data.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const Recoil := preload("res://game/weapons/recoil.gd")
const Armory := preload("res://game/weapons/armory.gd")
const WORLD_MASK := 1
## 월드(1)와 히트박스(4). 캐릭터 몸체 캡슐(2)은 맞히지 않는다.
const HIT_MASK := 5
## 아무것도 맞히지 않은 탄의 줄을 그리는 길이(m).
const OPEN_TRACE := 60.0
## 공중에서 정조준하면 남는 퍼짐의 비율과, 앉아 쏠 때 지향 사격 퍼짐에 곱하는 값.
const AIR_ADS_SHARE := 0.6
const CROUCH_STEADY := 0.75

## 지금 들고 있는 무기의 데이터와 상태.
var data: WeaponData
var state: WeaponState
var loadout: Array = []
var slot := 0
var recoil := Recoil.new()
## 0은 지향 사격, 1은 정조준.
var aim_blend := 0.0
var shots_fired := 0
var hits_landed := 0
## 발사된 탄의 판정을 맡는 함수. (origin: Vector3, direction: Vector3)를 받는다.
var resolve_shot: Callable

## 탄 규칙(커스텀 게임): "normal", "bottomless"(재장전 없음), "one"(한 발로 시작, 킬마다 한 발).
var ammo_rule := "normal"
var recoil_scale := 1.0
## 탄 퍼짐의 난수 씨앗. 서버가 목숨마다 새로 정해 알려 준다(같은 퍼짐이 매번 되풀이되지 않게).
var spread_seed := 0

var _player: CharacterBody3D
var _applied_recoil := Vector2.ZERO
## 아직 탄이 나가지 않은 당김이 있는지와, 손가락을 뗀 뒤에도 그것을 기억하는 남은 시간(초).
var _pull := false
var _pull_left := 0.0
var _states: Array = []
var _switch_left := 0.0
## 달리기를 멈춘 뒤 쏠 수 있을 때까지 남은 시간(초).
var _sprint_left := 0.0
## 퍼짐 난수에 쓰는 발사 번호. 온라인에서는 입력 번호를 써서, 탄 수가 어긋나도 서버와 같은 자리에 박힌다.
var _shot_token := 0
## 이번에 쏜 탄 가운데 맞은 것(사격장): [준 피해(0이면 못 맞힘), 헤드샷, 쓰러짐].
var _shot_hit := [0.0, false, false]


func setup(player: CharacterBody3D, weapons: Array) -> void:
	_player = player
	loadout = weapons
	resolve_shot = resolve_offline
	reset()


## 로드아웃을 바꾼다(리스폰 때). 탄창을 채우고 첫 칸(주무기)을 든다.
func set_loadout(weapons: Array) -> void:
	loadout = weapons
	slot = 0
	reset()


## 들고 있는 무기의 번호(game/weapons/armory.gd). 다른 플레이어에게 어떤 총을 보여 줄지 정한다.
func weapon_id() -> int:
	return maxi(Armory.id_of(data), 0)


## 모든 무기의 탄창을 채우고 상태를 처음으로 되돌린다(리스폰). 들고 있던 슬롯은 유지한다.
func reset() -> void:
	_states.clear()
	for index in loadout.size():
		var made := WeaponState.new(loadout[index], spread_seed + index + 1)
		if ammo_rule == "one":
			made.ammo = mini(1, made.ammo)
		_states.append(made)
	aim_blend = 0.0
	_forget_pull()
	_switch_left = 0.0
	_sprint_left = 0.0
	recoil.reset()
	_applied_recoil = Vector2.ZERO
	_select(clampi(slot, 0, loadout.size() - 1))


## 한 발 규칙에서 킬을 냈을 때 탄 한 발을 준다.
func grant_round() -> void:
	state.ammo += 1
	ammo_changed.emit(state.ammo, data.magazine_size)


## 모든 무기의 탄창을 채운다(보급 킬스트릭). 하던 재장전은 화면과 어긋나지 않게 끝까지 한다.
func fill_magazines() -> void:
	for made: WeaponState in _states:
		made.ammo = maxi(made.ammo, made.data.magazine_size)
	ammo_changed.emit(state.ammo, data.magazine_size)


## 서버와 어긋난 만큼 탄을 고친다(Prediction.reconcile_kit). 이미 탄창을 다 채운 재장전은 그대로 둔다.
func shift_ammo(by: int) -> void:
	state.ammo = maxi(state.ammo + by, 0)
	ammo_changed.emit(state.ammo, data.magazine_size)


## 무기 칸 하나에 남은 탄. 없는 칸이면 0.
func ammo_in(index: int) -> int:
	return _states[index].ammo if index < _states.size() else 0


func is_switching() -> bool:
	return _switch_left > 0.0


## 지금 쏘면 조준점에서 벗어날 수 있는 각도(도). 뛰어오르면 크게 벌어지고, 지향 사격은 이어 쏠수록 벌어지며,
## 앉으면 조금 준다.
func current_spread_deg() -> float:
	if data == null:
		return 0.0
	var speed_ratio := clampf(_player.horizontal_speed() / 7.5, 0.0, 1.0)
	var hip := data.hip_spread_deg + data.move_spread_deg * speed_ratio
	hip += data.hip_bloom_deg * state.bloom()
	if _player.is_low():
		hip *= CROUCH_STEADY
	var spread := lerpf(hip, data.ads_spread_deg, aim_blend)
	if not _player.is_on_floor():
		spread += data.air_spread_deg * lerpf(1.0, AIR_ADS_SHARE, aim_blend)
	return spread


## 산탄이 조준점 둘레로 퍼지는 각도(도). 한 발씩 나가는 총은 0.
func pellet_spread_deg() -> float:
	if data == null or data.pellets <= 1:
		return 0.0
	return lerpf(data.pellet_spread_deg, data.ads_pellet_spread_deg, aim_blend)


## 플레이어가 시선을 change(도, x: 오른쪽이 +, y: 위가 +)만큼 돌렸다. 반동을 누른 몫은 다시 돌아오지 않는다.
func counter_recoil(change: Vector2) -> void:
	_applied_recoil -= recoil.absorb(change)


## 한 틱 진행한다. pressed는 이번 틱에 새로 눌린 버튼 비트.
func tick(cmd: InputCmd, pressed: int, delta: float) -> void:
	var wanted := clampi(cmd.weapon, 0, loadout.size() - 1)
	if wanted != slot:
		state.cancel_reload()
		_select(wanted)
		_switch_left = data.swap_time
		aim_blend = 0.0
		_forget_pull()
	_switch_left = maxf(_switch_left - delta, 0.0)
	_sprint_left = data.sprint_out if _player.is_sprinting() else maxf(_sprint_left - delta, 0.0)
	var can_use: bool = not _player.blocks_weapon() and _switch_left <= 0.0
	var wants_aim := can_use and cmd.has(InputCmd.AIM)
	var aim_target := 1.0 if wants_aim else 0.0
	aim_blend = move_toward(aim_blend, aim_target, delta / maxf(data.ads_time, 0.01))

	_tick_reload(delta)
	if (pressed & InputCmd.RELOAD) != 0:
		_reload()

	_tick_pull(cmd, pressed, delta)
	# 달리다 쏘면 총을 바로잡는 동안(sprint_out) 기다렸다가 나간다. 누르고 있으면 잊지 않는다.
	var held := cmd.has(InputCmd.FIRE) and data.automatic
	if data.blade or not can_use or _sprint_left > 0.0 or not (held or _pull):
		return
	if state.can_fire():
		_pull = false
		_fire(cmd)
	elif state.ammo == 0 and state.phase == WeaponState.Phase.READY:
		if _pull:
			dry_fired.emit()
		_pull = false
		_reload()


## 방아쇠를 당긴 것을 기억한다. 연사 간격이나 재장전이 끝나기 조금 전에 누른 것도 버리지 않고 쏠 수 있는
## 첫 틱에 나간다(한 번 당기면 한 발). 누르고 있는 동안에는 잊지 않고, 떼면 fire_buffer만큼만 기억한다.
## 총을 바로잡는 동안(sprint_out)에는 그 시간이 줄지 않는다. 다시 달리면 잊는다.
func _tick_pull(cmd: InputCmd, pressed: int, delta: float) -> void:
	if (pressed & InputCmd.FIRE) != 0:
		_pull = true
		_pull_left = data.fire_buffer
	elif not _pull or _player.is_sprinting():
		_forget_pull()
	elif not cmd.has(InputCmd.FIRE) and _sprint_left <= 0.0:
		_pull_left -= delta
		_pull = _pull_left > 0.0


func _forget_pull() -> void:
	_pull = false
	_pull_left = 0.0


func _tick_reload(delta: float) -> void:
	var before := state.ammo
	var finished := state.update(delta)
	if state.ammo != before:
		ammo_changed.emit(state.ammo, data.magazine_size)
		if data.loads_shells():
			shell_loaded.emit()
	if finished:
		reload_finished.emit()


## 월드에 광선을 쏴 결과를 돌려준다. 맞은 것이 없으면 빈 딕셔너리.
func world_ray(origin: Vector3, direction: Vector3, mask: int) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * data.max_range)
	query.exclude = [_player.get_rid()]
	query.collision_mask = mask
	return _player.get_world_3d().direct_space_state.intersect_ray(query)


## 오프라인 판정: 물리 광선으로 더미 같은 피해 대상을 직접 맞힌다.
func resolve_offline(origin: Vector3, direction: Vector3) -> void:
	var result := world_ray(origin, direction, HIT_MASK)
	if result.is_empty():
		traced.emit(origin + direction * OPEN_TRACE)
		return
	var point: Vector3 = result["position"]
	var collider: Object = result["collider"]
	if collider == null or not collider.has_method("apply_damage"):
		impact.emit(point, result["normal"])
		return
	traced.emit(point)
	var headshot: bool = collider.get("is_head") == true
	var chest: bool = collider.has_method("is_chest") and collider.call("is_chest", point)
	var amount: float = WeaponState.damage_at(data, origin.distance_to(point), headshot, chest)
	var killed: bool = collider.call("apply_damage", amount)
	hits_landed += 1
	_shot_hit = [float(_shot_hit[0]) + amount, _shot_hit[1] or headshot, _shot_hit[2] or killed]


## 클라이언트 예측용 판정: 탄착 연출만 하고 피해는 서버 통보를 기다린다.
## body_distance는 광선이 화면의 다른 플레이어에 닿는 거리(없으면 -1). 닿으면 뒤쪽 벽에 자국을 남기지 않는다.
## 벽에 막히지 않고 그 사람에게 닿았으면 true.
func resolve_visual_only(origin: Vector3, direction: Vector3, body_distance := -1.0) -> bool:
	return show_shot(origin, direction, world_ray(origin, direction, WORLD_MASK), body_distance)


## 탄 하나의 연출 신호를 낸다: 사람에 막혔으면 줄만, 벽이면 탄착, 하늘이면 멀리까지 줄만.
## 사람에게 닿았으면 true.
func show_shot(origin: Vector3, direction: Vector3, wall: Dictionary, body_distance: float) -> bool:
	var open := wall.is_empty()
	var body := body_distance >= 0.0 \
		and (open or body_distance < origin.distance_to(wall["position"]))
	if body:
		traced.emit(origin + direction * body_distance)
	elif open:
		traced.emit(origin + direction * OPEN_TRACE)
	else:
		impact.emit(wall["position"], wall["normal"])
	return body


func _process(delta: float) -> void:
	if state == null or not _player.applies_recoil():
		return
	var offset := recoil.update(delta, data.recoil_recovery)
	var change := offset - _applied_recoil
	_applied_recoil = offset
	_player.add_view_rotation(deg_to_rad(-change.x), deg_to_rad(change.y))


func _select(index: int) -> void:
	slot = index
	data = loadout[index]
	state = _states[index]
	weapon_changed.emit(data)
	ammo_changed.emit(state.ammo, data.magazine_size)


func _reload() -> void:
	if ammo_rule != "one" and not data.blade and state.start_reload():
		reload_started.emit(state.reload_total)


func _fire(cmd: InputCmd) -> void:
	if state.phase == WeaponState.Phase.RELOADING:
		reload_stopped.emit()
	var loose := current_spread_deg()
	state.try_fire()
	if ammo_rule == "bottomless":
		state.ammo += 1
	shots_fired += 1
	var kick := state.last_kick * recoil_scale
	kick *= lerpf(data.hip_recoil_scale, data.ads_recoil_scale, aim_blend)
	recoil.add_kick(kick)

	_shot_token += 1
	state.reseed(spread_seed * 31 + (cmd.seq * 4 + slot if cmd.seq > 0 else -_shot_token))
	var spread := state.roll_spread(loose)
	var view := Basis.from_euler(Vector3(cmd.pitch, cmd.yaw, 0.0))
	var aim := (-view.z).rotated(view.y, spread.x).rotated(view.x, spread.y).normalized()
	var origin: Vector3 = _player.eye_position()
	var cone := pellet_spread_deg()
	_shot_hit = [0.0, false, false]
	for pellet in data.pellets:
		var direction := aim
		if data.pellets > 1:
			var offset := state.roll_spread(cone)
			direction = aim.rotated(view.y, offset.x).rotated(view.x, offset.y).normalized()
		resolve_shot.call(origin, direction)
	shot_resolved.emit()
	if float(_shot_hit[0]) > 0.0:
		hit_confirmed.emit(_shot_hit[1], _shot_hit[2], _shot_hit[0])

	fired.emit(kick)
	ammo_changed.emit(state.ammo, data.magazine_size)
