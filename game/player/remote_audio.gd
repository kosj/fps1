extends Node3D
## 다른 플레이어가 내는 소리: 총소리, 스치는 총알, 발소리, 장전, 휘두르기, 미끄러지기, 착지, 쓰러짐.
## 모습(remote_avatar.gd)이 만들어 붙이고, 일이 생길 때 set_weapon / shot / moved만 부른다.
## 미끄러지기, 착지, 쓰러짐은 움직임과 모습의 상태를 보고 스스로 알아낸다.
## 소리를 고르고 트는 일은 game/audio/world_sound.gd가 한다.

const WorldSound := preload("res://game/audio/world_sound.gd")
const Table := preload("res://game/audio/sound_table.gd")
## 이만큼(m) 걸을 때마다 발소리. 앉아 걷거나 천천히 걸으면 내지 않는다.
const STEP_DISTANCE := 2.4
const STEP_MIN_SPEED := 2.0
## 이보다 빠르면(m/s) 달리는 발소리, 느리면 걷는 발소리(작다).
const RUN_SPEED := 5.0
## 몸을 낮춘 채 이보다 빠르면 미끄러지는 중이다.
const SLIDE_SPEED := 5.5
## 이보다 빨리(m/s) 떨어지다 멈추면 착지음.
const FALL_SPEED := 4.5
const CHEST := Vector3(0.0, 1.3, 0.0)
## 스치는 소리를 내는 가장 짧은 간격(초). 여럿이 한꺼번에 쏴도 소리가 뭉치지 않게 한다.
const MISS_GAP := 0.09

static var _miss_time := -1.0

## 내 편인지. 내 편의 발소리는 적의 발소리를 가리지 않게 작다.
var ally := false

var _data: Resource
var _step_left := STEP_DISTANCE
var _fall := 0.0
var _sliding := false
var _alive := true
var _reload_step := 0


## 같은 프로그램 안의 봇이면 그 무기와 몸의 신호에서 장전과 휘두르기를 바로 안다.
## 서버에서 받은 사람이면 match_view.gd가 reloading()을 부른다.
func _ready() -> void:
	var body := get_parent().get_parent()
	if body == null or body.get("weapon") == null:
		return
	body.weapon.reload_started.connect(func(_time: float) -> void: reloading(true))
	body.weapon.reload_finished.connect(func() -> void: reloading(false))
	if body.has_signal("melee_swung"):
		body.melee_swung.connect(func(_from: Vector3, _to: Vector3) -> void: swing())


## 들고 있는 총이 바뀌었다(무기 데이터).
func set_weapon(data: Resource) -> void:
	_data = data
	_reload_step = 0


## 총소리. quiet는 소음기: 작은 소리가 가까이서만 들린다.
func shot(quiet: bool) -> void:
	var name := "quiet" if quiet else Table.shot_set(_data)
	if name.is_empty():
		swing()
		return
	WorldSound.shot(self, name, global_position + CHEST)


func swing() -> void:
	WorldSound.at(self, "swing", global_position + CHEST)


## 장전을 시작하고(true) 끝낼 때(false). 탄창을 빼는 소리와 끼우는 소리가 난다.
func reloading(on: bool) -> void:
	if _data == null or on == (_reload_step == 1):
		return
	_reload_step = 1 if on else 0
	var sound := _data.get("reload_start_sound" if on else "reload_end_sound") as AudioStream
	var row: Dictionary = Table.WORLD["reload"]
	WorldSound.play(self, sound, global_position + CHEST, row, row["db"], WorldSound.wobble(0.03))


## 매 프레임 실제로 움직인 속도(월드 기준 m/s)를 받는다.
func moved(velocity: Vector3, low: bool, delta: float) -> void:
	_check_death()
	if not _alive:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	_check_landing(velocity.y)
	var sliding := low and speed > SLIDE_SPEED
	if sliding and not _sliding:
		WorldSound.at(self, "slide", global_position, _side_db())
	_sliding = sliding
	if low or speed < STEP_MIN_SPEED or absf(velocity.y) > 2.0:
		return
	_step_left -= speed * delta
	if _step_left > 0.0:
		return
	_step_left = STEP_DISTANCE
	WorldSound.step(self, global_position,
		_side_db() + (0.0 if speed > RUN_SPEED else Table.WALK_STEP_DB))


func _side_db() -> float:
	return Table.ALLY_STEP_DB if ally else 0.0


func _check_landing(vertical: float) -> void:
	if vertical < -1.0:
		_fall = maxf(_fall, -vertical)
	elif _fall > 0.0:
		if _fall > FALL_SPEED:
			WorldSound.at(self, "land", global_position, _side_db() + clampf(_fall - 8.0, -5.0, 2.0))
		_fall = 0.0


func _check_death() -> void:
	var now := bool(get_parent().get("alive"))
	if _alive and not now:
		WorldSound.at(self, "death", global_position + Vector3.UP * 0.5)
	_alive = now


## 이 사람이 쏜 총알이 내 귀 옆 point를 지났다. gap은 귀에서의 거리(m). 가까울수록 크다.
func near_miss(point: Vector3, gap: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if ally or now - _miss_time < MISS_GAP:
		return
	_miss_time = now
	WorldSound.at(self, "near_miss", point, -2.0 * clampf(gap, 0.0, 3.0))
