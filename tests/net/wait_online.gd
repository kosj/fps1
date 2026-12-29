extends SceneTree
## ONLINE을 눌렀더니 서버가 자고 있다: BOT MATCH WHILE YOU WAIT로 봇과 놀다가, 깨어났다는 알림을 보고 일시 정지
## 화면의 JOIN ONLINE으로 들어간다(run_net_test.sh의 wake). 서버는 늦게 떠야 한다.
##   godot --headless --script res://tests/net/wait_online.gd -- --server-at=127.0.0.1:7777

const MAIN := "res://game/main.tscn"
const LIMIT := 90.0

var _probe: Node
var _step := 0
var _passed := 0.0


func _initialize() -> void:
	var address := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--server-at="):
			address = argument.trim_prefix("--server-at=")
	# 스크립트가 자동 불러오기보다 먼저 읽히지 않게 여기서 부른다.
	_probe = (load("res://game/net/server_probe.gd") as GDScript).new(address)
	root.add_child.call_deferred(_probe)
	change_scene_to_file(MAIN)


func _process(delta: float) -> bool:
	_passed += delta
	if _passed > LIMIT:
		_fail("stopped at step %d" % _step)
	var game := current_scene
	if game == null or not game.is_node_ready():
		return false
	match _step:
		0:
			if game.call("menu") != null and _probe.get("state") == "waking":
				var menu: Node = game.call("menu")
				menu.call("show_section", "online")
				menu.call("section", "online").get("card").emit_signal("bots_requested")
				_step = 1
		1:
			if game.call("local_player") != null:
				if game.get("mode") != 1:
					_fail("the wait is not a bot match")
				print("WAKE playing bots while the server is %s" % _probe.get("state"))
				_step = 2
		2:
			var said := str(game.call("local_player").get("hud").get("_notices").call("current"))
			if said.contains("SERVER IS READY"):
				print("WAKE told: %s" % said)
				game.call("pause_menu").call("_join_online")
				_step = 3
		3:
			if game.get("mode") == 3 and int(game.get("stats")["snapshots"]) > 30:
				print("WAKE joined the server")
				_step = 4
				quit(0)
	return false


func _fail(why: String) -> void:
	printerr("WAKE FAIL: %s" % why)
	quit(1)
