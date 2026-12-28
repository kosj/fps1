extends RefCounted
## 실제 플레이어 몸(player.gd)을 맵에 놓고 입력만으로 움직여 보는 도구(map_check가 쓴다).
## 사람과 봇이 지나갈 길을 게임과 똑같은 이동 코드로 확인한다.

const PLAYER := preload("res://game/player/player.tscn")
const InputCmd := preload("res://game/player/input_cmd.gd")
const TICK := 1.0 / 60.0
const ARRIVE := 0.6
## 벽으로 달려들며 뛰어 보는 시간(초)과, 이보다 벽에 가까운 자리만 시험한다(m).
const ESCAPE_TIME := 1.6
const ESCAPE_REACH := 3.0

var _player


func _init(parent: Node) -> void:
	_player = PLAYER.instantiate()
	_player.is_local = false
	_player.auto_simulate = false
	_player.view_from_cmd = true
	_player.require_mouse_capture = false
	parent.add_child(_player)


func free_body() -> void:
	_player.queue_free()


## from에서 to까지 달린다. 제시간에 닿으면 Vector3.INF, 아니면 멈춘 자리.
func run(from: Vector3, to: Vector3) -> Vector3:
	_place(from)
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var ticks := ceili((flat / 7.5 + 1.2) / TICK)
	for tick in ticks:
		var at: Vector3 = _player.global_position
		var left := Vector2(to.x - at.x, to.z - at.z)
		if left.length() < ARRIVE and absf(at.y - to.y) < 0.6:
			return Vector3.INF
		_step(atan2(-left.x, -left.y), InputCmd.SPRINT if left.length() > 1.5 else 0)
	return _player.global_position


## 벽 가까운 바닥마다 벽을 향해 달리며 점프한다. 경기장 밖으로 나가면 그 자리, 아니면 Vector3.INF.
func try_to_escape(floors: Array, size: Vector2) -> Vector3:
	var half := size / 2.0
	var tried := {}
	for at: Vector3 in floors:
		for wall: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			var gap := (half.x - at.x * wall.x) if wall.x != 0.0 else (half.y - at.z * wall.y)
			var key := [Vector3i((at / Vector3(3.0, 0.5, 3.0)).round()), wall]
			if gap > ESCAPE_REACH or tried.has(key):
				continue
			tried[key] = true
			_place(at)
			var yaw := atan2(-wall.x, -wall.y)
			for tick in ceili(ESCAPE_TIME / TICK):
				# 점프를 눌렀다 떼며(난간 잡기까지) 계속 벽으로 민다.
				var jump := InputCmd.JUMP if tick % 40 > 4 else 0
				_step(yaw, InputCmd.SPRINT | jump)
				var spot: Vector3 = _player.global_position
				if absf(spot.x) > half.x or absf(spot.z) > half.y:
					return at
	return Vector3.INF


func _place(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	_player.move_state = 0
	_player.crouching = false
	_step(0.0, 0, false)


func _step(yaw: float, buttons: int, forward := true) -> void:
	var cmd := InputCmd.new()
	cmd.yaw = yaw
	cmd.move = Vector2(0.0, -1.0 if forward else 0.0)
	cmd.buttons = buttons
	_player.simulate(cmd, TICK)
