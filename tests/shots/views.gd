extends Node3D
## 맵 그래픽 비교용 고정 시점 캡처. 그래픽을 다듬기 전후를 같은 자리에서 비교한다.
## 실행: godot --rendering-driver opengl3 res://tests/shots/views.tscn -- --map=depot --out=/tmp/views
## 장마다 하늘 자리를 희게 칠한 <이름>_sky.png도 남긴다(밝기 검사 check_luma.py가 하늘을 뺀다).
## 장마다 그리기 호출과 삼각형 수를 VIEW 줄로 적는다. --views=1,3은 그 장만, --low는 저사양 그래픽으로 찍는다.
## --at=x,y,z,x,y,z/...는 적은 자리(카메라, 바라보는 곳)에서만 찍는다. 맵을 고치며 볼 때 쓴다.
## --soldiers=x,y,z,각도/...는 적은 자리에 군인을 더 세운다(어두운 곳의 적이 보이는지 본다). --plain은 하늘을
## 칠한 그림을 만들지 않아 두 배 빠르다.
## --menu는 메뉴에 쓰는 맵 사진의 자리(MENU)에서 군인 없이 찍는다. 줄이기는 menu_pictures.py가 한다.
const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const Dressing := preload("res://maps/dressing.gd")
const Settings := preload("res://game/core/settings.gd")
## 맵마다 [카메라 자리, 바라보는 곳].
const VIEWS := {
	"depot": [
		[Vector3(-26, 26, 48), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 24), Vector3(0, 3.0, 0)],
		[Vector3(-20, 1.6, 26.6), Vector3(-20, 1.4, 4)],
		[Vector3(0, 4.9, 8.5), Vector3(-14, 1.6, -8)],
		[Vector3(20, 1.6, 22), Vector3(20, 3.0, 8)],
		[Vector3(8, 1.6, 4), Vector3(-2, 3.6, -1)],
	],
	"compound": [
		[Vector3(-22, 24, 44), Vector3(0, 0, 2)],
		[Vector3(0.5, 1.6, 20.4), Vector3(-3.6, 2.0, 5.5)],
		[Vector3(-18.4, 1.6, 18.6), Vector3(-12, 1.6, 3)],
		[Vector3(12, 4.9, 12.4), Vector3(-2, 3.2, -4)],
		[Vector3(3, 1.6, 4.6), Vector3(-5, 1.6, -4)],
		[Vector3(-9.2, 1.6, 30.6), Vector3(-7.4, 2.2, 18)],
	],
	"outpost": [
		[Vector3(-28, 26, 48), Vector3(0, 0, 0)],
		[Vector3(-4.4, 1.6, 21.5), Vector3(0, 4.0, 0)],
		[Vector3(-16, 1.6, 17.4), Vector3(-20, 2.0, 8)],
		[Vector3(14, 4.9, 9), Vector3(-8, 1.4, -8)],
		[Vector3(-15.6, 4.9, 5), Vector3(-18, 3.4, -12)],
		[Vector3(6, 1.6, 20.6), Vector3(20, 3.0, 12)],
	],
	"harbor": [
		[Vector3(-22, 27, 50), Vector3(0, 2, 0)],
		[Vector3(12, 1.6, 26), Vector3(16, 2.4, 8)],
		[Vector3(21, 1.6, 27.6), Vector3(23, 1.4, 8)],
		[Vector3(-4, 1.6, 23), Vector3(-15, 2.4, 9)],
		[Vector3(6, 4.9, 0), Vector3(24, 4.6, 0)],
		[Vector3(23.4, 4.9, 6), Vector3(23.4, 1.2, -3)],
	],
	"refinery": [
		[Vector3(-26, 26, 50), Vector3(0, 0, 2)],
		[Vector3(0, 1.6, 25), Vector3(-1, 6.0, 0)],
		[Vector3(-9.5, -0.2, 20), Vector3(-9.5, -0.9, 4)],
		[Vector3(9, 4.9, 0.4), Vector3(-4, 1.4, -0.4)],
		[Vector3(-29, 1.6, 25), Vector3(-14, 1.8, 6)],
		[Vector3(-7.4, -0.2, 1.0), Vector3(6, -0.6, -0.6)],
	],
}
## 메뉴 사진의 자리: 맵마다 그 맵의 랜드마크가 가운데에 크게 보인다.
const MENU := {
	"depot": [[Vector3(-5.5, 4.8, 26), Vector3(0.5, 5.4, 0)]],
	"compound": [[Vector3(9, 7.5, 32), Vector3(-5, 7.0, 8)]],
	"outpost": [[Vector3(-14, 5, 27), Vector3(1, 9, 0)]],
	"harbor": [[Vector3(-2, 8.5, 31), Vector3(15, 4.5, 0)]],
	"refinery": [[Vector3(-6, 6.5, 26), Vector3(-2.5, 5.0, 0)]],
}
const MENU_FOV := 58.0
var _frame := 0
var _view := 0
var _masking := false
var _plain := false
var _environment: Environment
var _exposure := 1.0
var _cam: Camera3D
var _views: Array
var _shown: Array = []
var _out := "/tmp/views"
var _map_name := "depot"


