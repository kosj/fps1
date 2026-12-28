extends Node3D
## 다른 플레이어가 내는 소리: 총소리(가까운 것, 먼 것, 소음기)와 발소리.
## 모습(remote_avatar.gd)이 만들어 붙이고, 일이 생길 때 set_weapon / shot / moved만 부른다.

const SUPPRESSED_SOUND := preload("res://game/audio/sfx/suppressed.ogg")
## 멀리서 쏜 총소리(날카로운 파열음 뒤에 건물 사이로 울리는 메아리). 듣는 사람(카메라)과
## 이보다 멀면 가까운 발사음 대신 이것을 낸다. 거리를 귀로 가늠할 수 있게 한다.
const DISTANT_SOUND := preload("res://game/audio/sfx/shot_distant.ogg")
const DISTANT_RANGE := 40.0
## 발소리 변형(내 발소리와 같은 VARCO 소리). 걸음마다 하나를 골라 3D로 낸다.
const STEP_SOUNDS := [
	preload("res://game/audio/sfx/step_1.ogg"),
	preload("res://game/audio/sfx/step_2.ogg"),
	preload("res://game/audio/sfx/step_3.ogg"),
	preload("res://game/audio/sfx/step_4.ogg"),
	preload("res://game/audio/sfx/step_5.ogg"),
	preload("res://game/audio/sfx/step_6.ogg"),
]
## 이만큼(m) 걸을 때마다 발소리. 앉아 걷거나 천천히 걸으면 내지 않는다.
const STEP_DISTANCE := 2.4
const STEP_MIN_SPEED := 3.0

var _shot_audio: AudioStreamPlayer3D
## 소음기 총소리(처음 들을 때 만든다).
var _quiet_audio: AudioStreamPlayer3D
var _step_audio: AudioStreamPlayer3D
var _far_audio: AudioStreamPlayer3D
var _step_left := STEP_DISTANCE


func _init() -> void:
	# 거리와 방향이 들리는 3D 총소리. 적의 위치를 귀로 알 수 있게 한다.
	_shot_audio = AudioStreamPlayer3D.new()
	_shot_audio.unit_size = 14.0
	_shot_audio.max_distance = 110.0
	_shot_audio.max_polyphony = 4
	_shot_audio.position.y = 1.4
	add_child(_shot_audio)
	_step_audio = AudioStreamPlayer3D.new()
	_step_audio.unit_size = 3.0
	_step_audio.max_distance = 28.0
	_step_audio.max_polyphony = 2
	_step_audio.volume_db = -4.0
	add_child(_step_audio)


## 들고 있는 총이 바뀌었다(무기 데이터).
func set_weapon(data: Resource) -> void:
	_shot_audio.stream = data.get("shot_sound")


## 총소리. quiet는 소음기: 작은 소리가 가까이서만 들린다.
func shot(quiet: bool) -> void:
	if quiet:
		_quiet_player().play()
	elif _listener_distance() > DISTANT_RANGE:
		_far_player().play()
	else:
		_shot_audio.play()


## 매 프레임 실제로 움직인 속도(월드 기준 m/s)를 받는다. 달리는 적의 발소리를 낸다
## (앉아 걷기와 공중은 조용하다).
func moved(velocity: Vector3, low: bool, delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if low or speed < STEP_MIN_SPEED or absf(velocity.y) > 2.0:
		return
	_step_left -= speed * delta
	if _step_left > 0.0 or not _step_audio.is_inside_tree():
		return
	_step_left = STEP_DISTANCE
	_step_audio.stream = STEP_SOUNDS.pick_random()
	_step_audio.pitch_scale = randf_range(0.93, 1.07)
	_step_audio.play()


func _listener_distance() -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	return camera.global_position.distance_to(global_position)


func _far_player() -> AudioStreamPlayer3D:
	if _far_audio == null:
		_far_audio = AudioStreamPlayer3D.new()
		_far_audio.stream = DISTANT_SOUND
		_far_audio.unit_size = 40.0
		_far_audio.max_distance = 180.0
		_far_audio.max_polyphony = 3
		_far_audio.position.y = 1.4
		add_child(_far_audio)
	return _far_audio


func _quiet_player() -> AudioStreamPlayer3D:
	if _quiet_audio == null:
		_quiet_audio = AudioStreamPlayer3D.new()
		_quiet_audio.stream = SUPPRESSED_SOUND
		_quiet_audio.unit_size = 4.0
		_quiet_audio.max_distance = 35.0
		_quiet_audio.max_polyphony = 4
		_quiet_audio.position.y = 1.4
		add_child(_quiet_audio)
	return _quiet_audio
