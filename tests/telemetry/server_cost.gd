extends Node
## 서버의 한 틱에 드는 CPU 시간을 잰다. 접속한 사람을 흉내 내어(입력을 직접 넣고, 보낼 것은 바이트로만
## 만든다) 창 없이 최대한 빨리 돌린다. 벽시계가 아니라 스레드가 쓴 CPU 시간을 재므로 다른 프로그램에 밀린
## 시간은 들어가지 않는다.
##
##   godot --headless --fixed-fps 60 res://tests/telemetry/server_cost.tscn -- --server \
##     --port=7990 --map=depot --mode=dom --seed=1 --no-countdown --people=6 --bots=5 --time=60
##
## bots는 서버의 BOTS와 같다(사람이 들어오면 비켜 준다). COST 줄의 share는 60Hz로 돌 때 코어 하나에서
## 차지하는 비율(소켓과 엔진이 기다리는 비용 1~2 %는 빠진다), units는 같은 자리에서 잰 고정된 일
## (game/core/cpu_clock.gd의 reference_work)의 몇 배인지다. 컴퓨터가 달라도 units는 비슷해서, CI의 예산은
## 이것으로 정한다(--max-units를 넘으면 실패). 끝의 late 줄은 CPU를 그만큼만 받는 서버에서 늦어질 틱의
## 비율이다(cpu_quota.gd). 5 %를 넘으면 서버가 봇을 줄인다(game/net/server_load.gd).

## 쓰지 않지만 먼저 읽는다. 이것을 잇는 아래의 가짜 세션을 먼저 읽으면, 엔진이 끝날 때 스크립트를 정리하는 차례가
## 꼬여 남은 자원이 수백 개라고 적힌다(판과는 관계없다).
const GameSession := preload("res://game/net/game_session.gd")
const Session := preload("res://tests/telemetry/fake_people_session.gd")
const LaunchArgs := preload("res://game/core/launch_args.gd")
const CpuClock := preload("res://game/core/cpu_clock.gd")
const CpuQuota := preload("res://tests/telemetry/cpu_quota.gd")
const QUOTAS := [0.1, 0.15, 0.25, 0.5]
## 고정된 일 한 번이 한가한 개발 컴퓨터에서 걸리는 시간(ms). ms와 late는 이 빠르기로 고쳐 적는다: 바쁜
## 컴퓨터에서는 코어를 나눠 쓰느라 같은 일에도 CPU 시간이 더 든다.
const QUIET_REFERENCE := 0.38
const WARM_UP := 300
## 고정된 일을 재는 간격(틱)과 한 번에 되풀이하는 수. 경기를 재는 사이사이에 재어 같은 형편에서 견준다.
const CHECK_TICKS := 300
const REPEATS := 400

var _session: Session
var _args := {}
var _tick := 0
var _limit := 0
var _begin := 0.0
var _spent := 0.0
var _reference := 0.0
var _checks := 0
## 틱마다 든 CPU 시간(한가한 컴퓨터의 ms). 앞 틱의 끝에서 이 틱의 끝까지다. _fresh부터는 아직 고치지 않았다.
var _costs := PackedFloat32Array()
var _last := 0.0
var _fresh := 0


func _ready() -> void:
	process_physics_priority = 1000
	_args = LaunchArgs.parse()
	_limit = WARM_UP + int(float(_args.get("time", "60")) * 60.0)
	_session = Session.new()
	add_child(_session)
	for index in int(_args.get("people", "0")):
		_session.join(index)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _tick == WARM_UP:
		_session.parts.clear()
		_session.bytes = 0
		_begin = CpuClock.thread_ms()
		_last = _begin
	if _tick <= WARM_UP:
		return
	var here := CpuClock.thread_ms()
	_costs.append(here - _last)
	_last = here
	if (_tick - WARM_UP) % CHECK_TICKS != 0:
		return
	var middle := CpuClock.thread_ms()
	for index in REPEATS:
		CpuClock.reference_work()
	_begin_again(middle)
	if _tick >= _limit:
		_report(float(_tick - WARM_UP))


func _begin_again(middle: float) -> void:
	var now := CpuClock.thread_ms()
	_spent += middle - _begin
	var reference := (now - middle) / REPEATS
	_reference += reference
	while _fresh < _costs.size():
		_costs[_fresh] *= QUIET_REFERENCE / maxf(reference, 0.001)
		_fresh += 1
	_checks += 1
	_begin = now
	_last = now


func _report(ticks: float) -> void:
	var units := _spent / ticks / maxf(_reference / _checks, 0.001)
	var quiet := units * QUIET_REFERENCE
	print("COST %d people %d bots: %.1f units, %.2f ms CPU per tick, share %.1f %%, %.1f kB/s each" % [
		_session.people, _session.peers().size() - _session.people, units, quiet, quiet * 6.0,
		_session.bytes / 1000.0 / (ticks / 60.0) / maxi(_session.people, 1)])
	print("COST   here %.2f ms, the fixed work took %.3f ms" % [_spent / ticks, _reference / _checks])
	for part: String in _session.parts:
		print("COST   %-9s %6.0f us per tick" % [part, _session.parts[part] / ticks])
	var late := PackedStringArray()
	for quota: float in QUOTAS:
		late.append("%.2f core %.1f %%" % [quota, CpuQuota.late_share(_costs, quota)])
	print("COST   late       %s" % ", ".join(late))
	var limit := float(_args.get("max-units", "0"))
	var over := limit > 0.0 and units > limit
	if over:
		print("FAIL: the server tick costs %.1f units (limit %.1f)" % [units, limit])
	get_tree().quit(1 if over else 0)
