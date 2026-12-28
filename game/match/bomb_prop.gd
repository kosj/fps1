extends Node3D
## 놓인 폭탄: 가방만 한 상자와 깜박이는 붉은 등. 터질 때가 가까울수록 빨리 삑 소리를 낸다(소리는 폭탄이
## 있는 곳에서 나서, 귀로 찾아갈 수 있다). 자리와 때는 bomb_view.gd가 정한다.

const Effects := preload("res://game/fx/effects.gd")
const Mixer := preload("res://game/audio/mixer.gd")
const WorldSound := preload("res://game/audio/world_sound.gd")
const BombRules := preload("res://game/match/bomb_rules.gd")
const BEEP := "res://game/audio/sfx/count_tick.ogg"
const BODY := Vector3(0.5, 0.2, 0.34)
## 삑 소리의 간격(초): 막 놓았을 때와 터지기 직전.
const SLOW := 1.0
const FAST := 0.14
const LIT := 0.09

## 터질 때까지 남은 시간(초).
var left := BombRules.FUSE

var _lamp := MeshInstance3D.new()
var _beep := AudioStreamPlayer3D.new()
var _wait := 0.0


func _init() -> void:
	_add_box(BODY, Vector3(0.0, BODY.y * 0.5, 0.0), Color(0.16, 0.17, 0.13))
	_add_box(Vector3(0.2, 0.05, 0.14), Vector3(0.1, BODY.y + 0.02, 0.0), Color(0.05, 0.05, 0.05))
	for side: float in [-1.0, 1.0]:
		_add_box(Vector3(0.05, 0.215, 0.36), Vector3(side * 0.16, BODY.y * 0.5, 0.0),
			Color(0.33, 0.29, 0.19))
	var bulb := BoxMesh.new()
	bulb.size = Vector3(0.07, 0.07, 0.07)
	_lamp.mesh = bulb
	_lamp.position = Vector3(-0.1, BODY.y + 0.035, 0.0)
	_lamp.material_override = StandardMaterial3D.new()
	_lamp.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_child(_lamp)
	_beep.stream = WorldSound.stream(BEEP)
	_beep.bus = &"World"
	_beep.unit_size = 9.0
	_beep.max_distance = 60.0
	_beep.volume_db = 2.0
	_beep.pitch_scale = 1.35
	_beep.position.y = 0.3
	add_child(_beep)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = beep_gap(left)
		Mixer.play(_beep)
	_lamp.material_override.albedo_color = Color(1.0, 0.12, 0.05) \
		if _wait > beep_gap(left) - LIT else Color(0.2, 0.02, 0.01)


## 남은 시간에 따른 삑 소리의 간격.
static func beep_gap(seconds: float) -> float:
	return lerpf(FAST, SLOW, clampf(seconds / BombRules.FUSE, 0.0, 1.0))


## 터진다. 라운드가 이미 끝난 뒤라 아무도 다치지 않는다.
func explode() -> void:
	var at := global_position + Vector3.UP * 0.3
	Effects.bomb(get_parent(), at)
	WorldSound.at(get_parent(), "airstrike", at)
	queue_free()


func _add_box(size: Vector3, at: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var part := MeshInstance3D.new()
	part.mesh = box
	part.position = at
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.9
	part.material_override = paint
	add_child(part)
