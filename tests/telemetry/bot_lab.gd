extends Node
## 봇 실험실: 실제 경기 장면을 화면 없이 돌리며 봇이 어떻게 싸우는지 재어 글로 찍는다(봇을 조율할 때).
## 무기마다 거리별 명중률과 킬·데스, 하는 일의 비율, 막혀 있던 시간, 뭉친 정도, 판 길이를 본다.
##
##   godot --headless --fixed-fps 60 res://tests/telemetry/bot_lab.tscn -- \
##     --spectate --bots=10 --map=depot --mode=tdm --seed=1 --time=120 [--rules=코드] [--one-match]
##
## --human이면 봇 하나를 보통 실력의 사람 흉내(human_model.gd)로 바꿔 그 사람의 킬/데스를 찍는다.
## --human=5면 같은 팀의 다섯을 바꿔 함께 센다(한 판으로 더 많이 잰다). --expect-kd=1.2,2.6이면 킬/데스가
## 그 사이가 아닐 때 실패로 끝난다. 난이도마다의 표는 docs/bot_levels.md에 있다.
## --log-kills면 킬마다 한 줄(시각, 죽은 사람, Authority.death_info)을 찍는다.
## --duel=2,0이면 팀 0의 봇은 모두 2번 총, 팀 1은 모두 0번 총만 든다(한 총의 쓰임새를 잴 때).
## 감염이면 생존자가 하나씩 줄어든 때와 감염자의 체력을 한 줄로 찍는다(고루 줄어드는지, 한꺼번에 무너지는지).
## 다른 사람의 몸과 손에 든 총은 아무도 보지 않으므로 떼어 내고 돌린다. 계산의 3할이 준다.
## --one-match면 판 하나가 끝날 때까지(최대 --time초) 돌리고 길이와 점수를 찍는다.
## --wave=8이면 생존을 그 물결부터 시작한다. --human과 함께면 진짜 경기처럼 그 사람의 목숨이 다할 때 진다.
## --expect-wave=10이면 그 물결까지 싸우지 못했을 때(적이 다 들어오기 전에 끝났을 때도) 실패로 끝난다.

const MAIN_SCENE := preload("res://game/main.tscn")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const HumanModel := preload("res://tests/telemetry/human_model.gd")
const Participant := preload("res://game/net/participant.gd")
const HUMAN_ID := 1000
const Armory := preload("res://game/weapons/armory.gd")
const Authority := preload("res://game/net/authority.gd")
const BANDS := [6.0, 12.0, 20.0, 30.0, 200.0]
const MARK := 5
const MODES := ["order", "fight", "hunt", "cover", "evade"]

var _args := {}
var _game: Node
var _tick := 0
var _limit := 7200
var _hits_seen := 0
## 무기 번호 -> {shots, hits(구간별 목록), kills, deaths, ttk, time}.
var _guns := {}
var _was_alive := {}
var _hurt_at := {}
var _mode_ticks := [0, 0, 0, 0, 0]
var _alive_ticks := 0
var _still_ticks := 0
var _alone := 0.0
var _causes := {}
var _heads := 0
var _lives: Array = []
var _born := {}
var _ttks: Array = []
var _visited := {}
## 사람 흉내들의 id와, 그들이 쏜 탄과 맞힌 탄.
var _humans: Array = []
var _human_shots := 0
var _human_hits := 0
## 마지막으로 적은 폭탄전의 라운드.
var _round_noted := 0
## 감염: 지난 틱의 생존자 수, 줄어든 때(초), 감염자가 태어난 체력.
var _left := -1
var _falls: Array = []
var _infected_health: Array = []
## 앞선 팀이 MARK점을 더할 때마다의 시각(분). 목표 점수를 바꾸면 판이 얼마나 길지 한 판으로 안다.
var _marks: Array = []


func _ready() -> void:
	_args = LaunchArgs.parse()
	_limit = int(float(_args.get("time", "120")) * 60.0)
	_game = MAIN_SCENE.instantiate()
	add_child(_game)
	_strip()
	if _args.has("human"):
		_swap_in_humans(maxi(int(str(_args["human"])), 1))
	if _args.has("wave"):
		_game.get("_rules").survival.wave = int(_args["wave"])


## 화면이 없으므로 아무도 보지 않는 것을 떼어 낸다.
func _strip() -> void:
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	for id: int in peers:
		var entry: Participant = peers[id]
		if entry.avatar != null:
			entry.avatar.queue_free()
			entry.avatar = null


