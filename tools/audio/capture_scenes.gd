extends Node
## 소리를 재는 상황들. 듣는 사람은 원점에 서서 -Z를 본다. 녹음하는 쪽(capture.gd는 데스크톱,
## capture_web.gd는 브라우저)이 begin(이름)과 finish(이름)을 넘기면, 상황마다 그 둘을 부르며 진행한다.
## 이름과 기대하는 값은 check_levels.py의 HEARD와 검사들에 있다. 재장전 소리가 나야 할 때처럼 소리만으로는
## 모르는 값은 facts에 담는다.

const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const Table := preload("res://game/audio/sound_table.gd")
const Ambience := preload("res://game/audio/ambience.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const UiSound := preload("res://game/audio/ui_sound.gd")
const Din := preload("res://game/audio/din.gd")
const MedalSound := preload("res://game/audio/medal_sound.gd")
const Armory := preload("res://game/weapons/armory.gd")
const ReloadTrack := preload("res://game/weapons/reload_track.gd")
const WeaponState := preload("res://game/weapons/weapon_state.gd")
## 뒤의 VOICED번은 아나운서가 말하는 동안이다(말하는 동안은 게임 소리가 줄어 더 조용하다).
const FIGHTS := 8
const VOICED := 2
const EAR := Vector3(0.0, 1.6, 0.0)
const CHEST := Vector3(0.0, 1.3, 0.0)
const FAR_SHOOTERS := [
	Vector3(8.0, 1.3, -23.0), Vector3(-14.0, 1.3, -29.0), Vector3(20.0, 1.3, -33.0)]
## 소음기를 다는 총(attachments.gd). 주무기만 단다.
const SUPPRESSED := ["rifle", "smg", "lmg", "dmr", "shotgun", "sniper"]
## 상황 묶음의 이름. run()에 일부만 넘길 수 있다.
const PARTS := ["own_guns", "other_guns", "rear", "rooms", "bodies", "mouths", "reloads", "world",
	"interface", "voices", "duck", "beds", "crowd", "fight", "small", "menu"]


## 내 몸 대신 서 있는 것. player_audio.gd가 보는 값만 있다.
class Body:
	extends Node3D
	var weapon := Gun.new()


class Gun:
	extends RefCounted
	var state := {"ammo": 30}
	var aim_blend := 0.0


var begin: Callable
var finish: Callable
## 지금 녹음에서 몇 초째인지 돌려준다. 바쁜 기계에서는 화면과 소리의 시계가 어긋나므로 녹음의 시계로 적는다.
var clock: Callable
## 소리 엔진이 한 번에 섞는 길이(초). 소리는 이 간격의 처음에서만 시작할 수 있다.
var chunk := 0.0
var facts := {}

var _scene: Node3D
var _body: Body
var _player: Node
var _avatar: Node3D
var _shooters: Array[Node3D] = []
var _guns := {}


func run(parts: Array) -> void:
	_build()
	await _wait(0.5)
	for part: String in PARTS:
		if parts.is_empty() or part in parts:
			await call("_" + part)


func _build() -> void:
	_scene = Node3D.new()
	add_child(_scene)
	var camera := Camera3D.new()
	camera.position = EAR
	_scene.add_child(camera)
	camera.make_current()
	for data: Resource in Armory.WEAPONS:
		if data.get("shot_sound") != null:
			_guns[Table.gun(data)] = data
	_body = Body.new()
	_scene.add_child(_body)
	_player = load("res://game/player/player_audio.gd").new()
	_body.add_child(_player)
	_avatar = load("res://game/player/remote_avatar.gd").new()
	_scene.add_child(_avatar)
	_avatar.position = Vector3(0.0, 0.0, 200.0)
	for index in 4:
		_shooters.append(Node3D.new())
		_scene.add_child(_shooters[index])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## action을 하고 seconds 동안 나온 소리를 name으로 남긴다.
func _grab(title: String, action: Callable, seconds := 0.9) -> void:
	await _wait(0.4)
	begin.call(title)
	action.call()
	await _wait(seconds)
	finish.call(title)


## wait초 뒤부터 gap초마다 count번 되풀이한다(연사). 화면이 느려도 정해진 때에 맞춰 부른다.
func _repeat(count: int, gap: float, action: Callable, wait := 0.0) -> void:
	var start := Time.get_ticks_msec() * 0.001 + wait
	for index in count:
		while Time.get_ticks_msec() * 0.001 < start + gap * index:
			await get_tree().process_frame
		action.call()


func _shoot(gun: String, at: Vector3, who := 0, ally := false) -> void:
	WorldSound.shot(_shooters[who], gun, at, ally)


func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	var box := StaticBody3D.new()
	box.position = at
	box.add_child(shape)
	_scene.add_child(box)
	return box


func _own_guns() -> void:
	for gun: String in _guns:
		var data: Resource = _guns[gun]
		_player.set_weapon(data)
		_body.weapon.state["ammo"] = 30
		await _grab("own_" + gun, func() -> void: _player.shot(data), 1.6)
		var gap := float(data.get("fire_interval"))
		if gap <= 0.11:
			await _grab("own_auto_" + gun,
				func() -> void: _repeat(15, gap, func() -> void: _player.shot(data)), 2.8)
	# 소음기를 달 수 있는 총 여섯.
	for gun: String in SUPPRESSED:
		var quiet: Resource = (_guns[gun] as Resource).duplicate()
		quiet.set("suppressed", true)
		quiet.set("cycle_sound", null)
		_player.set_weapon(quiet)
		await _grab("own_quiet_" + gun, func() -> void: _repeat(3, 1.0,
			func() -> void: _player.shot(quiet)), 3.0)
	_player.set_weapon(_guns["rifle"])
	# 마지막 여섯 발: 다섯 발째부터 쇳소리가 겹쳐 커진다.
	_body.weapon.state["ammo"] = 6
	await _grab("own_last_rounds", func() -> void: _repeat(6, 0.4, func() -> void:
		_body.weapon.state["ammo"] -= 1
		_player.shot(_guns["rifle"])), 2.8)
	_body.weapon.state["ammo"] = 30


func _other_guns() -> void:
	for away in [5, 10, 20, 30, 39, 41, 60, 90]:
		# 한 발의 크기는 변형마다 1 dB쯤 흔들린다. 네 발 가운데 큰 것으로 거리를 견준다.
		await _grab("enemy_rifle_%d" % away, func() -> void: _repeat(4, 1.2,
			func() -> void: _shoot("rifle", Vector3(0.0, 1.3, -away))), 5.0)
	for row: Array in [["rifle", 5], ["rifle", 10], ["rifle", 20], ["smg", 10], ["sniper", 10]]:
		var quiet: Array = Table.QUIET[row[0]]
		await _grab("enemy_quiet_%s_%d" % row, func() -> void: _repeat(3, 1.0, func() -> void:
			WorldSound.shot(_shooters[0], quiet[0], Vector3(0.0, 1.3, -row[1]), false, quiet)), 3.0)
	for gun: String in ["smg", "lmg", "dmr", "pistol", "revolver", "shotgun", "sniper"]:
		for away in [10, 60]:
			await _grab("enemy_%s_%d" % [gun, away],
				func() -> void: _shoot(gun, Vector3(0.0, 1.3, -away)), 1.6)
	await _grab("enemy_auto_rifle_10", func() -> void: _repeat(15, 0.085,
		func() -> void: _shoot("rifle", Vector3(0.0, 1.3, -10.0))), 2.2)
	await _grab("ally_rifle_10", func() -> void: _repeat(4, 1.2,
		func() -> void: _shoot("rifle", Vector3(0.0, 1.3, -10.0), 0, true)), 5.0)
	await _grab("enemy_rifle_right_10", func() -> void: _shoot("rifle", Vector3(10.0, 1.3, 0.0)))
	# 벽이 다 가린 것과, 모서리가 반쯤 가린 것.
	for row: Array in [["wall", 0.0], ["corner", 4.2]]:
		var wall := _box(Vector3(row[1], 2.0, -5.0), Vector3(8.0, 4.0, 0.3))
		await _wait(0.2)
		await _grab("enemy_rifle_%s_10" % row[0], func() -> void: _repeat(4, 1.2,
			func() -> void: _shoot("rifle", Vector3(0.0, 1.3, -10.0))), 5.0)
		if row[0] == "wall":
			await _grab("step_wall_10", _steps.bind(Vector3(0.0, 0.0, -10.0)), 2.6)
		wall.queue_free()
		await _wait(0.2)


## 앞과 뒤. 같은 거리에서 음색이 달라야 한다.
func _rear() -> void:
	for gun: String in ["rifle", "smg", "dmr"]:
		for row: Array in [["front", -10.0], ["back", 10.0]]:
			await _grab("%s_%s_10" % [gun, row[0]], func() -> void: _repeat(4, 1.2,
				func() -> void: _shoot(gun, Vector3(0.0, 1.3, row[1]))), 5.0)
	for row: Array in [["front", -5.0], ["back", 5.0]]:
		await _grab("step_%s_5" % row[0], _steps.bind(Vector3(0.0, 0.0, row[1])), 2.6)


## 바깥과 지붕 아래. 같은 총이 다르게 울려야 한다.
func _rooms() -> void:
	for row: Array in [["outdoor", 0.0], ["indoor", 0.0], ["roofed", -10.0]]:
		var roof: StaticBody3D = null
		if row[0] != "outdoor":
			roof = _box(Vector3(0.0, 4.0, row[1]), Vector3(9.0, 0.3, 9.0))
		await _wait(0.5)
		if row[0] == "roofed":
			await _grab("rifle_roofed_10", func() -> void: _repeat(4, 1.2,
				func() -> void: _shoot("rifle", Vector3(0.0, 1.3, -10.0), 1)), 5.0)
			await _grab("explosion_roofed_8", func() -> void:
				WorldSound.at(_scene, "explosion", Vector3(0.0, 0.3, -8.0)), 2.0)
		else:
			for gun: String in _guns:
				_player.set_weapon(_guns[gun])
				await _grab("%s_%s" % [row[0], gun], func() -> void: _repeat(3, 1.2,
					func() -> void: _player.shot(_guns[gun])), 3.6)
		if roof != null:
			roof.queue_free()
			await _wait(0.4)
	_player.set_weapon(_guns["rifle"])


func _steps(at: Vector3, db := 0.0) -> void:
	_repeat(6, 0.4, func() -> void: WorldSound.step(_scene, at, db))


## 발소리와 몸에서 나는 소리. 발소리는 변형마다 다르므로 여섯 걸음을 한 번에 녹음한다.
func _bodies() -> void:
	for away in [5, 10, 15]:
		await _grab("step_%d" % away, _steps.bind(Vector3(0.0, 0.0, -away)), 2.6)
	await _grab("step_ally_5", _steps.bind(Vector3(0.0, 0.0, -5.0), Table.ALLY_STEP_DB), 2.6)
	await _grab("step_walk_5", _steps.bind(Vector3(0.0, 0.0, -5.0), Table.WALK_STEP_DB), 2.6)
	await _grab("own_step",
		func() -> void: _repeat(6, 0.4, func() -> void: _player.play("step")), 2.6)
	for row: Array in [["death", 5], ["slide", 5], ["land", 5], ["swing", 3]]:
		await _grab("enemy_%s_%d" % row,
			func() -> void: WorldSound.at(_scene, row[0], Vector3(0.0, 0.5, -row[1])), 1.3)
	# 내 발치에 떨어지는 탄피. 바닥마다 다르다.
	for kind: String in Table.CASINGS:
		var file: Array = Table.CASINGS[kind]
		var row: Dictionary = Table.WORLD["casing"]
		await _grab("own_casing_" + kind, func() -> void: _repeat(3, 1.0, func() -> void:
			WorldSound.play(_scene, WorldSound._pick(file[0], file[1]), Vector3(0.7, 0.0, 0.1), row,
				row["db"], 1.0, {"rank": Table.RANK_SMALL, "kind": "casing", "hidden": 0.0})), 3.2)
	# 적이 무엇을 하려는지 알려 주는 소리들: 가까이와, 들려야 하는 끝자락.
	for key: String in ["pin", "throw", "vault", "jump", "flesh"]:
		for away in [5, 12]:
			await _grab("enemy_%s_%d" % [key, away],
				func() -> void: WorldSound.at(_scene, key, Vector3(0.0, 1.3, -away)), 1.3)
	var hands: Node = _avatar.get("_audio")
	_avatar.position = Vector3(0.0, 0.0, -5.0)
	for gun: String in ["shotgun", "sniper"]:
		await _grab("enemy_cycle_%s_5" % gun,
			func() -> void: hands.call("_hands", "cycle", _guns[gun].get("cycle_sound")), 1.3)
	for gun: String in ["rifle", "pistol"]:
		await _grab("enemy_equip_%s_5" % gun, func() -> void: hands.call("_hands", "equip",
			WorldSound.stream(Table.SFX + str(Table.GEAR[gun]["equip"]) + ".ogg")), 1.3)
	_avatar.position = Vector3(0.0, 0.0, 200.0)


## 사람의 목소리: 맞은 적의 신음과 비명, 우리 편이 외치는 말, 내 신음. 세 목소리의 변형을 다 들려준다.
func _mouths() -> void:
	for row: Array in [["cry", "hurt", 5], ["cry", "hurt", 15], ["cry", "death", 5],
			["cry", "death", 15], ["call", "reload", 8], ["call", "reload", 25], ["call", "grenade", 8],
			["call", "down", 8], ["own_cry", "hurt", 0]]:
		var count := Table.VOICES.size() * int(Table.LINES[row[1]])
		var said := [0]
		var gap := 1.8 if row[1] in ["death", "reload"] else 1.0
		await _grab("%s_%s_%d" % row, func() -> void: _repeat(count, gap, func() -> void:
			WorldSound.speak(_scene, [said[0] % Table.VOICES.size(), 1.0], row[1], row[0],
				Vector3(0.0, 1.55, -row[2]))
			said[0] += 1), count * gap)


## 모든 총의 재장전을 처음부터 끝까지: 탄이 남았을 때와 다 비웠을 때, 그리고 4 m 앞의 적이 할 때.
## 손이 움직이는 때는 동작(reload_track.gd)에서 바로 재어 facts에 남긴다.
func _reloads() -> void:
	for gun: String in _guns:
		var data: Resource = _guns[gun]
		_player.set_weapon(data)
		for empty in [false, true]:
			var title := "reload_%s_%s" % [gun, "empty" if empty else "partial"]
			var state := WeaponState.new(data)
			state.ammo = 0 if empty else int(data.get("magazine_size")) - 3
			state.start_reload()
			facts[title] = {}
			await _grab(title, _reload.bind(state, _moments(data, state.reload_total, empty), facts[title]),
				state.reload_total + 0.6)
	_avatar.position = Vector3(0.0, 0.0, -4.0)
	for gun: String in _guns:
		_avatar.set_weapon(Armory.WEAPONS.find(_guns[gun]))
		# 세 발 쏜 뒤에 장전한다(산탄총은 넣을 것이 세 발이다).
		_avatar.get("_audio").set("_fired", {gun: 3})
		await _grab("enemy_reload_%s_4" % gun, func() -> void: _avatar.set_reloading(true), 3.4)
		_avatar.set_reloading(false)
	_avatar.position = Vector3(0.0, 0.0, 200.0)


## player.gd가 하는 대로 소리를 부르며 재장전을 끝까지 진행한다. 화면이 moments의 순간을 지날 때마다 녹음의
## 몇 초째인지 seen에 적는다. frame은 가장 오래 걸린 프레임(초)이다. 소리는 프레임 단위로만 틀 수 있다.
func _reload(state: WeaponState, moments: Dictionary, seen: Dictionary) -> void:
	_player.reload_started(state.data, state.reload_total, state.reload_empty)
	var done := false
	seen["chunk"] = chunk
	while not done:
		await get_tree().process_frame
		seen["frame"] = maxf(seen.get("frame", 0.0), get_process_delta_time())
		var before := state.ammo
		done = state.update(get_process_delta_time())
		if state.data.loads_shells() and state.ammo > before:
			_player.play("shell")
		var at := state.reload_total if done else state.reload_total - state.reload_left
		for key: String in moments:
			if at >= float(moments[key]) and not seen.has(key):
				seen[key] = float(clock.call()) - (at - float(moments[key]))
	_player.reload_finished(state.data)


## 동작에서 큰 소리가 나야 할 때(초): 탄창이 꽂히거나 덮개가 닫혀 총이 울리는 때, 노리쇠가 닫히는 때,
## 산탄이 들어가는 때.
static func _moments(data: Resource, total: float, empty: bool) -> Dictionary:
	if data.call("loads_shells"):
		var shells := {}
		var at := float(data.get("reload_time")) * 0.5 + float(data.get("shell_time"))
		while at < total - float(data.get("reload_time")) * 0.5 + 0.01:
			shells["shell %d" % (shells.size() + 1)] = at
			at += float(data.get("shell_time"))
		return shells
	var track := ReloadTrack.new()
	var found := {}
	var strongest := 0.0
	var gone := false
	var pulled := false
	for step in int(total * 500.0):
		track.sample(data.get("reload_style"), step * 0.002, data.get("reload_time"), total, empty)
		gone = gone or track.drop > 0.99
		pulled = pulled or track.pull > 0.95
		if gone and track.drop < 0.01 and not found.has("slam") and track.bump > strongest:
			strongest = track.bump
			found["bump"] = step * 0.002
		if gone and pulled and track.pull < 0.05 and not found.has("slam"):
			found["slam"] = step * 0.002
	return found


func _world() -> void:
	for kind: String in Table.IMPACTS:
		await _grab("impact_%s_3" % kind, func() -> void: _hit(kind, 3.0))
	await _grab("impact_10", func() -> void: _hit("concrete", 10.0))
	await _grab("impact_shotgun_3", func() -> void:
		for pellet in 8:
			WorldSound.impact(_scene, Vector3(randf_range(-0.4, 0.4), 1.6, -3.0)))
	for row: Array in [["explosion", 8], ["flashbang", 8], ["airstrike", 20], ["bounce", 5],
			["explosion", 40], ["explosion", 60], ["smoke_pop", 10], ["plant_beep", 5], ["bomb_beep", 10],
			["sticky", 5]]:
		await _grab("%s_%d" % row,
			func() -> void: WorldSound.at(_scene, row[0], Vector3(0.0, 0.3, -row[1])), 2.6)
	var wall := _box(Vector3(0.0, 2.0, -5.0), Vector3(8.0, 4.0, 0.3))
	await _wait(0.2)
	await _grab("explosion_wall_12",
		func() -> void: WorldSound.at(_scene, "explosion", Vector3(0.0, 0.3, -12.0)), 2.6)
	wall.queue_free()
	await _grab("near_miss_1", func() -> void: WorldSound.at(_scene, "near_miss", EAR + Vector3.RIGHT))


func _hit(kind: String, away: float) -> void:
	var row: Array = Table.IMPACTS[kind]
	WorldSound.play(_scene, WorldSound._pick(row[0], row[1]), Vector3(0.0, 1.6, -away),
		Table.IMPACT_RANGE, Table.IMPACT_DB, 1.0, {"rank": Table.RANK_SMALL, "hidden": 0.0})


func _interface() -> void:
	for key: String in ["hit", "headshot", "kill", "hurt", "death", "heart", "dry", "land", "aim_in",
			"low_ammo"]:
		await _grab("player_" + key, func() -> void: _player.play(key), 1.3)
	for data: Resource in Armory.WEAPONS:
		_player.set_weapon(data)
		await _grab("equip_" + Table.gun(data), func() -> void: _player.play("equip"), 0.8)
	_player.set_weapon(_guns["rifle"])
	# 새로 만들면 Mixer.tick()을 둘이 불러, 말하는 동안 줄인 음량이 두 배로 빨리 돌아온다.
	var sounds := get_tree().root.get_node("UiSound")
	for sound: String in UiSound.SOUNDS:
		await _grab("ui_" + sound, func() -> void: sounds.play(sound), 0.4)
	var feed: Node = load("res://game/ui/xp_feed.gd").new()
	_scene.add_child(feed)
	await _grab("medal", func() -> void: Mixer.play(feed.get("_medal_sound")), 1.0)
	await _grab("medal_super", func() -> void:
		MedalSound.play(feed.get("_medal_sound"), "SUPER KILL"), 1.0)
	await _grab("level_up", func() -> void: Mixer.play(feed.get("_level_sound")), 2.2)
	feed.queue_free()


## 아나운서와 결과 음악. 말소리가 싸움 소리보다 얼마나 큰지는, 같은 말을 조용할 때 한 번 녹음하고
## (voice_airstrike_enemy), 말하는 동안 줄어든 싸움만 한 번 녹음해(under_voice) 견준다.
func _voices() -> void:
	var voice := Announcer.new()
	_scene.add_child(voice)
	for line: String in ["airstrike_enemy", "uav_enemy", "ten_seconds", "zone_all", "grenade"]:
		await _grab("voice_" + line, func() -> void: voice.announce(line), 2.4)
	for event: String in ["round_won", "round_lost", "round_draw", "victory"]:
		await _grab("music_" + event, func() -> void: voice.announce(event), 3.0)
		await _wait(3.4 if event == "victory" else 0.2)
	voice.queue_free()
	# under_voice는 셋이 쏘고 폭발까지 겹친 싸움, under_own은 나 혼자 쏘는 연사. over_*는 같은 때의 말소리만이다
	# (싸움이 크면 목소리도 커진다).
	for title: String in ["under_voice_1", "over_voice_1", "under_voice_2", "under_own", "over_own"]:
		var speaker := Announcer.new()
		_scene.add_child(speaker)
		var muted := AudioServer.get_bus_index("Voice" if title.begins_with("under") else "Effects")
		AudioServer.set_bus_mute(muted, true)
		if title.ends_with("own"):
			_player.set_weapon(_guns["rifle"])
			_repeat(30, 0.085, func() -> void: _player.shot(_guns["rifle"]))
		else:
			_loud_part()
		await _wait(0.3)
		speaker.announce("airstrike_enemy")
		# 음량이 다 줄어든 뒤부터 말이 끝날 때까지.
		await _wait(0.15)
		begin.call(title)
		await _wait(1.0)
		finish.call(title)
		await _wait(2.0)
		AudioServer.set_bus_mute(muted, false)
		speaker.queue_free()


func _beds() -> void:
	for bed: String in ["harbor", "refinery", "wind", "yard", "desert"]:
		var node := Node3D.new()
		_scene.add_child(node)
		Ambience.start(node, load("res://game/audio/sfx/ambience_%s.ogg" % bed) as AudioStream)
		await _wait(2.0)
		await _grab("ambience_" + bed, func() -> void: pass, 6.0)
		node.queue_free()


## 셋이 24~40 m에서 연사하는 가운데 폭발이 난다. 폭발이 끝까지 들리는지, 자리 수가 다른 데스크톱(32)과
## 웹(20)에서 잰다. 총소리가 그친 뒤의 울림을 폭발만 있을 때(crowd_blast)와 견준다.
func _crowd() -> void:
	var blast := Vector3(-3.0, 0.3, -14.0)
	await _grab("crowd_blast", func() -> void:
		await _wait(1.0)
		WorldSound.at(_scene, "explosion", blast), 4.0)
	var usual := WorldSound.pool.limit
	for limit in [32, 20]:
		var title := "crowd_%d" % limit
		WorldSound.pool.limit = limit
		WorldSound.pool.stolen.clear()
		await _grab(title, func() -> void:
			for index in 3:
				_repeat(18, 0.085, func() -> void:
					_shoot("rifle", FAR_SHOOTERS[index], index)
					WorldSound.impact(_scene, Vector3(randf_range(-3.0, 3.0), 1.0, -5.0)),
					0.01 + 0.03 * index)
			_repeat(8, 0.35, func() -> void: WorldSound.step(_scene, Vector3(4.0, 0.0, -6.0), 0.0))
			await _wait(1.0)
			var voice := WorldSound.at(_scene, "explosion", blast)
			var sound := voice.stream
			var start := Time.get_ticks_msec()
			while voice.playing and voice.stream == sound:
				await get_tree().process_frame
			facts[title] = {"blast": (Time.get_ticks_msec() - start) * 0.001,
				"length": sound.get_length() / voice.pitch_scale,
				"stolen": WorldSound.pool.stolen.duplicate()}, 4.4)
	WorldSound.pool.limit = usual


## 가장 시끄러운 순간: 나와 적 둘이 연사하고, 수류탄이 터지고, 산탄이 박히고, 아나운서가 말한다.
func _fight() -> void:
	for index in FIGHTS:
		var voice := Announcer.new()
		_scene.add_child(voice)
		await _grab("fight_%d" % (index + 1), func() -> void:
			if index >= FIGHTS - VOICED:
				voice.announce("airstrike_enemy")
			_loud_part(), 4.0)
		voice.queue_free()


## 아나운서가 말하는 동안 내 총의 버스가 얼마나 줄어드는지. 고르게 나는 소리로 재므로, 연사의 박자가 밀리는
## 바쁜 기계의 브라우저에서도 믿을 수 있다. duck_own은 혼자 쏠 때, duck_fight는 여럿이 싸울 때의 크기다.
## 끝에 voice가 붙은 것은 그때의 말소리다(싸움이 크면 목소리도 커진다).
func _duck() -> void:
	var steady := AudioStreamPlayer.new()
	steady.stream = _tone()
	steady.volume_db = -12.0
	steady.bus = &"Own"
	_scene.add_child(steady)
	Mixer.play(steady)
	for row: Array in [["own", Din.BURST], ["fight", Din.BURST + 12.0]]:
		var speaker := Announcer.new()
		_scene.add_child(speaker)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Voice"), true)
		await _wait(1.0)
		await _grab("duck_%s_before" % row[0], func() -> void: pass, 1.0)
		WorldSound.din.hear(row[1], Time.get_ticks_msec() * 0.001, 6.0)
		speaker.announce("airstrike_enemy")
		await _wait(0.3)
		await _grab("duck_%s_during" % row[0], func() -> void: pass, 0.5)
		await _wait(2.0)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Voice"), false)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Own"), true)
		WorldSound.din = Din.new()
		WorldSound.din.hear(row[1], Time.get_ticks_msec() * 0.001, 6.0)
		await _grab("duck_%s_voice" % row[0], func() -> void: speaker.announce("wave_final"), 1.8)
		await _wait(1.0)
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Own"), false)
		speaker.queue_free()
		WorldSound.din = Din.new()
	steady.queue_free()


