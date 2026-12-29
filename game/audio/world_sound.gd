extends RefCounted
## 맵의 한 자리에서 나는 소리를 튼다: 거리, 방향, 벽에 가림, 앞과 뒤, 지붕 아래, 총소리의 가까운 것과
## 먼 것. 일이 생긴 쪽은 at()이나 shot()만 부르면 된다. 자리가 모자랄 때 무엇을 남길지는 voice_pool.gd가
## 정한다. 아무도 듣지 않으면(headless) 아무것도 만들지 않는다.
##
## 웹은 거리에 따른 저역 통과가 듣지 않으므로, 벽 뒤와 등 뒤의 소리는 무딘 파일로 바꿔서 낸다.

const Mixer := preload("res://game/audio/mixer.gd")
const Table := preload("res://game/audio/sound_table.gd")
const SurfaceSound := preload("res://game/audio/surface_sound.gd")
const VoicePool := preload("res://game/audio/voice_pool.gd")
const Din := preload("res://game/audio/din.gd")
const WORLD_MASK := 1
## 동시에 낼 수 있는 소리 수. 웹은 소리 하나마다 드는 값이 커서 적게 둔다.
const VOICES := 32
const WEB_VOICES := 20
## 완전히 가린 소리가 줄어드는 양과, 총소리를 더 먼 곳의 것처럼 들리게 할 거리(m). 일부만 가리면 그만큼만.
const BEHIND_WALL_DB := -6.0
## 웹에는 소리마다 거는 필터가 없어, 필터가 덜어 냈을 만큼 더 줄인다.
const WEB_WALL_DB := -9.0
const WALL_DISTANCE := 20.0
const OPEN_HZ := 20500.0
const WALL_HZ := 1500.0
## 소리가 난 자리의 좌우로 이만큼(m) 떨어진 곳까지 줄 셋을 그어 얼마나 가렸는지 본다.
const HALF_WIDTH := 0.9
## 이 비율보다 많이 가리면 발소리를 무딘 파일로 바꾼다.
const MOSTLY_HIDDEN := 0.6
## 등 뒤의 소리는 이만큼 작고 무디다. 스테레오에서는 앞뒤가 똑같이 들리기 때문이다.
const REAR_DB := -1.5
const REAR_HZ := 5000.0
## 바로 뒤가 1, 옆이 0일 때 이보다 크면 등 뒤로 본다.
const REAR_FROM := 0.25
## 위층과 아래층의 발소리를 이만큼(비율) 높고 낮게 낸다. EAR_HEIGHT는 발밑에서 눈까지(m).
const HEIGHT_PITCH := 0.08
const EAR_HEIGHT := 1.6
## 이보다 가까우면(m) 가렸는지 보지 않는다.
const CLOSE := 1.5
## 머리 위와 비스듬한 위쪽으로 이만큼(m) 안에 지붕이 있으면 실내로 본다. 셋 가운데 둘.
const ROOF := 9.0
const ROOF_RAYS := [Vector3(0.0, 1.0, 0.0), Vector3(0.5, 1.0, 0.3), Vector3(-0.5, 1.0, -0.3)]
## 지붕을 다시 재는 간격(ms).
const ROOF_AGE := 300
## 남이 지붕 아래에서 쏜 총의 울림은 이 거리(m)까지만 낸다.
const ROOM_REACH := 30.0
## 한 발(산탄 포함)이 내는 탄착음은 이 시간(초) 안에 이만큼만.
const IMPACT_GAP := 0.05
const IMPACT_LIMIT := 2

## 가까운 폭발은 잠깐 총소리를 누른다. 폭발이 크게 들리고, 겹쳐서 넘치지도 않는다.
const BLASTS := ["explosion", "airstrike", "flashbang"]
const BLAST_REACH := 25.0
const BLAST_DUCK := 5.0
const BLAST_TIME := 0.35

static var pool: VoicePool
## 지금 싸움의 크기(아나운서가 본다). 내 총은 player_audio.gd가 알린다.
static var din := Din.new()

static var _last := {}
static var _bank := {}
static var _warmed := false
static var _impact_time := -1.0
static var _impact_count := 0
## 누가(노드의 번호) → [잰 때(ms), 지붕 아래인지].
static var _roofs := {}


