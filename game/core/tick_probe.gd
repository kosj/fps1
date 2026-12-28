extends Node
## 물리 틱 하나에 든 시간을 잰다: 그 틱의 모든 노드보다 먼저, 그리고 모두 끝난 뒤에 시각을 읽는다.
## 성능 기록(perf_log.gd)과 서버의 기록(game/net/server_load.gd)이 함께 쓴다.

## 이번 틱에 든 시간과, 앞의 틱이 시작한 뒤로 지난 시간(ms).
signal done(spent_ms: float, gap_ms: float)

const EDGE := 10000

var _begin := 0
var _gap := 0


func _init() -> void:
	process_physics_priority = -EDGE
	var last := After.new()
	last.probe = self
	last.process_physics_priority = EDGE
	add_child(last)


func _physics_process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	_gap = now - _begin if _begin > 0 else 0
	_begin = now


func _finish() -> void:
	done.emit((Time.get_ticks_usec() - _begin) / 1000.0, _gap / 1000.0)


class After extends Node:
	var probe: Node

	func _physics_process(_delta: float) -> void:
		probe._finish()
