extends RefCounted
## 무기 한 자루의 상태 기계. 노드와 무관하게 탄약, 연사 간격, 재장전, 반동 순서를 관리한다.
## 서버와 클라이언트가 같은 입력으로 같은 결과를 내도록 고정 틱에서만 갱신한다.

enum Phase { READY, RELOADING }

const WeaponData := preload("res://game/weapons/weapon_data.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
## 지향 사격의 퍼짐이 쌓이는 발수와, 다음 발을 쏠 때까지 그대로 남는 시간(연사 간격의 몇 배).
const BLOOM_SHOTS := 6.0
const BLOOM_KEPT := 1.5

var data: WeaponData
var ammo := 0
var phase := Phase.READY
var cooldown := 0.0
var reload_left := 0.0
## 이번 재장전에 걸리는 전체 시간과, 다 비운 채 시작했는지(빈 탄창이면 노리쇠도 당긴다).
var reload_total := 0.0
var reload_empty := false
var shot_index := 0
var since_last_shot := 0.0
## 마지막으로 발사한 탄의 반동(도). x: 좌우, y: 상승.
var last_kick := Vector2.ZERO

var _rng := RandomNumberGenerator.new()


func _init(p_data: WeaponData, p_seed: int = 1) -> void:
	data = p_data
	ammo = data.magazine_size
	_rng.seed = p_seed


## 한 틱 진행한다. 이번 틱에 재장전이 끝났으면 true.
func update(delta: float) -> bool:
	# 틱 하나만큼의 여유를 남겨 연사 속도가 틱 간격에 맞춰 느려지지 않게 한다.
	cooldown = maxf(cooldown - delta, -delta)
	since_last_shot += delta
	if since_last_shot >= data.recoil_reset_time:
		shot_index = 0
	if phase != Phase.RELOADING:
		return false
	reload_left -= delta
	if data.loads_shells():
		return _load_shells()
	# 새 탄창이 꽂힌 때부터 탄이 찬다. 그 뒤 무기를 바꿔도 헛일이 되지 않는다(쏘는 것은 끝까지 기다린다).
	if reload_total - reload_left >= seated_time(data):
		ammo = maxi(data.magazine_size, ammo)
	if reload_left > 0.0:
		return false
	phase = Phase.READY
	return true


## 한 발씩 넣는 총은 넣는 중에도 약실에 탄이 있으면 바로 쏠 수 있다(재장전이 끊긴다).
func can_fire() -> bool:
	if cooldown > 0.0 or ammo <= 0:
		return false
	return phase == Phase.READY or data.loads_shells()


## 발사를 시도한다. 성공하면 탄약, 쿨다운, last_kick을 갱신한다.
func try_fire() -> bool:
	if not can_fire():
		return false
	cancel_reload()
	ammo -= 1
	cooldown += data.fire_interval
	# 잠깐 쉬었다 쏘면 반동 순서도 쉰 만큼 뒤로 물러난다. 끊어 쏘기가 다 쉬었을 때만 이득이 되지 않게 한다.
	shot_index = roundi(shot_index * _kept())
	last_kick = kick_at(data, shot_index)
	shot_index += 1
	since_last_shot = 0.0
	return true


func start_reload() -> bool:
	if phase != Phase.READY or ammo >= data.magazine_size:
		return false
	phase = Phase.RELOADING
	reload_empty = ammo <= 0
	reload_total = reload_duration(data, ammo)
	reload_left = reload_total
	return true


## 탄이 ammo발 남았을 때 재장전에 걸리는 시간(초).
static func reload_duration(weapon: WeaponData, ammo_left: int) -> float:
	var time := weapon.reload_time
	if weapon.loads_shells():
		return time + weapon.shell_time * maxi(weapon.magazine_size - ammo_left, 0)
	return time * (weapon.empty_reload_scale if ammo_left <= 0 else 1.0)


## 재장전을 시작하고 새 탄창이 꽂힐 때까지의 시간(초). 화면의 손동작(reload_track.gd)과 같은 때다.
static func seated_time(weapon: WeaponData) -> float:
	return weapon.reload_time * ReloadTrack.seated(weapon.reload_style)


## 무기를 바꾸거나 한 발씩 넣다가 쏘면 진행 중이던 재장전은 취소된다.
func cancel_reload() -> void:
	if phase == Phase.RELOADING:
		phase = Phase.READY
		reload_left = 0.0


## 이어 쏜 만큼 벌어진 정도(0~BLOOM_SHOTS). 쏘기를 멈추면 반동 순서가 처음으로 돌아올 때까지 고르게 준다.
func bloom() -> float:
	return minf(shot_index, BLOOM_SHOTS) * _kept()


## 이어 쏜 것이 아직 남은 몫: 연사하는 동안은 1, 멈추면 recoil_reset_time에 0이 된다.
func _kept() -> float:
	var rest := maxf(data.recoil_reset_time - data.fire_interval * BLOOM_KEPT, 0.01)
	return clampf((data.recoil_reset_time - since_last_shot) / rest, 0.0, 1.0)


## 이번 발의 퍼짐에 쓸 난수. 서버와 클라이언트가 같은 값(입력 번호)을 주면 같은 자리에 박힌다.
func reseed(token: int) -> void:
	_rng.seed = hash(token)


## 원뿔 안에서 고르게 뽑은 편차(라디안). x: 좌우, y: 상하.
func roll_spread(spread_deg: float) -> Vector2:
	var radius := deg_to_rad(spread_deg) * sqrt(_rng.randf())
	var angle := _rng.randf() * TAU
	return Vector2(cos(angle), sin(angle)) * radius


## 거리와 부위에 따른 피해량. chest는 가슴 위쪽(머리가 아닌)을 맞혔는지.
static func damage_at(
	weapon: WeaponData, distance: float, headshot: bool, chest := false
) -> float:
	var span := maxf(weapon.falloff_end - weapon.falloff_start, 0.001)
	var falloff := clampf((distance - weapon.falloff_start) / span, 0.0, 1.0)
	var amount := lerpf(weapon.damage, weapon.min_damage, falloff)
	if headshot:
		amount *= weapon.headshot_multiplier
	elif chest:
		amount *= weapon.chest_multiplier
	return amount


## 한 발씩 넣기: 앞 동작(reload_time의 절반) 뒤부터 shell_time마다 한 발. 끝 동작까지 마치면 true.
func _load_shells() -> bool:
	var close := data.reload_time * 0.5
	var missing := data.magazine_size - ammo
	while missing > 0 and reload_left <= close + data.shell_time * (missing - 1):
		ammo += 1
		missing -= 1
	if reload_left > 0.0:
		return false
	phase = Phase.READY
	return true


## 이어 쏜 index번째 발의 반동(도). 패턴이 끝나면 마지막 recoil_loop발을 되풀이한다.
static func kick_at(weapon: WeaponData, index: int) -> Vector2:
	var pattern := weapon.recoil_pattern
	if pattern.is_empty():
		return Vector2.ZERO
	var loop := clampi(weapon.recoil_loop, 1, pattern.size())
	if index >= pattern.size():
		index = pattern.size() - loop + (index - pattern.size()) % loop
	return pattern[index]
