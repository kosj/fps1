extends Node
## 봇 대전 안의 총격 검사: 내 탄이 벽에 자국을 남기는지(발마다 신호 하나), 코앞의 산탄
## 한 번에 쓰러지는지, 달리다 쏘면 총을 고쳐 드는 만큼 늦는지, 상대가 쓰러지는 동작을 하는지 본다.
## 터치의 자동 발사가 적을 겨눌 때만, 켜 두었을 때만 쏘는지 보고, 끝으로 방금 리스폰한 적에 쏘아 본다.
## 사격 연습장(smoke.gd)과 달리 판정이 서버와 같은 코드(session_combat.gd)를 지난다.
##
##   godot --headless --fixed-fps 60 res://tests/smoke/combat_smoke.tscn

const MAIN_SCENE := preload("res://game/main.tscn")
const Settings := preload("res://game/core/settings.gd")
const Options := preload("res://game/core/options.gd")
const Participant := preload("res://game/net/participant.gd")
## 이 검사만 쓰는 설정 파일(내 설정은 그대로다).
const STORE := "user://combat_smoke.cfg"
const RIFLE := 0
const SHOTGUN := 2
const SHOTS := 10
const BOT := 1000
## 상대를 세워 둘 거리(m).
const RANGE := 4.0
## 사람과 산탄이 지나가는 길의 너비 절반(m).
const BODY := 0.6
## 가슴의 높이(눈높이의 몇 배). 봇은 싸우다 앉기도 하므로 쏘는 순간의 눈높이로 겨눈다.
const CHEST := 0.75

var _game: Node
var _player: Node3D
var _tick := 0
var _failures: Array[String] = []
var _impacts := 0
var _first_shot := 0
var _pressed_at := 0
var _hold_enemy := false
## 자동 발사 검사를 시작할 때까지 쏜 탄 수.
var _shots_before := 0
var _enemy_health := 0.0
## 상대에게 걸어 둘 리스폰 보호 시간(초).
var _shield := 0.0


func _ready() -> void:
	Settings.path = STORE
	_game = MAIN_SCENE.instantiate()
	add_child(_game)


func _physics_process(_delta: float) -> void:
	_tick += 1
	if _hold_enemy:
		_place_enemy()
	match _tick:
		5:
			_game.call("_on_start_requested", "bots", {"map": "depot", "mode": "tdm", "bots": 1})
		40:
			_begin()
		60:
			# 판이 시작되며 다시 태어나 시선이 처음으로 돌아가 있다.
			_aim(-0.6)
			Input.action_press("fire")
		200:
			_check_wall_shots()
		210:
			_start_sprint()
		240:
			_pressed_at = _tick
			_first_shot = 0
			Input.action_press("fire")
		270:
			_check_sprint_shot()
		280:
			_player.call("set_primary", SHOTGUN)
			_face_open_space()
			_hold_enemy = true
		340:
			_aim_at_chest()
			Input.action_press("fire")
		342:
			Input.action_release("fire")
		350:
			_check_blast()
			_player.call("set_primary", RIFLE)
			_player.call("set_touch", true)
		600:
			# 상대가 되살아났다. 꺼 둔 채로는 겨누기만 해서 쏘지 않는다.
			_aim_at_chest()
			_shots_before = _shots()
		640:
			_expect(_shots() == _shots_before, "it fired by itself with automatic fire off")
			Options.store("touch_autofire", true)
			_aim_at_chest()
		670:
			_expect(_shots() - _shots_before >= 3,
				"automatic fire shot %d times at a close enemy" % (_shots() - _shots_before))
			_aim(0.9)
			_shots_before = _shots()
		700:
			_expect(_shots() == _shots_before, "automatic fire went on into the sky")
			_player.call("set_touch", false)
		960:
			# 자동 발사에 쓰러진 상대가 다시 태어날 때까지 기다렸다.
			_shield = 1.0
			_place_enemy()
			_enemy_health = float(_game.call("peers")[BOT].player.health)
			_aim_at_chest()
			Input.action_press("fire")
		980:
			Input.action_release("fire")
			_check_blocked()
			_finish()


func _begin() -> void:
	_player = _game.call("local_player")
	_player.set("require_mouse_capture", false)
	(_game.get("_clock") as Object).call("start", 600.0, 0.0)
	_player.call("set_primary", RIFLE)
	var weapon: Node = _player.get("weapon")
	weapon.connect("impact", _on_impact)
	weapon.connect("fired", _on_fired)


func _shots() -> int:
	return int(_player.get("weapon").get("shots_fired"))


## 위아래로 pitch(라디안)를 겨눈다.
func _aim(pitch: float) -> void:
	_player.call("add_view_rotation", 0.0, pitch - float(_player.get("view_pitch")))


