extends RefCounted
## 권한 쪽(서버, 서버 없는 경기) 판정에서 참가자 목록만으로 계산되는 부분을 모았다.
## game_session.gd가 한 파일 줄 수 한도에 가까워 떼어 낸 순수 계산이다.
## peers는 game_session의 참가자들: id -> Participant(game/net/participant.gd).

const HitMath := preload("res://game/combat/hit_math.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Assists := preload("res://game/match/assists.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const WeaponPool := preload("res://game/match/weapon_pool.gd")
const Participant := preload("res://game/net/participant.gd")
## 리스폰 뒤 이 시간(초) 안에, 아직 쏘지 않았으면 로드아웃을 바로 바꿀 수 있다.
const SWAP_TIME := 6.0
## 근접 공격: 닿는 거리(m), 시선에서 벗어나도 되는 각도(라디안, 27.5도), 피해(체력 100이라 한 번에 쓰러진다).
## 코앞에서는 각도보다 몸의 폭이 넓으므로, 조준점이 몸 위에 있으면 각도와 상관없이 닿는다.
const MELEE_RANGE := 2.3
const MELEE_CONE := 0.48
const MELEE_DAMAGE := 100.0
## 발이 이 높이 아래면 맵 밖으로 떨어진 것이다(맵 바닥은 0 이상, tests/smoke/map_check가 확인한다).
const KILL_HEIGHT := -3.0


## 맵 밖으로 떨어졌는지(세션이 쓰러뜨리고 다시 태어나게 한다).
static func fell_out(position: Vector3) -> bool:
	return position.y < KILL_HEIGHT


## 총알이 reach 안에서 가장 먼저 맞는 상대를 찾는다. 상대 위치는 rewind_tick 시점으로 되감는다.
## 돌려주는 값은 [맞은 id(없으면 0), 거리, 헤드샷 여부, 가슴 위쪽인지, 막힌 거리]. 방금 리스폰한 상대는 맞지 않고
## 탄이 지나간다. 막힌 거리는 그런 상대에 닿은 거리(없으면 -1)이고, 쏜 사람에게 막혔다고 알리는 데 쓴다.
static func find_target(
	peers: Dictionary[int, Participant], shooter_id: int, origin: Vector3, direction: Vector3,
	reach: float,
	rewind_tick: float, friendly_fire := false
) -> Array:
	var best_id := 0
	var best_distance := reach
	var best_headshot := false
	var best_chest := false
	var blocked := -1.0
	var shooter_team := peers[shooter_id].team
	for id: int in peers:
		var entry: Participant = peers[id]
		if id == shooter_id or not entry.player.alive:
			continue
		# 같은 팀은 아군 사격을 켜지 않았으면 맞지 않는다.
		if entry.team == shooter_team and not friendly_fire:
			continue
		var past: Array = HitMath.history_at(entry.history, rewind_tick)
		if past.is_empty():
			continue
		var hit := HitMath.player_hit(origin, direction, past[0], past[1])
		var distance: float = hit[0]
		if distance < 0.0 or distance >= best_distance:
			continue
		if entry.protected > 0.0:
			blocked = distance if blocked < 0.0 else minf(blocked, distance)
		else:
			best_id = id
			best_distance = distance
			best_headshot = hit[1]
			best_chest = hit[2]
	return [best_id, best_distance, best_headshot, best_chest, blocked]


## 점수판 줄. 각 항목은 [id, 팀, 킬, 데스, 봇 여부, 이름, 점수, 목표, 도움, 도움 점수, 핑]이고 점수가 높은
## 순이다(칸 번호와 점수는 game/match/match_score.gd).
static func score_rows(peers: Dictionary[int, Participant]) -> Array:
	var rows: Array = []
	for id: int in peers:
		var entry: Participant = peers[id]
		var link := entry.link
		rows.append([
			id, entry.team, entry.kills, entry.deaths,
			entry.kind == "bot", entry.name,
			MatchScore.score_of(entry), MatchScore.objective_of(entry),
			entry.assists, entry.assist_xp,
			link.ping() if link != null else -1, entry.badge,
		])
	MatchScore.sort_rows(rows)
	return rows


## 세부 규칙을 몸에 적용한다. 앞 규칙에서 바꿔 둔 속도와 수류탄 수(생존, 감염)는 잊는다.
static func use_rules(entry: Participant, custom) -> void:
	entry.base_speed = Participant.UNSET
	entry.base_frags = Participant.UNSET
	entry.max_health = 0.0
	entry.look = Protocol.Look.PLAIN
	entry.player.apply_rules(custom)


## 새 판: 킬, 데스, 점령, 군번줄, 하드포인트 시간을 0으로.
static func reset_match_stats(entry: Participant) -> void:
	MatchScore.reset(entry)


## 스냅샷에 싣는 참가자 줄: [id, 위치, 방향, 플래그, 팀과 남다른 모습, 고개 각도]. 발사 표시는 읽으면서 지운다.
## 고개 각도는 총구와 예광탄이 위아래로도 맞는 쪽을 향하게 하는 데 쓴다.
static func snapshot_rows(peers: Dictionary[int, Participant]) -> Array:
	var rows: Array = []
	for id: int in peers:
		var player = peers[id].player
		var flags := 0
		if player.is_low():
			flags |= Protocol.FLAG_LOW
		if player.alive:
			flags |= Protocol.FLAG_ALIVE
		if peers[id].fired:
			flags |= Protocol.FLAG_FIRED
			peers[id].fired = false
		flags |= (int(player.weapon.weapon_id()) & Protocol.SLOT_MASK) << Protocol.SLOT_SHIFT
		if player.weapon.data.suppressed:
			flags |= Protocol.FLAG_SUPPRESSED
		flags |= int(player.weapon.data.build) << Protocol.BUILD_SHIFT
		if player.weapon.aim_blend > 0.5:
			flags |= Protocol.FLAG_AIMING
		if peers[id].protected > 0.0:
			flags |= Protocol.FLAG_PROTECTED
		if peers[id].since_damage < Protocol.FLINCH_WINDOW:
			flags |= Protocol.FLAG_HURT
		var gun = player.weapon.get("state")
		if gun != null and gun.reload_left > 0.0:
			flags |= Protocol.FLAG_RELOADING
		var side := peers[id].team | peers[id].look << Protocol.LOOK_SHIFT
		rows.append([id, player.global_position, player.rotation.y, flags, side, player.view_pitch])
	return rows


## 터치 조작의 조준 보조에 쓸, 지금 보이는 적들의 가슴 위치.
## others는 클라이언트에서는 아바타 목록(id -> RemoteAvatar), 그 밖에는 참가자 목록이다.
static func assist_targets(local, others: Dictionary, avatars: bool, own_team: int) -> Array:
	var candidates: Array = []
	for id: int in others:
		if avatars:
			var avatar = others[id]
			if avatar.alive and int(avatar.get_meta("team", -1)) != own_team:
				candidates.append([avatar.position, avatar.low])
		else:
			var other = others[id].player
			if others[id].team != own_team and other.alive:
				candidates.append([other.global_position, other.is_low()])
	var targets: Array = []
	var eye: Vector3 = local.eye_position()
	for candidate: Array in candidates:
		var chest: Vector3 = candidate[0] + Vector3.UP * _chest(candidate[1])
		var offset := chest - eye
		var wall: Dictionary = local.weapon.world_ray(eye, offset.normalized(), 1)
		if wall.is_empty() or eye.distance_to(wall["position"]) >= offset.length():
			targets.append(chest)
	return targets


## 폭발에 맞는 참가자와 피해. 각 항목은 [id, 피해, 맞은 자리(가슴)].
## 던진 사람 자신과 적만 맞고, 같은 팀은 맞지 않는다. 벽 뒤와 리스폰 보호 중인 사람은 제외한다.
## kind는 원인("frag", "sticky", "airstrike"). 공습은 부른 사람도 다치지 않는다.
static func blast_hits(
	peers: Dictionary[int, Participant], owner_id: int, at: Vector3, kind := "frag",
	friendly_fire := false
) -> Array:
	var hits: Array = []
	var owner_entry: Participant = peers[owner_id]
	for id: int in peers:
		var entry: Participant = peers[id]
		var player = entry.player
		if not player.alive or entry.protected > 0.0:
			continue
		var ally := id != owner_id and entry.team == owner_entry.team
		if ally and not friendly_fire:
			continue
		if id == owner_id and kind == "airstrike":
			continue
		var chest: Vector3 = player.global_position + Vector3.UP * _chest(player.is_low())
		var amount := Grenades.damage_at(at.distance_to(chest), kind)
		if amount <= 0.0:
			continue
		# 폭발 지점을 바닥에서 조금 띄워, 바닥의 수류탄이 낮은 턱에 가려지지 않게 한다.
		var from := at + Vector3.UP * 0.3
		var wall: Dictionary = player.weapon.world_ray(from, (chest - from).normalized(), 1)
		if wall.is_empty() or from.distance_to(wall["position"]) >= from.distance_to(chest) - 0.3:
			hits.append([id, amount, chest])
	return hits


## 주무기와 부착물을 고른다. code는 로드아웃 코드(game/weapons/attachments.gd, 주무기 번호만 줘도 된다).
## 막 태어나 아직 쏘지 않았으면 바로 바꾸고 true, 아니면 다음 리스폰 때 바꾸고 false.
## rules(match_rules.gd)가 있으면 커스텀 게임의 무기 제한을 따른다.
static func choose_primary(entry: Participant, code: int, rules = null) -> bool:
	var id := Armory.valid_primary(Armory.Attachments.primary_of(code))
	var build := Armory.Attachments.allowed(Armory.WEAPONS[id], Armory.Attachments.build_of(code))
	entry.wanted = Armory.Attachments.pack(id, build, Armory.Attachments.kit_of(code))
	entry.primary = entry.wanted
	if rules != null:
		entry.primary = WeaponPool.code_for(rules, entry, entry.wanted)
	var player = entry.player
	if player.alive and entry.swap_left > 0.0:
		arm(entry)
		return true
	return false


## 정해진 무기를 손에 들린다. 무기는 규칙이 바꿀 수 있지만(무기 제한, 건게임, 감염), 장비와 킬스트릭은
## 늘 본인이 고른 것이다.
static func arm(entry: Participant) -> void:
	var kit := Armory.Attachments.kit_of(entry.chosen())
	entry.player.set_primary(Armory.Attachments.with_kit(entry.primary, kit))


## 섬광탄에 눈이 머는 참가자와 정도(0~1). 각 항목은 [id, 정도].
## 적과 던진 사람만 걸린다. 벽 뒤는 안전하고, 등을 돌리고 있으면 덜 걸린다.
static func flash_hits(peers: Dictionary[int, Participant], owner_id: int, at: Vector3) -> Array:
	var hits: Array = []
	var owner_team := peers[owner_id].team
	var from := at + Vector3.UP * 0.25
	for id: int in peers:
		var entry: Participant = peers[id]
		var player = entry.player
		if not player.alive or (id != owner_id and entry.team == owner_team):
			continue
		var eye: Vector3 = player.eye_position()
		var distance := from.distance_to(eye)
		if distance >= Grenades.FLASH_RADIUS:
			continue
		var wall: Dictionary = player.weapon.world_ray(from, (eye - from).normalized(), 1)
		if not wall.is_empty() and from.distance_to(wall["position"]) < distance - 0.3:
			continue
		# 고개를 든 정도는 빼고 몸이 향한 방향만 본다(서버는 고개 각도를 따로 들고 있지 않다).
		var forward := Vector3.FORWARD.rotated(Vector3.UP, player.rotation.y)
		var toward := from - eye
		toward.y = 0.0
		var facing := forward.dot(toward.normalized()) if toward.length() > 0.01 else 1.0
		var face_factor := remap(clampf(facing, -0.4, 1.0), -0.4, 1.0, 0.2, 1.0)
		var near_factor := 1.0 - smoothstep(4.0, Grenades.FLASH_RADIUS, distance)
		var amount := clampf(face_factor * near_factor * 1.25, 0.0, 1.0)
		if amount >= 0.1:
			hits.append([id, amount])
	return hits


## 근접 공격에 맞는 적: 눈앞 MELEE_RANGE 안, 시선에서 MELEE_CONE 안, 벽에 막히지 않은 가장 가까운 적.
## 상대 위치는 총처럼 rewind_tick 시점으로 되감는다. 없으면 빈 배열, 있으면 [id, 맞은 자리]. 닿은 사람이 방금
## 리스폰해 맞지 않으면 id가 0이다.
static func melee_target(
	peers: Dictionary[int, Participant], id: int, origin: Vector3, direction: Vector3,
	friendly_fire := false,
	rewind_tick := INF
) -> Array:
	var team := peers[id].team
	var best: Array = []
	var best_distance := MELEE_RANGE
	for other: int in peers:
		var entry: Participant = peers[other]
		var player = entry.player
		var ally := entry.team == team and not friendly_fire
		if other == id or ally or not player.alive:
			continue
		var past: Array = HitMath.history_at(entry.history, rewind_tick)
		if past.is_empty():
			past = [player.global_position, player.is_low()]
		var chest: Vector3 = past[0] + Vector3.UP * _chest(past[1])
		var offset := chest - origin
		var distance := offset.length()
		var shielded := entry.protected > 0.0
		# 맞는 사람이 있으면 더 가까운 보호 중인 사람은 못 본 체한다.
		if distance > (MELEE_RANGE if best.is_empty() or int(best[0]) == 0 else best_distance):
			continue
		if shielded and not best.is_empty():
			continue
		if not _melee_aimed(origin, direction, past[0], past[1]):
			continue
		var wall: Dictionary = player.weapon.world_ray(origin, offset.normalized(), 1)
		if wall.is_empty() or origin.distance_to(wall["position"]) >= distance - 0.2:
			best = [0 if shielded else other, chest]
			best_distance = distance
	return best


## 시선이 그 사람을 향하는지. 머리를 보든 배를 보든 같게, 몸의 세로 축에서 시선과 가장 가까운 높이로 잰다.
static func _melee_aimed(origin: Vector3, direction: Vector3, feet: Vector3, low: bool) -> bool:
	var flat := Vector2(feet.x - origin.x, feet.z - origin.z).length()
	var level := Vector2(direction.x, direction.z).length()
	var sees := origin.y + direction.y / maxf(level, 0.05) * flat
	var top := HitMath.LOW_HEIGHT if low else HitMath.STAND_HEIGHT
	var offset := Vector3(feet.x, clampf(sees, feet.y + 0.2, feet.y + top - 0.1), feet.z) - origin
	var along := direction.dot(offset)
	if along <= 0.0:
		return false
	var aside := sqrt(maxf(offset.length_squared() - along * along, 0.0))
	return aside <= HitMath.BODY_RADIUS or along >= offset.length() * cos(MELEE_CONE)


## 참가자 한 명의 서버 쪽 기록(participant.gd). kind는 "local", "bot", "peer".
static func new_entry(kind: String, player, team: int, entry_name: String) -> Participant:
	var entry := Participant.new()
	entry.kind = kind
	entry.name = entry_name
	entry.player = player
	entry.team = team
	entry.primary = player.loadout_code
	entry.swap_left = SWAP_TIME
	return entry


## 죽은 사람에게 보낼 사망 정보(사망 카드와 데스캠):
## [죽인 사람 id, 원인, 무기 번호, 죽인 사람의 남은 체력, 거리(m), 헤드샷, 죽인 사람의 팀].
## 원인은 "gun"(이때만 무기 번호가 뜻을 가진다), "frag", "sticky", "airstrike", "melee". 자폭이면 빈 목록.
static func death_info(
	peers: Dictionary[int, Participant], shooter_id: int, target_id: int, cause: String,
	headshot: bool
) -> Array:
	if shooter_id == target_id or not peers.has(shooter_id) or not peers.has(target_id):
		return []
	var shooter = peers[shooter_id].player
	var target = peers[target_id].player
	var distance: float = shooter.global_position.distance_to(target.global_position)
	return [
		shooter_id, "gun" if cause.is_empty() else cause, int(shooter.weapon.weapon_id()),
		ceili(shooter.health), roundi(distance), headshot, peers[shooter_id].team,
	]


## 참가자의 최대 체력. 생존의 저거넛처럼 따로 정한 값이 있으면 그것.
static func max_health(entry: Participant) -> float:
	var own := entry.max_health
	return own if own > 0.0 else float(entry.player.max_health)


## 리스폰: 체력, 자세, 로드아웃, 탄약, 수류탄을 되돌리고 보호 시간을 준다(자리는 세션이 정한다).
static func reset_for_spawn(entry: Participant, spawn_protection: float) -> void:
	var player = entry.player
	player.health = max_health(entry)
	player.alive = true
	player.move_state = 0
	player.crouching = false
	arm(entry)
	player.weapon.spread_seed = randi() & 0xFFFFFF
	player.weapon.reset()
	player.grenades = player.frags_per_life
	player.flashes = player.flashes_per_life
	player.melee_cooldown = 0.0
	entry.protected = spawn_protection
	entry.swap_left = SWAP_TIME
	entry.since_damage = 999.0
	entry.blind = 0.0
	entry.death = []
	Assists.forget(entry)
	entry.history.clear()


## 한 틱 동안 참가자의 타이머를 줄이고(피해 뒤 시간은 늘리고), 지연 보상용 위치를 기록한다.
static func tick_entry(entry: Participant, tick: int, delta: float, history_size: int) -> void:
	var player = entry.player
	entry.since_damage += delta
	entry.protected = maxf(entry.protected - delta, 0.0)
	entry.swap_left = maxf(entry.swap_left - delta, 0.0)
	entry.blind = maxf(entry.blind - delta, 0.0)
	# 가득 차면 가장 오래된 줄을 고쳐 다시 쓴다(틱마다 사람마다 새 목록을 만들지 않는다).
	var history: Array = entry.history
	var row: Array = [0, Vector3.ZERO, false] if history.size() < history_size else history.pop_front()
	row[0] = tick
	row[1] = player.global_position
	row[2] = player.is_low()
	history.append(row)


## 발에서 가슴까지의 높이(m). low는 앉거나 엎드린 사람.
static func _chest(low: bool) -> float:
	return 0.7 if low else 1.1
