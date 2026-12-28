extends RefCounted
## 맵의 한 자리에서 나는 소리를 튼다: 거리, 방향, 벽에 가림, 총소리의 가까운 것과 먼 것.
## 일이 생긴 쪽은 at()이나 shot()만 부르면 된다. 플레이어(AudioStreamPlayer3D)는 여기서
## 정해진 수만큼 만들어 돌려 쓴다. 아무도 듣지 않으면(headless) 아무것도 만들지 않는다.
##
## 웹은 거리에 따른 저역 통과가 듣지 않으므로, 벽 뒤의 소리는 무딘 파일로 바꿔서 낸다.

const Mixer := preload("res://game/audio/mixer.gd")
const Table := preload("res://game/audio/sound_table.gd")
const SurfaceSound := preload("res://game/audio/surface_sound.gd")
const WORLD_MASK := 1
## 동시에 낼 수 있는 소리 수. 웹은 소리 하나마다 드는 값이 커서 적게 둔다.
const VOICES := 32
const WEB_VOICES := 20
## 좌우를 이보다 세게 벌린다(1이면 오른쪽 끝의 소리도 왼쪽 귀에 6 dB 작게만 들린다).
const PANNING := 1.5
## 벽 뒤에서 나는 소리가 줄어드는 양과, 총소리를 더 먼 곳의 것처럼 들리게 할 거리(m).
const BEHIND_WALL_DB := -6.0
const WALL_DISTANCE := 20.0
const OPEN_HZ := 20500.0
const WALL_HZ := 1500.0
## 등 뒤의 소리는 이만큼 작다. 스테레오에서는 앞뒤가 똑같이 들리기 때문이다.
const REAR_DB := -2.5
## 이보다 가까우면(m) 가렸는지 보지 않는다.
const CLOSE := 1.5
## 한 발(산탄 포함)이 내는 탄착음은 이 시간(초) 안에 이만큼만.
const IMPACT_GAP := 0.05
const IMPACT_LIMIT := 2

## 가까운 폭발은 잠깐 총소리를 누른다. 폭발이 크게 들리고, 겹쳐서 넘치지도 않는다.
const BLASTS := ["explosion", "airstrike", "flashbang"]
const BLAST_REACH := 25.0
const BLAST_DUCK := 5.0
const BLAST_TIME := 0.35

static var _voices: Array[AudioStreamPlayer3D] = []
static var _last := {}
static var _bank := {}
static var _warmed := false
static var _impact_time := -1.0
static var _impact_count := 0


## key(Table.WORLD)의 소리를 point에서 낸다. extra_db는 그때그때의 세기.
static func at(from: Node, key: String, point: Vector3, extra_db := 0.0) -> AudioStreamPlayer3D:
	if not Mixer.audible() or not from.is_inside_tree():
		return null
	var row: Dictionary = Table.WORLD[key]
	if key in BLASTS and distance(from, point) < BLAST_REACH:
		Mixer.duck("Weapons", BLAST_DUCK, BLAST_TIME)
	return play(from, _pick(row["file"], row["count"]), point, row, row["db"] + extra_db,
		float(row.get("pitch", 1.0)) * wobble(row["wobble"]))


## 다른 사람의 총소리. 가까우면 날카로운 소리, 멀면 울리는 소리, 그 사이는 섞는다.
static func shot(from: Node, name: String, point: Vector3) -> void:
	if not Mixer.audible() or not from.is_inside_tree() or not Table.SHOTS.has(name):
		return
	var row: Dictionary = Table.SHOTS[name]
	if str(row["far"]).is_empty():
		play(from, _pick_shot(name, row["near"]), point, Table.QUIET_RANGE, row["db"], wobble(0.03))
		return
	var hidden := is_hidden(from, point)
	var away := distance(from, point) + (WALL_DISTANCE if hidden else 0.0)
	var mix := clampf(inverse_lerp(Table.CROSSFADE.x, Table.CROSSFADE.y, away), 0.0, 1.0)
	var pitch := wobble(0.03)
	if mix < 0.98:
		play(from, _pick_shot(name, row["near"]), point, Table.SHOT_RANGE,
			row["db"] + linear_to_db(cos(mix * PI * 0.5)) + randf_range(-1.0, 1.0), pitch, hidden)
	if mix > 0.02:
		play(from, _pick(row["far"], Table.FAR[row["far"]]), point, Table.FAR_RANGE,
			row["far_db"] + linear_to_db(sin(mix * PI * 0.5)), pitch, hidden)


## 발소리. db는 달리기, 걷기, 아군에 따라 부르는 쪽이 정한다.
static func step(from: Node, point: Vector3, db: float) -> void:
	if not Mixer.audible() or not from.is_inside_tree():
		return
	var kind := surface(from, point, true)
	if is_hidden(from, point + Vector3.UP * 0.5):
		kind = "dull"
	play(from, step_stream(kind), point, Table.STEP_RANGE, Table.STEP_DB + db, wobble(0.04), false)


## 탄착음. 산탄처럼 한꺼번에 여러 발이 박혀도 IMPACT_LIMIT개만 낸다.
static func impact(from: Node, point: Vector3) -> void:
	if not Mixer.audible() or not from.is_inside_tree():
		return
	if distance(from, point) > float(Table.IMPACT_RANGE["max"]):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _impact_time > IMPACT_GAP:
		_impact_time = now
		_impact_count = 0
	_impact_count += 1
	if _impact_count > IMPACT_LIMIT:
		return
	var kind := surface(from, point)
	var row: Array = Table.IMPACTS[kind]
	play(from, _pick(row[0], row[1]), point, Table.IMPACT_RANGE, Table.IMPACT_DB, wobble(0.06), false)