func _aim_at_chest() -> void:
	var enemy: Node3D = _game.call("peers")[BOT].player
	var eye: Vector3 = _player.call("eye_position")
	var enemy_eye: Vector3 = enemy.call("eye_position")
	var chest := lerpf(enemy.global_position.y, enemy_eye.y, CHEST)
	_aim(atan2(chest - eye.y, RANGE))


## 방금 리스폰한 적에 쏘면 피 대신 막혔다는 표시가 뜨고 체력은 그대로다.
func _check_blocked() -> void:
	var enemy: Node3D = _game.call("peers")[BOT].player
	var marker: RefCounted = _player.get("hud").get("crosshair").get("_marker")
	_expect(_shots() > _shots_before, "no shot was fired at the fresh spawn")
	_expect(bool(marker.get("blocked")) and bool(marker.call("showing")),
		"shots into a fresh spawn show no blocked marker")
	_expect(float(enemy.get("health")) >= _enemy_health, "a fresh spawn was hurt")


func _on_impact(_point: Vector3, _normal: Vector3) -> void:
	_impacts += 1


func _on_fired(_kick: Vector2) -> void:
	if _first_shot == 0:
		_first_shot = _tick
	if not _hold_enemy and int(_player.get("weapon").get("shots_fired")) >= SHOTS:
		Input.action_release("fire")


func _check_wall_shots() -> void:
	var shots := int(_player.get("weapon").get("shots_fired"))
	_expect(shots == SHOTS, "fired %d shots, wanted %d" % [shots, SHOTS])
	_expect(_impacts == shots, "%d shots at the ground left %d impacts" % [shots, _impacts])


func _start_sprint() -> void:
	_aim(0.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")


func _check_sprint_shot() -> void:
	Input.action_release("fire")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var wanted := float(_player.get("weapon").get("data").get("sprint_out")) * 60.0
	var waited := float(_first_shot - _pressed_at)
	_expect(_first_shot > 0 and absf(waited - wanted) <= 3.0,
		"out of a sprint the first shot took %.0f ticks, wanted %.0f" % [waited, wanted])


## 상대를 세울 자리가 벽에 가리지 않게 가장 트인 쪽을 본다. 한 줄로만 재면 벽 모서리를 스치는 쪽을
## 트였다고 보아 산탄의 절반이 벽에 박힌다. 몸의 너비와 가슴 높이까지 잰다.
func _face_open_space() -> void:
	_aim(0.0)
	var widest := 0.0
	var best := 0.0
	for step in 16:
		var yaw := TAU * step / 16.0
		var toward := Vector3.FORWARD.rotated(Vector3.UP, yaw)
		var aside := toward.cross(Vector3.UP)
		var eye: Vector3 = _player.call("eye_position")
		var room := 60.0
		for offset: Vector3 in [Vector3.ZERO, aside * BODY, -aside * BODY, Vector3.DOWN * BODY]:
			var wall: Dictionary = _player.get("weapon").call("world_ray", eye + offset, toward, 1)
			if not wall.is_empty():
				room = minf(room, (eye + offset).distance_to(wall["position"]))
		if room > widest:
			widest = room
			best = yaw
	_player.rotation.y = best


## 상대를 코앞에 세워 두고 가만히 있게 한다.
func _place_enemy() -> void:
	var peers: Dictionary[int, Participant] = _game.call("peers")
	if not peers.has(BOT) or _player == null:
		return
	peers[BOT].protected = _shield
	# 상대가 쏘는 총에 내가 먼저 쓰러지지 않게 한다. 봇이 한 발에 쓰러뜨리는 총도 들므로 체력으로는 모자란다.
	for id: int in peers:
		if peers[id].player == _player:
			peers[id].protected = 1.0
	var enemy: Node3D = peers[BOT].player
	if bool(enemy.get("alive")):
		enemy.global_position = _player.global_position - _player.global_basis.z * RANGE
		enemy.set("velocity", Vector3.ZERO)


func _check_blast() -> void:
	var peers: Dictionary[int, Participant] = _game.call("peers")
	var enemy: Node = peers[BOT].player
	_expect(not enemy.get("alive"), "a point-blank blast left %.0f health" % enemy.get("health"))
	var landed := int(_game.get("stats").get("server_hits", 0))
	_expect(landed >= 5, "only %d pellets landed at %.0f m" % [landed, RANGE])
	var body: Node = peers[BOT].avatar
	_expect(str(body.get("_animation").get("current_animation")).begins_with("fall_"),
		"the enemy did not play a fall")


func _finish() -> void:
	for failure in _failures:
		printerr("COMBAT SMOKE FAIL ", failure)
	Settings.path = Settings.PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STORE))
	print("combat smoke: %d failures" % _failures.size())
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append("tick %d: %s" % [_tick, message])
