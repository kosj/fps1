extends Node3D
## 총의 움직임을 증거로 남기는 도구. 실제 맵에 플레이어를 세우고 총과 동작마다 프레임을 1/60초마다
## 차례대로 저장하고, 같은 프레임의 수치(총의 자리와 각도, 카메라, 노리쇠, 탄피)를 CSV로 적는다.
## 실행: godot --fixed-fps 60 res://tests/shots/motion_shots.tscn -- --out=build/motion --guns=0,3
##   --guns     무기 번호(armory.gd). 기본은 칼을 뺀 모두. 5는 칼.
##   --actions  shot burst reload empty draw first sprint melee throw walk turn land.
##   --aims     hip,ads. 정조준한 채 하지 않는 동작은 hip만 찍는다.
##   --every=N  N프레임마다 한 장만 저장한다. 0이면 그림 없이 CSV만(--headless로 빠르게).
##   --last=N   동작마다 N프레임까지만, --since=N은 N프레임부터만 그림을 남긴다.
##   --map=NAME 맵(기본 depot). test_flat이면 빈 평지에 하늘과 해만 두어 몇 배 빨리 찍는다.
##   --look=도  시선의 상하. --png 손실 없는 그림(기본은 JPG).
##   --hud      화면 표시를 남긴다(기본은 총과 탄피를 가리지 않게 끈다).
## 결과: <out>/<총>_<동작>_<hip|ads>/f_000.jpg ... 와 motion.csv. tools/telemetry/motion_sheet.py가
## 이것으로 연속 사진, 영상, 반동 그래프를 만든다. 옛 코드에서도 돌도록 부품은 이름으로 찾는다.

const PLAYER_SCENE := preload("res://game/player/player.tscn")
const Armory := preload("res://game/weapons/armory.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
const SETTLE := 70
## 동작을 시작하기 전에 찍어 두는 프레임(쉬는 자세가 기준이 된다).
const LEAD := 4
const FPS := 60.0
const HIP_ONLY := ["draw", "first", "sprint", "melee", "throw", "walk", "turn", "land"]
const NAMES := {0: "vk7", 1: "kestrel", 2: "m90", 3: "lr12", 4: "p9", 5: "k7", 6: "dr8", 7: "l75",
	8: "rv6"}
## 연사로 찍는 발수. 손으로 넘기는 총은 느려서 세 발이면 된다.
const BURST := 8
const SLOW_BURST := 3
const HELD_KEYS := ["fire", "aim", "reload", "move_forward", "sprint", "melee", "grenade", "jump",
	"weapon_1", "weapon_2"]
const HEAD := "frame,time,shot,ammo,gun_x_mm,gun_y_mm,gun_z_mm,gun_pitch_deg,gun_yaw_deg," \
	+ "gun_roll_deg,sight_x_deg,sight_y_deg,cam_pitch_deg,cam_yaw_deg,cam_roll_deg,cam_fov," \
	+ "view_pitch_deg,view_yaw_deg,action_mm,mag_mm,hammer_deg,cylinder_deg,casings," \
	+ "case1_x,case1_y,case1_z,case2_x,case2_y,case2_z,case3_x,case3_y,case3_z"

var _player: CharacterBody3D
var _out := "build/motion"
var _every := 1
var _format := "jpg"
var _look := 0.0
var _hud := false
var _most := 100000
var _since := 0
var _jobs: Array = []
var _job := -1
var _folder := ""
var _frame := 0
var _last := 0
## 지난 프레임까지 쏜 수와 남은 탄. 틱은 이 노드보다 먼저 돌아서, 그림과 맞추려면 하나 늦춰 읽는다.
var _shots := 0
var _shots_seen := 0
var _ammo_seen := 0
var _start_shots := 0
var _rows := PackedStringArray()
var _rest := Transform3D.IDENTITY
var _view_rest := Vector2.ZERO
var _spawn := Vector3.ZERO
var _spawn_yaw := 0.0


func _ready() -> void:
	var guns := [0, 1, 2, 3, 6, 7, 4, 8]
	var actions := ["shot", "burst"]
	var aims := ["hip", "ads"]
	var map_name := "depot"
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--out": _out = value
			"--guns": guns = Array(value.split(",")).map(func(x: String) -> int: return int(x))
			"--actions": actions = Array(value.split(","))
			"--aims": aims = Array(value.split(","))
			"--every": _every = int(value)
			"--map": map_name = value
			"--look": _look = float(value)
			"--png": _format = "png"
			"--hud": _hud = true
			"--last": _most = int(value)
			"--since": _since = int(value)
	for gun: int in guns:
		for action: String in actions:
			for aim: String in aims:
				if aim == "hip" or not HIP_ONLY.has(action) and gun != 5:
					_jobs.append([gun, action, aim])
	var map := (load("res://maps/%s/%s.tscn" % [map_name, map_name]) as PackedScene).instantiate()
	add_child(map)
	if map_name == "test_flat":
		_light_flat()
	_player = PLAYER_SCENE.instantiate()
	_player.set("require_mouse_capture", false)
	if map.has_method("spawn_points"):
		var points: Array = map.call("spawn_points", 0)
		if not points.is_empty():
			_spawn = (points[0] as Transform3D).origin + Vector3.UP * 0.1
			_spawn_yaw = (points[0] as Transform3D).basis.get_euler().y
	_player.position = _spawn
	add_child(_player)
	_player.hud.visible = _hud
	_next_job()


## 빈 평지에 바닥 그림과 하늘, 해를 둔다.
func _light_flat() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load("res://maps/textures/concrete_floor_diff.jpg")
	stone.albedo_color = Color(0.8, 0.78, 0.75)
	stone.uv1_scale = Vector3(50.0, 50.0, 1.0)
	plane.material = stone
	ground.mesh = plane
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.55, 0.62, 0.7)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	sky.environment.ambient_light_energy = 0.7
	add_child(sky)


