extends SceneTree
## 게임이 실제로 내는 소리를 상황마다 녹음한다. 듣는 사람은 원점에 서서 -Z를 본다.
##
##   godot --headless --script res://tools/audio/capture.gd -- <저장할 폴더> [fight]
##   python3 tools/audio/check_levels.py --captures <저장할 폴더>
##
## 데스크톱의 넘침 막기(Master의 리미터)는 끄고 잰다. 웹에는 그것이 없으므로 파일과 표의
## 크기만으로 넘치지 않아야 한다. 싸움은 변형과 겹치는 때가 매번 달라 여러 번 녹음한다(fight를 주면
## 그것만 한다).

const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const Ambience := preload("res://game/audio/ambience.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const UiSound := preload("res://game/audio/ui_sound.gd")
## 뒤의 VOICED번은 아나운서가 말하는 동안이다(말하는 동안은 게임 소리가 줄어 더 조용하다).
const FIGHTS := 8
const VOICED := 2
const EAR := Vector3(0.0, 1.6, 0.0)

var _capture: AudioEffectCapture
var _folder := ""
var _scene: Node3D
var _avatar: Node3D
var _player: Node
var _guns := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_folder = args[0] if not args.is_empty() else "user://capture"
	DirAccess.make_dir_recursive_absolute(_folder)
	Mixer.force = true
	Mixer.apply()
	AudioServer.set_bus_effect_enabled(0, 0, false)
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 9.0
	AudioServer.add_bus_effect(0, _capture)
	_build()
	await _wait(0.5)
	if args.size() < 2:
		await _own_guns()
		await _other_guns()
		await _bodies()
		await _world()
		await _interface()
		await _beds()
	for index in FIGHTS:
		await _fight("fight_%d" % (index + 1), index >= FIGHTS - VOICED)
	print("captured into %s at %d Hz" % [_folder, int(AudioServer.get_mix_rate())])
	quit()


func _build() -> void:
	_scene = Node3D.new()
	root.add_child(_scene)
	current_scene = _scene
	var camera := Camera3D.new()
	camera.position = EAR
	_scene.add_child(camera)
	camera.make_current()
	for file in DirAccess.get_files_at("res://game/weapons/data"):
		if file.ends_with(".tres"):
			var data := load("res://game/weapons/data/" + file) as Resource
			if data.get("shot_sound") != null:
				_guns[WorldSound.Table.shot_set(data)] = data
	# 이 무기가 아직 없어도 소리 묶음은 잰다.
	for row: Array in [["lmg", 0.1], ["dmr", 0.24]]:
		if not _guns.has(row[0]):
			var stand_in: Resource = (_guns["rifle"] as Resource).duplicate()
			stand_in.set("shot_sound", load(WorldSound.Table.shot_path(row[0], 0)))
			stand_in.set("fire_interval", row[1])
			_guns[row[0]] = stand_in
	var body := Node3D.new()
	_scene.add_child(body)
	_player = load("res://game/player/player_audio.gd").new()
	body.add_child(_player)
	_avatar = load("res://game/player/remote_avatar.gd").new()
	_scene.add_child(_avatar)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## action을 하고 seconds 동안 나온 소리를 name.f32(스테레오 32비트 실수)로 남긴다.
func _grab(name: String, action: Callable, seconds := 0.9) -> void:
	await _wait(0.4)
	_capture.clear_buffer()
	action.call()
	await _wait(seconds)
	var frames := _capture.get_buffer(_capture.get_frames_available())
	var file := FileAccess.open(_folder.path_join(name + ".f32"), FileAccess.WRITE)
	file.store_buffer(frames.to_byte_array())


## wait초 뒤부터 gap초마다 count번 되풀이한다(연사).
func _repeat(count: int, gap: float, action: Callable, wait := 0.0) -> void:
	if wait > 0.0:
		await _wait(wait)
	for index in count:
		action.call()
		await _wait(gap)


func _own_guns() -> void:
	for gun: String in _guns:
		var data: Resource = _guns[gun]
		_player.set_weapon(data)
		await _grab("own_" + gun, func() -> void: _player.shot(data), 1.2)
		var gap := float(data.get("fire_interval"))
		if gap <= 0.11:
			await _grab("own_auto_" + gun,
				func() -> void: _repeat(15, gap, func() -> void: _player.shot(data)), 2.4)
	var quiet: Resource = (_guns["rifle"] as Resource).duplicate()
	quiet.set("suppressed", true)
	_player.set_weapon(quiet)
	await _grab("own_quiet", func() -> void: _player.shot(quiet))
	_player.set_weapon(_guns["rifle"])


func _other_guns() -> void:
	var chest := Vector3(0.0, 1.3, 0.0)
	for away in [5, 10, 20, 30, 39, 41, 60, 90]:
		# 한 발의 크기는 변형마다 1 dB쯤 흔들린다. 네 발 가운데 큰 것으로 거리를 견준다.
		await _grab("enemy_rifle_%d" % away, func() -> void: _repeat(4, 1.2,
			func() -> void: WorldSound.shot(_scene, "rifle", Vector3(0.0, 0.0, -away) + chest)), 5.0)
	for away in [5, 10, 20]:
		await _grab("enemy_quiet_%d" % away,
			func() -> void: WorldSound.shot(_scene, "quiet", Vector3(0.0, 0.0, -away) + chest))
	for gun: String in ["smg", "lmg", "dmr", "pistol", "shotgun", "sniper"]:
		await _grab("enemy_%s_10" % gun,
			func() -> void: WorldSound.shot(_scene, gun, Vector3(0.0, 0.0, -10.0) + chest), 1.4)
	await _grab("enemy_auto_rifle_10", func() -> void: _repeat(15, 0.085,
		func() -> void: WorldSound.shot(_scene, "rifle", Vector3(0.0, 0.0, -10.0) + chest)), 2.2)
	await _grab("enemy_rifle_right_10",
		func() -> void: WorldSound.shot(_scene, "rifle", Vector3(10.0, 0.0, 0.0) + chest))
	await _grab("enemy_rifle_back_10",
		func() -> void: WorldSound.shot(_scene, "rifle", Vector3(0.0, 0.0, 10.0) + chest))
	var wall := _wall(Vector3(0.0, 2.0, -5.0), Vector3(8.0, 4.0, 0.3))
	await _wait(0.2)
	await _grab("enemy_rifle_wall_10",
		func() -> void: WorldSound.shot(_scene, "rifle", Vector3(0.0, 0.0, -10.0) + chest))
	await _grab("step_wall_10",
		func() -> void: WorldSound.step(_scene, Vector3(0.0, 0.0, -10.0), 0.0), 0.5)
	wall.queue_free()
	await _wait(0.2)


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	var wall := StaticBody3D.new()
	wall.position = at
	wall.add_child(shape)
	_scene.add_child(wall)
	return wall


## 발소리와 몸에서 나는 소리. 발소리는 변형마다 다르므로 여섯 걸음을 한 번에 녹음한다.
func _bodies() -> void:
	for away in [5, 10, 15]:
		await _grab("step_%d" % away, func() -> void: _repeat(6, 0.4,
			func() -> void: WorldSound.step(_scene, Vector3(0.0, 0.0, -away), 0.0)), 2.6)
	await _grab("step_ally_5", func() -> void: _repeat(6, 0.4, func() -> void:
		WorldSound.step(_scene, Vector3(0.0, 0.0, -5.0), WorldSound.Table.ALLY_STEP_DB)), 2.6)
	await _grab("step_walk_5", func() -> void: _repeat(6, 0.4, func() -> void:
		WorldSound.step(_scene, Vector3(0.0, 0.0, -5.0), WorldSound.Table.WALK_STEP_DB)), 2.6)
	await _grab("own_step",
		func() -> void: _repeat(6, 0.4, func() -> void: _player.play("step")), 2.6)
	for row: Array in [["death", 5], ["slide", 5], ["land", 5], ["swing", 3]]:
		await _grab("enemy_%s_%d" % row,
			func() -> void: WorldSound.at(_scene, row[0], Vector3(0.0, 0.5, -row[1])), 1.3)
	_avatar.position = Vector3(0.0, 0.0, -4.0)
	_avatar.set_weapon(0)
	await _grab("enemy_reload_4", func() -> void: _avatar.set_reloading(true))
	_avatar.set_reloading(false)


func _world() -> void:
	for kind: String in WorldSound.Table.IMPACTS:
		await _grab("impact_%s_3" % kind, func() -> void: _hit(kind, 3.0))
	await _grab("impact_10", func() -> void: _hit("concrete", 10.0))
	await _grab("impact_shotgun_3", func() -> void:
		for pellet in 8:
			WorldSound.impact(_scene, Vector3(randf_range(-0.4, 0.4), 1.6, -3.0)))
	for row: Array in [["explosion", 8], ["flashbang", 8], ["airstrike", 20], ["bounce", 5]]:
		await _grab("%s_%d" % row,
			func() -> void: WorldSound.at(_scene, row[0], Vector3(0.0, 0.3, -row[1])), 2.0)
	await _grab("near_miss_1", func() -> void: WorldSound.at(_scene, "near_miss", EAR + Vector3.RIGHT))


func _hit(kind: String, away: float) -> void:
	var row: Array = WorldSound.Table.IMPACTS[kind]
	WorldSound.play(_scene, WorldSound._pick(row[0], row[1]), Vector3(0.0, 1.6, -away),
		WorldSound.Table.IMPACT_RANGE, WorldSound.Table.IMPACT_DB, 1.0, false)


func _interface() -> void:
	for key: String in ["hit", "headshot", "kill", "hurt", "death", "heart", "dry", "equip", "land"]:
		await _grab("player_" + key, func() -> void: _player.play(key), 1.3)
	await _grab("own_reload", func() -> void: _player.reload_started(_guns["rifle"], 2.0), 2.2)
	# 새로 만들면 Mixer.tick()을 둘이 불러, 말하는 동안 줄인 음량이 두 배로 빨리 돌아온다.
	var sounds := root.get_node("UiSound")
	for sound: String in UiSound.SOUNDS:
		await _grab("ui_" + sound, func() -> void: sounds.play(sound), 0.4)
	var voice := Announcer.new()
	_scene.add_child(voice)
	for line: String in ["uav_enemy", "ten_seconds", "zone_all"]:
		await _grab("voice_" + line, func() -> void: voice.announce(line), 2.0)
	await _grab("music_victory", func() -> void: voice.announce("victory"), 6.0)
	var feed: Node = load("res://game/ui/xp_feed.gd").new()
	_scene.add_child(feed)
	await _grab("medal", func() -> void: Mixer.play(feed.get("_medal_sound")), 1.0)
	await _grab("level_up", func() -> void: Mixer.play(feed.get("_level_sound")), 2.2)


func _beds() -> void:
	for bed: String in ["harbor", "refinery", "wind", "yard", "desert"]:
		var node := Node3D.new()
		_scene.add_child(node)
		Ambience.start(node, load("res://game/audio/sfx/ambience_%s.ogg" % bed) as AudioStream)
		await _wait(2.0)
		await _grab("ambience_" + bed, func() -> void: pass, 6.0)
		node.queue_free()


## 가장 시끄러운 순간: 나와 적 둘이 연사하고, 수류탄이 터지고, 산탄이 박히고, 아나운서가 말한다.
func _fight(title: String, voiced: bool) -> void:
	var data: Resource = _guns["rifle"]
	_player.set_weapon(data)
	var voice := Announcer.new()
	_scene.add_child(voice)
	await _grab(title, func() -> void:
		_repeat(30, 0.085, func() -> void: _player.shot(data))
		# 같은 프레임에 시작하면 두 총이 끝까지 한 표본도 어긋나지 않고 겹친다. 실제로는 그렇지 않다.
		_repeat(28, 0.085, func() -> void: WorldSound.shot(_scene, "rifle", Vector3(6.0, 1.3, -8.0)),
			randf_range(0.01, 0.085))
		_repeat(35, 0.065, func() -> void: WorldSound.shot(_scene, "smg", Vector3(-4.0, 1.3, -4.0)),
			randf_range(0.01, 0.065))
		_repeat(12, 0.2, func() -> void: WorldSound.impact(_scene, Vector3(0.5, 1.6, -2.0)))
		if voiced:
			voice.announce("airstrike_enemy")
		await _wait(0.7)
		WorldSound.at(_scene, "explosion", Vector3(2.0, 0.3, -6.0))
		await _wait(0.5)
		WorldSound.at(_scene, "airstrike", Vector3(-3.0, 0.3, -9.0)), 4.0)