## 끝없이 이어지는 1 kHz 소리.
func _tone() -> AudioStreamWAV:
	var count := 4410
	var data := PackedByteArray()
	data.resize(count * 2)
	for index in count:
		data.encode_s16(index * 2, int(12000.0 * sin(TAU * 1000.0 * index / 44100.0)))
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = 44100
	tone.data = data
	tone.loop_mode = AudioStreamWAV.LOOP_FORWARD
	tone.loop_end = count
	return tone


## 작은 스피커·밤 모드: 발소리는 크고, 총과 폭발은 작다. 가장 시끄러운 순간에도 넘치지 않아야 한다.
func _small() -> void:
	Mixer.set_small_speakers(true)
	_player.set_weapon(_guns["rifle"])
	await _grab("small_step_10", _steps.bind(Vector3(0.0, 0.0, -10.0)), 2.6)
	await _grab("small_own_auto_rifle",
		func() -> void: _repeat(15, 0.085, func() -> void: _player.shot(_guns["rifle"])), 2.8)
	await _grab("small_explosion_8",
		func() -> void: WorldSound.at(_scene, "explosion", Vector3(0.0, 0.3, -8.0)), 2.6)
	await _grab("small_heart", func() -> void: _player.play("heart"), 1.3)
	for index in 2:
		await _grab("small_fight_%d" % (index + 1), _loud_part, 4.0)
	Mixer.set_small_speakers(false)


