extends RefCounted
## 판의 흐름: 시작 카운트다운 -> 경기 -> (비겼으면) 연장 -> 결과 화면 -> 다음 판.
## - 카운트다운과 결과 화면에서는 아무도 움직이거나 쏘지 못한다(시선과 무기 선택은 된다).
## - 제한 시간이 끝났는데 비겼으면 연장: 먼저 앞서는 쪽이 이기고, 그래도 비기면 무승부다.
## - 결과 화면은 사람이 모두 "계속"을 누르면 바로 넘어간다(skip).
## 판정 권한이 있는 쪽에서만 돌고, 클라이언트는 Roster.extra_status로 받는다. 순수 계산이다.

enum Phase { COUNTDOWN, LIVE, OVERTIME, OVER }

const COUNTDOWN := 5.0
const OVERTIME := 60.0
const INTERMISSION := 12.0
## tick이 돌려주는 일.
const NOTHING := ""
const GO := "go"
const WENT_OVERTIME := "overtime"
const FINISHED := "over"
const NEXT := "next"

var phase := Phase.LIVE
## 화면의 경기 시계(초). 카운트다운 동안은 멈춰 있고, 연장에서는 연장 시간이 흐른다.
var time_left := 300.0
## 카운트다운이나 결과 화면이 끝날 때까지 남은 시간(초).
var wait_left := 0.0
## 비겼을 때 더 하는 시간(초). 0이면 무승부로 끝낸다(길이가 정해져야 하는 자동 테스트).
var extra := OVERTIME


## 새 판. countdown이 0이면 곧바로 시작한다(생존은 첫 물결 전의 쉬는 시간이 그 일을 한다).
func start(match_time: float, countdown := COUNTDOWN) -> void:
	time_left = match_time
	wait_left = countdown
	phase = Phase.COUNTDOWN if countdown > 0.0 else Phase.LIVE


## 경기 도중에 seconds초 동안 모두를 세워 둔다(섬멸전의 새 라운드). 경기 시계는 멈춘다.
func hold(seconds: float) -> void:
	if phase == Phase.LIVE and seconds > 0.0:
		wait_left = seconds
		phase = Phase.COUNTDOWN


## 움직임과 사격을 막는 때인지.
func frozen() -> bool:
	return phase == Phase.COUNTDOWN or phase == Phase.OVER


func is_over() -> bool:
	return phase == Phase.OVER


## 점수가 오르는 때인지.
func scoring() -> bool:
	return phase == Phase.LIVE or phase == Phase.OVERTIME


## 결과 화면을 건너뛴다.
func skip() -> void:
	if phase == Phase.OVER:
		wait_left = 0.0


## 이번 틱에 비겼는지를 알아야 하는지(시간이 다 됐거나 연장전).
func needs_tie(delta: float) -> bool:
	return phase == Phase.OVERTIME or time_left <= delta


## 한 틱. decided는 목표 점수 등으로 판이 끝났는지, tied는 지금 비기고 있는지.
func tick(delta: float, decided: bool, tied: bool) -> String:
	if frozen():
		return _wait(delta)
	time_left = maxf(time_left - delta, 0.0)
	if decided or (phase == Phase.OVERTIME and not tied):
		return _finish()
	if time_left > 0.0:
		return NOTHING
	if tied and phase == Phase.LIVE and extra > 0.0:
		phase = Phase.OVERTIME
		time_left = extra
		return WENT_OVERTIME
	return _finish()


## 카운트다운과 결과 화면의 한 틱.
func _wait(delta: float) -> String:
	wait_left = maxf(wait_left - delta, 0.0)
	if wait_left > 0.0:
		return NOTHING
	if phase == Phase.OVER:
		return NEXT
	phase = Phase.LIVE
	return GO


func _finish() -> String:
	phase = Phase.OVER
	wait_left = INTERMISSION
	return FINISHED
