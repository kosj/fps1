extends Node
## 한 틱에 드는 계산을 잰다. 웹 빌드는 스레드 하나로 돌아서, 봇이 많은 판의 한 틱이 무거워지면
## 휴대폰에서 화면이 끊긴다.
##
##   godot --headless --fixed-fps 60 res://tests/telemetry/tick_cost.tscn -- \
##     --spectate --bots=9 --map=depot --mode=tdm --seed=1 --no-countdown --time=40
##
## 주 스레드가 실제로 돈 시간(리눅스의 schedstat, 다른 프로그램에 밀린 시간은 빠진다)과 부분별 시간,
## 그리고 한 틱에 뻗은 광선과 찾은 길의 수를 찍는다.

const MAIN_SCENE := preload("res://game/main.tscn")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const BotMeter := preload("res://tests/telemetry/bot_meter.gd")
const CLOCK := "/proc/thread-self/schedstat"
## 맵을 연 직후(엄폐물을 만드는 동안)는 빼고 잰다(틱).
const WARM_UP := 600

var _game: Node
var _meter: BotMeter
var _tick := 0
var _limit := 2400
var _cpu_from := 0
var _session := 0
var _sums := {}
var _peaks := {}


func _ready() -> void:
	var args := LaunchArgs.parse()
	_limit = WARM_UP + int(float(args.get("time", "40")) * 60.0)
	_game = MAIN_SCENE.instantiate()
	if _game.get("_director") != null:
		_meter = BotMeter.new()
		_game.set("_director", _meter)
	add_child(_game)
	_game.set_physics_process(false)


func _physics_process(delta: float) -> void:
	_tick += 1
	if _tick == WARM_UP:
		_cpu_from = _cpu()
		_session = 0
		if _meter != null:
			_meter.spent.clear()
	if _meter != null:
		_meter.start_tick()
	var from := _cpu()
	_game._physics_process(delta)
	if _tick <= WARM_UP:
		return
	_session += _cpu() - from
	if _meter != null:
		_count("rays", _meter.rays)
		_count("path rays", _meter.path_rays)
		_count("paths", _meter.paths)
		_count("brains", _meter.brains)
	if _tick >= _limit:
		_report()


func _count(what: String, amount: int) -> void:
	_sums[what] = int(_sums.get(what, 0)) + amount
	_peaks[what] = maxi(int(_peaks.get(what, 0)), amount)


func _report() -> void:
	var ticks := float(_tick - WARM_UP)
	print("COST main thread %.0f us/tick, session %.0f" % [
		(_cpu() - _cpu_from) / ticks / 1000.0, _session / ticks / 1000.0])
	if _meter != null:
		for part: String in _meter.spent:
			var times: PackedInt32Array = _meter.spent[part]
			times.sort()
			# 다른 프로그램에 밀려 튄 값은 빼고 평균을 낸다.
			var kept := times.slice(0, ceili(times.size() * 0.95))
			var mean := 0.0
			for time in kept:
				mean += float(time) / kept.size()
			print("COST   %-8s %6.1f us/tick, %5.2f calls, median %d us, mean %.0f us" % [
				part, mean * times.size() / ticks, times.size() / ticks,
				times[times.size() / 2], mean])
	for what: String in _sums:
		print("COST   %s %.2f per tick, peak %d" % [what, _sums[what] / ticks, _peaks[what]])
	get_tree().quit()


## 이 스레드가 지금까지 돈 시간(나노초). 리눅스가 아니면 벽시계.
static func _cpu() -> int:
	var file := FileAccess.open(CLOCK, FileAccess.READ)
	if file == null:
		return Time.get_ticks_usec() * 1000
	return int(file.get_line().get_slice(" ", 0))