## 이 노드가 나무의 맨 위라 자식보다 먼저 돈다. 그래서 여기서 읽는 수치와 그림은 둘 다 지난 프레임의 것이다.
func _process(_delta: float) -> void:
	if _job >= _jobs.size():
		return
	_frame += 1
	var at := _frame - SETTLE
	RenderingServer.render_loop_enabled = _every > 0 and at >= maxi(_since, 0) - 2
	if at < 0:
		_player.view_model.visible = true
		return
	if at == 0:
		_rest = _gun_pose()
		_view_rest = Vector2(_player.view_pitch, _player.rotation.y)
		_start_shots = _player.weapon.shots_fired
		_shots = _start_shots
	else:
		_record(at - 1)
	_shots_seen = _player.weapon.shots_fired
	_ammo_seen = _player.weapon.state.ammo
	_act(_jobs[_job][1], at)
	if at > _last:
		_finish_job()


func _next_job() -> void:
	_job += 1
	for key: String in HELD_KEYS:
		Input.action_release(key)
	if _job >= _jobs.size():
		get_tree().quit()
		return
	var gun: int = _jobs[_job][0]
	var action: String = _jobs[_job][1]
	_folder = "%s/%s_%s_%s" % [_out, NAMES.get(gun, str(gun)), action, _jobs[_job][2]]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_folder))
	_frame = 0
	_rows = PackedStringArray([HEAD])
	_player.global_position = _spawn
	_player.velocity = Vector3.ZERO
	_player.rotation.y = _spawn_yaw
	(_player.get("_head") as Node3D).rotation.x = deg_to_rad(_look)
	if gun != Armory.SIDEARM:
		_player.call("set_primary", gun)
	# 같은 총을 다시 찍을 때도 탄창을 채우고 쌓인 반동을 지운다.
	_player.weapon.reset()
	Input.action_press("weapon_2" if gun == Armory.SIDEARM else "weapon_1")
	var data: Resource = Armory.WEAPONS[gun]
	if _jobs[_job][2] == "ads":
		Input.action_press("aim")
	_last = mini(_length(action, data), _most)


## 이 동작을 몇 프레임까지 찍을지.
func _length(action: String, data: Resource) -> int:
	var seconds := 1.0
	match action:
		"shot":
			seconds = maxf(0.8, float(data.fire_interval) + 0.35)
		"burst":
			seconds = float(data.fire_interval) * (_burst(data) - 1) + 0.9
		"reload":
			seconds = WeaponState.reload_duration(data, _left_for(data)) + 0.25
		"empty":
			seconds = WeaponState.reload_duration(data, 0) + 0.25
		"draw":
			seconds = float(data.swap_time) + 0.45
		"first":
			seconds = float(data.swap_time) + 1.0
		"sprint":
			seconds = 1.55
		"walk":
			seconds = 1.6
		"land":
			seconds = 1.3
	return LEAD + int(seconds * FPS)


func _burst(data: Resource) -> int:
	return SLOW_BURST if data.hand_cycled() else BURST


func _left_for(data: Resource) -> int:
	return int(data.magazine_size) - 3 if data.loads_shells() else int(data.magazine_size) / 3


