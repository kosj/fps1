extends Node
## 관전 검사: 섬멸전에서 쓰러지면 데스캠이 적을 비추다 3초 뒤 살아 있는 우리 편의 등 뒤로 옮겨 가는지,
## 발사와 정조준으로 사람을 넘기는지, 보던 사람이 쓰러지면 다음 사람으로 가는지, 다음 라운드에 내 눈으로
## 돌아오는지 본다. 봇끼리는 쓰러지지 않게 체력을 채워 둔다.
##
##   godot --headless --fixed-fps 60 res://tests/smoke/watch_smoke.tscn

const MAIN_SCENE := preload("res://game/main.tscn")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const SpectateCam := preload("res://game/player/spectate_cam.gd")
const DeathCam := preload("res://game/player/death_cam.gd")
const Participant := preload("res://game/net/participant.gd")
const ME := 1

var _game: Node
var _tick := 0
var _failures: Array[String] = []
var _first := 0
var _healthy := true


func _ready() -> void:
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _healthy and _tick > 20:
		for id: int in _peers():
			_peers()[id].player.health = 100.0
	match _tick:
		5:
			var rules := CustomPresets.build({"mode": "elim", "allies": 3, "enemies": 4})
			_game.call("_on_start_requested", "custom", {"rules": rules})
		20:
			_game.call("local_player").set("require_mouse_capture", false)
		300:
			_kill(ME)
		420:
			_expect(_camera() is DeathCam, "2 s after death the camera should show the killer")
			_expect(_mark_shown(), "the killer should be marked for the first seconds")
		500:
			_check_watching()
			Input.action_press("fire")
		501:
			Input.action_release("fire")
		505:
			_expect(_watched() != _first, "fire did not move on to the next teammate")
			Input.action_press("aim")
		506:
			Input.action_release("aim")
		510:
			_expect(_watched() == _first, "aim did not go back to the teammate before")
			_kill(_first)
		540:
			_expect(_watched() == _first, "the view should stay a moment on a teammate who fell")
		620:
			_expect(_watched() != _first and bool(_peers()[_watched()].player.alive),
				"the view did not move on from a fallen teammate")
			_end_round()
		1080:
			_check_back()
			_finish()


func _peers() -> Dictionary:
	return _game.call("peers")


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


func _view() -> Object:
	return _game.get("_view").get("death_view")


func _watched() -> int:
	return int(_view().get("watched"))


func _mark_shown() -> bool:
	return bool(_camera().get("_mark").visible)


func _kill(id: int) -> void:
	var team: int = _peers()[id].team
	for other: int in _peers():
		if _peers()[other].team != team:
			(_game.get("_combat") as Object).call("apply_damage", other, id, 5000.0, false, Vector3.ZERO)
			return


func _check_watching() -> void:
	_first = _watched()
	_expect(_first != 0 and _camera() is SpectateCam, "3 s after death nobody is being watched")
	if _first == 0:
		return
	var mate: Participant = _peers()[_first]
	_expect(mate.team == _peers()[ME].team, "an enemy is being watched")
	var gap: float = _camera().global_position.distance_to(mate.player.global_position)
	_expect(gap > 0.5 and gap < 5.0, "the camera is %.1f m from the teammate" % gap)
	var hud: Node = _game.call("local_player").get("hud")
	_expect(not bool(hud.get("_death").visible), "the death card is still up while spectating")


## 상대를 모두 쓰러뜨려 라운드를 끝낸다.
func _end_round() -> void:
	_healthy = false
	for id: int in _peers():
		if _peers()[id].team != _peers()[ME].team:
			_kill(id)


func _check_back() -> void:
	var player: Node3D = _game.call("local_player")
	_expect(bool(player.get("alive")), "the next round did not start")
	_expect(_watched() == 0 and not (_camera() is SpectateCam) and player.is_ancestor_of(_camera()),
		"the camera did not come back to the player")


func _finish() -> void:
	for failure in _failures:
		printerr("WATCH SMOKE FAIL ", failure)
	print("watch smoke: %d failures" % _failures.size())
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("tick %d: %s" % [_tick, message])
