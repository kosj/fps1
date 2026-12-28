extends Node3D
## 맵 그래픽 비교용 고정 시점 캡처. 그래픽을 다듬기 전후를 같은 자리에서 비교한다.
## 실행: godot --rendering-driver opengl3 res://tests/shots/views.tscn -- --map=depot --out=/tmp/views
const Catalog := preload("res://maps/catalog.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const Dressing := preload("res://maps/dressing.gd")
## 맵마다 [카메라 자리, 바라보는 곳].
const VIEWS := {
	"depot": [
		[Vector3(-26, 26, 48), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 27), Vector3(0, 2.4, 0)],
		[Vector3(-27, 1.6, 24), Vector3(-18, 1.4, 8)],
		[Vector3(10.5, 4.8, 1), Vector3(-14, 2.0, 8)],
		[Vector3(20, 1.6, 20), Vector3(20, 3.0, 4)],
		[Vector3(7, 1.6, 5), Vector3(0, 4.0, 0)],
	],
	"compound": [
		[Vector3(-24, 24, 42), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 20), Vector3(-1, 2.4, 0)],
		[Vector3(-22, 1.6, 18), Vector3(-14, 1.4, 6)],
		[Vector3(17, 4.8, 12), Vector3(0, 3.4, 0)],
		[Vector3(3, 1.6, 4.6), Vector3(-5, 1.6, -4)],
		[Vector3(22, 1.6, 8), Vector3(8, 3.4, 0)],
	],
	"outpost": [
		[Vector3(-28, 26, 48), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 23), Vector3(0, 4.0, 0)],
		[Vector3(-16, 1.6, 17.4), Vector3(-20, 2.0, 8)],
		[Vector3(14, 4.2, 9), Vector3(-8, 1.4, -8)],
		[Vector3(-15.6, 4.2, 5), Vector3(-18, 3.4, -12)],
		[Vector3(6, 1.6, 20.6), Vector3(20, 3.0, 12)],
	],
	"harbor": [
		[Vector3(-22, 27, 50), Vector3(0, 2, 0)],
		[Vector3(3, 1.6, 25), Vector3(-1, 5.0, 0)],
		[Vector3(-27, 1.6, 24), Vector3(-20, 1.4, 6)],
		[Vector3(6.5, 4.8, 5), Vector3(-7, 2.0, -4)],
		[Vector3(11.4, 4.8, 13), Vector3(24, 1.4, 8)],
		[Vector3(26, 1.6, 17), Vector3(12, 2.4, 14)],
	],
	"refinery": [
		[Vector3(-24, 28, 54), Vector3(0, 0, 0)],
		[Vector3(0, 1.6, 27), Vector3(-1, 6.0, 0)],
		[Vector3(-30, 1.6, 25), Vector3(-20, 2.0, 8)],
		[Vector3(12.6, 4.8, 18), Vector3(-10, 2.6, 2)],
		[Vector3(-14, 4.8, 16), Vector3(-12, 3.8, 0)],
		[Vector3(9, 1.6, 10), Vector3(-3, 3.4, -2)],
	],
}
var _frame := 0
var _view := 0
var _cam: Camera3D
var _views: Array
var _out := "/tmp/views"
var _map_name := "depot"


func _ready() -> void:
	var args := LaunchArgs.parse()
	_map_name = str(args.get("map", "depot"))
	_out = str(args.get("out", _out))
	DirAccess.make_dir_recursive_absolute(_out)
	_views = VIEWS[_map_name]
	var map := (load(Catalog.path(_map_name)) as PackedScene).instantiate()
	add_child(map)
	# 마지막 장은 하늘 사진 속 해를 바라본다: 해와 그림자 방향이 맞는지 확인한다.
	var sun_uv: Vector2 = map.get_script().get_script_constant_map().get("SKY_SUN", Vector2.ZERO)
	if sun_uv != Vector2.ZERO:
		var eye := Vector3(0, 30, 0)
		_views = _views + [[eye, eye + Dressing.sky_direction(sun_uv) * 10.0]]
	# 크기 비교용 군인 둘.
	for spot: Vector3 in [Vector3(-3, 0, 22), Vector3(4, 0, 14)]:
		var soldier := RemoteAvatar.new()
		add_child(soldier)
		soldier.position = spot
	_cam = Camera3D.new()
	_cam.fov = 75
	add_child(_cam)
	_aim()


func _aim() -> void:
	_cam.position = _views[_view][0]
	_cam.look_at(_views[_view][1])


func _process(_delta: float) -> void:
	_frame += 1
	# 찍기 직전 몇 프레임만 그린다(GPU가 없는 환경에서 몇 배 빠르다). GPU 파티클을 쓰면 없애야 한다.
	RenderingServer.render_loop_enabled = _frame >= 10
	if _frame < 14:
		return
	_frame = 0
	get_viewport().get_texture().get_image().save_png("%s/%s_%d.png" % [_out, _map_name, _view])
	_view += 1
	if _view >= _views.size():
		get_tree().quit()
		return
	_aim()