## key(Table.WORLD)의 소리를 point에서 낸다. extra_db는 그때그때의 세기.
static func at(from: Node, key: String, point: Vector3, extra_db := 0.0) -> AudioStreamPlayer3D:
	if not _heard(from):
		return null
	var row: Dictionary = Table.WORLD[key]
	var pitch := float(row.get("pitch", 1.0)) * wobble(row["wobble"])
	var note := {"rank": int(row.get("rank", Table.RANK_BODY)), "kind": key}
	if key in BLASTS:
		if distance(from, point) < BLAST_REACH:
			Mixer.duck("Own", BLAST_DUCK, BLAST_TIME)
			Mixer.duck("Weapons", BLAST_DUCK, BLAST_TIME)
		if roofed(from, point + Vector3.UP * 0.5, false):
			var room: Array = Table.BLAST_ROOM
			play(from, _pick(room[0], 1), point, row, row["db"] + float(room[1]), room[2],
				{"rank": Table.RANK_FAR, "kind": "blast_room"})
	var db: float = row["db"] + extra_db
	if row.has("far"):
		note["hidden"] = hidden_share(from, point)
		var wall := Table.BLAST_WALL_WEB if OS.has_feature("web") else Table.BLAST_WALL
		var mix := _far_share(from, point, wall * float(note["hidden"]), Table.BLAST_CROSSFADE)
		if mix > 0.02:
			note["fade"] = linear_to_db(sin(mix * PI * 0.5))
			var far := play(from, _pick(row["far"][0], row["far"][1]), point, row, db, pitch, note)
			if mix > 0.98:
				return far
		note["fade"] = linear_to_db(cos(mix * PI * 0.5))
	return play(from, _pick(row["file"], row["count"]), point, row, db, pitch, note)


## 먼 소리로 바뀐 정도(0 가까운 소리만, 1 먼 소리만). more는 벽 때문에 더 멀게 치는 거리(m).
static func _far_share(from: Node, point: Vector3, more: float, fade: Vector2) -> float:
	return clampf(inverse_lerp(fade.x, fade.y, distance(from, point) + more), 0.0, 1.0)


## 다른 사람의 총소리. 가까우면 날카로운 소리, 멀면 울리는 소리, 그 사이는 섞는다. from은 쏜 사람의
## 노드(사람마다 자리의 한도가 있다). ally는 우리 편. quiet는 소음기를 단 총의 Table.QUIET 줄(크기와 높낮이).
static func shot(
	from: Node, name: String, point: Vector3, ally := false, quiet: Array = []
) -> void:
	if not _heard(from) or not Table.SHOTS.has(name):
		return
	var row: Dictionary = Table.SHOTS[name]
	var side := Table.ALLY_SHOT_DB if ally else 0.0
	var note := {"rank": Table.RANK_ALLY if ally else Table.RANK_SHOT, "kind": "shot",
		"hidden": hidden_share(from, point)}
	if str(row["far"]).is_empty():
		var db: float = row["db"] + side
		var pitch_of_gun := 1.0
		if quiet.size() == 4:
			db += float(quiet[2])
			pitch_of_gun = quiet[3]
		play(from, _pick_shot(name, row, false), point, Table.QUIET_RANGE, db,
			pitch_of_gun * wobble(0.03), note)
		return
	var mix := _far_share(from, point, WALL_DISTANCE * float(note["hidden"]), Table.CROSSFADE)
	var pitch := wobble(0.03)
	if mix < 0.98:
		play(from, _pick_shot(name, row, is_behind(from, point)), point, Table.SHOT_RANGE,
			row["db"] + side + linear_to_db(cos(mix * PI * 0.5)) + randf_range(-1.0, 1.0), pitch, note)
	if mix > 0.02:
		note["rank"] = Table.RANK_SMALL if ally else Table.RANK_FAR
		note["kind"] = "far"
		play(from, _pick(row["far"], Table.FAR[row["far"]]), point, Table.FAR_RANGE,
			row["far_db"] + side + linear_to_db(sin(mix * PI * 0.5)), pitch, note)
	if distance(from, point) < ROOM_REACH and roofed(from, point):
		note["rank"] = Table.RANK_SMALL
		note["kind"] = "room"
		play(from, _pick(row["room"], 1), point, Table.SHOT_RANGE,
			row["db"] + side + float(row["room_db"]), pitch, note)


