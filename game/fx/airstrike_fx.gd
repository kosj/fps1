extends Node3D
## 정밀 공습 연출: 제트기 두 대가 폭격 줄을 따라 낮게 지나가고, 지점마다 차례로 폭발한다.
## 피해 판정은 서버(game/match/killstreaks.gd)가 하고, 여기는 보이고 들리는 것만 맡는다.
## 서버가 알려 준 "첫 폭탄까지 남은 시간"에 맞춰 시작하므로 늦게 받아도 폭발 시각이 거의 같다.

const Killstreaks := preload("res://game/match/killstreaks.gd")
const Effects := preload("res://game/fx/effects.gd")
const ROAR_SOUND := preload("res://game/audio/sfx/jet_flyby.ogg")
const BLAST_SOUND := preload("res://game/audio/sfx/explosion.ogg")
const ALTITUDE := 28.0
const JET_SPEED := 95.0
## 제트기가 폭격 줄 가운데를 지나는 때(첫 폭탄 기준, 초). 폭탄보다 조금 앞서 지나간다.
const PASS_TIME := 0.1
const JET_SHOWN := 2.6

var _points: Array = []
var _left := 0.0
var _dropped := 0
var _center := Vector3.ZERO
var _heading := Vector3.FORWARD
var _jets: Array[Node3D] = []
var _roar: AudioStreamPlayer3D


## points: 폭탄 지점들, left: 첫 폭탄까지 남은 시간(초).
func setup(points: Array, left: float) -> void:
	_points = points
	_left = left
	if points.size() >= 2:
		_heading = (points[-1] as Vector3) - (points[0] as Vector3)
		_heading.y = 0.0
		_heading = _heading.normalized() if _heading.length() > 0.01 else Vector3.FORWARD
	for point: Vector3 in points:
		_center += point / points.size()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		queue_free()
		return
	for offset: Vector3 in [Vector3.ZERO, Vector3(5.0, 1.5, 7.0)]:
		var jet := jet_model()
		jet.set_meta("offset", offset)
		jet.visible = false
		add_child(jet)
		_jets.append(jet)
	_roar = AudioStreamPlayer3D.new()
	_roar.stream = ROAR_SOUND
	_roar.unit_size = 45.0
	_roar.max_distance = 400.0
	_roar.volume_db = 4.0
	_jets[0].add_child(_roar)


func _process(delta: float) -> void:
	_left -= delta
	var since_pass := -_left - PASS_TIME
	var side := _heading.cross(Vector3.UP)
	for jet: Node3D in _jets:
		var offset: Vector3 = jet.get_meta("offset")
		var at := _center + _heading * (JET_SPEED * since_pass - offset.z) + side * offset.x
		jet.global_position = Vector3(at.x, ALTITUDE + offset.y, at.z)
		jet.look_at(jet.global_position + _heading, Vector3.UP)
		jet.visible = absf(since_pass) < JET_SHOWN
	if _roar != null and not _roar.playing and since_pass > -1.6 and since_pass < 0.0:
		_roar.play()
	while _dropped < _points.size() and _left <= -_dropped * Killstreaks.BOMB_INTERVAL + 1e-4:
		_blast(_points[_dropped])
		_dropped += 1
	if _dropped >= _points.size() and since_pass > JET_SHOWN + 1.5:
		queue_free()


func _blast(at: Vector3) -> void:
	var parent := get_parent()
	Effects.explosion(parent, at)
	get_tree().call_group(&"blast_feel", &"feel_blast", at)
	var audio := AudioStreamPlayer3D.new()
	audio.stream = BLAST_SOUND
	audio.unit_size = 30.0
	audio.max_distance = 160.0
	audio.volume_db = 4.0
	audio.pitch_scale = randf_range(0.8, 0.95)
	parent.add_child(audio)
	audio.global_position = at
	audio.play()
	audio.finished.connect(audio.queue_free)


## 단순한 제트기: 동체, 기수, 삼각 날개, 꼬리 날개. 앞이 -Z.
static func jet_model() -> Node3D:
	var root := Node3D.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.3, 0.33, 0.36)
	paint.metallic = 0.4
	paint.roughness = 0.55
	var body := CylinderMesh.new()
	body.top_radius = 0.55
	body.bottom_radius = 0.75
	body.height = 9.0
	_part(root, body, paint, Vector3.ZERO, Vector3(-PI / 2.0, 0.0, 0.0))
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = 0.55
	nose.height = 2.4
	_part(root, nose, paint, Vector3(0.0, 0.0, -5.7), Vector3(-PI / 2.0, 0.0, 0.0))
	var wing := PrismMesh.new()
	wing.size = Vector3(9.5, 4.2, 0.18)
	_part(root, wing, paint, Vector3(0.0, 0.0, 0.6), Vector3(-PI / 2.0, 0.0, 0.0))
	var tail := PrismMesh.new()
	tail.size = Vector3(3.6, 1.6, 0.14)
	_part(root, tail, paint, Vector3(0.0, 0.0, 4.0), Vector3(-PI / 2.0, 0.0, 0.0))
	var fin := BoxMesh.new()
	fin.size = Vector3(0.14, 1.9, 1.6)
	_part(root, fin, paint, Vector3(0.0, 1.1, 3.9), Vector3(0.35, 0.0, 0.0))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.62, 0.25)
	var exhaust := SphereMesh.new()
	exhaust.radius = 0.5
	exhaust.height = 1.0
	_part(root, exhaust, glow, Vector3(0.0, 0.0, 4.6), Vector3.ZERO)
	return root


static func _part(root: Node3D, mesh: Mesh, material: Material, at: Vector3, turn: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	instance.rotation = turn
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
