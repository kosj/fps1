extends SceneTree
## 다른 플레이어의 모습을 찍는 화면 캡처. 맵 없이 중립 조명이라 빠르다(1분 안팎).
##   xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 --fixed-fps 60 \
##     --script res://tests/shots/soldier_shots.gd -- --out=/tmp/soldiers [--only=aim,run] [--low]
## 결과(<out>/*.png):
##   aim, front, back      총마다 정조준한 자세를 옆, 앞, 뒤에서(위아래로 겨눈 사람과 앉은 사람 포함)
##   ready                 들고만 있는 자세를 앞에서. 아군과 적이 번갈아 선다
##   teams, teams_back     적 셋과 아군 셋을 가까이서(차림과 옷감)
##   looks, looks_back     보통 적, 중화기병, 저거넛, 감염된 적과 아군, 보통 아군
##   camo                  위장을 입힌 남의 총
##   hands_<이름>          두 손이 총에 닿은 자리를 가까이서(앞 왼쪽, 오른쪽)
##   reload_<이름>         재장전 한 번을 여섯 순간으로 나눠 나란히
##   run, slide, air       달리기, 미끄러지기, 뛰어오르고 떨어지기
##   range                 5, 15, 40 m 앞의 적과 아군
##   flinch_<ms>, fall_<ms> 맞고 움찔하기, 앞·뒤·머리에서 맞아 쓰러지기
## --sequence=run,fall_back(또는 all)을 주면 움직임마다 옆과 앞에서 1초 60장을 찍는다(soldier_sequence.gd).
## --every=2면 두 프레임에 한 장이다.
const Sequence := preload("res://tests/shots/soldier_sequence.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const Settings := preload("res://game/core/settings.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
## 세워 둘 사람: [무기 번호, 부착물, 겨눈 높이(라디안), 앉았는지].
const LINE := [
	[0, 0, 0.0, false], [1, 0, 0.6, false], [2, 0, -0.6, false], [3, 0, 0.0, true],
	[4, 0, 0.0, false], [6, 0, 0.2, false], [7, 0, 0.0, false], [0, 1, 0.0, true],
	[8, 0, 0.0, false],
]
const GUNS := {"rifle": 0, "smg": 1, "shotgun": 2, "sniper": 3, "pistol": 4,
	"revolver": 8, "dmr": 6, "lmg": 7}
const GAP := 1.35
## 재장전 그림의 순간들(걸리는 시간에서 차지하는 몫).
const RELOAD_SHARES := [0.08, 0.26, 0.4, 0.55, 0.7, 0.86]
const FALL_TIMES := [0.1, 0.25, 0.42, 0.6, 0.85, 1.6]
const RELOAD_FRAMES := 200
## 자세가 자리 잡을 때까지 흘리는 프레임.
const SETTLE := 40

var _out := "/tmp/soldiers"
var _camera := Camera3D.new()
var _people: Array = []
var _frame := 0
## 장마다 [이름, 준비 함수, 그 뒤 찍을 때까지의 프레임, 매 프레임 부를 함수].
var _plan: Array = []
var _step := -1
var _left := 0
var _sequence: Sequence


func _initialize() -> void:
	var only: PackedStringArray = []
	var motions: PackedStringArray = []
	var every := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--sequence="):
			motions = arg.trim_prefix("--sequence=").split(",")
		elif arg.begins_with("--every="):
			every = int(arg.trim_prefix("--every="))
		elif arg == "--low":
			Settings.write(Settings.LOW_GRAPHICS, true)
	DirAccess.make_dir_recursive_absolute(_out)
	_build_stage(motions.is_empty())
	if not motions.is_empty():
		_sequence = Sequence.new(root, motions, _out, every)
		return
	for index in LINE.size():
		var person := RemoteAvatar.new()
		root.add_child(person)
		_people.append(person)
	Settings.forget(Settings.LOW_GRAPHICS)
	root.add_child(_camera)
	_write_plan()
	if not only.is_empty():
		_plan = _plan.filter(func(shot: Array) -> bool:
			return Array(only).any(func(name: String) -> bool:
				return str(shot[0]).begins_with(name)))


func _write_plan() -> void:
	_plan = [
		["aim", _aim_line.bind(PI * 0.5), SETTLE, Callable()],
		["front", _aim_line.bind(PI), SETTLE, Callable()],
		["back", _aim_line.bind(0.35), SETTLE, Callable()],
		["ready", _ready_line, SETTLE, Callable()],
		["teams", _teams.bind(PI), SETTLE, Callable()],
		["teams_back", _teams.bind(0.0), SETTLE, Callable()],
		["looks", _looks.bind(PI), SETTLE, Callable()],
		["looks_back", _looks.bind(0.0), SETTLE, Callable()],
		["camo", _camos, SETTLE, Callable()],
	]
	for gun: String in GUNS:
		_plan.append(["hands_" + gun, _hands.bind(GUNS[gun]), SETTLE, Callable()])
	for gun: String in ["rifle", "pistol", "shotgun", "lmg"]:
		_plan.append(["reload_" + gun, _reload.bind(GUNS[gun]), 0, _reload_step.bind(GUNS[gun])])
	_plan.append(["run", _run, SETTLE, _move.bind(Vector3(-7.4, 0.0, 0.0))])
	_plan.append(["slide", _slide, SETTLE, _move.bind(Vector3(-8.0, 0.0, 0.0))])
	_plan.append(["air", _air, SETTLE, _fly])
	_plan.append(["range", _range, SETTLE, Callable()])
	_plan.append(["flinch_050", _flinch, 3, Callable()])
	_plan.append(["flinch_130", Callable(), 5, Callable()])
	for index in FALL_TIMES.size():
		var since: float = FALL_TIMES[index] - (FALL_TIMES[index - 1] if index > 0 else 0.0)
		_plan.append(["fall_%04d" % roundi(FALL_TIMES[index] * 1000.0),
			_kill if index == 0 else Callable(), roundi(since * 60.0), Callable()])


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	if _sequence != null:
		var done := _sequence.advance()
		RenderingServer.render_loop_enabled = _sequence.wants_picture()
		return done
	if _left <= 0:
		if _step >= 0:
			root.get_texture().get_image().save_png("%s/%s.png" % [_out, _plan[_step][0]])
		_step += 1
		if _step >= _plan.size():
			return true
		if (_plan[_step][1] as Callable).is_valid():
			(_plan[_step][1] as Callable).call()
		_left = int(_plan[_step][2]) + 2
		if str(_plan[_step][0]).begins_with("reload"):
			_left = RELOAD_FRAMES + 2
	_left -= 1
	var each: Callable = _plan[_step][3]
	if each.is_valid():
		each.call()
	# 찍을 때만 그린다(소프트웨어 렌더러에서 한 장이 몇 초 걸린다).
	RenderingServer.render_loop_enabled = _left <= 1
	return false


func _look(from: Vector3, to: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(from, to)


## 모두 처음 자세로: 자리, 방향, 무기, 색.
func _stand(index: int, at: Vector3, turn: float, gun: Array, enemy := true) -> void:
	var person: RemoteAvatar = _people[index]
	person.visible = true
	person.position = at
	person.rotation.y = turn
	person.set_color(UiStyle.cloth(-1 if enemy else 1))
	person.set_tag("Soldier %d" % index, false)
	person.set_look(Protocol.Look.PLAIN)
	person.set_camo("none")
	person.set_weapon(gun[0], gun[1])
	person.pitch = gun[2]
	person.aiming = true
	person.set_reloading(false)
	person.set_pose(gun[3], true)


func _slot(index: int, count := 8, gap := GAP) -> Vector3:
	return Vector3((index - (count - 1) * 0.5) * gap, 0.0, 0.0)


func _hide_from(count: int) -> void:
	for index in range(count, _people.size()):
		(_people[index] as RemoteAvatar).position = Vector3(0.0, 0.0, 60.0)


func _aim_line(turn: float) -> void:
	for index in LINE.size():
		_stand(index, _slot(index), turn, LINE[index])
	_look(Vector3(-0.2, 1.15, 10.4), Vector3(-0.2, 0.95, 0.0), 34.0)


func _ready_line() -> void:
	for index in LINE.size():
		var gun: Array = [LINE[index][0], 0, 0.0, false]
		_stand(index, _slot(index), PI + 0.25, gun, index % 2 == 0)
		(_people[index] as RemoteAvatar).aiming = false
	_look(Vector3(0.0, 1.35, 10.4), Vector3(0.0, 0.95, 0.0), 34.0)


## 왼쪽 셋은 적, 오른쪽 셋은 아군. 가운데 사람은 정조준하고 있다.
func _teams(turn: float) -> void:
	for index in 6:
		_stand(index, _slot(index, 6, 0.95), turn + [0.5, 0.0, -0.4][index % 3],
			[[0, 6, 1][index % 3], 0, 0.0, false], index < 3)
		(_people[index] as RemoteAvatar).aiming = index % 3 == 1
	_hide_from(6)
	_look(Vector3(0.0, 1.5, 5.6), Vector3(0.0, 1.0, 0.0), 34.0)


func _looks(turn: float) -> void:
	var looks := [Protocol.Look.PLAIN, Protocol.Look.HEAVY, Protocol.Look.BOSS,
		Protocol.Look.INFECTED, Protocol.Look.INFECTED, Protocol.Look.PLAIN]
	for index in 6:
		_stand(index, _slot(index, 6, 0.95), turn + [0.4, 0.2, -0.3][index % 3],
			[[0, 7, 7, 5, 5, 0][index], 0, 0.0, false], index < 4)
		(_people[index] as RemoteAvatar).set_look(looks[index])
		(_people[index] as RemoteAvatar).aiming = false
	_hide_from(6)
	_look(Vector3(0.0, 1.5, 5.6), Vector3(0.0, 1.0, 0.0), 34.0)


func _camos() -> void:
	var camos := ["none", "tiger", "ocean", "toxic", "gold", "aurora"]
	for index in 6:
		_stand(index, _slot(index, 6, 0.95), PI * 0.5 + 0.35, [[0, 7, 3][index % 3], 0, 0.0, false],
			index % 2 == 0)
		(_people[index] as RemoteAvatar).set_camo(camos[index])
	_hide_from(6)
	_look(Vector3(0.0, 1.5, 5.6), Vector3(0.0, 1.0, 0.0), 34.0)


## 같은 사람 넷: 왼쪽 앞, 오른쪽 앞, 왼쪽, 뒤 오른쪽에서 두 손을 본다.
func _hands(gun: int) -> void:
	var turns := [PI - 0.7, PI + 0.8, PI * 0.5, -0.8]
	for index in 4:
		_stand(index, _slot(index, 4, 1.15), turns[index], [gun, 0, 0.0, false], index != 1)
		(_people[index] as RemoteAvatar).aiming = index != 1
	_hide_from(4)
	_look(Vector3(0.0, 1.62, 3.9), Vector3(0.0, 1.36, 0.0), 34.0)


func _reload(gun: int) -> void:
	for index in RELOAD_SHARES.size():
		_stand(index, _slot(index, 6, 1.25), PI - 0.75, [gun, 0, 0.0, false])
		(_people[index] as RemoteAvatar).aiming = false
	_hide_from(RELOAD_SHARES.size())
	_look(Vector3(-0.3, 1.5, 7.4), Vector3(-0.3, 1.05, 0.0), 34.0)


## 사람마다 다른 때에 시작해, 찍는 순간에 서로 다른 대목이 보이게 한다.
func _reload_step(gun: int) -> void:
	var data := (_people[0] as RemoteAvatar).Armory.WEAPONS[gun] as Resource
	var length: float = data.reload_time + data.shell_time
	for index in RELOAD_SHARES.size():
		if _left == maxi(roundi(length * RELOAD_SHARES[index] * 60.0), 2):
			(_people[index] as RemoteAvatar).set_reloading(true)


func _run() -> void:
	for index in 6:
		var gun: int = [0, 1, 3, 4, 7, 2][index]
		_stand(index, _slot(index, 6, 1.6), PI * 0.5, [gun, 0, 0.0, false], index % 2 == 0)
		(_people[index] as RemoteAvatar).aiming = false
	_hide_from(6)
	_look(Vector3(-0.45, 1.3, 9.0), Vector3(-0.45, 0.95, 0.0), 34.0)


func _slide() -> void:
	_run()
	for index in 6:
		var person: RemoteAvatar = _people[index]
		person.set_pose(true, true)
		person.aiming = index % 2 == 1
		person.rotation.y = PI * 0.5 + (0.9 if index >= 3 else 0.0)


## 찍는 순간에 제자리에 오도록 움직인다.
func _move(velocity: Vector3) -> void:
	for index in 6:
		var way := velocity.rotated(Vector3.UP, (_people[index] as RemoteAvatar).rotation.y - PI * 0.5)
		(_people[index] as RemoteAvatar).position = _slot(index, 6, 1.6) - way * _left / 60.0


func _air() -> void:
	_run()
	for index in 6:
		var person: RemoteAvatar = _people[index]
		person.aiming = index % 3 == 2
		person.rotation.y = [PI * 0.5, PI * 0.5, PI + 0.5, PI * 0.5, PI + 0.5, 0.4][index]


## 앞의 셋은 오르는 중, 뒤의 셋은 떨어지는 중.
func _fly() -> void:
	for index in 6:
		var rise := 2.6 if index < 3 else -3.4
		var forward := -(_people[index] as RemoteAvatar).global_transform.basis.z * 4.5
		(_people[index] as RemoteAvatar).position = _slot(index, 6, 1.6) + Vector3.UP * 0.45 \
			- (forward + Vector3.UP * rise) * _left / 60.0


func _range() -> void:
	for index in 6:
		var far: float = [5.0, 15.0, 40.0][index / 2]
		var side: float = [-0.55, 0.55][index % 2] * (1.0 + far * 0.06) + [0.0, 5.5, -14.0][index / 2]
		_stand(index, Vector3(side, 0.0, -far), PI, [[0, 6, 1][index / 2], 0, 0.0, false],
			index % 2 == 0)
		(_people[index] as RemoteAvatar).aiming = index % 2 == 0
	_hide_from(6)
	_look(Vector3(0.0, 1.6, 0.0), Vector3(0.0, 1.2, -10.0), 50.0)


func _flinch() -> void:
	_aim_line(PI)
	for index in LINE.size():
		var push := Vector3.RIGHT.rotated(Vector3.UP, index * TAU / LINE.size())
		(_people[index] as RemoteAvatar).hit_from(push, index % 4 == 3, false)


## 화면 왼쪽을 보고 선 넷: 앞, 뒤, 머리, 옆에서 차례로 맞는다.
func _kill() -> void:
	for index in 4:
		_stand(index, _slot(index, 4, 2.6), PI * 0.5, LINE[index * 2], index != 1)
	_hide_from(4)
	_look(Vector3(0.0, 2.2, 10.4), Vector3(0.0, 0.7, 0.0), 34.0)
	for index in 4:
		var person: RemoteAvatar = _people[index]
		var push: Vector3 = [Vector3.RIGHT, Vector3.LEFT, Vector3.RIGHT, Vector3.BACK][index % 4]
		person.hit_from(push, index % 4 == 2, true)
		person.set_pose(person.low, false)


func _build_stage(with_floor: bool) -> void:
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
	if not with_floor:
		return
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	floor_mesh.mesh = plane
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.4, 0.42, 0.4)
	floor_mesh.material_override = paint
	root.add_child(floor_mesh)
	# 쓰러지는 몸과 총이 재는 땅.
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	root.add_child(ground)