func _physics_process(_delta: float) -> void:
	_tick += 1
	var clock: Object = _game.get("_clock")
	if not _args.has("one-match"):
		clock.set("time_left", 200.0)
		if _game.get("_rules").mode == "tdm":
			_game.set("_team_scores", [0, 0])
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	if _args.has("duel") and _tick <= 2:
		for id: int in peers:
			var gun := int(str(_args["duel"]).get_slice(",", peers[id].team))
			peers[id].kit = [gun, gun]
			Authority.choose_primary(peers[id], gun)
	for id: int in peers:
		_watch(peers, id)
	_note_round(_game.get("_rules").bomb)
	_note_wave(_game.get("_rules").survival, peers)
	_note_infection(peers)
	var lead := int((_game.get("_team_scores") as Array).max())
	while lead >= MARK * (_marks.size() + 1):
		_marks.append(snappedf(_tick / 3600.0, 0.1))
	var finished := int(_game.get("stats")["matches_finished"]) > 0 or _human_out(peers)
	if _tick >= _limit or finished and _args.has("one-match"):
		_report(finished)


## 폭탄전의 라운드가 끝날 때마다 한 줄: 공격팀, 놓은 자리, 끝난 까닭, 이긴 팀.
func _note_round(bomb: RefCounted) -> void:
	if bomb == null or bomb.fighting() or bomb.number == _round_noted:
		return
	_round_noted = bomb.number
	print("ROUND %d ends at %.1f min: team %d attacks, planted at %s, %s, team %d wins (%s)" % [
		bomb.number, _tick / 3600.0, bomb.attackers,
		bomb.sites[bomb.planted][0] if bomb.planted >= 0 else "none", bomb.how, bomb.last_winner,
		"attack" if bomb.last_winner == bomb.attackers else "defence"])


## 생존의 물결을 막을 때마다 한 줄: 걸린 때와 그때까지 사람 흉내가 쓰러진 횟수.
func _note_wave(survival: RefCounted, peers: Dictionary[int, Participant]) -> void:
	if survival == null or survival.cleared <= _round_noted:
		return
	_round_noted = survival.cleared
	print("WAVE %d cleared at %.1f min, stand-in fell %d times" % [survival.cleared, _tick / 3600.0,
		peers[HUMAN_ID].deaths if peers.has(HUMAN_ID) else 0])


func _note_infection(peers: Dictionary[int, Participant]) -> void:
	var infection: RefCounted = _game.get("_rules").infection
	if infection == null:
		return
	var left: int = infection.survivors(peers).size()
	if _left > left:
		_falls.append("%d at %.0f s" % [left, _tick / 60.0])
	_left = left


## 생존에서 사람 흉내가 목숨을 다 썼는지. 진짜 경기는 여기서 끝난다(roster.gd의 _humans_out). 사람 흉내는
## 봇 자리에 앉아 있어 그 규칙에 걸리지 않으므로 여기서 본다.
func _human_out(peers: Dictionary[int, Participant]) -> bool:
	if not _args.has("human") or _game.get("_rules").survival == null:
		return false
	return not peers[HUMAN_ID].player.alive and peers[HUMAN_ID].lives == 0


## 첫 봇과 같은 팀의 봇 count명을 바꾼다.
func _swap_in_humans(count: int) -> void:
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	for id: int in peers:
		if _humans.size() < count and peers[id].kind == "bot" \
				and peers[id].team == peers[HUMAN_ID].team:
			_swap_in_human(peers[id], int(_args.get("seed", "1")) * 31 + 7 + id - HUMAN_ID)
			_humans.append(id)


func _swap_in_human(entry: Participant, number: int) -> void:
	entry.player.weapon.fired.disconnect(entry.bot.on_fired)
	var human := HumanModel.new(number)
	entry.bot = human
	# 생존의 우리 편 봇은 사람 곁을 지킨다(bot_orders.gd의 _guard_people).
	entry.leads = true
	# 사람이 처음 드는 총으로. 봇의 주머니에서 저격총이 나온 판은 사람의 실력을 재지 못한다.
	entry.kit = [Armory.PRIMARIES[0], Armory.PRIMARIES[0]]
	Authority.choose_primary(entry, entry.kit[0])
	entry.player.weapon.fired.connect(human.on_fired)


