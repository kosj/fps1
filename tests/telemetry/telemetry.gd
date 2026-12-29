extends Node
## 봇 경기 텔레메트리: 실제 경기 장면을 화면 없이 돌리며 이동·킬 자리, 무기, 교전 거리, 교전 시간(TTK)을
## 모아 JSON으로 저장한다. tools/telemetry/report.py가 히트맵과 표를 만든다(맵·무기 균형을 볼 때).
##
##   godot --headless --fixed-fps 60 res://tests/telemetry/telemetry.tscn -- \
##     --spectate --bots=10 --map=depot --mode=tdm --seed=1 --time=300 --out=/tmp/depot.json
## --equal을 주면(봇 12명) 두 팀이 주무기 여섯 가지를 하나씩 똑같이 든다: 총끼리 견줄 때 쓴다.

const MAIN_SCENE := preload("res://game/main.tscn")
const Turned := preload("res://maps/turned.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Authority := preload("res://game/net/authority.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Participant := preload("res://game/net/participant.gd")
const SAMPLE_TICKS := 30

var _args := {}
var _game: Node
var _tick := 0
var _limit := 18000
var _map_id := 0
var _arena := Vector2.ZERO
var _boxes: Array = []
var _samples: Array = []
var _kills: Array = []
var _spawns: Array = []
var _was_alive := {}
var _born := {}
var _first_hurt := {}
var _health := {}


func _ready() -> void:
	_args = LaunchArgs.parse()
	_limit = int(float(_args.get("time", "300")) * 60.0)
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _physics_process(_delta: float) -> void:
	_tick += 1
	# 판이 끝나면 다음 맵으로 넘어가므로 시간과 팀 데스매치의 점수를 되돌려 둔다. 점수를 스스로 세는
	# 방식(점령전 등)은 판이 끝나므로, 맵이 바뀌는 순간 그때까지 모은 한 맵의 자료를 쓰고 끝낸다.
	(_game.get("_clock") as Object).set("time_left", 200.0)
	if str(_args.get("mode", "tdm")) == "tdm":
		_game.set("_team_scores", [0, 0])
	if _map_id == 0:
		_note_map()
	elif not is_instance_id_valid(_map_id):
		_save()
		return
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	if _tick == 10 and _args.has("equal"):
		_share_guns(peers)
	for id: int in peers:
		var entry: Participant = peers[id]
		var player: Node3D = entry.player
		var at := player.global_position
		var alive := bool(player.get("alive"))
		var health := float(player.get("health"))
		if alive and health < float(_health.get(id, 100.0)) and not _first_hurt.has(id):
			_first_hurt[id] = _tick
		if health >= 100.0:
			_first_hurt.erase(id)
		_health[id] = health
		if alive and not bool(_was_alive.get(id, false)):
			_spawns.append([_tick, entry.team, _xz(at)] + _threat(peers, id, at))
			_born[id] = _tick
		elif not alive and bool(_was_alive.get(id, false)):
			_log_kill(peers, id, entry, at)
		_was_alive[id] = alive
		if alive and _tick % SAMPLE_TICKS == 0:
			_samples.append([
				entry.team, snappedf(at.x, 0.1), snappedf(at.z, 0.1), snappedf(at.y, 0.1),
			])
	if _tick >= _limit:
		_save()


## 팀마다 주무기를 차례로 하나씩 나눠 준다. 부착물은 봇이 원래 받는 것을 그대로 쓴다.
func _share_guns(peers: Dictionary[int, Participant]) -> void:
	var given := {}
	for id: int in peers:
		var entry: Participant = peers[id]
		var team := entry.team
		var turn := int(given.get(team, 0))
		given[team] = turn + 1
		var step := turn + int(_args.get("seed", 0))
		var gun: int = Armory.PRIMARIES[step % Armory.PRIMARIES.size()]
		Authority.choose_primary(entry, Attachments.pack(gun, (turn * 7 + 3) % Attachments.BUILD_COUNT))


## 태어난 순간의 위험: [가장 가까운 적까지 거리, 나를 볼 수 있는(벽이 안 가리는) 가장 가까운 적까지 거리].
## 없으면 -1.
func _threat(peers: Dictionary[int, Participant], id: int, at: Vector3) -> Array:
	var nearest := INF
	var seen := INF
	var solo := str(_args.get("mode", "tdm")) == "ffa"
	for other: int in peers:
		var body: Node3D = peers[other].player
		var same := peers[other].team == peers[id].team and not solo
		if other == id or same or not bool(body.get("alive")):
			continue
		var distance := at.distance_to(body.global_position)
		nearest = minf(nearest, distance)
		var query := PhysicsRayQueryParameters3D.create(
			at + Vector3.UP * 1.5, body.global_position + Vector3.UP * 1.5, 1
		)
		if body.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			seen = minf(seen, distance)
	return [
		snappedf(nearest, 0.1) if nearest < INF else -1.0,
		snappedf(seen, 0.1) if seen < INF else -1.0,
	]


func _log_kill(
	peers: Dictionary[int, Participant], id: int, entry: Participant, at: Vector3
) -> void:
	var info: Array = entry.death
	if info.size() < 7 or not peers.has(int(info[0])):
		return
	var killer: Node3D = peers[int(info[0])].player
	_kills.append({
		"tick": _tick, "victim": id, "killer": int(info[0]), "cause": str(info[1]),
		"weapon": int(info[2]), "distance": int(info[4]), "headshot": bool(info[5]),
		"team": int(info[6]), "at": _xz(at), "from": _xz(killer.global_position),
		"height": snappedf(at.y, 0.1), "from_height": snappedf(killer.global_position.y, 0.1),
		"life": (_tick - int(_born.get(id, _tick))) / 60.0,
		# 두 사람이 든 주무기: 무기마다 킬/데스를 낼 때 쓴다(권총이나 수류탄으로 잡아도 주무기로 센다).
		"killer_primary": int(killer.get("primary")),
		"victim_primary": int(entry.player.get("primary")),
		"ttk": (_tick - int(_first_hurt.get(id, _tick))) / 60.0,
	})
	_first_hurt.erase(id)


func _xz(at: Vector3) -> Array:
	return [snappedf(at.x, 0.1), snappedf(at.z, 0.1)]


func _note_map() -> void:
	var map: Node = _game.get("_map")
	if map == null:
		return
	_map_id = map.get_instance_id()
	_arena = map.get("arena_size")
	for box: Array in map.get("layout_boxes"):
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		_boxes.append([
			center.x, center.y, center.z, size.x, size.y, size.z, Turned.yaw_of(box),
		])


func _save() -> void:
	var data := {
		"map": str(_args.get("map", "depot")), "mode": str(_args.get("mode", "tdm")),
		"seconds": _tick / 60.0, "arena": [_arena.x, _arena.y], "boxes": _boxes,
		"samples": _samples, "kills": _kills, "spawns": _spawns,
		"scores": _game.get("_team_scores"), "stats": _game.get("stats"),
	}
	var path := str(_args.get("out", "/tmp/telemetry.json"))
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))
	print("TELEMETRY ", path, " kills=", _kills.size())
	get_tree().quit()
