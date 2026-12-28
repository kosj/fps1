extends SceneTree
## 다른 플레이어의 모습을 옆에서 찍는 화면 캡처: 총마다 드는 자세와 겨눈 높이, 맞고 움찔하기,
## 앞·뒤·머리에서 맞아 쓰러지기, 앞에서 본 모습. 맵 없이 중립 조명이라 빠르다.
##   xvfb-run godot --rendering-driver opengl3 --resolution 1280x480 --fixed-fps 60 \
##     --script res://tests/shots/soldier_shots.gd -- --out=/tmp/soldiers
## 결과: <out>/aim.png, front.png, flinch_<ms>.png, fall_<ms>.png
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
## 세워 둘 사람: [무기 번호, 부착물, 겨눈 높이(라디안), 앉았는지].
const LINE := [
	[0, 0, 0.0, false], [1, 0, 0.6, false], [2, 0, -0.6, false], [3, 0, 0.0, true],
	[4, 0, 0.0, false], [6, 0, 0.2, false], [7, 0, 0.0, false], [0, 1, 0.0, true],
	[8, 0, 0.0, false],
]
const FALL_TIMES := [0.1, 0.25, 0.42, 0.6, 1.1]

var _out := "/tmp/soldiers"
var _camera := Camera3D.new()
var _people: Array = []
var _frame := 0
var _shots: Array = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	_build_stage()
	for index in LINE.size():
		var person := RemoteAvatar.new()
		root.add_child(person)
		person.position = Vector3((index - (LINE.size() - 1) * 0.5) * 1.35, 0.0, 0.0)
		person.rotation.y = PI * 0.5
		_people.append(person)
	_camera.fov = 34.0
	_camera.position = Vector3(0.0, 1.1, 7.2)
	root.add_child(_camera)
	_shots = [[30, "aim"], [39, "front"], [43, "flinch_050"], [48, "flinch_130"]]
	for time: float in FALL_TIMES:
		_shots.append([60 + roundi(time * 60.0), "fall_%04d" % roundi(time * 1000.0)])


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_stand()
	elif _frame == 32:
		_turn_to_camera()
	elif _frame == 40:
		_flinch()
	elif _frame == 50:
		_stand()
	elif _frame == 60:
		_kill()
	# 찍을 때만 그린다(소프트웨어 렌더러에서 한 장이 몇 초 걸린다).
	RenderingServer.render_loop_enabled = _shots.any(func(shot: Array) -> bool:
		return absi(int(shot[0]) - _frame) <= 1)
	for shot: Array in _shots:
		if _frame == int(shot[0]) + 1:
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, shot[1]])
	return _frame > int(_shots.back()[0]) + 1


func _stand() -> void:
	for index in LINE.size():
		var person: RemoteAvatar = _people[index]
		person.rotation.y = PI * 0.5
		person.set_weapon(LINE[index][0], LINE[index][1])
		person.pitch = LINE[index][2]
		person.set_pose(LINE[index][3], true)


func _turn_to_camera() -> void:
	for person: RemoteAvatar in _people:
		person.rotation.y = PI


func _flinch() -> void:
	for index in LINE.size():
		var push := Vector3.RIGHT.rotated(Vector3.UP, index * TAU / LINE.size())
		(_people[index] as RemoteAvatar).hit_from(push, index % 4 == 3, false)


## 화면 왼쪽을 보고 선 사람들: 앞, 뒤, 머리, 옆에서 차례로 맞는다.
func _kill() -> void:
	for index in LINE.size():
		var person: RemoteAvatar = _people[index]
		var push: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.RIGHT, Vector3.BACK][index % 4]
		person.hit_from(push, index % 4 == 2, true)
		person.set_pose(person.low, false)


func _build_stage() -> void:
	var world := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color(0.55, 0.62, 0.7)
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.7, 0.7, 0.7)
	world.environment = air
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	floor_mesh.mesh = plane
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.4, 0.42, 0.4)
	floor_mesh.material_override = paint
	root.add_child(floor_mesh)
	# 판정 상자: 보이는 몸과 맞는지 바닥의 선으로 견준다.
	for index in LINE.size():
		var mark := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.02, 0.01, 1.2)
		mark.mesh = box
		mark.position = Vector3((index - (LINE.size() - 1) * 0.5) * 1.35, 0.0, 0.0)
		root.add_child(mark)
