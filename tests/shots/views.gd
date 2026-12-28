extends Node3D
## 맵 그래픽 비교용 고정 시점 캡처. 그래픽을 다듬기 전후를 같은 자리에서 비교한다.
## 실행: godot --rendering-driver opengl3 res://tests/shots/views.tscn -- --map=depot --out=/tmp/views
## 장마다 하늘 자리를 희게 칠한 <이름>_sky.png도 남긴다(밝기 검사 check_luma.py가 하늘을 뺀다).
## --views=1,3은 그 장만, --low는 저사양 그래픽으로 찍는다.
const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const Dressing := preload("res://maps/dressing.gd")
const Settings := preload("res://game/core/settings.gd")
## 맵마다 [카메라 자리, 바라보는 곳].
const VIEWS := {
	"depot": [
		[Vector3(-26, 24, 46), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 34), Vector3(0, 1.4, 10)],
		[Vector3(-22, 1.6, 12), Vector3(-5, 1.6, -6)],
		[Vector3(18, 1.6, -4), Vector3(28, 3.0, -30)],
	],
	"compound": [
		[Vector3(-26, 22, 40), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 27.5), Vector3(0, 1.4, 0)],
		[Vector3(-22, 1.6, 7), Vector3(-8, 1.4, 0)],
		[Vector3(6, 1.6, -4.5), Vector3(-4, 1.2, 6)],
	],
	"outpost": [
		[Vector3(-30, 24, 48), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 30), Vector3(0, 1.4, 8)],
		[Vector3(-7, 1.6, 12), Vector3(14.5, 1.6, -2)],
		[Vector3(-18, 1.6, 4.8), Vector3(-17, 1.2, -5)],
	],
	"harbor": [
		[Vector3(-20, 26, 52), Vector3(0, 0, 0)],
		[Vector3(8, 1.6, 31), Vector3(4, 1.8, 6)],
		[Vector3(-20, 1.6, 14), Vector3(-21, 1.6, -8)],
		[Vector3(4.5, 1.6, 4.5), Vector3(-5, 1.2, -4)],
	],
	"refinery": [
		[Vector3(-22, 26, 56), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 34), Vector3(0, 1.4, 8)],
		[Vector3(-28.5, 1.6, 25), Vector3(-29, 1.6, -10)],
		[Vector3(-14, 1.6, 17), Vector3(-24, 2.0, 15)],
		[Vector3(7, 1.6, 7), Vector3(-6, 2.0, -3)],
		[Vector3(13, 1.6, 23), Vector3(24, 1.4, 10)],
	],
}
var _frame := 0
var _view := 0
var _masking := false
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
	_views = VIEWS[_map_name]
	if args.has("low"):
		Settings.write(Settings.LOW_GRAPHICS, true)
	var map := (load(Catalog.path(_map_name)) as PackedScene).instantiate()
	add_child(map)
	Settings.apply_quality(map, get_viewport())
	Settings.forget(Settings.LOW_GRAPHICS)
	_environment = (map.get_node("WorldEnvironment") as WorldEnvironment).environment
	# 마지막 장은 하늘 사진 속 해를 바라본다: 해와 그림자 방향이 맞는지 확인한다.
	var sun_uv: Vector2 = map.get_script().get_script_constant_map().get("SKY_SUN", Vector2.ZERO)
	if sun_uv != Vector2.ZERO:
		var eye := Vector3(0, 30, 0)
		_views = _views + [[eye, eye + Dressing.sky_direction(sun_uv) * 10.0]]
	if args.has("views"):
		var wanted := str(args["views"]).split(",")
		_shown = Array(wanted).map(func(text: String) -> int: return int(text))
	else:
		_shown = range(_views.size())
	# 크기 비교용 군인 둘.
	for spot: Vector3 in [Vector3(-3, 0, 22), Vector3(4, 0, 14)]:
		var soldier := RemoteAvatar.new()
		add_child(soldier)
		soldier.position = spot
	_cam = Camera3D.new()
	_cam.fov = 75
	add_child(_cam)
	_exposure = _environment.tonemap_exposure
	_aim()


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
		_mask(true)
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
