extends Node
## 성능 기록. 주소에 ?perf=1을 붙이거나 --perf로 켜면 PERIOD초마다 한 줄을 콘솔에 남긴다.
## 휴대폰에서도 원격 디버깅 없이 비교할 수 있게 화면 왼쪽 아래에도 같은 줄을 보여 준다.
##   PERF 57.8 fps | frame p50 16.7 p95 18.1 p99 33.4 ms | slow 0.3 % | script 3.1 physics 4.2 ms |
##   tick 1.2 ms | draws 212 tris 184k | video 143 MB | net 3.9 kB/s
## script와 physics는 지난 1초에서 가장 느린 한 번이고, tick은 60Hz 규칙·봇 계산 한 번의 평균이다.

const PERIOD := 5.0
## 이보다 긴 프레임(ms)은 끊김으로 센다.
const SLOW := 33.4

## 받은 스냅샷 바이트. 접속한 쪽(net_client.gd)이 더한다.
static var received_bytes := 0

## 물리 틱의 맨 앞과 맨 뒤에서 시각을 알리는 노드.
class Probe extends Node:
	signal reached

	func _init(order: int) -> void:
		process_physics_priority = order

	func _physics_process(_delta: float) -> void:
		reached.emit()


var _tick_begin := 0
var _tick_spent := 0
var _ticks := 0
var _frames := PackedFloat32Array()
var _passed := 0.0
var _label: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_constant_override("outline_size", 4)
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(_label)
	var first := Probe.new(-10000)
	first.reached.connect(func() -> void: _tick_begin = Time.get_ticks_usec())
	add_child(first)
	var last := Probe.new(10000)
	last.reached.connect(_on_tick_done)
	add_child(last)


func _on_tick_done() -> void:
	_tick_spent += Time.get_ticks_usec() - _tick_begin
	_ticks += 1


func _process(delta: float) -> void:
	_frames.append(delta * 1000.0)
	_passed += delta
	if _passed < PERIOD:
		return
	var line := "PERF " + summary(_frames, _passed)
	line += " | script %.1f physics %.1f ms" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]
	line += " | tick %.1f ms" % (_tick_spent / 1000.0 / maxi(_ticks, 1))
	line += " | draws %d tris %dk" % [
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)]
	line += " | video %d MB | net %.1f kB/s" % [
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		received_bytes / 1000.0 / _passed]
	print(line)
	_label.text = line
	_frames.clear()
	_passed = 0.0
	_tick_spent = 0
	_ticks = 0
	received_bytes = 0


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
