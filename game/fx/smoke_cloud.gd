extends Node3D
## 연막탄의 연기 한 덩이가 보이는 모습. 어디를 얼마나 가리는지는 game/combat/smoke_field.gd가 정하고,
## 여기서는 그 크기에 맞춰 그린다: 속을 채우는 눌린 공 하나(그리기 호출 둘, shaders/smoke*.gdshader)와,
## 둘레에서 피어나는 연기 조각(fx_hub.gd가 모아 그린다). 눈이 연기 속으로 들어가면 공을 눈둘레로 옮겨 그린다.
## 연기 목록에서 사라지면(다 걷혔거나 판이 바뀌면) 스스로 없어진다.

const SmokeField := preload("res://game/combat/smoke_field.gd")
const FxHub := preload("res://game/fx/fx_hub.gd")
const LoopPlayer := preload("res://game/audio/loop_player.gd")
const SoundTable := preload("res://game/audio/sound_table.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const Settings := preload("res://game/core/settings.gd")
const SHADER := preload("res://game/fx/shaders/smoke.gdshader")
const LOW_SHADER := preload("res://game/fx/shaders/smoke_low.gdshader")
const CORE_SHADER := preload("res://game/fx/shaders/smoke_core_soft.gdshader")
const LOW_CORE_SHADER := preload("res://game/fx/shaders/smoke_core.gdshader")
## 깊이를 적는 속 공의 크기(보이는 공에 견준 비율): 밖에서 볼 때와, 눈이 연기 속일 때. 막보다 작아야
## 눈앞을 지나는 연기 조각이 막과 만나는 자리에 각진 자국이 남지 않는다.
const CORE := 0.7
const CORE_VEIL := 0.45
## 보이는 공은 시선을 막는 공보다 이만큼 크다. 그 사이가 옅은 가장자리라, 다 가려진 곳이 곧 막힌 곳이다.
const FRINGE := 1.2
## 눈이 연기 속일 때 눈둘레에 두는 막의 반지름(m). 이보다 가까운 것(손에 든 총)은 보인다.
const VEIL := 1.4
## 눈이 가장자리에서 이만큼(m) 앞이면 미리 막으로 바꾼다(공의 앞면이 화면에 너무 가까워 잘리기 전에).
const EARLY := 0.35
## 둘레의 연기 조각이 나오는 간격(초)과, 터질 때 한꺼번에 나오는 수.
const PUFF_EVERY := 0.13
const LOW_PUFF_EVERY := 0.3
const BURST := 14
const COLOR := Color(0.86, 0.87, 0.88)
const NOISE_SIZE := 128
## 연기가 새는 소리: 이만큼(초) 걸려 커지고, 걷히기 시작할 때부터 이만큼 걸려 사라진다.
const HISS := "smoke_hiss"
const HISS_IN := 0.25
const HISS_OUT := 1.6

static var _ball: SphereMesh
static var _noise: Texture2D

var _field: SmokeField
var _number := 0
var _age := 0.0
var _center := Vector3.ZERO
var _until_puff := 0.0
var _shell: MeshInstance3D
var _material: ShaderMaterial
var _core: ShaderMaterial
var _hiss := LoopPlayer.new()


## 이 덩이가 field의 몇 번째 연기인지. add_child 전에 부른다.
func setup(field: SmokeField, number: int, at: Vector3, age: float) -> void:
	_field = field
	_number = number
	_age = age
	_center = SmokeField.center_of(at)


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if _ball == null:
		_ball = SphereMesh.new()
		_ball.radius = 1.0
		_ball.height = 2.0
		_ball.radial_segments = 28
		_ball.rings = 14
		_noise = _make_noise()
	_material = ShaderMaterial.new()
	var low := Settings.low_graphics()
	_material.shader = LOW_SHADER if low else SHADER
	# 겉을 다 그린 다음 속의 깊이를 적고(1), 그다음에 연기 조각과 불꽃(fx_hub.gd, 2 이상)이 온다.
	_material.set_shader_parameter("cloudy", _noise)
	_material.set_shader_parameter("center", _center)
	_material.set_shader_parameter("flatten", SmokeField.FLATTEN)
	_material.set_shader_parameter("ground", _center.y - SmokeField.LIFT)
	_core = ShaderMaterial.new()
	_core.shader = LOW_CORE_SHADER if low else CORE_SHADER
	_core.set_shader_parameter("center", _center)
	_core.set_shader_parameter("flatten", SmokeField.FLATTEN)
	_core.render_priority = 1
	_material.next_pass = _core
	_shell = MeshInstance3D.new()
	_shell.mesh = _ball
	_shell.material_override = _material
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)
	_draw_shell()
	_start_hiss()
	if _age < SmokeField.GROW:
		for index in BURST:
			_puff(index * 0.03)


