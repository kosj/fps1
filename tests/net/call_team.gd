extends SceneTree
## 접속해서 팀 신호를 보내거나 듣는다(run_net_test.sh의 calls). 들은 것을 "CALL ..." 한 줄씩 찍고, DONE초 뒤에 나간다.
##   --role=caller  5초 뒤 말 하나를 보내고, 12초부터 3초 동안 쏟아붓는다
##   --role=mute    12초가 되기 전에, 처음 들은 신호를 보낸 사람을 듣지 않기로 한다
##   --role=listen  듣기만 한다

const MAIN := "res://game/main.tscn"
const FIRST := 5.0
const FLOOD := 12.0
const FLOOD_TIME := 3.0
const DONE := 20.0

var _role := "listen"
var _heard := 0
var _said := 0
var _time := 0.0
var _together := false


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			_role = argument.trim_prefix("--role=")
	change_scene_to_file(MAIN)


func _process(delta: float) -> bool:
	var game := current_scene
	if game == null or not game.is_node_ready() or game.call("local_player") == null:
		return false
	var radio := game.get_node("TeamRadio")
	var calls: Array = game.call("local_player").get("hud").get("calls").get("_calls")
	var total := int(game.get("stats")["calls"])
	if total != _heard:
		_heard = total
		var row: Array = calls.back() if not calls.is_empty() else [0, -1, ""]
		print("CALL %s heard number %d: kind %d from %s" % [_role, _heard, row[1], row[2]])
		if _role == "mute" and _heard == 1:
			radio.call("hush", row[0], true)
	# 넷이 다 들어온 뒤부터 센다(점수판의 줄).
	_together = _together or int(game.get("stats")["score_rows"]) >= 4
	if not _together:
		return false
	_time += delta
	if _time > DONE:
		print("CALL %s done" % _role)
		quit()
		return false
	if _role != "caller":
		return false
	if _said == 0 and _time > FIRST:
		_said = 1
		radio.call("say", 2)
	elif _time > FLOOD and _time < FLOOD + FLOOD_TIME:
		_said += 1
		radio.call("say", 2)
	elif _said > 1 and _time > FLOOD + FLOOD_TIME:
		print("CALL caller said %d" % _said)
		_said = -1
	return false