func _watch(peers: Dictionary[int, Participant], id: int) -> void:
	var entry: Participant = peers[id]
	var player = entry.player
	if not _was_alive.has(id):
		player.weapon.fired.connect(_on_fired.bind(id))
	var alive: bool = player.alive
	if alive:
		_alive_ticks += 1
		_gun(player.weapon.weapon_id())["time"] += 1
		if player.horizontal_speed() < 0.4:
			_still_ticks += 1
		if entry.bot != null:
			_mode_ticks[entry.bot.mode] += 1
		_alone += _mate_gap(peers, id)
		var cell := Vector2i(roundi(player.global_position.x / 4.0),
			roundi(player.global_position.z / 4.0))
		_visited[cell] = int(_visited.get(cell, 0)) + 1
		if player.health >= 99.0:
			_hurt_at.erase(id)
		elif not _hurt_at.has(id):
			_hurt_at[id] = _tick
	if alive and not bool(_was_alive.get(id, false)):
		_born[id] = _tick
		if _left >= 0 and entry.max_health > 0.0 and entry.team == 1:
			_infected_health.append(roundi(entry.max_health))
	elif not alive and bool(_was_alive.get(id, false)):
		_on_death(id, entry)
	_was_alive[id] = alive


func _on_death(id: int, entry: Participant) -> void:
	_lives.append((_tick - int(_born.get(id, _tick))) / 60.0)
	_gun(int(Armory.Attachments.primary_of(entry.primary)))["deaths"] += 1
	var info: Array = entry.death
	if _args.has("log-kills"):
		print("KILL %.1f s: %d (team %d) %s, lives %d" % [
			_tick / 60.0, id, entry.team, info, entry.lives])
	if info.size() < 7:
		return
	var killer: Participant = _game.get("_peers").get(int(info[0]))
	if killer != null:
		_gun(int(Armory.Attachments.primary_of(killer.primary)))["carried"] += 1
	_causes[info[1]] = int(_causes.get(info[1], 0)) + 1
	if str(info[1]) == "gun":
		var gun := _gun(int(info[2]))
		gun["kills"] += 1
		gun["reach"] += int(info[4])
	_heads += int(bool(info[5]))
	_ttks.append((_tick - int(_hurt_at.get(id, _tick))) / 60.0)
	_hurt_at.erase(id)


func _on_fired(_kick: Vector2, id: int) -> void:
	var hits := int(_game.get("stats")["server_hits"])
	var landed := hits > _hits_seen
	_hits_seen = hits
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	var entry: Participant = peers[id]
	if entry.bot == null:
		return
	if id in _humans:
		_human_shots += 1
		_human_hits += int(landed)
	var distance := 100.0
	var target: int = entry.bot.target
	if peers.has(target):
		distance = entry.player.global_position.distance_to(
			peers[target].player.global_position)
	var gun := _gun(entry.player.weapon.weapon_id())
	for band in BANDS.size():
		if distance < BANDS[band]:
			gun["shots"][band] += 1
			gun["hits"][band] += int(landed)
			return


func _gun(id: int) -> Dictionary:
	if not _guns.has(id):
		_guns[id] = {"shots": [0, 0, 0, 0, 0], "hits": [0, 0, 0, 0, 0], "kills": 0, "deaths": 0,
			"time": 0, "reach": 0, "carried": 0}
	return _guns[id]


func _mate_gap(peers: Dictionary[int, Participant], id: int) -> float:
	var best := 60.0
	for other: int in peers:
		if other != id and peers[other].team == peers[id].team \
				and peers[other].player.alive:
			best = minf(best, peers[id].player.global_position.distance_to(
				peers[other].player.global_position))
	return best