static func surface(from: Node, point: Vector3, floor_only := false) -> String:
	return SurfaceSound.at(from.get_tree().get_first_node_in_group("arena"), point, floor_only)


## stream을 point에서 튼다. shape는 unit, max, cap이 있는 표의 줄. hidden을 넘기면 다시 재지 않는다.
static func play(
	from: Node, stream: AudioStream, point: Vector3, shape: Dictionary, db: float, pitch := 1.0,
	hidden: Variant = null
) -> AudioStreamPlayer3D:
	if stream == null or not Mixer.audible() or not from.is_inside_tree():
		return null
	var away := distance(from, point)
	if away > float(shape["max"]):
		return null
	var blocked: bool = is_hidden(from, point) if hidden == null else hidden
	var voice := _voice(from.get_tree())
	voice.stream = stream
	voice.unit_size = shape["unit"]
	voice.max_distance = shape["max"]
	var change := (BEHIND_WALL_DB if blocked else 0.0) + rear_db(from, point)
	if shape.has("ease"):
		change += float(shape["ease"]) * maxf(log(away / float(shape["unit"])) / log(2.0), 0.0)
	voice.max_db = float(shape["cap"]) + change
	voice.volume_db = db + change
	voice.pitch_scale = pitch
	voice.attenuation_filter_cutoff_hz = WALL_HZ if blocked else OPEN_HZ
	voice.bus = StringName(str(shape.get("bus", "World")))
	voice.global_position = point
	Mixer.play(voice)
	return voice


## 듣는 자리(카메라)에서 point까지의 거리.
static func distance(from: Node, point: Vector3) -> float:
	var camera := from.get_viewport().get_camera_3d()
	return 0.0 if camera == null else camera.global_position.distance_to(point)


## 듣는 자리와 point 사이를 맵이 가로막는지. 벽에 붙은 자리도 재도록 조금 당겨서 잰다.
static func is_hidden(from: Node, point: Vector3) -> bool:
	var camera := from.get_viewport().get_camera_3d()
	if camera == null or camera.get_world_3d() == null:
		return false
	var ear := camera.global_position
	var reach := ear.distance_to(point)
	if reach < CLOSE:
		return false
	var target := ear.lerp(point, (reach - 0.3) / reach)
	var query := PhysicsRayQueryParameters3D.create(ear, target, WORLD_MASK)
	return not camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## 등 뒤로 갈수록 조금 작게. 옆까지는 그대로다.
static func rear_db(from: Node, point: Vector3) -> float:
	var camera := from.get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var toward := camera.global_position.direction_to(point)
	return REAR_DB * maxf(0.0, toward.dot(camera.global_basis.z))


## 높낮이를 조금 흔든다. 같은 소리가 되풀이되는 느낌을 줄인다.
static func wobble(amount: float) -> float:
	return 1.0 + randf_range(-amount, amount)


## 바로 앞에 낸 변형은 피해서 고른다.
static func next_variant(name: String, count: int) -> int:
	var index := randi() % maxi(count, 1)
	if count > 1 and index == int(_last.get(name, -1)):
		index = (index + 1) % count
	_last[name] = index
	return index


## 경기에서 쓰는 파일을 미리 읽어 둔다. 웹은 처음 틀 때 OGG를 풀어 화면이 멈칫하므로, 파일마다
## 한 프레임씩 나눠 브라우저에 넘긴다.
static func warm(tree: SceneTree) -> void:
	if _warmed or not Mixer.audible():
		return
	_warmed = true
	for path: String in Table.files():
		var sound := stream(path)
		if sound != null and OS.has_feature("web"):
			AudioServer.register_stream_as_sample(sound)
		await tree.process_frame


## 한 번 읽은 파일을 쥐고 있는다(놓으면 틀 때마다 다시 읽는다).
static func stream(path: String) -> AudioStream:
	if not _bank.has(path):
		# 웹에서 아직 받지 못한 음성과 음악(game/core/asset_pack.gd)은 이번만 조용히 넘어간다.
		if not ResourceLoader.exists(path):
			return null
		_bank[path] = load(path) as AudioStream
	return _bank[path]


static func step_stream(kind: String) -> AudioStream:
	var row: Array = Table.STEPS[kind]
	return _pick(row[0], row[1])


static func _pick(file: String, count: int) -> AudioStream:
	return stream(Table.path(file, count, next_variant(file, count)))


static func _pick_shot(name: String, count: int) -> AudioStream:
	return stream(Table.shot_path(name, next_variant("shot_" + name, count)))


## 쉬고 있는 플레이어. 모두 쓰고 있으면 가장 먼저 시작한 것을 멈추고 쓴다.
static func _voice(tree: SceneTree) -> AudioStreamPlayer3D:
	for index in range(_voices.size() - 1, -1, -1):
		if not is_instance_valid(_voices[index]):
			_voices.remove_at(index)
	var free := 0
	while free < _voices.size() and _voices[free].playing:
		free += 1
	var voice: AudioStreamPlayer3D
	if free < _voices.size():
		voice = _voices[free]
		_voices.remove_at(free)
	elif _voices.size() < (WEB_VOICES if OS.has_feature("web") else VOICES):
		voice = AudioStreamPlayer3D.new()
		voice.panning_strength = PANNING
		voice.attenuation_filter_db = -24.0
		tree.root.add_child(voice)
	else:
		voice = _voices.pop_front()
		voice.stop()
	_voices.append(voice)
	return voice
