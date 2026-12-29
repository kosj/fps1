extends Node
## 총격 연출 캡처: 실제 봇 대전(depot)에서 적을 앞에 세워 두고, 조준선(소총·산탄총), 쏘는 순간,
## 맞힘·킬 마커와 킬 로그, 피격 방향, 발밑 수류탄 경고, 신관을 태우는 고리, 벽에 붙어 선 긴 총들을 찍는다.
##
##   xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     res://tests/shots/fight_shots.tscn -- --out=/tmp/fight
##   ... -- --only=wall,hurt     적은 장만 찍는다(fx_shots도 같다)

const MAIN_SCENE := preload("res://game/main.tscn")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Participant := preload("res://game/net/participant.gd")
const BOTS := 3
const FIRST_BOT := 1000
## 찍기 전 이만큼의 프레임만 그린다(소프트웨어 렌더러에서 한 장이 몇 초 걸린다).
const DRAW_LEAD := 2
## 이만큼의 프레임 앞에서부터는 체력 표시가 보통대로 돌아와 있다.
const CALM_LEAD := 8
## depot에서 서는 자리. 스폰은 무작위라, 고치기 전후를 같은 자리에서 견주려면 옮겨 세워야 한다.
const STAGE := Vector3(14.6, 0.1, 36.4)

var _out := "/tmp/fight"
var _game: Node
var _player: Node3D
var _tick := 0
## 차례: [프레임, 부를 함수 또는 찍을 이름].
var _plan: Array = []
var _spots := {}


func _ready() -> void:
	_out = str(LaunchArgs.parse().get("out", _out))
	DirAccess.make_dir_recursive_absolute(_out)
	_game = MAIN_SCENE.instantiate()
	add_child(_game)
	_plan = _make_plan()
	var only := str(LaunchArgs.parse().get("only", ""))
	if only != "":
		_plan = _plan.filter(func(step: Array) -> bool:
			return not step[1] is String or step[1] in only.split(","))


## 찍을 차례. 다른 장면(fx_shots.gd)은 이것만 바꾼다.
func _make_plan() -> Array:
	return [
		[5, _start], [40, _begin], [80, _place.bind(0, 0, 9.0)], [110, "hip_rifle"],
		[112, _press.bind("fire")], [122, "firing"], [123, _release.bind("fire")],
		[140, _place.bind(0, 2, 9.0)], [180, "hip_shotgun"],
		[182, _press.bind("aim")], [215, "aim_shotgun"], [216, _release.bind("aim")],
		[220, _place.bind(16, 0, 14.0)], [250, _press.bind("aim")], [285, "aim_dot"],
		[286, _hit.bind(false, false)], [288, "marker_hit"], [310, _hit.bind(true, true)],
		[315, "marker_kill"], [320, _release.bind("aim")], [330, _press.bind("grenade")], [400, "cook"],
		[402, _release.bind("grenade")], [405, "throw"], [480, _place.bind(0, 7, 14.0)],
		[520, "hip_lmg"], [522, _press.bind("aim")], [570, "aim_lmg"], [571, _release.bind("aim")],
		[600, _face_wall], [640, "wall"], [650, _hurt], [653, "hurt"],
		[660, _press.bind("aim")], [700, "wall_aim"], [701, _release.bind("aim")],
		[702, _swap.bind(6)], [760, "wall_dmr"], [762, _swap.bind(3)], [820, "wall_sniper"],
		[822, _swap.bind(2)], [880, "wall_shotgun"], [881, _press.bind("fire")],
		[883, "wall_fire"], [884, _release.bind("fire")], [885, _quit],
	]


func _physics_process(_delta: float) -> void:
	_tick += 1
	_hold_everyone()
	var drawing := false
	for step: Array in _plan:
		if step[1] is String:
			drawing = drawing or absi(int(step[0]) - _tick) <= DRAW_LEAD
	RenderingServer.render_loop_enabled = drawing
	for step: Array in _plan:
		if int(step[0]) != _tick:
			continue
		if step[1] is String:
			_snap(step[1])
		else:
			(step[1] as Callable).call()


func _snap(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, shot_name])
	print("FIGHT SHOT ", shot_name)


func _start() -> void:
	var map := "depot"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			map = arg.trim_prefix("--map=")
	_game.call("_on_start_requested", "bots", {"map": map, "mode": "tdm", "bots": BOTS})


