extends RefCounted
## 접속한 사람 하나와의 통신 상태(서버). 클라이언트를 믿지 않는 계산이 여기 모여 있다. 노드와 무관해
## 단위 테스트한다. 들이고 내보내는 일은 server_door.gd가 한다.
## - 순서: 입력 번호는 하나씩만 오른다. 번호가 탄 퍼짐의 씨앗이라, 마음에 드는 번호로 건너뛰지 못하게 한다.
## - 속도: 서버의 한 틱에 입력 하나 몫이 생기고, 지연으로 밀린 만큼(BUDGET_CAP)만 모아 쓸 수 있다.
##   입력을 두 배로 보내도 두 배로 빨라지지 않고, 계속 그러면 내보낸다. 서버가 벅차 틱을 버리면 버린 만큼의
##   몫을 더 준다: 서버가 느린 것이지 그 사람이 빠른 것이 아니다.
## - 끊김: 입력이 끊기면 몸이 공중에 멈춰 있지 않게 마지막 이동을 대신 잇는다(coast). 그동안 놓친 입력이
##   뒤늦게 몰려오면 이미 지나간 시간이라 버린다. 늘 몰아서 오는 연결은 한 틱에 하나씩만 꺼내 고르게
##   움직인다. 그래서 상대 화면에서 멈췄다가 두 배로 달려 나오지 않는다.
## - 시점: 지연 보상으로 되감는 양은 서버가 잰 왕복 지연(trip)에 묶는다. 클라이언트가 그린 시점(view_tick)이라고
##   우겨도, 받은 스냅샷(seen)보다 새것일 수 없고 왕복 지연보다 한참 옛것일 수 없다.
## - 핑: 점수판에 보이는 왕복 지연(ping)은 따로 잰다. 되감는 양을 정하는 trip은 천천히만 오르기 때문이다.
## - 밀림: 확인이 한참 늦는 사람에게는 스냅샷을 드물게 보내, 낡은 스냅샷이 전송 버퍼에 쌓이지 않게 한다.

