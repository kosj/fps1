extends Node
## 커스텀 게임 검사: 화면에서 규칙을 바꾸고, 공유 코드를 붙여 넣고, 저장하고, 건 게임을 시작해
## 규칙이 실제 경기에 들어갔는지 본다. 카운트다운, 무기 단계, 칼 승리, 다음 판까지 확인한다.
##
##   godot --headless --fixed-fps 60 res://tests/smoke/custom_smoke.tscn

const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const GunGame := preload("res://game/match/gun_game.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Participant := preload("res://game/net/participant.gd")
const GUN_GAME := 1
const HARDCORE := 4
const KEYS := ["custom/last", "custom/slot_1"]

var _game: Node
var _tick := 0
var _failures: Array[String] = []
var _saved := {}


func _ready() -> void:
	for key: String in KEYS:
		_saved[key] = str(Settings.read(key, ""))
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _physics_process(_delta: float) -> void:
	_tick += 1
	match _tick:
		5:
			_use_menu()
		30:
			_check_start()
		360:
			_check_live()
		370:
			_climb()
		390:
			_check_win()
		400:
			_finish()


func _use_menu() -> void:
	var menu: Node = _game.call("menu")
	menu.call("show_section", "custom")
	var section: Node = menu.get("custom")
	section.call("load_rules", CustomPresets.rules(HARDCORE))
	var before := CustomCode.encode(section.get("rules"))
	section.get("rules").call("step", "map", 1)
	section.call("refresh")
	var after := str(section.get("code_edit").get("text"))
	_expect(after != before and CustomCode.decode(after) != null, "the share code did not follow")
	section.call("_save_slot")
	section.get("code_edit").set("text", CustomCode.encode(CustomPresets.rules(GUN_GAME)))
	section.call("_on_code_typed", CustomCode.encode(CustomPresets.rules(GUN_GAME)))
	_expect(CustomPresets.find(section.get("rules")) == GUN_GAME, "pasting a code did not load it")
	section.call("_open_slot", 0)
	_expect(CustomCode.encode(section.get("rules")) == after, "the saved slot did not come back")
	section.call("load_rules", CustomPresets.rules(GUN_GAME))
	section.get("start_button").emit_signal("pressed")


func _check_start() -> void:
	_expect(_game.call("is_started"), "START CUSTOM GAME did not start the match")
	_expect(_game.call("peers").size() == 8, "gun game should have 8 players")
	var player: Node = _game.call("local_player")
	player.set("require_mouse_capture", false)
	_expect(int(player.get("primary")) == Armory.SIDEARM, "gun game should start with the pistol")
	_expect(int(player.get("grenades")) == 0, "gun game should have no grenades")
	var clock: Object = _game.get("_clock")
	_expect(clock.call("frozen"), "the match should start with a countdown")


func _check_live() -> void:
	_expect(not (_game.get("_clock") as Object).call("frozen"), "the countdown did not end")


## 봇을 차례로 쓰러뜨려 마지막 단계(칼)까지 오른다.
func _climb() -> void:
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	peers[1].tier = 0
	var combat: Object = _game.get("_combat")
	for tier in GunGame.size() - 1:
		var victim := 1000 + tier % 7
		peers[victim].player.alive = true
		combat.call("apply_damage", 1, victim, 1000.0, false, Vector3.ZERO)
	var player: Node = _game.call("local_player")
	_expect(int(player.get("primary")) == Armory.KNIFE, "the last weapon should be the knife")
	_expect((_game.get("_clock") as Object).call("scoring"), "the match ended before the knife kill")


func _check_win() -> void:
	var peers: Dictionary[int, Participant] = _game.get("_peers")
	peers[1000].player.alive = true
	var combat: Object = _game.get("_combat")
	combat.call("apply_damage", 1, 1000, 1000.0, false, Vector3.ZERO, "melee")


func _finish() -> void:
	_expect((_game.get("_clock") as Object).call("is_over"), "the knife kill did not end the match")
	for key: String in KEYS:
		if _saved[key] == "":
			Settings.forget(key)
		else:
			Settings.write(key, _saved[key])
	for failure in _failures:
		printerr("CUSTOM SMOKE FAIL ", failure)
	print("custom smoke: %d failures" % _failures.size())
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("tick %d: %s" % [_tick, message])