func _begin() -> void:
	_player = _game.call("local_player")
	_player.set("require_mouse_capture", false)
	(_game.get("_clock") as Object).call("start", 600.0, 0.0)
	if str(LaunchArgs.parse().get("map", "depot")) == "depot":
		_player.global_position = STAGE


## 나를 가장 트인 쪽을 보게 세우고, 총을 쥐여 주고, 적들을 앞에 늘어놓는다.
func _place(build_step: int, weapon: int, distance: float) -> void:
	_player.call("set_primary", weapon + build_step)
	_face(true)
	_spots.clear()
	var ahead := -_player.global_basis.z
	var side := _player.global_basis.x
	for index in BOTS:
		_spots[FIRST_BOT + index] = _player.global_position + ahead * (distance + index * 3.0) \
			+ side * [0.0, -1.8, 1.8][index]


func _hold_everyone() -> void:
	if _player == null:
		return
	# 찍지 않는 동안에는 봇의 총알이나 제 수류탄에 죽지 않는다: 죽으면 다음 장이 부활 화면이 된다.
	var soon := _plan.any(func(step: Array) -> bool:
		return step[1] is String and absi(int(step[0]) - _tick) <= CALM_LEAD)
	_player.set("health", 100.0 if soon else 1.0e6)
	var peers: Dictionary[int, Participant] = _game.call("peers")
	for id: int in _spots:
		if peers.has(id) and bool(peers[id].player.get("alive")):
			peers[id].player.global_position = _spots[id]
			peers[id].player.set("velocity", Vector3.ZERO)
			peers[id].player.set("health", 100.0)


func _face(open: bool) -> void:
	var best := -1.0
	for step in 24:
		var yaw := TAU * step / 24.0
		var toward := Vector3.FORWARD.rotated(Vector3.UP, yaw)
		var eye: Vector3 = _player.call("eye_position")
		var aside := toward.cross(Vector3.UP)
		var room := 60.0
		# 트인 쪽은 1.5 m 너비로 잰다: 한 줄만 재면 모서리를 스치는 쪽을 트였다고 본다.
		for offset: Vector3 in ([Vector3.ZERO, aside * 1.5, -aside * 1.5] if open else [Vector3.ZERO]):
			var wall: Dictionary = _player.get("weapon").call("world_ray", eye + offset, toward, 1)
			if not wall.is_empty():
				room = minf(room, (eye + offset).distance_to(wall["position"]))
		var score := room if open else 100.0 - room
		if score > best:
			best = score
			_player.rotation.y = yaw
	_player.call("add_view_rotation", 0.0, -float(_player.get("view_pitch")) - 0.04)


func _face_wall() -> void:
	_spots.clear()
	_face(false)
	var toward := -_player.global_basis.z
	var wall: Dictionary = _player.get("weapon").call(
		"world_ray", _player.call("eye_position"), toward, 1)
	if not wall.is_empty():
		var at: Vector3 = wall["position"]
		_player.global_position = Vector3(at.x, _player.global_position.y, at.z) - toward * 0.55


## 그 자리에 선 채 주무기만 바꿔 든다.
func _swap(weapon: int) -> void:
	_player.call("set_primary", weapon)


func _press(action: String) -> void:
	Input.action_press(action)


func _release(action: String) -> void:
	Input.action_release(action)


func _hit(headshot: bool, killed: bool) -> void:
	_player.call("show_hit", headshot, killed)
	if not killed:
		return
	var view: Object = _game.get("_view")
	var hud: Node = _player.get("hud")
	view.call("show_kill", hud, 1001, 1002, 0, false, 1, ["", 2])
	view.call("show_kill", hud, 1002, 1001, 1, false, 1, ["frag", 0])
	view.call("show_kill", hud, 1, 1000, 0, true, 1, ["", 6])


func _hurt() -> void:
	var side := _player.global_basis.x
	_player.call("show_damage_from", _player.global_position + side * 12.0, 45.0)
	_player.call("show_damage_from", _player.global_position + _player.global_basis.z * 9.0, 12.0)
	var item := [FIRST_BOT, _player.global_position + side * 2.5 + Vector3.UP * 0.5,
		Vector3.DOWN, "frag", 0.0, 1]
	(_game.get("_grenades") as Object).callv("throw", item)


func _quit() -> void:
	get_tree().quit()
