extends RefCounted
## 봇의 발. 길찾기 그래프를 따라 걷고, 막히면 뛰어넘거나 길을 다시 찾고, 우리 편과 겹쳐 서지 않는다.
## 시선과 따로 움직인다: 갈 방향(세계 좌표)을 지금 시선에 맞는 이동 입력으로 바꾼다.

const InputCmd := preload("res://game/player/input_cmd.gd")
const BotView := preload("res://game/bots/bot_view.gd")
const NODE_RADIUS := 1.3
const ARRIVED := 1.2
## 이만큼 떨어진 목적지로만 달린다(m).
const SPRINT_FROM := 7.0
## 우리 편과 이보다 가까우면 옆으로 비켜선다(m).
const ELBOW := 1.1
const REPATH_TIME := 8.0
const JUMP_TIME := 0.06
## 목적지가 이만큼(남은 거리에 대한 비율) 옮겨 갔을 때만 길을 다시 찾는다. 멀리 있는 적은 조금
## 움직여도 가는 길이 같다.
const GOAL_DRIFT := 0.2
const GOAL_DRIFT_MIN := 1.5

## 지금 향하는 곳을 보는 방향(길을 따라 볼 곳). 걷고 있지 않으면 ZERO.
var heading := Vector3.ZERO
## 막혀서 포기했다. 읽는 쪽이 다른 곳을 고른 뒤 끈다.
var gave_up := false

## 길을 고르는 취향. 봇마다 다르고, 같은 --seed면 같다(객체 번호를 쓰면 실행할 때마다 달라진다).
var _taste := randi()
var _path: Array = []
var _goal := Vector3.INF
var _age := 0.0
var _stuck := 0.0
var _tries := 0
## 뛰기 버튼을 더 누르고 있을 시간(초).
var _jump_left := 0.0


func reset() -> void:
	_path.clear()
	_goal = Vector3.INF
	_stuck = 0.0
	_tries = 0
	_jump_left = 0.0
	gave_up = false
	heading = Vector3.ZERO


## goal로 한 걸음. 도착해 있으면 true. sprint면 앞을 보고 있을 때 달린다.
func go(cmd: InputCmd, view: BotView, goal: Vector3, yaw: float, sprint: bool) -> bool:
	# 다리 위아래처럼 층이 다르면 도착한 것이 아니다.
	var left := maxf(flat(view.feet, goal), absf(view.feet.y - goal.y) - 0.6)
	if left < ARRIVED:
		_stuck = 0.0
		heading = Vector3.ZERO
		return true
	var target := _next_point(view, goal)
	heading = target - view.feet
	heading.y = 0.0
	heading = heading.normalized()
	push(cmd, _spread(view, heading), yaw)
	if sprint and left > SPRINT_FROM and cmd.move.y < -0.7:
		cmd.buttons |= InputCmd.SPRINT
	_unstick(cmd, view)
	return false


## 세계 좌표의 방향 way로 움직이게 입력을 채운다.
static func push(cmd: InputCmd, way: Vector3, yaw: float) -> void:
	var forward := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var flat_way := Vector2(way.x, way.z)
	cmd.move = Vector2(flat_way.dot(right), -flat_way.dot(forward)).limit_length(1.0)


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## 우리 편과 겹치면 살짝 비켜난 방향.
func _spread(view: BotView, way: Vector3) -> Vector3:
	return (way + shove(view) * 0.8).limit_length(1.0)


## 너무 가까운 우리 편에게서 멀어지는 방향(없으면 ZERO).
static func shove(view: BotView) -> Vector3:
	var away := Vector3.ZERO
	for mate: Vector3 in view.mates:
		var gap := view.feet - mate
		gap.y = 0.0
		var distance := gap.length()
		if distance < ELBOW and distance > 0.01:
			away += gap / distance * (1.0 - distance / ELBOW)
	return away.limit_length(1.0)


func _next_point(view: BotView, goal: Vector3) -> Vector3:
	if view.navigator == null:
		return goal
	_age += view.delta
	var drift := maxf(view.feet.distance_to(goal) * GOAL_DRIFT, GOAL_DRIFT_MIN)
	if _path.is_empty() or _goal.distance_to(goal) > drift or _age > REPATH_TIME:
		_path = view.navigator.call("path", view.feet, goal, _taste, view.quiet)
		_goal = goal
		_age = 0.0
	while _path.size() > 1 and flat(view.feet, _path[0]) < NODE_RADIUS \
			and absf(view.feet.y - (_path[0] as Vector3).y) < 1.6:
		_path.pop_front()
	return goal if _path.size() <= 1 else _path[0]


## 막혔으면 먼저 뛰어넘고, 길을 다시 찾고, 그래도 안 되면 포기한다.
func _unstick(cmd: InputCmd, view: BotView) -> void:
	var speed := Vector2(view.velocity.x, view.velocity.z).length()
	_stuck = _stuck + view.delta if speed < 0.6 else maxf(_stuck - view.delta * 2.0, 0.0)
	if _jump_left > 0.0:
		_jump_left -= view.delta
		cmd.buttons |= InputCmd.JUMP
	elif _stuck > 0.4 and _tries == 0:
		_tries = 1
		_jump_left = JUMP_TIME
	elif _stuck > 1.0 and _tries == 1:
		_tries = 2
		_path.clear()
		_jump_left = JUMP_TIME
	elif _stuck > 1.6:
		reset()
		gave_up = true
	if _stuck <= 0.0:
		_tries = 0