## 프레임마다 누를 단추.
func _act(action: String, at: int) -> void:
	var data: Resource = _player.weapon.data
	var state: Object = _player.weapon.state
	match action:
		"shot":
			_hold("fire", at in [LEAD, LEAD + 1])
		"burst":
			var fired: int = _player.weapon.shots_fired - _start_shots
			var pressed := at >= LEAD and fired < _burst(data)
			_hold("fire", pressed and (data.automatic or at % 4 < 2))
			if state.ammo == 0 and fired < _burst(data):
				state.ammo = 1
		"reload", "empty":
			if at == LEAD - 1:
				state.ammo = 0 if action == "empty" else _left_for(data)
				_player.weapon.ammo_changed.emit(state.ammo, data.magazine_size)
			_hold("reload", at in [LEAD, LEAD + 1])
		"draw", "first":
			if at == LEAD:
				# 처음 꺼내는 것으로 친다(옛 코드에는 그런 구분이 없다).
				var drawn: Variant = _player.view_model.get("_drawn")
				if action == "first" and drawn is Dictionary:
					drawn.clear()
				_player.weapon.weapon_changed.emit(data)
		"sprint":
			_hold("move_forward", at >= LEAD and at < 60)
			_hold("sprint", at >= LEAD and at < 54)
		"walk":
			_hold("move_forward", at >= LEAD and at < 76)
		"melee":
			_hold("melee", at in [LEAD, LEAD + 1])
		"throw":
			_hold("grenade", at in [LEAD, LEAD + 1])
		"land":
			_hold("jump", at in [LEAD, LEAD + 1])
		"turn":
			# 0.2초에 오른쪽으로 90도 돌고 멈춘다.
			if at >= LEAD and at < LEAD + 12:
				_player.add_view_rotation(-deg_to_rad(7.5), 0.0)
				_player.view_model.add_look_delta(Vector2(75.0, 0.0))


func _hold(key: String, down: bool) -> void:
	if down:
		Input.action_press(key)
	else:
		Input.action_release(key)


func _camera() -> Camera3D:
	return _player.get("_camera") as Camera3D


## 카메라에서 본 총의 자리.
func _gun_pose() -> Transform3D:
	var rig := _camera()
	return rig.global_transform.affine_inverse() * (_player.view_model as Node3D).global_transform


func _part(part_name: String) -> Node3D:
	var model := _player.view_model.get("_model") as Node3D
	return model.find_child(part_name, true, false) as Node3D if model != null else null


func _record(index: int) -> void:
	if _every > 0 and index >= _since and index % _every == 0:
		var image := get_viewport().get_texture().get_image()
		if _format == "png":
			image.save_png("%s/f_%03d.png" % [_folder, index])
		else:
			image.convert(Image.FORMAT_RGB8)
			image.save_jpg("%s/f_%03d.jpg" % [_folder, index], 0.9)
	var pose := _gun_pose()
	var moved := (pose.origin - _rest.origin) * 1000.0
	var turn := (pose.basis * _rest.basis.inverse()).orthonormalized().get_euler()
	var camera := _camera()
	var data: Resource = _player.weapon.data
	var ahead: float = data.bead_distance if data.bead_distance > 0.0 else 0.55
	var bead := pose * Vector3(0.0, data.sight_height, -ahead)
	var row := [index, "%.4f" % (index / FPS), _shots_seen - _shots, _ammo_seen,
		moved.x, moved.y, moved.z, rad_to_deg(turn.x), rad_to_deg(turn.y), rad_to_deg(turn.z),
		rad_to_deg(atan2(bead.x, -bead.z)), rad_to_deg(atan2(bead.y, -bead.z)),
		rad_to_deg(camera.rotation.x), rad_to_deg(camera.rotation.y), rad_to_deg(camera.rotation.z),
		camera.fov, rad_to_deg(_player.view_pitch - _view_rest.x),
		rad_to_deg(wrapf(_player.rotation.y - _view_rest.y, -PI, PI)),
		_shift("action"), _shift("mag"), _turned("hammer", 0), _turned("cylinder", 2)]
	_shots = _shots_seen
	var cases := _casings()
	row.append(cases.size())
	for slot in 3:
		var at: Vector3 = cases[slot] if slot < cases.size() else Vector3.INF
		for axis in 3:
			row.append(at[axis] if at.is_finite() else "")
	_rows.append(",".join(row.map(func(value: Variant) -> String:
		return "%.3f" % value if value is float else str(value))))


## 부품이 제자리에서 옮겨 간 거리(mm).
func _shift(part_name: String) -> float:
	var part := _part(part_name)
	return part.position.length() * 1000.0 if part != null and part.visible else 0.0


func _turned(part_name: String, axis: int) -> float:
	var part := _part(part_name)
	return rad_to_deg(part.rotation[axis]) if part != null else 0.0


## 공중과 바닥의 탄피(가장 새것부터, 카메라 기준 m). 옛 코드는 엔진의 입자라 자리를 알 수 없다.
func _casings() -> Array:
	var node := get_tree().get_first_node_in_group(&"casings")
	if node == null:
		return []
	var eye := _camera().global_transform.affine_inverse()
	return (node.call("places") as Array).map(func(at: Vector3) -> Vector3: return eye * at)


func _finish_job() -> void:
	var file := FileAccess.open(_folder + "/motion.csv", FileAccess.WRITE)
	file.store_string("\n".join(_rows) + "\n")
	print("MOTION ", _folder)
	_next_job()