func _ready() -> void:
	var args := LaunchArgs.parse()
	_map_name = str(args.get("map", "depot"))
	_out = str(args.get("out", _out))
	DirAccess.make_dir_recursive_absolute(_out)
	var for_menu := args.has("menu")
	_views = (MENU if for_menu else VIEWS)[_map_name]
	if args.has("at"):
		_views = _asked(str(args["at"]))
	if args.has("low"):
		Settings.write(Settings.LOW_GRAPHICS, true)
	var map := (load(Catalog.path(_map_name)) as PackedScene).instantiate()
	add_child(map)
	Settings.apply_quality(map, get_viewport())
	_environment = (map.get_node("WorldEnvironment") as WorldEnvironment).environment
	# 마지막 장은 하늘 사진 속 해를 바라본다: 해와 그림자 방향이 맞는지 확인한다.
	var sun_uv: Vector2 = map.get_script().get_script_constant_map().get("SKY_SUN", Vector2.ZERO)
	if sun_uv != Vector2.ZERO and not for_menu and not args.has("at"):
		var eye := Vector3(0, 30, 0)
		_views = _views + [[eye, eye + Dressing.sky_direction(sun_uv) * 10.0]]
	if args.has("views"):
		var wanted := str(args["views"]).split(",")
		_shown = Array(wanted).map(func(text: String) -> int: return int(text))
	else:
		_shown = range(_views.size())
	_plain = args.has("plain")
	# 크기 비교용 군인 둘.
	var posts: Array = [] if for_menu else [[-3.0, 0.0, 22.0, 0.0], [4.0, 0.0, 14.0, 0.0]]
	if args.has("soldiers"):
		for one in str(args["soldiers"]).split("/"):
			posts.append(Array(one.split_floats(",")))
	for post: Array in posts:
		var soldier := RemoteAvatar.new()
		add_child(soldier)
		soldier.position = Vector3(post[0], post[1], post[2])
		soldier.rotation.y = deg_to_rad(post[3])
	# 군인도 저사양 모습으로 만들어진 뒤에 설정을 되돌린다.
	Settings.forget(Settings.LOW_GRAPHICS)
	_cam = Camera3D.new()
	_cam.fov = MENU_FOV if for_menu else 75.0
	add_child(_cam)
	_exposure = _environment.tonemap_exposure
	_aim()


## --at의 카메라들: "자리 x,y,z,보는 곳 x,y,z"를 /로 잇는다.
static func _asked(text: String) -> Array:
	var views: Array = []
	for one in text.split("/"):
		var at := one.split_floats(",")
		views.append([Vector3(at[0], at[1], at[2]), Vector3(at[3], at[4], at[5])])
	return views


func _aim() -> void:
	_cam.position = _views[_shown[_view]][0]
	_cam.look_at(_views[_shown[_view]][1])


func _process(_delta: float) -> void:
	_frame += 1
	# 찍기 직전 몇 프레임만 그린다(GPU가 없는 환경에서 몇 배 빠르다). GPU 파티클을 쓰면 없애야 한다.
	RenderingServer.render_loop_enabled = _frame >= 10
	if _frame < 14:
		return
	_frame = 0
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s_%d" % [_out, _map_name, _shown[_view]]
	if not _masking:
		image.save_png(path + ".png")
		print("VIEW %s %d draws %d tris %d" % [_map_name, _shown[_view],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		if not _plain:
			_mask(true)
			return
		_next()
		return
	image.resize(image.get_width() / 2, image.get_height() / 2, Image.INTERPOLATE_NEAREST)
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			var is_sky := color.r > 0.9 and color.g < 0.1 and color.b > 0.9
			image.set_pixel(x, y, Color.WHITE if is_sky else Color.BLACK)
	image.convert(Image.FORMAT_L8)
	image.save_png(path + "_sky.png")
	_mask(false)
	_next()


func _next() -> void:
	_view += 1
	if _view >= _shown.size():
		get_tree().quit()
		return
	_aim()


## 하늘만 자홍색으로 칠해, 그림에서 하늘이 차지한 자리를 가려낼 수 있게 한다.
func _mask(on: bool) -> void:
	_masking = on
	_environment.background_mode = Environment.BG_COLOR if on else Environment.BG_SKY
	_environment.background_color = Color(1.0, 0.0, 1.0)
	_environment.fog_enabled = not on
	_environment.glow_enabled = not on and not Settings.low_graphics()
	_environment.tonemap_mode = (
		Environment.TONE_MAPPER_LINEAR if on else Environment.TONE_MAPPER_ACES
	)
	_environment.tonemap_exposure = 1.0 if on else _exposure
	_environment.adjustment_enabled = false
	if on:
		_frame = 8
