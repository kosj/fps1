extends Node
## 모든 화면을 여러 창 크기와 UI 크기로 띄워 배치 문제를 찾는다(layout_audit.gd). 문제가 있으면 실패로 끝난다.
##
##   godot --headless --fixed-fps 60 res://tests/ui/ui_check.tscn
##   ... -- --only=menu_custom --size=844x390      화면이나 크기를 골라서(이름의 일부)
##   ... -- --kind=phone                           휴대폰 크기만(desktop이면 그 밖의 크기만)
##   ... -- --snap=/tmp/ui --only=hud              화면이 있으면(xvfb-run) 그림도 저장한다
##
## 창 크기(논리 픽셀)와 UI 크기로 실제 게임과 같은 캔버스 크기를 구해 그 크기의 SubViewport에 띄운다.
## 화면 목록과 상태는 ui_screens.gd에 있다. 3D 장면 없이 돌아 빠르고, 내 설정이 아니라 따로 둔 파일(STORE)을 쓴다.

const Settings := preload("res://game/core/settings.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Audit := preload("res://tests/ui/layout_audit.gd")
const Screens := preload("res://tests/ui/ui_screens.gd")
const OnlineSection := preload("res://game/ui/menu/online_section.gd")
const UiScreen := preload("res://game/ui/ui_screen.gd")
## [창 크기, 휴대폰인지, UI 크기, 노치(왼쪽, 위, 오른쪽, 아래. 창 크기에 대한 비율), 그림 배율].
const SIZES := [
	[Vector2(1280, 720), false, 1.0, Vector4.ZERO, 1.0],
	[Vector2(1920, 1080), false, 1.0, Vector4.ZERO, 1.0],
	[Vector2(1280, 720), false, 0.8, Vector4.ZERO, 1.0],
	[Vector2(1280, 720), false, 1.5, Vector4.ZERO, 1.0],
	[Vector2(1280, 720), false, 2.0, Vector4.ZERO, 1.0],
	[Vector2(1024, 768), false, 1.0, Vector4.ZERO, 1.0],
	[Vector2(844, 390), true, 1.5, Vector4(0.056, 0.0, 0.056, 0.054), 2.0],
	[Vector2(844, 390), true, 1.0, Vector4.ZERO, 2.0],
	[Vector2(844, 390), true, 2.0, Vector4.ZERO, 2.0],
	[Vector2(667, 375), true, 1.5, Vector4.ZERO, 2.0],
	[Vector2(932, 430), true, 1.5, Vector4(0.063, 0.0, 0.063, 0.049), 2.0],
	[Vector2(390, 844), true, 1.5, Vector4(0.0, 0.056, 0.0, 0.04), 2.0],
	[Vector2(390, 844), true, 2.0, Vector4(0.0, 0.056, 0.0, 0.04), 2.0],
]
## 휴대폰에서 가장 작은 글자(CSS px). 스스로 UI를 작게 한 사람(1.0)은 그대로 둔다.
const LEAST_PX := 11.0
const PHONE_SCALE := 1.5
## 화면을 띄우고 배치가 자리 잡기를 기다리는 프레임 수.
const SETTLE := 5
const STORE := "user://ui_check.cfg"

var _args := {}
var _failures := 0
var _checked := 0


func _ready() -> void:
	_args = LaunchArgs.parse()
	OnlineSection.probe = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE))
	Settings.path = STORE
	_run()


func _run() -> void:
	for size: Array in SIZES:
		var window: Vector2 = size[0]
		var tag := "%dx%d" % [window.x, window.y]
		if _args.has("size") and str(_args["size"]) != tag:
			continue
		if _args.has("kind") and (str(_args["kind"]) == "phone") != bool(size[1]):
			continue
		if _args.has("scale") and not is_equal_approx(float(_args["scale"]), size[2]):
			continue
		_prepare(size)
		for screen: String in Screens.names(size[1]):
			if _args.has("only") and not screen.contains(str(_args["only"])):
				continue
			await _check(screen, size, "%s@%.1f" % [tag, size[2]])
	print("ui check: %d screens, %d problems" % [_checked, _failures])
	get_tree().quit(1 if _failures > 0 or _checked == 0 else 0)


func _prepare(size: Array) -> void:
	Settings._mobile = 1 if size[1] else 0
	Settings.write(Settings.TOUCH_MODE, "on" if size[1] else "off")
	Settings.write(Settings.UI_SCALE, size[2])
	Settings.write(Settings.LOW_GRAPHICS, true)
	UiScreen.fake_insets = size[3]


func _check(screen: String, size: Array, tag: String) -> void:
	var canvas := Settings.canvas_size(size[0], size[2])
	var port := SubViewport.new()
	port.size_2d_override = Vector2i(canvas.round())
	port.size_2d_override_stretch = true
	port.size = Vector2i((size[0] * float(size[4])).round())
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	port.handle_input_locally = true
	add_child(port)
	var screens := Screens.new(port, size[1])
	screens.show(screen)
	for frame in SETTLE:
		await get_tree().process_frame
	screens.settle(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	var audit := Audit.new()
	audit.min_target = UiScreen.MIN_TAP if size[1] else 0.0
	if size[1] and float(size[2]) >= PHONE_SCALE:
		audit.min_font = ceili(LEAST_PX * canvas.x / size[0].x)
	var problems := audit.check(port, canvas.round())
	problems.append_array(screens.extra_problems(canvas.round()))
	_checked += 1
	for problem in problems:
		_failures += 1
		printerr("UI %s %s: %s" % [tag, screen, problem])
	if _args.has("snap") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var folder := str(_args["snap"])
		DirAccess.make_dir_recursive_absolute(folder)
		var path := "%s/%s_%s.png" % [folder, tag.replace("@", "_x"), screen]
		port.get_texture().get_image().save_png(path)
		print("snap ", path)
	port.queue_free()
	await get_tree().process_frame
