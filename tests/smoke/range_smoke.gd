extends Node
## 처음 하는 사람의 길 검사: 시작 화면이 권하는 대로 사격장에 들어가, 단계 카드(drill_card.gd)가 시키는 것을
## 하나씩 실제 입력으로 하고, START MATCH로 고른 경기가 시작되는지 본다.
## - 맨 처음 시키는 것은 걷기다. 사격장에 없는 점수판을 보라는 팁은 나오지도, 본 것으로 남지도 않는다.
## - 사격장에서 던진 수류탄은 날아가 과녁을 쓰러뜨리고, 다 쓰면 다시 채워진다. 점착 폭탄과 연막탄도 그렇다.
##
##   godot --headless --fixed-fps 60 res://tests/smoke/range_smoke.tscn

const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const HintRules := preload("res://game/ui/hud/hint_rules.gd")
const DrillRules := preload("res://game/ui/hud/drill_rules.gd")
const TargetDummy := preload("res://game/combat/target_dummy.gd")
## 이 검사만 쓰는 설정 파일(처음 켠 사람과 같게 비어 있다).
const STORE := "user://range_smoke.cfg"
const PICKED_MAP := "compound"
## 과녁에서 떨어져 서는 거리(m)와 가슴 높이.
const AWAY := 9.0
const CHEST := 1.1

var _game: Node
var _player: Node3D
var _card: Node
var _tick := 0
var _failures: Array[String] = []
var _target: TargetDummy
var _asked: Array = []


func _ready() -> void:
	Settings.path = STORE
	for key: String in ["hud/hints_seen", DrillRules.DONE]:
		Settings.forget(key)
	Settings.write(Settings.MAP, PICKED_MAP)
	Settings.write(Settings.GAME_MODE, "ffa")
	Settings.write(Settings.BOT_COUNT, 3)
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _card != null and is_instance_valid(_card):
		var step := str(_card.call("step"))
		if not step.is_empty() and not step in _asked:
			_asked.append(step)
	match _tick:
		5:
			_press_offer()
		40:
			_enter()
		60:
			_expect(_asked == ["move"], "the range first asks for %s" % [_asked])
			Input.action_press("move_forward")
		130:
			Input.action_release("move_forward")
			_player.call("add_view_rotation", 0.9, 0.0)
		140:
			_player.call("add_view_rotation", 0.9, 0.0)
			Input.action_press("aim")
		180:
			_expect(_asked == ["move", "look", "aim", "fire"],
				"after walking, looking and aiming it had asked for %s" % [_asked])
			_face_target()
		184:
			Input.action_press("fire")
		200:
			Input.action_release("fire")
			Input.action_release("aim")
			_expect(_target.damage_taken > 0.0, "shooting at the target did nothing")
		210:
			Input.action_press("reload")
		214:
			Input.action_release("reload")
		400:
			Input.action_press("crouch")
		420:
			Input.action_release("crouch")
			_expect(not _card.call("is_finished"), "it ended before a throw")
		440:
			_throw_all()
		900:
			_check_end()
			# 로드아웃에서 다른 장비를 고른 사람도 사격장에서 써 볼 수 있어야 한다.
			_player.set("lethal", "sticky")
			_player.set("tactical", "smoke")
			_target.damage_taken = 0.0
			_throw_all()
		1260:
			_check_other_gear()
			_start_match()
		1370:
			_check_match()
			_finish()


func _press_offer() -> void:
	var menu: Node = _game.call("menu")
	var offer: Control = menu.call("section", "play").get("offer")
	_expect(offer != null and offer.is_visible_in_tree(), "PLAY does not offer the range")
	# 첫 단추가 사격장이고 둘째가 나중에다.
	(offer.find_children("*", "Button", true, false)[0] as Button).pressed.emit()


func _enter() -> void:
	_player = _game.call("local_player")
	_expect(_player != null, "the offer did not open the range")
	_player.set("require_mouse_capture", false)
	_card = _player.get("hud").get("drill")
	_expect(_card != null and (_card as Control).is_visible_in_tree(), "the range shows no steps")
	_expect(not HintRules.seen().has("scores"), "the range used up the tip about the score board")


## 과녁 앞에 서서 가슴을 겨눈다.
func _face_target() -> void:
	for node: Node in _game.get("_map").get_children():
		if node is TargetDummy and _target == null:
			_target = node
	var from := _target.global_position + Vector3(0.0, 0.05, AWAY)
	_player.global_position = from
	var eye: Vector3 = _player.call("eye_position")
	var way := _target.global_position + Vector3.UP * CHEST - eye
	_player.call("add_view_rotation", angle_difference(_player.rotation.y, atan2(-way.x, -way.z)),
		atan2(way.y, Vector2(way.x, way.z).length()) - float(_player.get("view_pitch")))


## 들고 있는 수류탄을 모두 과녁 쪽으로 던진다(누름과 놓음을 번갈아).
func _throw_all() -> void:
	_face_target()
	for action: String in ["grenade", "grenade", "tactical"]:
		Input.action_press(action)
		await get_tree().create_timer(0.1, true, true).timeout
		Input.action_release(action)
		await get_tree().create_timer(1.2, true, true).timeout


func _check_end() -> void:
	_expect(_asked == DrillRules.STEPS, "the steps were asked as %s" % [_asked])
	_expect(_card.call("is_finished"), "doing everything did not finish the steps")
	_expect(DrillRules.was_finished(), "the finished steps were not remembered")
	_expect(_target.deaths > 0 or _target.damage_taken > 100.0, "the frags did not hurt the target")
	_expect(int(_player.get("grenades")) > 0, "the grenades were not refilled")


func _check_other_gear() -> void:
	_expect(_target.damage_taken > 0.0, "the sticky bombs did not hurt the target")
	var clouds: Array = (_game.get("_grenades") as Node).get("smoke").clouds
	_expect(not clouds.is_empty(), "the smoke grenade made no smoke")


func _start_match() -> void:
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)


func _check_match() -> void:
	var peers: Dictionary = _game.call("peers")
	_expect(peers.size() == 4, "START MATCH gave a match of %d, picked 3 bots" % peers.size())
	var player: Node = _game.call("local_player")
	_expect(player != null and player != _player, "I am still in the range")
	if player == null:
		return
	var hud: Node = player.get("hud")
	_expect(hud.get("drill") == null, "the steps are still there in the match")
	var info: Dictionary = hud.get("match_info")
	_expect(str(info.get("mode", "")) == "ffa" and str(info.get("map", "")) == PICKED_MAP,
		"it started %s on %s" % [info.get("mode", "nothing"), info.get("map", "no map")])
	var menus := _game.find_children("*", "CanvasLayer", true, false).filter(
		func(node: Node) -> bool: return node.has_method("resume"))
	_expect(menus.size() == 1, "there are %d pause screens" % menus.size())


func _finish() -> void:
	for action: String in ["move_forward", "aim", "fire", "reload", "crouch", "grenade", "tactical"]:
		Input.action_release(action)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE))
	for failure in _failures:
		printerr("RANGE SMOKE FAIL ", failure)
	print("range smoke: %d failures" % _failures.size())
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("tick %d: %s" % [_tick, message])