## 발소리. db는 달리기, 걷기에 따라 부르는 쪽이 정한다. ally면 자리가 모자랄 때 먼저 끊긴다.
static func step(from: Node, point: Vector3, db: float, ally := false) -> void:
	if not _heard(from):
		return
	var kind := surface(from, point, true)
	var hidden := hidden_share(from, point + Vector3.UP * 0.5)
	var sound: AudioStream
	if hidden > MOSTLY_HIDDEN:
		sound = step_stream("dull")
		# 무딘 파일이 이미 가린 만큼 작다.
		hidden = 0.0
	elif is_behind(from, point):
		sound = _pick("back_" + str(Table.STEPS[kind][0]), Table.BACK_STEPS)
	else:
		sound = step_stream(kind)
	play(from, sound, point, Table.STEP_RANGE, Table.STEP_DB + db,
		wobble(0.04) * height_pitch(from, point),
		{"rank": Table.RANK_ALLY if ally else Table.RANK_BODY, "kind": "step", "hidden": hidden})


## 위층의 발소리는 조금 높게, 아래층의 것은 조금 낮게. 스테레오로는 위아래를 알 수 없어서 주는 단서다.
static func height_pitch(from: Node, point: Vector3) -> float:
	var camera := from.get_viewport().get_camera_3d()
	if camera == null:
		return 1.0
	var above := point.y + EAR_HEIGHT - camera.global_position.y
	return 1.0 + HEIGHT_PITCH * signf(above) * smoothstep(1.2, 2.8, absf(above))


## 탄착음. 산탄처럼 한꺼번에 여러 발이 박혀도 IMPACT_LIMIT개만 낸다.
static func impact(from: Node, point: Vector3) -> void:
	if not _heard(from) or distance(from, point) > float(Table.IMPACT_RANGE["max"]):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _impact_time > IMPACT_GAP:
		_impact_time = now
		_impact_count = 0
	_impact_count += 1
	if _impact_count > IMPACT_LIMIT:
		return
	var row: Array = Table.IMPACTS[surface(from, point)]
	play(from, _pick(row[0], row[1]), point, Table.IMPACT_RANGE, Table.IMPACT_DB, wobble(0.06),
		{"rank": Table.RANK_SMALL, "kind": "impact", "hidden": 0.0})


## 사람의 목소리. voice는 SoldierVoice.of()가 정한 [목소리, 높낮이], key는 Table.WORLD의 "cry"나 "call". 한 사람은
## 한 번에 한 마디만 한다(voice_pool.gd의 mouth): 비명은 하던 말과 신음을 끊는다.
static func speak(
	from: Node, voice: Array, line: String, key: String, point: Vector3, extra_db := 0.0
) -> void:
	if not _heard(from):
		return
	var row: Dictionary = Table.WORLD[key]
	var index := next_variant("%d%s" % [voice[0], line], Table.LINES[line])
	play(from, stream(Table.person_path(voice[0], line, index)), point, row, row["db"] + extra_db,
		float(voice[1]) * wobble(row["wobble"]), {"rank": row["rank"], "kind": "mouth"})


static func surface(from: Node, point: Vector3, floor_only := false) -> String:
	return SurfaceSound.at(from.get_tree().get_first_node_in_group("arena"), point, floor_only)


## stream을 point에서 튼다. shape는 unit, max, cap이 있는 표의 줄. note는 rank(중요도), kind(종류),
## hidden(가린 비율. 넘기면 다시 재지 않는다), fade(먼 소리와 섞는 dB. 가까워서 cap에 걸린 소리도 이만큼 준다).
static func play(
	from: Node, stream: AudioStream, point: Vector3, shape: Dictionary, db: float, pitch := 1.0,
	note := {}
) -> AudioStreamPlayer3D:
	if stream == null or not _heard(from):
		return null
	var away := distance(from, point)
	if away > float(shape["max"]):
		return null
	var hidden: float = note["hidden"] if note.has("hidden") else hidden_share(from, point)
	var unit := float(shape["unit"])
	var web := OS.has_feature("web")
	var change := (WEB_WALL_DB if web else BEHIND_WALL_DB) * hidden + rear_db(from, point)
	change += float(note.get("fade", 0.0))
	if shape.has("ease"):
		change += float(shape["ease"]) * maxf(log(away / unit) / log(2.0), 0.0)
	var cap := float(shape["cap"])
	var heard := minf(db - linear_to_db(maxf(away, 0.1) / unit), cap) + change
	if pool == null:
		pool = VoicePool.new(WEB_VOICES if web else VOICES)
	var voice := pool.take(from.get_tree(), [int(note.get("rank", Table.RANK_BODY)),
		from.get_instance_id(), str(note.get("kind", "")), heard], stream.get_length() / pitch)
	if voice == null:
		return null
	voice.stream = stream
	voice.unit_size = unit
	voice.max_distance = shape["max"]
	voice.max_db = cap + change
	voice.volume_db = db + change
	voice.pitch_scale = pitch
	var clear := REAR_HZ if is_behind(from, point) else OPEN_HZ
	voice.attenuation_filter_cutoff_hz = clear * pow(WALL_HZ / clear, hidden)
	voice.bus = StringName(str(shape.get("bus", "World")))
	voice.global_position = point
	if Mixer.play(voice) and voice.bus != &"World":
		din.hear(heard, Time.get_ticks_msec() * 0.001,
			Din.BLAST_HOLD if voice.bus == &"Blast" else Din.HOLD)
	return voice


