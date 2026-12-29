extends Node
## 3D 해상도(설정의 "3D resolution")에 따른 프레임 비용을 잰다. 로컬 봇전을 띄우고 내 플레이어를
## 스폰 자리에 맞지 않게 세워 둔 채, 3D 해상도를 정하고 데운 다음 프레임 수로 구간을 잰다.
## 저장된 설정은 바꾸지 않는다.
##
##   xvfb-run -s "-screen 0 1920x1080x24" godot --rendering-driver opengl3 --fixed-fps 60 \
##     --resolution 1688x780 res://tests/shots/perf_probe.tscn -- --scale=0.6 --bots=5
##
## --fixed-fps 60 이면 프레임마다 물리 한 번이라 두 실행의 게임 쪽 일이 같고 차이는 그리기에서 난다.
## wall_ms 는 프레임 간 실제 시간(기계가 바쁘면 흔들린다), cpu_ms 는 프로세스 CPU 시간(리눅스 전용,
## 소프트웨어 렌더러라면 그리기 일 전체가 여기에 잡힌다)을 프레임 수로 나눈 값이다.
## 절대값은 기계마다 다르니 같은 기계에서 --scale=1 과 번갈아 돌려 비교한다.

const MAIN_SCENE := preload("res://game/main.tscn")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const Participant := preload("res://game/net/participant.gd")
const WARMUP_FRAMES := 30
const MEASURE_FRAMES := 60

var _game: Node
var _scale := 1.0
var _frame := 0
var _last_usec := 0
var _cpu_start := 0.0
var _frames := PackedFloat64Array()


func _ready() -> void:
	var args := LaunchArgs.parse()
	_scale = clampf(float(args.get("scale", "1")), 0.25, 1.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _process(_delta: float) -> void:
	_frame += 1
	if _frame == WARMUP_FRAMES:
		_start()
	elif _frame > WARMUP_FRAMES:
		var now := Time.get_ticks_usec()
		_frames.append((now - _last_usec) / 1000.0)
		_last_usec = now
		if _frames.size() == MEASURE_FRAMES:
			_report()


func _start() -> void:
	var player: Node = _game.call("local_player")
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	if player != null:
		player.set("require_mouse_capture", false)
	if peers.has(1):
		peers[1].protected = 1.0e6
	var viewport := get_viewport()
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = _scale
	_cpu_start = _cpu_seconds()
	_last_usec = Time.get_ticks_usec()


func _report() -> void:
	var cpu_ms := (_cpu_seconds() - _cpu_start) * 1000.0 / MEASURE_FRAMES
	var sorted := _frames.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in _frames:
		total += ms
	var average := total / _frames.size()
	var size := Vector2(DisplayServer.window_get_size()) * _scale
	print("PERF scale=%.2f 3d=%dx%d frames=%d wall_ms=%.1f p95_ms=%.1f cpu_ms=%.1f gpu=%s" % [
		_scale, size.x, size.y, _frames.size(), average, sorted[int(sorted.size() * 0.95)],
		cpu_ms, RenderingServer.get_video_adapter_name()])
	get_tree().quit()


## 이 프로세스가 지금까지 쓴 CPU 시간(초, 모든 스레드). /proc 이 없으면 0.
func _cpu_seconds() -> float:
	var output: Array = []
	if OS.execute("cat", ["/proc/%d/stat" % OS.get_process_id()], output) != 0:
		return 0.0
	var fields := str(output[0]).get_slice(") ", 1).split(" ")
	return (float(fields[11]) + float(fields[12])) / 100.0
