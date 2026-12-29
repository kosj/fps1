extends RefCounted
## 정해진 동작을 반복하는 단순 봇. 자동 테스트에서 접속한 사람 대신 입력을 만든다. 경기의 봇은 combat_bot.gd다.

const InputCmd := preload("res://game/player/input_cmd.gd")
const NextVote := preload("res://game/match/next_vote.gd")
const STRAFE_PERIOD := 3.0
const AIM_HEIGHT := 1.0
## 상대가 보이기 시작하고 이만큼(초) 겨눈 뒤에 쏜다. 리스폰 보호(1.5초)와 네트워크 지연보다 길다: 보호받는
## 상대에게 쏜 탄은 지연 보상과 관계없이 빗나가서 명중률 검사를 흐린다.
const FIRE_DELAY := 2.0
const THROW_PERIOD := 2.5
## 짧게 끊어 쏜다: BURST_PERIOD마다 BURST_TIME만 당긴다. 계속 당기면 반동으로 총구가 올라가 빗나간다.
const BURST_PERIOD := 0.45
const BURST_TIME := 0.12
## 돌아다니는 봇(hunter): 서서 겨누고 쏘기까지(초), 지점에 닿은 것으로 치는 거리(m), 막혔다고 보는 시간(초).
const HUNT_DELAY := 0.7
const ARRIVED := 0.8
const STUCK_AFTER := 0.8
const EYE_HEIGHT := 1.6
const PROPOSE_AFTER := 33.0
const VOTE_EVERY := 1.0

## "idle", "strafer"(좌우 왕복), "shooter"(가장 가까운 적을 조준 사격),
## "runner"(달리기, 슬라이딩, 점프, 앉기를 섞어 이동 예측을 시험),
## "thrower"(THROW_PERIOD마다 앞쪽 위로 수류탄과 섬광탄을 번갈아 던짐),
## "hunter"(맵을 뛰어다니다가 적이 보이면 서서 조준 사격).
var kind := "idle"
## 두 점 사이에 벽이 없는지 (Vector3, Vector3) -> bool. 없으면 벽을 보지 않는다(빈 시험장).
var sees := Callable()
## 발 위치에서 다음에 돌아다닐 길 (Vector3) -> 지점 목록. hunter가 쓴다.
var way := Callable()
## 다음 판 투표에서 고를 번호(음수면 고르지 않는다)와, 서버에 제안할 규칙 코드(없으면 빈 글자).
var wants_vote := -1
var wants_rules := ""

var _time := 0.0
var _tracking_time := 0.0
## 마지막으로 표를 보낸 때(접속한 뒤의 초).
var _voted_at := -VOTE_EVERY
## hunter가 갈 길, 다음 지점에 가장 가까웠던 거리, 마지막으로 가까워진 때.
var _route: Array = []
var _closest := INF
var _moved_at := 0.0


func _init(p_kind: String = "idle") -> void:
	kind = p_kind


## eye는 자기 눈 위치, targets는 화면에 보이는 적들의 발 위치.
func make_cmd(delta: float, eye: Vector3, targets: Array) -> InputCmd:
	_time += delta
	var cmd := InputCmd.new()
	match kind:
		"strafer":
			# 어디서 태어나든 쏘는 사람의 시선을 가로질러 움직인다. 한쪽으로만 보면 시선을 따라 움직이는
			# 자리가 나와, 지연 보상이 없어도 잘 맞는다.
			var watcher := _nearest(eye, targets)
			if watcher != Vector3.INF:
				cmd.yaw = atan2(eye.x - watcher.x, eye.z - watcher.z)
			cmd.move.x = 1.0 if fmod(_time, STRAFE_PERIOD) < STRAFE_PERIOD / 2.0 else -1.0
		"shooter":
			_aim_and_fire(cmd, delta, eye, targets, FIRE_DELAY)
		"hunter":
			if not _aim_and_fire(cmd, delta, eye, targets, HUNT_DELAY):
				_wander(cmd, eye - Vector3.UP * EYE_HEIGHT)
		"runner":
			_run_course(cmd)
		"thrower":
			cmd.pitch = 0.3
			var phase := fmod(_time, THROW_PERIOD * 2.0)
			if phase < 0.05:
				cmd.buttons = InputCmd.GRENADE
			elif absf(phase - THROW_PERIOD) < 0.025:
				cmd.buttons = InputCmd.TACTICAL
	return cmd


