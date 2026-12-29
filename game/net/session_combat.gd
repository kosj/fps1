extends RefCounted
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)의 전투 처리: 탄 판정, 폭발, 근접, 피해와 죽음, 킬 알림.
## game_session.gd에서 떼어 냈다. 참가자 목록과 규칙, 네트워크 호출은 세션의 것을 쓴다.

const Protocol := preload("res://game/net/net_protocol.gd")
const Authority := preload("res://game/net/authority.gd")
const Assists := preload("res://game/match/assists.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const Vitals := preload("res://game/match/vitals.gd")
const Effects := preload("res://game/fx/effects.gd")
const FlashBlind := preload("res://game/fx/flash_blind.gd")
const HitCue := preload("res://game/combat/hit_cue.gd")
const SoundTable := preload("res://game/audio/sound_table.gd")
const Participant := preload("res://game/net/participant.gd")
const MatchFlow := preload("res://game/net/match_flow.gd")
const SessionApi := preload("res://game/net/session_api.gd")

const PIN_REACH := float(SoundTable.WORLD["pin"]["max"])
## 피해가 온 자리를 따로 주지 않으면(총, 근접) 쏜 사람의 자리로 본다.
const FROM_SHOOTER := Vector3.INF

## 이번 입력을 만든 사람이 화면에서 보던 틱. 세션이 참가자마다 움직이기 전에 정한다.
var view_tick := 0.0
var lag_comp := true
## 피해를 주는 때인지. 판이 끝나 결과가 나온 뒤에는 쏘고 던져도 아무도 다치지 않는다.
var armed := true
## 킬을 점수로 바꾸는 쪽. 세션이 넣어 준다.
var flow: MatchFlow

var _session: SessionApi
var _grenades: Grenades
## 마지막으로 던진 것의 번호.
var _thrown := 0
## 지금 쏘는 한 번에 맞은 사람들: id -> [피해 합, 헤드샷, 맞은 자리]. 산탄 여러 알을 한 번으로 묶는다.
var _shot_hits := {}
## 이번 한 번이 피해를 주지 않는 몸(방금 리스폰한 적, 헤드샷만 세는 규칙에서 몸통)에 닿았는지.
var _shot_blocked := false


func _init(session: SessionApi) -> void:
	_session = session


## 참가자의 무기와 장비가 여기로 판정을 맡기게 한다.
func attach(player, id: int) -> void:
	player.weapon.resolve_shot = resolve_shot.bind(id)
	player.weapon.shot_resolved.connect(_on_shot_resolved.bind(id))
	player.grenade_thrown.connect(_on_grenade_thrown.bind(id))
	player.melee_swung.connect(_on_melee.bind(id))
	player.pin_pulled.connect(_on_pin_pulled.bind(id))


## 던진 것들을 지켜본다. 사람에게 붙는 것과 연기의 자리는 여기서만 정하고 모두에게 알린다.
## 접속한 쪽에서는 참가자 목록이 비어 있어 아무도 붙들지 않는다.
func watch(grenades: Grenades) -> void:
	_grenades = grenades
	grenades.bodies = _standing
	grenades.stuck.connect(func(number: int, id: int, offset: Vector3) -> void:
		_session.tell_all(&"_rpc_stuck", [number, id, offset]))


## 점착 폭탄이 붙을 수 있는 사람: [[id, 발 위치, 낮은 자세인지, 팀], ...].
func _standing() -> Array:
	var found: Array = []
	var peers := _session.peers()
	for id: int in peers:
		var player = peers[id].player
		if player.alive and peers[id].protected <= 0.0:
			found.append([id, player.global_position, player.is_low(), peers[id].team])
	return found


## 탄 판정. 쏜 사람이 화면에서 보던 시점(view_tick)으로 상대 위치를 되감아 맞았는지 계산한다.
## 되감는 양에는 상한을 두어, 지연이 큰 사용자가 한참 전 위치를 맞히지 못하게 한다.
## 피해는 모아 두었다가 이번 발의 탄이 모두 지나간 뒤(_on_shot_resolved) 한 번에 준다.
func resolve_shot(origin: Vector3, direction: Vector3, shooter_id: int) -> void:
	var peers := _session.peers()
	if not peers.has(shooter_id):
		return
	var stats := _session.stats
	stats["server_shots"] += 1
	var shooter = peers[shooter_id].player
	var reach: float = shooter.weapon.data.max_range
	var wall: Dictionary = shooter.weapon.world_ray(origin, direction, 1)
	if not wall.is_empty():
		reach = origin.distance_to(wall["position"])

	var custom := _session.rules().custom
	var found := Authority.find_target(peers, shooter_id, origin, direction, reach, _rewind_tick(),
		custom.friendly_fire())
	var best_id: int = found[0]
	var distance: float = found[1]
	var headshot: bool = found[2]
	_show_shot(peers[shooter_id], origin, direction, wall, distance if best_id != 0 else found[4])
	if best_id == 0 or (bool(custom.value("headshots")) and not headshot):
		_shot_blocked = _shot_blocked or best_id != 0 or float(found[4]) >= 0.0
		return
	stats["server_hits"] += 1
	var amount: float = WeaponState.damage_at(shooter.weapon.data, distance, headshot, found[3])
	var hit: Array = _shot_hits.get(best_id, [0.0, false, Vector3.ZERO])
	hit[0] = float(hit[0]) + amount * float(custom.value("damage"))
	hit[1] = bool(hit[1]) or headshot
	hit[2] = origin + direction * distance
	_shot_hits[best_id] = hit


## 상대 위치를 되감을 틱. 총과 근접 공격이 함께 쓴다.
func _rewind_tick() -> float:
	var now := float(_session.tick_number())
	return clampf(view_tick, now - Protocol.MAX_REWIND_TICKS, now) if lag_comp else now


## 한 번 쏜 탄이 모두 지나갔다. 맞은 사람마다 피해와 맞힘 알림을 한 번씩만 준다.
func _on_shot_resolved(shooter_id: int) -> void:
	var hits := _shot_hits
	if hits.is_empty() and _shot_blocked:
		_tell_blocked(shooter_id, false)
	_shot_hits = {}
	_shot_blocked = false
	for id: int in hits:
		var hit: Array = hits[id]
		apply_damage(shooter_id, id, hit[0], hit[1], hit[2])


## 때린 사람에게 막혔다고 알린다(회색 표시와 둔한 소리). 접속한 사람의 총은 그 화면이 스냅샷을 보고 스스로
## 알리므로(match_view.gd의 touch) 보내지 않는다.
func _tell_blocked(id: int, by_melee: bool) -> void:
	var entry: Participant = _session.peers()[id]
	if entry.kind == "local":
		entry.player.show_hit(false, false, 0.0)
	elif entry.kind == "peer" and by_melee:
		_session.send_to(id, "_rpc_hit", [false, false, Vector3.ZERO, 0.0, false])


## 이 화면에 보이는 사람이 쏜 탄의 줄과 탄착. body_distance는 사람에 맞은 거리(아니면 -1).
func _show_shot(
	entry: Participant, origin: Vector3, direction: Vector3, wall: Dictionary, body_distance: float
) -> void:
	if entry.kind == "local":
		entry.player.weapon.show_shot(origin, direction, wall, body_distance)
	elif entry.avatar != null:
		if body_distance >= 0.0:
			entry.avatar.add_shot_end(origin + direction * body_distance)
		elif wall.is_empty():
			entry.avatar.add_shot_end(origin + direction * entry.player.weapon.OPEN_TRACE)
		else:
			entry.avatar.add_shot_end(wall["position"], wall["normal"])


## 피해를 주고, 죽으면 점수와 킬 알림까지 처리한다. 총과 수류탄이 함께 쓴다.
## cause는 총이면 비우고, 그 밖에는 "frag", "sticky", "airstrike", "melee"(사망 카드에 보인다).
## source는 피해가 온 자리다. 폭발은 터진 자리를 줘서 피격 표시와 쓰러지는 쪽이 폭발을 가리키게 한다.
func apply_damage(
	shooter_id: int, target_id: int, amount: float, headshot: bool, at: Vector3, cause := "",
	source := FROM_SHOOTER
) -> void:
	if not armed:
		return
	var peers := _session.peers()
	var shooter_entry: Participant = peers[shooter_id]
	var shooter = shooter_entry.player
	var target_entry: Participant = peers[target_id]
	var target = target_entry.player
	var from: Vector3 = shooter.global_position if source == FROM_SHOOTER else source
	var dealt := minf(amount, target.health)
	var armored := HitCue.is_armored(target.health, target.max_health)
	Assists.note(target_entry, shooter_id, dealt, _seconds())
	target.health = maxf(target.health - amount, 0.0)
	target_entry.since_damage = 0.0
	target_entry.hurt_by = shooter_id
	var killed: bool = target.health <= 0.0
	if target_entry.avatar != null:
		target_entry.avatar.hit_from(target.global_position - from, headshot, killed)
	if killed:
		_on_killed(peers, shooter_id, target_id, headshot, cause)
	if target_entry.kind == "peer":
		_session.send_to(target_id, "_rpc_damaged", [from, amount])
	elif target_entry.kind == "local":
		target.show_damage_from(from, amount)
	if shooter_id == target_id:
		return
	_drain(shooter_entry, target_entry, amount)
	if shooter_entry.kind == "peer":
		_session.send_to(shooter_id, "_rpc_hit", [headshot, killed, at, dealt, armored])
	elif shooter_entry.kind == "local":
		shooter.show_hit(headshot, killed, dealt, armored)
		Effects.hit_puff(_session, at)


## 맵 밖으로 떨어졌으면 쓰러뜨린다(자폭처럼 킬로 세지 않는다). 세션이 매 틱 부른다.
func check_fall(id: int, entry: Participant) -> void:
	var player = entry.player
	if player.alive and Authority.fell_out(player.global_position):
		apply_damage(id, id, 100000.0, false, player.global_position, "fall")


## 폭발. 수류탄과 점착 폭탄, 공습은 피해를, 섬광탄은 눈부심을, 연막탄은 연기를 준다.
func explode(owner_id: int, at: Vector3, kind: String) -> void:
	var peers := _session.peers()
	if not peers.has(owner_id):
		return
	if kind == "smoke":
		at = _grenades.roomiest(at)
		_grenades.add_smoke(at)
		_session.tell_all(&"_rpc_smoke", [[[at, 0.0]]])
		return
	var friendly := _session.rules().custom.friendly_fire()
	if kind == "flash":
		for hit: Array in Authority.flash_hits(peers, owner_id, at):
			_session.stats["flashed"] += 1
			_blind(peers[hit[0]], hit[0], hit[1])
		return
	var tally: Array = (_session.stats["lethals"] as Dictionary).get_or_add(kind, [0, 0, 0])
	tally[0] += 1
	for hit: Array in Authority.blast_hits(peers, owner_id, at, kind, friendly):
		var target: Participant = peers[hit[0]]
		# 앞의 피해로 이미 쓰러진 사람은 건너뛴다.
		if not target.player.alive:
			continue
		_session.stats["blast_hits"] += 1
		apply_damage(owner_id, hit[0], hit[1], false, hit[2], kind, at)
		if target.team != peers[owner_id].team:
			tally[1] += 1
			tally[2] += int(not target.player.alive)


func _blind(entry: Participant, id: int, amount: float) -> void:
	entry.blind = amount * Grenades.FLASH_TIME
	if entry.kind == "peer":
		_session.send_to(id, "_rpc_flashed", [amount])
	elif entry.kind == "local":
		FlashBlind.apply(entry.player.hud, amount)


## 쓰러졌을 때: 리스폰 대기, 사망 정보, 점수, 킬스트릭, 킬에 붙는 규칙(회복, 탄 한 발)을 처리한다.
func _on_killed(
	peers: Dictionary[int, Participant], shooter_id: int, target_id: int, headshot: bool,
	cause: String
) -> void:
	var rules := _session.rules()
	var shooter_entry: Participant = peers[shooter_id]
	var target_entry: Participant = peers[target_id]
	var target = target_entry.player
	target.alive = false
	target_entry.respawn = rules.respawn_delay(target_entry.team)
	target_entry.deaths += 1
	target_entry.death = Authority.death_info(peers, shooter_id, target_id, cause, headshot)
	Assists.settle(peers, shooter_id, target_entry, Authority.max_health(target_entry), _seconds())
	# 자폭과 아군 사격은 킬로 세지 않는다.
	var earned := shooter_id != target_id and shooter_entry.team != target_entry.team
	if earned:
		shooter_entry.last_kill = target_entry.death
		shooter_entry.kills += 1
		flow.score_kill(shooter_entry, target_entry, target.global_position, cause)
		_reward(shooter_entry, rules.custom)
		if shooter_entry.avatar != null:
			shooter_entry.avatar.got_kill()
	_session.stats["total_kills"] += 1
	_session.streaks().on_kill(shooter_entry if earned else null, target_entry)
	var how := [cause, int(shooter_entry.player.weapon.weapon_id())]
	_session.announce_kill([shooter_id, target_id, shooter_entry.team, headshot, how])


func _seconds() -> float:
	return float(_session.tick_number()) / Protocol.TICK_RATE


## 흡혈 규칙: 준 피해의 일부만큼 회복한다.
func _drain(entry: Participant, target_entry: Participant, amount: float) -> void:
	var share := float(_session.rules().custom.value("drain"))
	var player = entry.player
	if share > 0.0 and player.alive and entry.team != target_entry.team:
		var gained := minf(amount, 100.0) * share
		player.health = Vitals.heal(player.health, gained, Authority.max_health(entry))


func _reward(entry: Participant, custom) -> void:
	var player = entry.player
	if not player.alive:
		return
	player.health = Vitals.heal(
		player.health, float(custom.value("heal")), Authority.max_health(entry))
	if str(custom.value("ammo")) == "one":
		player.weapon.grant_round()


## 던지는 장비: 던진 사실을 모두에게 알린다. 터지면 explode로 온다.
func _on_grenade_thrown(
	origin: Vector3, direction: Vector3, kind: String, cooked: float, id: int
) -> void:
	_session.stats["grenades"] += 1
	_thrown += 1
	var team := _session.peers()[id].team
	var item := [id, origin, direction, kind, cooked, team, _thrown]
	_grenades.callv("throw", item)
	_session.tell_all(&"_rpc_grenade", [item])


## 핀을 뽑는 소리는 들릴 만큼 가까운 사람에게만 알린다(벽 뒤의 먼 적을 알려 주지 않는다).
func _on_pin_pulled(id: int) -> void:
	var peers := _session.peers()
	var at: Vector3 = peers[id].player.global_position
	for other: int in peers:
		if other != id and peers[other].kind == "peer" \
				and at.distance_to(peers[other].player.global_position) < PIN_REACH:
			_session.send_to(other, &"_rpc_pin", [id])


func _on_melee(origin: Vector3, direction: Vector3, id: int) -> void:
	var peers := _session.peers()
	if not peers.has(id):
		return
	var hit := Authority.melee_target(peers, id, origin, direction,
		_session.rules().custom.friendly_fire(), _rewind_tick())
	if hit.is_empty():
		return
	if int(hit[0]) == 0:
		_tell_blocked(id, true)
	else:
		_session.stats["melee_hits"] += 1
		var player = peers[id].player
		player.melee_busy = player.MELEE_BUSY
		# 체력이 늘어난 규칙에서도 한 번에 쓰러뜨린다(저거넛은 제외).
		var amount := maxf(Authority.MELEE_DAMAGE, _session.rules().custom.max_health())
		apply_damage(id, hit[0], amount, false, hit[1], "melee")