## 시작 화면 음악. 다 커진 뒤부터 잰다. 경기보다 작으면 게임이 고장 난 것처럼 들린다.
func _menu() -> void:
	var music: Node = load("res://game/audio/menu_music.gd").new()
	_scene.add_child(music)
	await _wait(3.0)
	await _grab("menu_music", func() -> void: pass, 24.0)
	music.queue_free()


func _loud_part() -> void:
	var data: Resource = _guns["rifle"]
	_player.set_weapon(data)
	_repeat(30, 0.085, func() -> void: _player.shot(data))
	# 같은 프레임에 시작하면 두 총이 끝까지 한 표본도 어긋나지 않고 겹친다. 실제로는 그렇지 않다.
	_repeat(28, 0.085, _shoot.bind("rifle", Vector3(6.0, 1.3, -8.0), 1), randf_range(0.01, 0.085))
	_repeat(35, 0.065, _shoot.bind("smg", Vector3(-4.0, 1.3, -4.0), 2), randf_range(0.01, 0.065))
	_repeat(12, 0.2, func() -> void: WorldSound.impact(_scene, Vector3(0.5, 1.6, -2.0)))
	_repeat(6, 0.4, func() -> void: _player.play("hit"))
	await _wait(0.7)
	WorldSound.at(_scene, "explosion", Vector3(2.0, 0.3, -6.0))
	await _wait(0.5)
	WorldSound.at(_scene, "airstrike", Vector3(-3.0, 0.3, -9.0))