func _report(finished: bool) -> void:
	set_physics_process(false)
	var minutes := _tick / 3600.0
	var stats: Dictionary = _game.get("stats")
	var kills := int(stats["total_kills"])
	print("LAB %s %s bots=%s %s: %.1f min, kills/min %.1f, scores %s%s" % [
		_args.get("mode", "tdm"), _args.get("map", "?"), _args.get("bots", "5"),
		_args.get("difficulty", "normal"), minutes, kills / minutes, _game.get("_team_scores"),
		" FINISHED" if finished else ""])
	if not _humans.is_empty():
		var tally := _human_tally()
		print("  HUMAN kills %d deaths %d K/D %.2f accuracy %d%%" % [tally[0], tally[1],
			tally[0] / maxf(tally[1], 1.0), 100 * _human_hits / maxi(_human_shots, 1)])
	if _left >= 0:
		_infected_health.sort()
		print("  survivors left: %s" % ", ".join(PackedStringArray(_falls)))
		print("  infected health p10 %d, p50 %d, p90 %d" % [_pick(_infected_health, 0.1),
			_pick(_infected_health, 0.5), _pick(_infected_health, 0.9)])
	print("  leader at every %d points (min): %s" % [MARK, _marks])
	_ttks.sort()
	_lives.sort()
	print("  head %d%%, ttk p50 %.2f, life p50 %.1f p90 %.1f, causes %s" % [
		100 * _heads / maxi(kills, 1), _pick(_ttks, 0.5), _pick(_lives, 0.5), _pick(_lives, 0.9),
		_causes])
	print("  grenades thrown %d, blast hits %d, flashed %d" % [
		stats["grenades"], stats["blast_hits"], stats["flashed"]])
	var share := PackedStringArray()
	for index in MODES.size():
		share.append("%s %d%%" % [MODES[index], 100 * _mode_ticks[index] / maxi(_alive_ticks, 1)])
	print("  %s; still %d%%, nearest mate %.1f m, cells %d; captures %d, tags %d, hill %d%s" % [
		", ".join(share), 100 * _still_ticks / maxi(_alive_ticks, 1),
		_alone / maxi(_alive_ticks, 1), _visited.size(), stats["zone_captures"],
		stats["tags_confirmed"], stats["hill_time"], _mode_notes(stats)])
	var ids := _guns.keys()
	ids.sort()
	for id: int in ids:
		var gun: Dictionary = _guns[id]
		var cells := PackedStringArray()
		for band in BANDS.size():
			var shots: int = gun["shots"][band]
			cells.append("%4d/%2d%%" % [shots, 100 * gun["hits"][band] / maxi(shots, 1)])
		print(("  gun %d: kills %3d, by its carriers %3d deaths %3d K/D %.2f reach %4.1f m"
			+ " | shots/acc <6 %s <12 %s <20 %s <30 %s far %s") % ([id, gun["kills"], gun["carried"],
			gun["deaths"], gun["carried"] / maxf(gun["deaths"], 1.0),
			gun["reach"] / maxf(gun["kills"], 1.0)] + Array(cells)))
	get_tree().quit(int(_fell_short() or _off_the_mark()))


## 사람 흉내들의 [킬, 데스].
func _human_tally() -> Array:
	var tally := [0, 0]
	for id: int in _humans:
		var human: Participant = _game.get("_peers")[id]
		tally[0] += human.kills
		tally[1] += human.deaths
	return tally


## --expect-kd: 사람 흉내의 킬/데스가 정한 폭을 벗어났는지.
func _off_the_mark() -> bool:
	if not _args.has("expect-kd"):
		return false
	var band := str(_args["expect-kd"]).split(",")
	var tally := _human_tally()
	var ratio: float = tally[0] / maxf(tally[1], 1.0)
	if ratio >= float(band[0]) and ratio <= float(band[1]):
		return false
	print("FAIL the stand-in's K/D is %.2f, expected %s to %s" % [ratio, band[0], band[1]])
	return true


## --expect-wave: 그 물결의 적이 모두 들어올 때까지 싸웠는지.
func _fell_short() -> bool:
	var wanted := int(_args.get("expect-wave", "0"))
	if wanted == 0:
		return false
	var survival: RefCounted = _game.get("_rules").survival
	if survival.wave > wanted or survival.wave == wanted and survival.fighting() \
			and survival.waiting == 0:
		return false
	print("FAIL wave %d was not played to the end" % wanted)
	return true


## 방식에서만 뜻이 있는 것: 주운 군번줄과 버린 군번줄, 막은 물결.
func _mode_notes(stats: Dictionary) -> String:
	if stats.has("tags_denied"):
		return ", denied %d, expired %d" % [stats["tags_denied"], stats["tags_expired"]]
	if stats.has("plants") and _game.get("_rules").bomb != null:
		return ", planted %d, defused %d, blown up %d" % [stats["plants"], stats["defuses"],
			stats.get("blasts", 0)]
	var survival: RefCounted = _game.get("_rules").survival
	if survival == null:
		return ""
	return ", cleared %d, wave %d, %d to go, %d not in yet" % [survival.cleared, survival.wave,
		survival.remaining(_game.get("_peers")), survival.waiting]


static func _pick(sorted: Array, at: float) -> float:
	return sorted[int((sorted.size() - 1) * at)] if not sorted.is_empty() else 0.0
