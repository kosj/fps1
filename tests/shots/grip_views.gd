extends SceneTree
## 1인칭 총과 팔(손 자세)을 확인하는 화면 캡처: 무기 5종을 플레이어 시점(지향, 정조준),
## 오른쪽, 왼쪽 아래에서 찍는다. 맵 없이 중립 조명이라 빠르다(30초 안팎).
##   xvfb-run godot --rendering-driver opengl3 --resolution 1280x720 \
##     --script res://tests/shots/grip_views.gd -- --out=/tmp/grip
## 결과: <out>/w<무기 번호>_<view|ads|right|left_low|side>.png (side: 총 전체 옆모습, 부착물 확인용)
## 손 자리를 맞출 때는 <out>/params.json에 무기 데이터 값을 덮어써서 .tres를 고치지 않고 볼 수 있다:
##   {"all": {"support_roll": 190}, "4": {"grip_point": [0.03, -0.1, 0.12]}}
## GRIP_HIDE=right(또는 left) 환경 변수로 한쪽 팔을 숨긴다.
## --map=res://maps/depot/depot.tscn을 주면 그 맵의 조명(해, 하늘)으로 지향·정조준만 찍는다.
## --weapons=0,4처럼 찍을 무기를 고를 수 있다.
const ViewModel := preload("res://game/weapons/view_model.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
## params.json의 이 값들은 무기 데이터에 바로 넣지 않고 게임처럼 Attachments.apply로 단다.
const ATTACHMENT_FIELDS := ["optic", "muzzle", "extended_mag"]
var frames := 0
var cam: Camera3D
var side_cam: Camera3D
var vm
var holder: Node3D
var out := "/tmp/grip"
var weapon := 0
var step := 0
var views := []
var map_path := ""
var weapons: Array = [0, 1, 2, 3, 4]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.split("=")[1]
		if arg.begins_with("--map="):
			map_path = arg.split("=")[1]
		if arg.begins_with("--weapons="):
			weapons = Array(arg.split("=")[1].split(",")).map(func(v: String) -> int: return int(v))
	weapon = int(weapons[0])
	if map_path != "":
		root.add_child((load(map_path) as PackedScene).instantiate())
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.62, 0.7)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.6, 0.6)
	e.ambient_light_energy = 0.7
	env.environment = e
	if map_path == "":
		root.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50, 30, 0)
		root.add_child(sun)
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-20, 200, 0)
		fill.light_energy = 0.5
		root.add_child(fill)
	cam = Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.01
	root.add_child(cam)
	cam.current = true
	if map_path != "":
		cam.global_position = Vector3(0.0, 1.6, 14.0)
	vm = ViewModel.new()
	cam.add_child(vm)
	views = [
		["view", null],
		["ads", null],
		["right", Transform3D(Basis(Vector3.UP, deg_to_rad(90)), Vector3(0.75, -0.15, -0.4))],
		["left_low", Transform3D(Basis.looking_at(Vector3(0.75, 0.35, 0.3)), Vector3(-0.6, -0.5, -0.65))],
		["side", Transform3D(Basis(Vector3.UP, deg_to_rad(90)), Vector3(1.25, -0.16, -0.5))],
	]
	if map_path != "":
		views = views.slice(0, 2)
	_set_weapon()


func _set_weapon() -> void:
	var data: Resource = Armory.loadout(weapon)[0] if weapon < 4 else Armory.loadout(0)[1]
	var params: Variant = JSON.parse_string(FileAccess.get_file_as_string(out + "/params.json"))
	var fitted := [0, 0, 0]
	if params is Dictionary:
		for key: String in ["all", str(weapon)]:
			var values: Dictionary = params.get(key, {})
			for field: String in values:
				var value: Variant = values[field]
				if field in ATTACHMENT_FIELDS:
					fitted[ATTACHMENT_FIELDS.find(field)] = int(value)
					continue
				data.set(field, Vector3(value[0], value[1], value[2]) if value is Array else value)
	if fitted != [0, 0, 0]:
		data = Attachments.apply(data, Attachments.build_code(fitted[0], fitted[1], fitted[2]))
	vm.set_weapon(data)
	if OS.get_environment("GRIP_HIDE") == "right":
		vm._arm_right.scale = Vector3(0.001, 0.001, 0.001)
	if OS.get_environment("GRIP_HIDE") == "left":
		vm._left_active.scale = Vector3(0.001, 0.001, 0.001)


func _process(_delta: float) -> bool:
	frames += 1
	if frames % 4 != 0:
		return false
	var view: Array = views[step]
	if step == 0:
		vm.aim_blend = 0.0
		cam.current = true
	elif step == 1:
		vm.aim_blend = 1.0
	if frames % 8 == 0:
		root.get_texture().get_image().save_png("%s/w%d_%s.png" % [out, weapon, view[0]])
		step += 1
		if step >= views.size():
			step = 0
			var next_index := weapons.find(weapon) + 1
			if next_index >= weapons.size():
				return true
			weapon = int(weapons[next_index])
			_set_weapon()
		else:
			var next: Array = views[step]
			if next[1] != null:
				vm.aim_blend = 0.0
				if side_cam == null:
					side_cam = Camera3D.new()
					side_cam.fov = 45.0
					side_cam.near = 0.01
					cam.add_child(side_cam)
				side_cam.transform = next[1]
				side_cam.current = true
			else:
				cam.current = true
	return false
