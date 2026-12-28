extends RefCounted
## 정해진 동작을 반복하는 단순 봇. 자동 테스트에서 사람 대신 입력을 만든다.
## M4에서 전술 판단을 하는 봇으로 확장한다.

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
const PROPOSE_AFTER := 33.0
const VOTE_EVERY := 1.0

## "idle", "strafer"(좌우 왕복), "shooter"(가장 가까운 적을 조준 사격),
## "runner"(달리기, 슬라이딩, 점프, 앉기를 섞어 이동 예측을 시험),
## "thrower"(THROW_PERIOD마다 앞쪽 위로 수류탄과 섬광탄을 번갈아 던짐).
var kind := "idle"
## 다음 판 투표에서 고를 번호(음수면 고르지 않는다)와, 서버에 제안할 규칙 코드(없으면 빈 글자).
var wants_vote := -1
var wants_rules := ""

var _time := 0.0
var _tracking_time := 0.0
## 마지막으로 표를 보낸 때(접속한 뒤의 초).
var _voted_at := -VOTE_EVERY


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
			_aim_and_fire(cmd, delta, eye, targets)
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


func _aim_and_fire(cmd: InputCmd, delta: float, eye: Vector3, targets: Array) -> void:
	var best := _nearest(eye, targets)
	if best == Vector3.INF:
		_tracking_time = 0.0
		return
	var to_target := best + Vector3.UP * AIM_HEIGHT - eye
	cmd.yaw = atan2(-to_target.x, -to_target.z)
	cmd.pitch = atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
	cmd.buttons = InputCmd.AIM
	_tracking_time += delta
	# 정조준이 끝난 뒤부터 쏜다.
	var aimed_for := _tracking_time - FIRE_DELAY
	if aimed_for >= 0.0 and fmod(aimed_for, BURST_PERIOD) < BURST_TIME:
		cmd.buttons |= InputCmd.FIRE


## 가장 가까운 적의 발 위치. 없으면 Vector3.INF.
static func _nearest(eye: Vector3, targets: Array) -> Vector3:
	var best := Vector3.INF
	for target: Vector3 in targets:
		if best == Vector3.INF or eye.distance_to(target) < eye.distance_to(best):
			best = target
	return best