## 다음 판의 투표와 제안(--vote, --propose). next는 상태의 NEXT 칸, elapsed는 접속한 뒤의 시간(초).
## 제안은 서버가 받아 줄 때(rules_proposal.gd의 SETTLE)까지 기다렸다가 한 번만 한다.
## 고른 표가 서버에 닿았으면 true(결과 화면을 넘겨도 된다).
func speak(next: Dictionary, elapsed: float, vote: Callable, propose: Callable) -> bool:
	if not wants_rules.is_empty() and elapsed > PROPOSE_AFTER and not next.has("options"):
		propose.call(wants_rules)
		wants_rules = ""
	if wants_vote < 0 or not next.has("options"):
		return false
	# 제안에 표를 던지려는데 올라온 제안이 없으면 그냥 넘긴다.
	var nothing := wants_vote == NextVote.PROPOSAL and not next.has("proposal")
	var landed := nothing or int(next["mine"]) == wants_vote
	# 상태가 온 틱에만 불리므로(두 틱에 한 번) 시계의 정각을 기다리면 영영 어긋날 수 있다.
	if not landed and elapsed - _voted_at >= VOTE_EVERY:
		_voted_at = elapsed
		vote.call(wants_vote)
	return landed


## 6초 주기로 달리기 → 슬라이딩 → 점프 → 시선을 돌리며 옆걸음 → 앉아서 후진을 반복한다.
func _run_course(cmd: InputCmd) -> void:
	var phase := fmod(_time, 6.0)
	if phase < 1.5:
		cmd.move = Vector2(0.0, -1.0)
		cmd.buttons = InputCmd.SPRINT
	elif phase < 1.7:
		cmd.move = Vector2(0.0, -1.0)
		cmd.buttons = InputCmd.SPRINT | InputCmd.CROUCH
	elif phase < 3.0:
		cmd.move = Vector2(0.0, -1.0)
	elif phase < 3.2:
		cmd.move = Vector2(0.0, -1.0)
		cmd.buttons = InputCmd.JUMP
	elif phase < 4.5:
		cmd.move = Vector2(1.0, 0.0)
		cmd.yaw = 0.8 * sin(_time * 2.0)
	else:
		cmd.move = Vector2(0.0, 1.0)
		cmd.buttons = InputCmd.CROUCH


## 정해진 길을 뛰어 따라간다. 다음 지점에 가까워지지 않으면 옆으로 비켜서 보고, 그래도 안 되면 길을 새로 찾는다
## (모서리에 걸렸거나, 리스폰으로 길에서 멀어졌다).
func _wander(cmd: InputCmd, feet: Vector3) -> void:
	var gap := _gap(feet)
	while gap < ARRIVED:
		_route.pop_front()
		_closest = INF
		gap = _gap(feet)
	if gap < _closest - 0.3:
		_closest = gap
		_moved_at = _time
	var stuck := _time - _moved_at
	if _route.is_empty() or stuck > STUCK_AFTER * 3.0:
		_route = way.call(feet) if way.is_valid() else []
		_closest = INF
		_moved_at = _time
	if _route.is_empty():
		return
	var to: Vector3 = _route[0] - feet
	cmd.yaw = atan2(-to.x, -to.z)
	cmd.move = Vector2(0.0, -1.0)
	cmd.buttons = InputCmd.SPRINT
	if stuck > STUCK_AFTER:
		cmd.move = Vector2(1.0 if fmod(_time, 4.0) < 2.0 else -1.0, -0.4)
		if fmod(stuck, 0.5) < 0.1:
			cmd.buttons |= InputCmd.JUMP


## 다음 지점까지의 거리(바닥에서 잰 것). 길이 없으면 INF.
func _gap(feet: Vector3) -> float:
	if _route.is_empty():
		return INF
	var gap: Vector3 = _route[0] - feet
	return Vector2(gap.x, gap.z).length()


## 보이는 적 가운데 가장 가까운 쪽을 겨누고, wait초 뒤부터 끊어 쏜다. 보이는 적이 없으면 false.
func _aim_and_fire(
	cmd: InputCmd, delta: float, eye: Vector3, targets: Array, wait: float
) -> bool:
	if sees.is_valid():
		targets = targets.filter(func(feet: Vector3) -> bool:
			return sees.call(eye, feet + Vector3.UP * AIM_HEIGHT))
	var best := _nearest(eye, targets)
	if best == Vector3.INF:
		_tracking_time = 0.0
		return false
	var to_target := best + Vector3.UP * AIM_HEIGHT - eye
	cmd.yaw = atan2(-to_target.x, -to_target.z)
	cmd.pitch = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	cmd.buttons = InputCmd.AIM
	_tracking_time += delta
	# 정조준이 끝난 뒤부터 쏜다.
	var aimed_for := _tracking_time - wait
	if aimed_for >= 0.0 and fmod(aimed_for, BURST_PERIOD) < BURST_TIME:
		cmd.buttons |= InputCmd.FIRE
	return true


## 가장 가까운 적의 발 위치. 없으면 Vector3.INF.
static func _nearest(eye: Vector3, targets: Array) -> Vector3:
	var best := Vector3.INF
	for target: Vector3 in targets:
		if best == Vector3.INF or eye.distance_to(target) < eye.distance_to(best):
			best = target
	return best