static func din_level() -> float:
	return din.level(Time.get_ticks_msec() * 0.001)


## 듣는 자리(카메라)에서 point까지의 거리.
static func distance(from: Node, point: Vector3) -> float:
	var camera := from.get_viewport().get_camera_3d()
	return 0.0 if camera == null else camera.global_position.distance_to(point)


## 듣는 자리와 point 사이를 맵이 가린 비율(0 트임, 1 모두 막힘). point와 그 좌우를 함께 재서, 모서리를
## 돌아 나올 때 소리가 한 번에 바뀌지 않게 한다. 벽에 붙은 자리도 재도록 조금 당겨서 잰다.
static func hidden_share(from: Node, point: Vector3) -> float:
	var camera := from.get_viewport().get_camera_3d()
	if camera == null or camera.get_world_3d() == null:
		return 0.0
	var ear := camera.global_position
	var reach := ear.distance_to(point)
	if reach < CLOSE:
		return 0.0
	var middle := ear.lerp(point, (reach - 0.3) / reach)
	var aside := ear.direction_to(point).cross(Vector3.UP).normalized() * HALF_WIDTH
	var space := camera.get_world_3d().direct_space_state
	var blocked := 0
	for target: Vector3 in [middle, middle + aside, middle - aside]:
		var query := PhysicsRayQueryParameters3D.create(ear, target, WORLD_MASK)
		if not space.intersect_ray(query).is_empty():
			blocked += 1
	return blocked / 3.0


## point가 지붕 아래인지. cached면 from(쏜 사람)마다 잠깐 기억해 연사할 때마다 재지 않는다.
static func roofed(from: Node, point: Vector3, cached := true) -> bool:
	var now := Time.get_ticks_msec()
	var who := from.get_instance_id()
	if cached and _roofs.has(who) and now - int(_roofs[who][0]) < ROOF_AGE:
		return _roofs[who][1]
	var world := from.get_viewport().find_world_3d()
	if world == null:
		return false
	var space := world.direct_space_state
	var hits := 0
	for ray: Vector3 in ROOF_RAYS:
		var query := PhysicsRayQueryParameters3D.create(
			point, point + ray.normalized() * ROOF, WORLD_MASK)
		if not space.intersect_ray(query).is_empty():
			hits += 1
	if cached:
		if _roofs.size() > 64:
			_roofs.clear()
		_roofs[who] = [now, hits >= 2]
	return hits >= 2


## 등 뒤로 갈수록 조금 작게. 옆까지는 그대로다.
static func rear_db(from: Node, point: Vector3) -> float:
	return REAR_DB * maxf(0.0, _rear(from, point))


static func is_behind(from: Node, point: Vector3) -> bool:
	return _rear(from, point) > REAR_FROM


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


static func _pick_shot(name: String, row: Dictionary, behind: bool) -> AudioStream:
	if behind and int(row["back"]) > 0:
		return stream(Table.back_path(name, next_variant("back_" + name, row["back"])))
	return stream(Table.shot_path(name, next_variant("shot_" + name, row["near"])))


## point에서 key(Table.WORLD)의 소리를 내면 들릴 만큼 가까운지.
static func can_hear(from: Node, point: Vector3, key: String) -> bool:
	return _heard(from) and distance(from, point) < float(Table.WORLD[key]["max"])


## 소리를 틀 수 있고 듣는 자리도 있는지.
static func _heard(from: Node) -> bool:
	return Mixer.audible() and from.is_inside_tree()


## 듣는 쪽의 뒤 방향과 얼마나 가까운지: 바로 뒤 1, 옆 0, 앞 -1.
static func _rear(from: Node, point: Vector3) -> float:
	var camera := from.get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	return camera.global_position.direction_to(point).dot(camera.global_basis.z)
