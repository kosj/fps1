extends Node
## 성능 기록. 주소에 ?perf=1을 붙이거나 --perf로 켜면 PERIOD초마다 한 줄을 콘솔에 남긴다.
## 휴대폰에서도 원격 디버깅 없이 비교할 수 있게 화면 왼쪽 아래에도 같은 줄을 보여 준다.
##   PERF 57.8 fps | frame p50 16.7 p95 18.1 p99 33.4 ms | slow 0.3 % | script 3.1 physics 4.2 ms |
##   tick 1.2 ms 2.9 units | draws 212 (3d 120 shadow 12 canvas 80) tris 184k | scale 75 % |
##   video 143 MB | net 3.9 kB/s
## tick의 units는 가운데 값이 고정된 일(cpu_clock.gd)의 몇 배인지다. 기기의 빠르기와 상관없이 견줄 수 있어
## tests/web/perf_check.sh의 예산으로 쓴다.
## script와 physics는 지난 1초에서 가장 느린 한 번이고, tick은 60Hz 규칙·봇 계산 한 번의 평균이다. scale은
## 3D 해상도 배율이다(벅차면 frame_governor.gd가 낮춘다). 프레임 시간은 벽시계로 잰다: 아주 느린 기기에서는
## 엔진이 밀린 시간을 버려 _process의 delta가 실제보다 짧다.

const TickProbe := preload("res://game/core/tick_probe.gd")
const CpuClock := preload("res://game/core/cpu_clock.gd")
const PERIOD := 5.0
## 고정된 일을 재는 간격(초)과 한 번에 되풀이하는 수(브라우저의 시계는 0.1ms 단위다).
const REFERENCE_EVERY := 0.5
const REFERENCE_REPEATS := 4
## 이보다 긴 프레임(ms)은 끊김으로 센다.
const SLOW := 33.4

## 받은 스냅샷 바이트. 접속한 쪽(net_client.gd)이 더한다.
static var received_bytes := 0

var _tick_times := PackedFloat32Array()
var _references := PackedFloat32Array()
var _until_reference := 0.0
var _frames := PackedFloat32Array()
var _passed := 0.0
var _last := 0
var _label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last = Time.get_ticks_usec()
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_constant_override("outline_size", 4)
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_label)
	var probe := TickProbe.new()
	probe.done.connect(_on_tick_done)
	add_child(probe)


func _on_tick_done(spent_ms: float, _gap_ms: float) -> void:
	_tick_times.append(spent_ms)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var delta := (now - _last) / 1000000.0
	_last = now
	_until_reference -= delta
	if _until_reference <= 0.0:
		_until_reference = REFERENCE_EVERY
		var begin := Time.get_ticks_usec()
		for index in REFERENCE_REPEATS:
			CpuClock.reference_work()
		_references.append((Time.get_ticks_usec() - begin) / 1000.0 / REFERENCE_REPEATS)
	_frames.append(delta * 1000.0)
	_passed += delta
	if _passed < PERIOD:
		return
	var line := "PERF " + summary(_frames, _passed)
	line += " | script %.1f physics %.1f ms" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
	line += " | tick %.1f ms %.1f units" % [
		_mean(_tick_times), _middle(_tick_times) / maxf(_middle(_references), 0.001)]
	line += " | draws %d (%s) tris %dk" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		_draw_parts(get_viewport().get_viewport_rid()),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)]
	line += " | scale %d %%" % roundi(get_viewport().scaling_3d_scale * 100.0)
	line += " | video %d MB | net %.1f kB/s" % [
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		received_bytes / 1000.0 / _passed]
	print(line)
	_label.text = line
	_frames.clear()
	_passed = 0.0
	_tick_times.clear()
	_references.clear()
	received_bytes = 0


## 화면 하나를 그린 횟수를 나눠 적는다: 3D 세계, 그림자, 캔버스(HUD, 이름표, 터치 단추).
static func _draw_parts(viewport: RID) -> String:
	var parts := PackedStringArray()
	for row: Array in [["3d", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE],
			["shadow", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW],
			["canvas", RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS]]:
		parts.append("%s %d" % [row[0], RenderingServer.viewport_get_render_info(viewport, row[1],
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	return " ".join(parts)


## 프레임 시간(ms) 목록을 한 줄로: 평균 fps, 중앙값과 느린 쪽 5%, 1%, 끊긴 프레임의 비율.
static func summary(frames: PackedFloat32Array, seconds: float) -> String:
	if frames.is_empty():
		return "no frames"
	var sorted := frames.duplicate()
	sorted.sort()
	var at := func(part: float) -> float:
		return sorted[mini(int(sorted.size() * part), sorted.size() - 1)]
	var slow := 0
	for frame in sorted:
		slow += 1 if frame > SLOW else 0
	return "%.1f fps | frame p50 %.1f p95 %.1f p99 %.1f ms | slow %.1f %%" % [
		sorted.size() / seconds, at.call(0.5), at.call(0.95), at.call(0.99),
		100.0 * slow / sorted.size()]


static func _mean(times: PackedFloat32Array) -> float:
	var sum := 0.0
	for time in times:
		sum += time
	return sum / maxi(times.size(), 1)


static func _middle(times: PackedFloat32Array) -> float:
	if times.is_empty():
		return 0.0
	var sorted := times.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