const InputCmd := preload("res://game/player/input_cmd.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const BUDGET_CAP := 12.0
## 클라이언트의 시계가 조금 빠른 정도(2%)는 봐준다.
const BUDGET_RATE := 1.02
## 서버의 틱이 이만큼까지 밀린 것은 엔진이 몰아서 돌며 따라잡는다. 그보다 밀린 시간은 버려진다.
const CATCH_UP := 8.0
## 버린 시간만큼 밀린 입력을 한 틱에 더 처리하는 최대 수.
const MAX_EXTRA := 3
## 실제 시간보다 이만큼(초) 앞서 보냈으면 시계를 빨리 돌리는 것이다.
const LEAD_LIMIT := 2.0
## 형식이나 번호가 틀린 입력을 이만큼 보내면 내보낸다. 제대로 된 클라이언트는 하나도 보내지 않는다.
const BAD_LIMIT := 20
const SILENT_TIME := 12.0
const IDLE_TIME := 120.0
## 입력이 이만큼(틱) 끊기면 대신 움직인다. 방금 끊겼거나 이만큼 몰아서 온 적이 있는 연결(SHAKY_TICKS 동안)은
## 덜 기다리고, 밀린 입력을 서둘러 따라잡지 않는다.
const PATIENCE := 6
const SHORT_PATIENCE := 2
const SHAKY_TICKS := 180
## 흔들리는 연결에서는 이 시간(틱) 동안 늘 남아돌던 만큼만 따라잡는다.
const SLACK_WINDOW := 30
## 마지막 이동을 잇는 가장 긴 시간(틱). 그 뒤로는 서 있는다.
const COAST_TICKS := 30
## 왕복 지연(틱): 첫 값의 상한, 입력 하나마다 늘고 줄 수 있는 양. 갑자기 늦어졌다고 우겨도 1초에 3틱까지만
## 인정하고, 흔들리는 연결에서는 빠른 쪽에 가까운 값이 된다.
const TRIP_START := 6.0
const TRIP_RISE := 0.05
const TRIP_FALL := 0.1
const TRIP_MAX := 60.0
const VIEW_SLACK := 3.0
## 확인이 왕복 지연보다 이만큼(틱) 더 늦으면 스냅샷을 SLOW_INTERVAL마다만 보낸다.
const BEHIND_TICKS := 30
const SLOW_INTERVAL := 12
## 새 값 하나가 점수판의 핑에 드는 몫. 초당 30번쯤 재므로 1초 남짓이면 새 값에 가까워진다.
const PING_SHARE := 0.05

const TOO_FAST := "Your game runs too fast for this server. Reload the page."
const BAD_INPUT := "The server did not understand this client. Reload the page."
const IDLE := "You were away for too long."
## 입력이 아주 끊겼다(회선이 죽었거나 탭이 숨었다). 듣지 못할 이유를 보내지 않고 끊고, 자리는 맡아 둔다(seats.gd).
const SILENT := "No input for a while."

## 받아서 아직 처리하지 않은 입력(InputCmd).
var queue: Array = []
## 마지막으로 처리한 입력 번호. 스냅샷에 실어, 클라이언트가 자기 예측과 비교한다.
var last_seq := 0
## 입력 없이 대신 움직인 틱 가운데 아직 뒤늦은 입력으로 메우지 않은 수. 이것도 스냅샷에 싣는다.
var coasted := 0
## 결과 화면에서 "계속"을 눌렀는지.
var ready := false
## 지난번에 보낸 상태(MatchStatus). 달라진 칸만 보낼 때 견준다.
var sent: Array = []
## 이 사람이 받은 가장 새 스냅샷의 틱과, 서버가 잰 왕복 지연(틱).
var seen := 0
var trip := 0.0
## 버린 입력의 수(형식이나 번호가 틀린 것은 bad에도 센다).
var rejected := 0
var bad := 0

var _queued_seq := 0
var _budget := BUDGET_CAP
## 실제 시간보다 밀린 서버 틱과, 서버가 버린 시간 때문에 더 처리할 입력.
var _late := 0.0
var _owed := 0.0
var _last: InputCmd
var _starved := 0
var _shaky := 0
var _low := Protocol.MAX_QUEUE
var _slack := 0
var _window := 0
var _measured := false
## 점수판에 보일 왕복 지연(틱). 아직 재지 못했으면 음수.
var _ping := -1.0
var _lead := 0.0
var _silent := 0.0
var _still := 0.0
var _mark: Array = []


func _init(now := 0) -> void:
	seen = now


## 입력을 받는다. cmd는 InputCmd.from_array의 결과라 형식이 틀렸으면 null이다. now는 서버 틱.
func receive(cmd: InputCmd, now: int) -> void:
	if cmd == null or cmd.seq < 1 or (_queued_seq > 0 and cmd.seq != _queued_seq + 1):
		rejected += 1
		bad += 1
		return
	_queued_seq = cmd.seq
	_lead += 1.0 / Protocol.TICK_RATE
	_silent = 0.0
	var mark := [cmd.move, cmd.yaw, cmd.pitch, cmd.buttons]
	if mark != _mark:
		_mark = mark
		_still = 0.0
	if cmd.seen > 0:
		cmd.seen = clampi(cmd.seen, mini(seen, now), now)
		if cmd.seen > seen:
			_note_ping(now - cmd.seen)
		seen = cmd.seen
	if queue.size() >= Protocol.MAX_QUEUE:
		if coasted <= 0:
			rejected += 1
			return
		_skip_oldest()
	queue.append(cmd)
	if queue.size() > PATIENCE:
		_shaky = SHAKY_TICKS


## 한 틱이 지났다. seconds는 실제로 지난 시간. 내보낼 사람이면 그 이유, 아니면 빈 글자.
func tick(seconds: float) -> String:
	_late = maxf(_late + seconds * Protocol.TICK_RATE - 1.0, -CATCH_UP)
	var lost := maxf(_late - CATCH_UP, 0.0)
	_late -= lost
	_owed = minf(_owed + lost, Protocol.MAX_QUEUE)
	_budget = minf(_budget + (1.0 + lost) * BUDGET_RATE, BUDGET_CAP)
	# 연결이 막혔다가 한꺼번에 오는 것은 앞선 것이 아니므로, 말없이 지난 시간은 빼 둔다.
	_lead = maxf(_lead - seconds * BUDGET_RATE, -SILENT_TIME)
	_silent += seconds
	_still += seconds
	if bad > BAD_LIMIT:
		return BAD_INPUT
	if _lead > LEAD_LIMIT:
		return TOO_FAST
	if _silent > SILENT_TIME:
		return SILENT
	return IDLE if _still > IDLE_TIME else ""


## 이번 틱에 처리할 입력들. 밀렸으면 두 개까지 따라잡되 시간 예산 안에서만.
func take() -> Array:
	_shaky = maxi(_shaky - 1, 0)
	if queue.is_empty():
		_starved += 1
		_note_slack()
		return []
	_starved = 0
	# 대신 움직인 만큼은 이미 지나간 시간이다. 밀린 입력이 없으면 클라이언트도 멈춰 있던 것이라 잊는다.
	var skip := mini(coasted, queue.size() - 1)
	for index in skip:
		_skip_oldest()
	if skip == 0:
		coasted = 0
	var behind := queue.size() > 2 and (_shaky <= 0 or _slack > 0)
	var extra := mini(ceili(_owed), MAX_EXTRA)
	var steps := mini(1 + extra if extra > 0 else (2 if behind else 1), int(_budget))
	_owed = maxf(_owed - extra, 0.0)
	_slack -= 1 if behind and extra == 0 else 0
	_budget -= steps
	var taken := queue.slice(0, steps)
	queue = queue.slice(steps)
	if steps > 0:
		_last = taken.back()
		last_seq = _last.seq
	_note_slack()
	return taken


## take가 빈손이었을 때 대신 쓸 입력. 아직 기다릴 만하면 null. 이동만 잇고 쏘지 않는다(simulate의 replay).
func coast() -> InputCmd:
	var patience := SHORT_PATIENCE if _shaky > 0 else PATIENCE
	if _last == null or _starved <= patience or _budget < 1.0:
		return null
	_shaky = SHAKY_TICKS
	_budget -= 1.0
	coasted += 1
	var cmd: InputCmd = InputCmd.from_array(_last.to_array())
	if _starved > PATIENCE + COAST_TICKS:
		cmd.move = Vector2.ZERO
	return cmd


## 이 입력을 만들 때 화면에서 보던 틱. 말한 대로 믿지 않고 잰 왕복 지연 안으로 묶는다.
func view_tick(cmd: InputCmd, now: int) -> float:
	if cmd.seen > 0:
		var sample := clampf(now - cmd.seen, 0.0, TRIP_MAX)
		trip = trip + clampf(sample - trip, -TRIP_FALL, TRIP_RISE) if _measured \
			else minf(sample, TRIP_START)
		_measured = true
	var allowed := minf(trip + Protocol.INTERP_TICKS + VIEW_SLACK, Protocol.MAX_REWIND_TICKS)
	var oldest := now - allowed
	return clampf(cmd.view_tick, oldest, maxf(float(cmd.seen), oldest))


## 점수판에 보일 왕복 지연(밀리초). 아직 모르면 -1.
func ping() -> int:
	return roundi(_ping * 1000.0 / Protocol.TICK_RATE) if _ping >= 0.0 else -1


## 새 스냅샷을 처음 확인해 준 입력이 온 순간의 차이가 왕복 지연이다. 보낸 틱과 받은 틱이 한 틱씩 걸치므로
## 하나를 뺀다(같은 컴퓨터에서 0에 가깝게).
func _note_ping(ticks: int) -> void:
	var sample := maxf(ticks - 1.0, 0.0)
	_ping = sample if _ping < 0.0 else lerpf(_ping, sample, PING_SHARE)


## 이번 틱에 스냅샷을 보낼지. 받은 확인이 한참 밀렸으면(전송 버퍼에 쌓이는 중이거나 탭이 숨었다) 드물게 보낸다.
func wants_snapshot(now: int) -> bool:
	return now - seen - trip < BEHIND_TICKS or now % SLOW_INTERVAL == 0


## 요즘 입력이 가장 적게 남았을 때에도 남아 있던 수를 센다. 그만큼은 없어도 끊기지 않는다.
func _note_slack() -> void:
	_low = mini(_low, queue.size())
	_window += 1
	if _window >= SLACK_WINDOW:
		_slack = maxi(_low - 1, 0)
		_low = Protocol.MAX_QUEUE
		_window = 0


func _skip_oldest() -> void:
	_last = queue.pop_front()
	last_seq = _last.seq
	coasted -= 1