func _process(delta: float) -> void:
	_age += delta
	if not _field.clouds.any(func(cloud: Array) -> bool: return int(cloud[2]) == _number):
		queue_free()
		return
	_draw_shell()
	if _hiss.is_on() and _age >= SmokeField.LIFE - SmokeField.THIN - HISS_OUT:
		_hiss.stop(HISS_OUT)
	_until_puff -= delta
	if _until_puff <= 0.0 and _age < SmokeField.LIFE - SmokeField.THIN - 0.6:
		var hub := FxHub.of(self)
		_until_puff = LOW_PUFF_EVERY if hub != null and hub.is_low() else PUFF_EVERY
		_puff(0.0)


func _start_hiss() -> void:
	var row: Dictionary = SoundTable.LOOPS[HISS]
	add_child(_hiss)
	_hiss.setup(WorldSound.stream(SoundTable.SFX + HISS + ".ogg"), &"World", 0.05, row)
	_hiss.place(_center)
	_hiss.start(row["db"], HISS_IN)


func _draw_shell() -> void:
	var radius := maxf(SmokeField.RADIUS * FRINGE * SmokeField.size_at(_age), 0.05)
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else Vector3.INF
	var offset := eye - _center
	offset.y /= SmokeField.FLATTEN
	var inside := camera != null and offset.length() < radius + EARLY
	if inside:
		_shell.transform = Transform3D(Basis.from_scale(Vector3.ONE * VEIL), eye)
	else:
		_shell.transform = Transform3D(
			Basis.from_scale(Vector3(1.0, SmokeField.FLATTEN, 1.0) * radius * 1.02), _center)
	_material.set_shader_parameter("veil", inside)
	_core.set_shader_parameter("share", CORE_VEIL if inside else CORE)
	_core.set_shader_parameter("veil", inside)
	_material.set_shader_parameter("radius", radius)
	_core.set_shader_parameter("radius", radius)
	_material.set_shader_parameter("density", SmokeField.density_at(_age))
	_material.set_shader_parameter("age", _age)


## 둘레에서 피어나는 연기 한 조각. 공의 겉에서 나와야 깊이에 가리지 않는다. 절반은 바닥 가까이에서 나와,
## 공이 바닥과 만나는 선을 덮는다.
func _puff(after: float) -> void:
	var hub := FxHub.of(self)
	if hub == null:
		return
	var way := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	var lift := randf_range(-0.28, -0.1) if randf() < 0.5 else randf_range(0.0, 1.0)
	var flat := sqrt(maxf(1.0 - lift * lift, 0.0))
	var radius := SmokeField.RADIUS * SmokeField.size_at(_age + after + 0.12) * 1.05
	var at := _center + Vector3(way.x * flat, lift * SmokeField.FLATTEN, way.z * flat) * radius
	# 다 퍼지기 전에는 작게 피어난다: 덩이보다 큰 조각이 둘레에 따로 떠 보이지 않게 한다.
	var young := 0.35 + 0.65 * SmokeField.size_at(_age + after)
	hub.call("volume",
		at, way * randf_range(0.1, 0.35) + Vector3.UP * randf_range(0.05, 0.3),
		Vector2(after, randf_range(2.0, 3.2)), Vector2(1.3, randf_range(2.6, 3.6)) * young,
		FxHub.PUFF, Color(COLOR.darkened(randf_range(0.05, 0.2)), 0.45),
		Vector3(-0.02, 0.6, randf_range(-0.25, 0.25))
	)


## 이음매 없이 이어지는 구름무늬. 한 번만 만든다.
static func _make_noise() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.022
	noise.fractal_octaves = 4
	var image := noise.get_seamless_image(NOISE_SIZE, NOISE_SIZE)
	image.convert(Image.FORMAT_L8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
