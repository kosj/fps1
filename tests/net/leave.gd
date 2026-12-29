extends SceneTree
## 접속해 잠깐 놀다가 일시정지 메뉴의 LEAVE를 누른 사람처럼 나간다(run_net_test.sh의 reconnect).
## 서버는 스스로 나간 사람의 자리를 맡아 두지 않아야 한다.

const MAIN := "res://game/main.tscn"
const STAY_MSEC := 3000

var _leave_at := 0


func _initialize() -> void:
	change_scene_to_file(MAIN)


func _process(_delta: float) -> bool:
	if current_scene == null or current_scene.get("_local") == null:
		return false
	if _leave_at == 0:
		_leave_at = Time.get_ticks_msec() + STAY_MSEC
	elif _leave_at > 0 and Time.get_ticks_msec() > _leave_at:
		_leave_at = -1
		current_scene.call("_return_to_menu")
		create_timer(2.0).timeout.connect(quit)
	return false
