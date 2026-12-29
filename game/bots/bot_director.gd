extends RefCounted
## 봇 감독. 판정 권한이 있는 쪽(서버, 혼자 하는 경기)에 하나 있고, 모든 봇에게
## - 볼 수 있는 것과 들은 것을 알려 주고,
## - 팀의 할 일을 나눠 주고(bot_orders.gd, 폭탄전은 bomb_orders.gd),
## - 이번 틱의 입력을 받아 온다(combat_bot.gd).
## 봇은 여기서 준 것만 안다. 벽 너머의 적 위치를 넘기지 않는다.
##
## 웹 빌드는 스레드 하나로 돌기 때문에 계산을 아낀다. 봇마다 BRAIN_TICKS에 한 번 둘러보고 판단하고,
## 그 사이에는 HAND_TICKS마다 조준만 고친다. 봇들이 번갈아 하므로 한 틱의 일이 고르다. 한 틱에 뻗는
## 시야 광선에도 끝이 있다(SIGHT_RAYS). 다시 무거워지면 tests/telemetry/tick_cost가 잡아낸다.

const InputCmd := preload("res://game/player/input_cmd.gd")
const BombOrders := preload("res://game/bots/bomb_orders.gd")
const BotSkill := preload("res://game/bots/bot_skill.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const CombatBot := preload("res://game/bots/combat_bot.gd")
const CoverMap := preload("res://game/bots/cover_map.gd")
const NavGraph := preload("res://game/bots/nav_graph.gd")
const SmokeField := preload("res://game/combat/smoke_field.gd")
const WeaponSense := preload("res://game/bots/weapon_sense.gd")
const Participant := preload("res://game/net/participant.gd")
const WORLD_MASK := 1
## 봇 하나가 둘러보고 판단하는 간격과, 그 사이에 손을 움직이는 간격(틱). 초당 10번과 30번.
const BRAIN_TICKS := 6
const HAND_TICKS := 2
## 기기가 벅찰 때의 BRAIN_TICKS(초당 6번). 혼자 하는 경기에서만 쓴다(game_session.gd).
const TIRED_BRAIN_TICKS := 10
## 한 틱에 모든 봇이 나눠 쓰는 시야 광선. 다 쓰면 못 본 적은 지난번에 보이던 대로 둔다.
const IDLE_BUILD_STEPS := 4
const SIGHT_RAYS := 14
## 총소리와 발소리를 살피는 간격(틱).
const LISTEN_TICKS := 3
const SIGHT_RANGE := 66.0
## 이만큼 붙은 적은 등 뒤에 있어도 안다(m).
const TOUCH_RANGE := 2.6
const SIDE_RANGE := 9.0
## 시야각의 절반의 cos. 가까우면 곁눈으로도 본다.
const CONE := 0.5
const NEAR_CONE := 0.1
const MATE_RANGE := 4.0
## 소리가 들리는 거리(m): 총, 소음기, 달리는 발소리, 폭발.
const SHOT_LOUD := 46.0
const QUIET_LOUD := 13.0
const STEP_LOUD := 13.0
const BLAST_LOUD := 40.0
const STEP_SPEED := 6.2
const STEP_TICKS := 24
## 한 팀이 수류탄을 던지는 가장 짧은 간격(초).
const TEAM_THROW_GAP := 4.0
## 팀마다 할 일을 다시 나누는 간격(틱). ORDER_TURNS번으로 나눠, 한 틱에 한두 팀씩만 한다.
const ORDER_TICKS := 24
const ORDER_TURNS := 4
const DANGER_RANGE := 9.0
const STRIKE_WARNING := 1.8
## 우리 팀의 UAV가 훑고 지나가는 간격(틱). 그때마다 적이 있는 곳을 미니맵에서 읽은 것으로 친다.
const SWEEP_TICKS := 180

var navigator: NavGraph
var cover := CoverMap.new()
var orders := BombOrders.new()
var brain_ticks := BRAIN_TICKS

## 피어 있는 연기(game/combat/smoke_field.gd). 봇은 사람과 똑같이 그 너머를 보지 못한다.
var smoke: SmokeField

## 눈에 띄지 않는 길을 만들었는지(엄폐물이 다 만들어진 뒤 한 번).
var _hushed := false
var _tick := 0
var _now := 0.0
var _space: PhysicsDirectSpaceState3D
var _query := PhysicsRayQueryParameters3D.new()
## id -> BotView, 그리고 사람을 포함한 모두의 지난 틱 상태(살아 있었는지, 쏜 발 수).
var _views := {}
var _was_alive := {}
## id -> 마지막으로 만든 입력.
var _cmds := {}
var _shots := {}
## 곧 터질 곳: [위치, 부른 팀].
var _bombs: Array = []
## 지난 틱에 움직인 봇이 있는지. 모두 멈춰 있으면(시작 카운트다운) 엄폐물을 더 빨리 만든다.
var _busy := false
## 이 틱부터 엄폐물을 찾는다(맵을 연 바로 뒤에는 물리 세계가 비어 있다).
var _build_from := 0
## 최근의 소리: [위치, 크기, 낸 사람의 팀, 틱].
var _noises: Array = []
var _throw_wait := {}
var _rays_left := 0


func _init() -> void:
	_query.collision_mask = WORLD_MASK


## 맵이 바뀌었다: 길, 엄폐물, 전망을 새로 만든다(엄폐물은 여러 틱에 나눠 만든다).
func use_map(map: Node3D) -> void:
	_space = map.get_world_3d().direct_space_state if map.is_inside_tree() else null
	navigator = null
	var points: Array = map.call("nav_points")
	if map.has_method("nav_graph"):
		navigator = NavGraph.new(map.call("nav_graph"), map.get_world_3d())
	cover = CoverMap.new(points, _space)
	orders.use_map(map, cover)
	for id: int in _views:
		_views[id].navigator = navigator
		_views[id].cover = cover
	_noises.clear()
	_hushed = false
	_build_from = _tick + 3


## 봇을 만들어 참가자 기록에 붙인다.
func add_bot(id: int, entry: Participant, p_seed: int, level: String) -> CombatBot:
	var bot := CombatBot.new(p_seed, entry.player.rotation.y)
	bot.set_difficulty(BotSkill.mixed(id) if level == "mixed" else level, true)
	entry.bot = bot
	entry.player.weapon.fired.connect(bot.on_fired)
	var view := BotView.new()
	view.navigator = navigator
	view.cover = cover
	view.sees = clear
	_views[id] = view
	_was_alive.erase(id)
	return bot


func remove_bot(id: int) -> void:
	_views.erase(id)
	_cmds.erase(id)
	_was_alive.erase(id)
	_shots.erase(id)


## 두 점 사이에 벽이 없는지.
func clear(from: Vector3, to: Vector3) -> bool:
	if _space == null:
		return true
	_query.from = from
	_query.to = to
	return _space.intersect_ray(_query).is_empty()


## 맵의 아무 곳까지 걸어가는 길(접속한 사람을 흉내 내는 script_bot.gd의 hunter가 쓴다). 길이 없는 맵이면 빈 목록.
func stroll(from: Vector3, map: Node) -> Array:
	return navigator.path(from, map.call("nav_points").pick_random()) if navigator != null else []


## 새 판: 판마다 남는 것이 없게 한다.
func reset() -> void:
	_noises.clear()
	_throw_wait.clear()
	orders.reset()


## 한 틱에 한 번, 봇들이 움직이기 전에. grenades(game/combat/grenades.gd)와
## streaks(game/match/killstreaks.gd)에서 곧 터질 곳을 읽는다.
func tick(peers: Dictionary[int, Participant], rules, grenades, streaks, delta: float) -> void:
	_tick += 1
	_now += delta
	if _views.is_empty():
		return
	if _tick > _build_from:
		for step in 1 if _busy or cover.is_ready() else IDLE_BUILD_STEPS:
			cover.build_step()
		if navigator != null and cover.is_ready() and not _hushed:
			_hushed = true
			navigator.hush(cover.exposures())
	_busy = false
	_rays_left = SIGHT_RAYS
	if _tick % brain_ticks == 0:
		_find_bombs(peers, grenades, streaks)
	for team: int in _throw_wait:
		_throw_wait[team] = maxf(float(_throw_wait[team]) - delta, 0.0)
	_listen(peers)
	for id: int in peers:
		var entry: Participant = peers[id]
		var alive: bool = entry.player.alive
		if alive and not bool(_was_alive.get(id, false)) and entry.bot != null:
			_fill(_views[id], entry, rules)
			entry.bot.respawned(entry.player.rotation.y)
			orders.drop(id)
			_cmds.erase(id)
			entry.hurt_by = 0
		_was_alive[id] = alive
	if _tick % SWEEP_TICKS == 0:
		_read_radar(peers, streaks)
	if _tick % (ORDER_TICKS / ORDER_TURNS) == 1:
		var turn := _tick / (ORDER_TICKS / ORDER_TURNS) % ORDER_TURNS
		orders.update(peers, _views, rules, _now, turn, ORDER_TURNS)


## 사람이 팀에 보낸 신호(net/team_radio.gd). 대답할 봇의 번호를 돌려준다(없으면 0).
func hear_call(peers: Dictionary[int, Participant], rules, team: int, call: Array) -> int:
	return orders.hear(peers, _views, rules, team, call, _now)


## 살아 있는 봇의 이번 틱 입력.
func command(peers: Dictionary[int, Participant], id: int, rules, delta: float) -> InputCmd:
	_busy = true
	var turn := (_tick + id) % brain_ticks
	var fresh := not _cmds.has(id)
	if turn != 0 and not fresh:
		if turn % HAND_TICKS != 0:
			return _cmds[id]
		return _follow(peers, id, rules, delta * HAND_TICKS)
	_look_around(peers, id)
	_cmds[id] = _decide(peers, id, rules, delta)
	return _cmds[id]


func _decide(peers: Dictionary[int, Participant], id: int, rules, delta: float) -> InputCmd:
	var entry: Participant = peers[id]
	var view: BotView = _views[id]
	var bot: CombatBot = entry.bot
	view.delta = delta * brain_ticks
	view.hand = delta * HAND_TICKS
	_fill(view, entry, rules)
	var attacker := entry.hurt_by
	view.hurt_by = attacker
	view.hurt_from = Vector3.INF
	if attacker != 0 and peers.has(attacker) and attacker != id:
		view.hurt_from = peers[attacker].player.global_position
	entry.hurt_by = 0
	if bot.done:
		orders.next(peers, _views, id, rules, _now)
	var cmd := bot.make_cmd(view)
	_check_hands(peers, id, rules, cmd)
	return cmd


## 판단과 판단 사이: 싸우는 적의 지금 자리만 알려 주고 손을 움직이게 한다.
func _follow(peers: Dictionary[int, Participant], id: int, rules, delta: float) -> InputCmd:
	var entry: Participant = peers[id]
	var view: BotView = _views[id]
	var bot: CombatBot = entry.bot
	var player = entry.player
	var weapon = player.weapon
	view.now = _now
	view.hand = delta
	view.eye = player.eye_position()
	view.feet = player.global_position
	view.ready = weapon.state.can_fire() and not weapon.is_switching()
	view.aimed = weapon.aim_blend
	if entry.hurt_by != 0:
		bot.flinch()
	var feet := Vector3.INF
	var velocity := Vector3.ZERO
	if bot.target != 0 and peers.has(bot.target):
		var enemy = peers[bot.target].player
		if enemy.alive:
			feet = enemy.global_position
			velocity = enemy.velocity
	var cmd := bot.follow(view, feet, velocity)
	_check_hands(peers, id, rules, cmd)
	return cmd


## 아군 사격이 켜져 있으면 우리 편 앞에서는 쏘지 않고, 누가 던졌으면 팀이 잠시 참는다.
func _check_hands(peers: Dictionary[int, Participant], id: int, rules, cmd: InputCmd) -> void:
	if cmd.has(InputCmd.FIRE) and rules.custom.friendly_fire() and _mate_in_the_way(peers, id, cmd):
		cmd.buttons &= ~InputCmd.FIRE
	if (cmd.buttons & (InputCmd.GRENADE | InputCmd.TACTICAL)) != 0:
		_throw_wait[peers[id].team] = TEAM_THROW_GAP


func _fill(view: BotView, entry: Participant, rules) -> void:
	var player = entry.player
	var weapon = player.weapon
	view.now = _now
	view.eye = player.eye_position()
	view.feet = player.global_position
	view.velocity = player.velocity
	view.low = player.is_low()
	view.health = player.health / maxf(entry.max_health, player.max_health)
	view.blind = entry.blind > 0.0
	view.in_smoke = smoke != null and smoke.depth(view.eye) > 0.15
	view.sticky = str(player.get("lethal")) == "sticky"
	view.smokes = str(player.get("tactical")) == "smoke"
	view.primary = weapon.loadout[0]
	view.quiet = WeaponSense.of(view.primary).sneaks()
	view.weapon = weapon.data
	view.slot = weapon.slot
	view.ammo = weapon.state.ammo
	view.ready = weapon.state.can_fire() and not weapon.is_switching()
	view.reloading = weapon.state.phase == weapon.WeaponState.Phase.RELOADING
	view.aimed = weapon.aim_blend
	view.primary_ammo = weapon.ammo_in(0)
	view.sidearm = weapon.loadout[1] if weapon.loadout.size() > 1 else null
	view.sidearm_ammo = weapon.ammo_in(1)
	view.frags = player.grenades
	view.flashes = player.flashes
	view.one_round = weapon.ammo_rule == "one"
	view.headshots = bool(rules.custom.value("headshots"))
	view.fearless = rules.infection != null and entry.team == rules.infection.INFECTED
	view.may_throw = float(_throw_wait.get(entry.team, 0.0)) <= 0.0


## 쏜 소리와 달리는 발소리를 모은다. 사람마다 LISTEN_TICKS에 한 번씩, 번갈아.
func _listen(peers: Dictionary[int, Participant]) -> void:
	while not _noises.is_empty() and _tick - int(_noises[0][3]) >= brain_ticks:
		_noises.pop_front()
	for id: int in peers:
		if (_tick + id) % LISTEN_TICKS != 0:
			continue
		var entry: Participant = peers[id]
		var player = entry.player
		var weapon = player.weapon
		var fired: int = weapon.shots_fired
		if fired > int(_shots.get(id, fired)):
			var loud := QUIET_LOUD if weapon.data.suppressed else SHOT_LOUD
			_noises.append([player.global_position, loud, entry.team, _tick])
		elif (_tick + id) % STEP_TICKS == 0 and player.alive \
				and player.horizontal_speed() > STEP_SPEED:
			_noises.append([player.global_position, STEP_LOUD, entry.team, _tick])
		_shots[id] = fired


## 우리 팀의 UAV가 떠 있으면 적들의 자리를 팀 소식에 올린다. 누가 어디 있는지 정확히 겨누게 하지 않고,
## 돌아다니는 봇이 갈 곳을 고를 때만 쓴다(bot_roam.gd).
func _read_radar(peers: Dictionary[int, Participant], streaks) -> void:
	var seen := {}
	for id: int in _views:
		if not peers.has(id):
			continue
		var team := peers[id].team
		if seen.has(team) or not streaks.sees_all(team):
			continue
		seen[team] = true
		for other: int in peers:
			if peers[other].team != team and peers[other].player.alive:
				orders.spotted(team, other, peers[other].player.global_position, _now)


func _find_bombs(peers: Dictionary[int, Participant], grenades, streaks) -> void:
	_bombs.clear()
	for row: Array in grenades.live():
		if peers.has(row[1]):
			_bombs.append([row[0], peers[row[1]].team, row[1]])
	for strike: Array in streaks.strikes:
		# 공습은 부른 팀을 다치게 하지 않는다. 떨어지기 직전에야 소리로 안다.
		if float(strike[4]) < STRIKE_WARNING:
			for point: Vector3 in (strike[3] as Array).slice(int(strike[5])):
				_bombs.append([point, int(strike[2]), 0])


## 봇 하나가 둘러본다: 보이는 적, 들린 소리, 가까운 우리 편, 터질 것.
func _look_around(peers: Dictionary[int, Participant], id: int) -> void:
	var view: BotView = _views[id]
	var entry: Participant = peers[id]
	var player = entry.player
	var team := entry.team
	var eye: Vector3 = player.eye_position()
	var feet: Vector3 = player.global_position
	var yaw: float = player.rotation.y
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var blind := entry.blind > 0.0
	var before := view.enemies
	view.enemies = []
	view.mates.clear()
	view.noises.clear()
	view.dangers.clear()
	for other: int in peers:
		var row: Participant = peers[other]
		var target = row.player
		if other == id or not target.alive:
			continue
		var at: Vector3 = target.global_position
		if row.team == team:
			if feet.distance_squared_to(at) < MATE_RANGE * MATE_RANGE:
				view.mates.append(at)
		elif not blind and _in_sight(eye, forward, at):
			var height := _visible_height(eye, at, target.is_low()) if _rays_left > 0 \
				else _height_before(before, other)
			if height > 0.0:
				view.enemies.append(_sighting(other, row, at, height, eye))
				orders.spotted(team, other, at, _now)
	for noise: Array in _noises:
		if int(noise[2]) != team:
			view.noises.append(noise)
	for bomb: Array in _bombs:
		# 같은 팀의 수류탄은 다치지 않는다. 자기가 던진 것은 다친다.
		var hurts: bool = int(bomb[1]) != team or int(bomb[2]) == id
		if hurts and feet.distance_to(bomb[0]) < DANGER_RANGE:
			view.dangers.append(bomb[0])


## 볼 수 있는 거리와 방향인지(벽은 아직 모른다).
static func _in_sight(eye: Vector3, forward: Vector3, at: Vector3) -> bool:
	var offset := at - eye
	offset.y += 1.0
	var gap := offset.length_squared()
	if gap > SIGHT_RANGE * SIGHT_RANGE:
		return false
	if gap < TOUCH_RANGE * TOUCH_RANGE:
		return true
	var cone := NEAR_CONE if gap < SIDE_RANGE * SIDE_RANGE else CONE
	return forward.dot(offset) > cone * sqrt(gap)


## 이 적에게서 보이는 가장 겨누기 좋은 높이(가슴, 안 되면 머리). 안 보이면 0.
func _visible_height(eye: Vector3, at: Vector3, low: bool) -> float:
	var chest := 0.62 if low else 1.15
	_rays_left -= 1
	if smoke != null and smoke.blocks(eye, at + Vector3(0.0, chest, 0.0)):
		return 0.0
	if clear(eye, at + Vector3(0.0, chest, 0.0)):
		return chest
	var top := 0.94 if low else 1.6
	_rays_left -= 1
	return top if clear(eye, at + Vector3(0.0, top, 0.0)) else 0.0


static func _height_before(enemies: Array, id: int) -> float:
	for row: Array in enemies:
		if row[0] == id:
			return row[3]
	return 0.0


static func _sighting(
	id: int, entry: Participant, at: Vector3, height: float, eye: Vector3
) -> Array:
	var target = entry.player
	var toward := eye - at
	toward.y = 0.0
	var yaw: float = target.rotation.y
	var looking := Vector3(-sin(yaw), 0.0, -cos(yaw))
	return [
		id, at, target.velocity, height,
		looking.dot(toward.normalized()) > 0.75, target.weapon.state.since_last_shot < 0.2,
		entry.protected > 0.0, target.weapon.data.blade,
	]


## 아군 사격이 켜져 있을 때: 총구 앞에 우리 편이 있는지.
func _mate_in_the_way(peers: Dictionary[int, Participant], id: int, cmd: InputCmd) -> bool:
	var eye: Vector3 = peers[id].player.eye_position()
	var way := -Basis.from_euler(Vector3(cmd.pitch, cmd.yaw, 0.0)).z
	for other: int in peers:
		var mate = peers[other].player
		if other == id or not mate.alive or peers[other].team != peers[id].team:
			continue
		var to: Vector3 = mate.global_position + Vector3.UP - eye
		var along := to.dot(way)
		if along > 0.3 and (to - way * along).length() < 0.8:
			return true
	return false
