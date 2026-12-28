extends Node
## 기기가 벅차면 3D 해상도를 낮추고, 넉넉해지면 되돌린다. 틱(규칙과 봇 계산)이 벅차면 strained로 알린다:
## 혼자 하는 경기의 봇이 판단을 덜 자주 한다(game_session.gd). 서버와 판정에는 손대지 않는다.
## - 설정의 해상도(Settings.render_scale)가 천장이다. 설정에서 끌 수 있다(options.gd의 adaptive).
## - 화면이 없거나 --fixed-fps로 도는 실행(자동 테스트, 화면 캡처)에서는 하지 않는다.
## - 60fps를 넘기려고 낮추지는 않는다. 프레임 상한(Engine.max_fps)이 더 낮으면 그것이 목표다.

## 틱이 벅차기 시작했다(true), 넉넉해졌다(false).
signal strained(on: bool)

const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const TickProbe := preload("res://game/core/tick_probe.gd")
## 이만큼(초) 모아서 한 번 판단한다.
const WINDOW := 2.0
const TARGET_FPS := 60.0
## 한 창에서 느린 쪽 20 %의 경계가 목표보다 이만큼 길면 벅찬 것이다. 어쩌다 한 번 튀는 것은 세지 않는다.
const SLOW_PART := 0.8
const SLACK := 1.25
## 이보다 긴 프레임(ms)은 탭이 가려졌거나 맵을 짓는 중이다. 모으던 것을 버린다.
const PAUSED_MS := 400.0
## 틱 하나의 평균이 이보다 길면(ms) 벅차고, 이보다 짧은 창이 CALM_WINDOWS번 이어지면 넉넉하다.
const TICK_HEAVY := 8.0
const TICK_LIGHT := 5.0
const CALM_WINDOWS := 5
## 밀린 틱을 한 프레임에 몰아 도는 최대 수. 틱이 벅찬 기기가 엔진의 기본대로 여덟씩 돌면 밀린 틱을 돌다가 더
## 밀린다. 넉넉한 기기에서는 줄이지 않는다: 잠깐 멈췄을 때 버리는 틱이 늘어 온라인에서 몸이 튄다.
const CATCH_UP := 8
const HEAVY_CATCH_UP := 4

var _judge := Judge.new()
var _frames := PackedFloat32Array()
var _last := 0
var _game_time := 0.0
var _tick_spent := 0.0
var _ticks := 0
var _heavy := false
var _light_windows := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	var probe := TickProbe.new()
	probe.done.connect(func(spent_ms: float, _gap_ms: float) -> void:
		_tick_spent += spent_ms
		_ticks += 1)
	add_child(probe)


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var frame := (now - _last) / 1000.0
	_last = now
	if frame > PAUSED_MS:
		_forget()
		return
	_frames.append(frame)
	_game_time += delta * 1000.0
	var passed := 0.0
	for time in _frames:
		passed += time
	if passed < WINDOW * 1000.0:
		return
	# --fixed-fps면 게임의 시간이 실제 시간과 따로 간다.
	if absf(_game_time - passed) > passed * 0.5:
		set_process(false)
		return
	_look_at_ticks()
	_look_at_frames()
	_forget()


func _look_at_frames() -> void:
	var viewport := get_viewport()
	var ceiling := Settings.render_scale()
	if not Options.on("adaptive"):
		_judge = Judge.new()
	else:
		var target := 1000.0 / TARGET_FPS
		if Engine.max_fps > 0:
			target = maxf(target, 1000.0 / Engine.max_fps)
		_judge.look(slow_frame(_frames), target * SLACK, Settings.MIN_RENDER_SCALE / ceiling)
	var wanted := ceiling * _judge.scale
	if absf(viewport.scaling_3d_scale - wanted) > 0.005:
		viewport.scaling_3d_scale = wanted


func _look_at_ticks() -> void:
	var mean := _tick_spent / maxi(_ticks, 1)
	_light_windows = _light_windows + 1 if mean < TICK_LIGHT else 0
	if not _heavy and mean > TICK_HEAVY:
		_heavy = true
		Engine.max_physics_steps_per_frame = HEAVY_CATCH_UP
		strained.emit(true)
	elif _heavy and _light_windows >= CALM_WINDOWS:
		_heavy = false
		Engine.max_physics_steps_per_frame = CATCH_UP
		strained.emit(false)


func _forget() -> void:
	_frames.clear()
	_game_time = 0.0
	_tick_spent = 0.0
	_ticks = 0


## 느린 쪽 20 %가 시작되는 프레임 시간(ms).
static func slow_frame(frames: PackedFloat32Array) -> float:
	if frames.is_empty():
		return 0.0
	var sorted := frames.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * SLOW_PART), sorted.size() - 1)]


## 한 창의 프레임 시간을 보고 배율을 정한다(노드와 무관한 계산이라 단위 테스트한다).
class Judge extends RefCounted:
	## 한 번에 낮추는 배율. 그리는 점은 28 % 준다.
	const STEP := 0.85
	## 낮춘 뒤 프레임 시간이 이만큼 줄지 않았으면 효과가 없는 것이다(점이 아니라 CPU가 벅차다).
	const GAIN := 0.92
	## 화면 주기에 묶여 한 단계로는 티가 나지 않을 수 있어 두 단계까지 해 본다. 그래도 그대로면 되돌리고
	## 이만큼(창)은 다시 해 보지 않는다.
	const TRIES := 2
	const GIVE_UP := 30
	## 이만큼(창) 넉넉하면 한 단계 올려 본다. 올리자마자 느려지면 다음에는 두 배로 기다린다.
	const PATIENCE := 8
	const MAX_PATIENCE := 64

	## 천장에 곱하는 배율(0~1).
	var scale := 1.0

	var _good := 0
	var _patience := PATIENCE
	var _raised := 0
	var _rest := 0
	## 낮추기 시작할 때의 배율과 프레임 시간, 그 뒤로 낮춘 횟수.
	var _from := 1.0
	var _before := 0.0
	var _tries := 0

	func look(frame_ms: float, budget_ms: float, lowest: float) -> void:
		_rest = maxi(_rest - 1, 0)
		_raised = maxi(_raised - 1, 0)
		scale = maxf(scale, lowest)
		if _tries > 0 and frame_ms < _before * GAIN:
			_tries = 0
		if frame_ms <= budget_ms:
			_tries = 0
			_rise()
			return
		_good = 0
		if _raised > 0:
			_patience = mini(_patience * 2, MAX_PATIENCE)
			_raised = 0
		if _tries >= TRIES or (_tries > 0 and scale <= lowest):
			scale = _from
			_tries = 0
			_rest = GIVE_UP
		elif _rest == 0 and scale > lowest:
			if _tries == 0:
				_from = scale
				_before = frame_ms
			_tries += 1
			scale = maxf(scale * STEP, lowest)

	func _rise() -> void:
		_good += 1
		if scale >= 1.0 or _good < _patience:
			return
		_good = 0
		_raised = 2
		scale = minf(scale / STEP, 1.0)
