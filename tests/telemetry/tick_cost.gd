extends Node
## 한 틱에 드는 계산을 잰다. 웹 빌드는 스레드 하나로 돌아서, 봇이 많은 판의 한 틱이 무거워지면
## 휴대폰에서 화면이 끊긴다.
##
##   godot --headless --fixed-fps 60 res://tests/telemetry/tick_cost.tscn -- \
##     --spectate --bots=9 --map=depot --mode=tdm --seed=1 --no-countdown --time=40
##
## 경기의 한 틱에 걸린 시간(가운데 값: 다른 프로그램에 밀려 튄 값에 흔들리지 않는다),
## 부분별 시간, 그리고 한 틱에 한 일(봇의 광선, 길찾기, 판단)의 수를 찍는다. --check면 일의 수가 BUDGET을 넘을 때
## 실패한다. 시간은 컴퓨터가 바쁘면 흔들리지만 세어지는 것은 그렇지 않다.

const MAIN_SCENE := preload("res://game/main.tscn")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const BotMeter := preload("res://tests/telemetry/bot_meter.gd")
## 봇 하나가 한 틱에 해도 되는 일의 평균과, 봇이 몇이든 한 틱에 몰려도 되는 가장 많은 일.
const BUDGET := {
	"rays": [1.2, 45], "paths": [0.02, 4], "path rays": [0.35, 220], "brains": [0.18, 4],
	"hands": [0.35, 7],
}
## 맵을 연 직후(엄폐물을 만드는 동안)는 빼고 잰다(틱).
const WARM_UP := 600

var _game: Node
var _args := {}
var _meter: BotMeter
var _tick := 0
var _limit := 2400
## 틱마다 걸린 시간(마이크로초).
var _sessions := PackedInt32Array()
var _sums := {}
var _peaks := {}


func _ready() -> void:
	_args = LaunchArgs.parse()
	_limit = WARM_UP + int(float(_args.get("time", "40")) * 60.0)
	_game = MAIN_SCENE.instantiate()
	if _game.get("_director") != null:
		_meter = BotMeter.new()
		_game.set("_director", _meter)
	add_child(_game)
	_game.set_physics_process(false)


func _physics_process(delta: float) -> void:
	_tick += 1
	var from := Time.get_ticks_usec()
	if _tick == WARM_UP and _meter != null:
		_meter.spent.clear()
	if _meter != null:
		_meter.start_tick()
	_game._physics_process(delta)
	if _tick <= WARM_UP:
		return
	_sessions.append(Time.get_ticks_usec() - from)
	if _meter != null:
		_count("rays", _meter.rays)
		_count("path rays", _meter.path_rays)
		_count("paths", _meter.paths)
		_count("brains", _meter.brains)
		_count("hands", _meter.hands)
	if _tick >= _limit:
		_report()


func _count(what: String, amount: int) -> void:
	_sums[what] = int(_sums.get(what, 0)) + amount
	_peaks[what] = maxi(int(_peaks.get(what, 0)), amount)


func _report() -> void:
	var ticks := float(_tick - WARM_UP)
	_sessions.sort()
	print("COST match tick: median %d us, best quarter %d us, worst twentieth %d us" % [
		_sessions[_sessions.size() / 2], _sessions[_sessions.size() / 4],
		_sessions[_sessions.size() * 19 / 20]])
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
	get_tree().quit(int(_args.has("check") and _over_budget()))


func _over_budget() -> bool:
	var over := false
	var bots: int = _game.get("_peers").size()
	for what: String in BUDGET:
		var mean: float = float(_sums.get(what, 0)) / (_tick - WARM_UP) / bots
		var peak: int = _peaks.get(what, 0)
		if mean > BUDGET[what][0] or peak > BUDGET[what][1]:
			over = true
			print("FAIL: %s %.3f per bot and tick (limit %.3f), peak %d (limit %d)" % [
				what, mean, BUDGET[what][0], peak, BUDGET[what][1]])
	return over
