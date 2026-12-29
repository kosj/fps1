extends Node
## 서버가 얼마나 바쁜지 재고, 벅차면 봇을 줄이게 한다. PERIOD초마다, 그리고 끝날 때 한 줄을 남긴다
## (호스팅 서비스의 기록에서 읽는다).
##   LOAD 7 people 3 bots | tick mean 1.4 p95 2.3 max 8.1 ms | late 0.2 % | cpu 9 % | out 52 kB/s
## - tick: 60Hz 한 틱의 규칙, 봇, 통신에 든 시간. 이 서버에 주어진 CPU 몫을 넘으면 틱이 밀린다.
## - late: 앞의 틱에서 LATE_MS보다 늦게 시작한 틱의 비율. 호스팅이 CPU를 뺏으면 이것이 먼저 오른다.
## - cpu: 프로세스 전체가 쓴 CPU(코어 하나가 100 %). 리눅스에서만 나온다.
## 몇 명까지 받을 수 있는지와 재는 방법은 docs/server.md에 있다.

## 벅차서 봇이 하나 없어야 한다(-1), 넉넉해져 하나 돌아와도 된다(1).
signal bots_should_change(by: int)

const CpuClock := preload("res://game/core/cpu_clock.gd")
const TickProbe := preload("res://game/core/tick_probe.gd")
const Participant := preload("res://game/net/participant.gd")
const PERIOD := 60.0
## 60Hz 틱의 간격은 16.7ms다. 두 틱 넘게 벌어지면 늦은 것이다.
const LATE_MS := 34.0
## 이 시간(초)마다 늦은 틱의 비율(%)을 보고 STRAINED를 넘으면 봇을 하나 줄이고, CALM보다 작은 때가
## CALM_CHECKS번 이어지면 하나 되돌린다.
const CHECK_TIME := 10.0
const STRAINED := 5.0
const CALM := 0.5
const CALM_CHECKS := 18

## 참가자 목록(세션의 것)과, 지난 줄 뒤로 보낸 스냅샷 바이트(net_server.gd가 더한다).
var peers: Dictionary[int, Participant] = {}
var sent_bytes := 0

var _probe := TickProbe.new()
var _spent := PackedFloat32Array()
var _late := 0
## 이 줄의 동안 가장 많았던 사람과 그때의 봇.
var _people := 0
var _others := 0
var _cpu_before := 0.0
var _began := Time.get_ticks_usec()
var _check_ticks := 0
var _check_late := 0
var _calm := 0
## 켠 뒤로 가장 바빴던 줄의 한 틱의 일(work_ms)과 늦은 틱(자동 테스트의 --max-tick-ms와 --max-late가 본다).
var _worst_mean := 0.0
var _total_late := 0
var _total := 0


func _ready() -> void:
	_probe.done.connect(_on_tick)
	add_child(_probe)
	_cpu_before = CpuClock.process_seconds()


func _on_tick(spent_ms: float, gap_ms: float) -> void:
	# 사람이 없으면 경기가 멈춰 있어 잴 것이 없다.
	var here := people()
	if here == 0:
		return
	if here >= _people:
		_people = here
		_others = peers.size() - here
	var late := int(gap_ms > LATE_MS)
	_spent.append(spent_ms)
	_total += 1
	_late += late
	_total_late += late
	_check_late += late
	_check_ticks += 1
	if _check_ticks >= CHECK_TIME * Engine.physics_ticks_per_second:
		_check(100.0 * _check_late / _check_ticks)
		_check_ticks = 0
		_check_late = 0
	if _spent.size() >= PERIOD * Engine.physics_ticks_per_second:
		report()


func _check(late_share: float) -> void:
	_calm = _calm + 1 if late_share < CALM else 0
	if late_share > STRAINED:
		bots_should_change.emit(-1)
	elif _calm >= CALM_CHECKS:
		_calm = 0
		bots_should_change.emit(1)


## 접속한 사람 수.
func people() -> int:
	var count := 0
	for id: int in peers:
		count += int(peers[id].link != null)
	return count


## 지금까지 모은 것을 한 줄로 찍고 다시 센다.
func report() -> void:
	if _spent.is_empty():
		return
	var now := Time.get_ticks_usec()
	var seconds := maxf((now - _began) / 1000000.0, 0.001)
	var cpu := CpuClock.process_seconds()
	print("LOAD %d people %d bots | %s | late %.1f %% | cpu %s | out %.0f kB/s" % [
		_people, _others, summary(_spent), 100.0 * _late / _spent.size(),
		"%.0f %%" % (100.0 * (cpu - _cpu_before) / seconds) if cpu > 0.0 else "?",
		sent_bytes / 1000.0 / seconds])
	_worst_mean = maxf(_worst_mean, work_ms(mean(_spent), cpu - _cpu_before, _spent.size()))
	sent_bytes = 0
	_spent.clear()
	_people = 0
	_late = 0
	_cpu_before = cpu
	_began = now


## 통계(NETSTATS)에 더할 값.
func totals() -> Dictionary:
	return {"tick_ms": snappedf(_worst_mean, 0.01),
		"late_share": snappedf(100.0 * _total_late / maxi(_total, 1), 0.01)}


## 한 틱의 일(ms): 틱에 걸린 시간에는 다른 프로세스에 CPU를 뺏겨 멈춰 있던 때도 들어 있다. 프로세스가 쓴 CPU를
## 틱마다 나눈 것보다 클 수는 없으니 작은 쪽을 쓴다. cpu_seconds는 리눅스가 아니면 0이다.
static func work_ms(wall_ms: float, cpu_seconds: float, ticks: int) -> float:
	if cpu_seconds <= 0.0 or ticks <= 0:
		return wall_ms
	return minf(wall_ms, 1000.0 * cpu_seconds / ticks)


static func mean(times: PackedFloat32Array) -> float:
	var sum := 0.0
	for time in times:
		sum += time
	return sum / maxi(times.size(), 1)


static func summary(times: PackedFloat32Array) -> String:
	var sorted := times.duplicate()
	sorted.sort()
	return "tick mean %.2f p95 %.2f max %.1f ms" % [
		mean(times), sorted[int(sorted.size() * 0.95)], sorted[-1]]
