extends Node3D
## 킬 컨펌드의 군번줄. 바닥 위에서 천천히 돌고 오르내리는 금속판 두 장과, 벽 너머로도 보이는 아이콘.
## 적의 군번줄(주우면 점수)은 호박색, 아군의 군번줄(주우면 상대 점수를 막음)은 파란색.

const UiStyle := preload("res://game/ui/ui_style.gd")
const SPIN := 2.2
const BOB := 0.08
## 아이콘이 보이는 거리(m). 멀리 있는 군번줄까지 다 보이면 화면이 어지럽다.
const ICON_RANGE := 28.0

var _plate := StandardMaterial3D.new()
var _icon := Label3D.new()
var _body := Node3D.new()
var _age := 0.0


func _init() -> void:
	_plate.metallic = 0.7
	_plate.roughness = 0.35
	_plate.emission_enabled = true
	_plate.emission_energy_multiplier = 0.8
	for offset: float in [-0.03, 0.03]:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.2, 0.32, 0.015)
		var plate := MeshInstance3D.new()
		plate.mesh = mesh
		plate.material_override = _plate
		plate.position = Vector3(offset, offset * 1.5, offset)
		plate.rotation.z = offset * 4.0
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(plate)
	_body.position.y = 0.55
	add_child(_body)
	_icon.font = UiStyle.FONT_ICONS
	_icon.text = UiStyle.glyph("tags")
	_icon.font_size = 96
	_icon.outline_size = 18
	_icon.outline_modulate = Color(0.0, 0.0, 0.0, 0.7)
	_icon.pixel_size = 0.0006
	_icon.fixed_size = true
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.no_depth_test = true
	_icon.position.y = 1.25
	add_child(_icon)


## ally: 우리 편이 쓰러진 자리(주우면 거부)인지.
func set_ally(ally: bool) -> void:
	var color: Color = UiStyle.ally() if ally else UiStyle.ACCENT
	_plate.albedo_color = color.lerp(Color(0.8, 0.82, 0.85), 0.35)
	_plate.emission = color
	_icon.modulate = color


func _process(delta: float) -> void:
	_age += delta
	_body.rotation.y = _age * SPIN
	_body.position.y = 0.55 + sin(_age * 3.0) * BOB
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		_icon.visible = camera.global_position.distance_to(global_position) < ICON_RANGE
