extends Camera3D
## 데스캠: 내가 죽으면 쓰러지는 눈높이에서 나를 죽인 사람 쪽으로 천천히 돌아,
## 리스폰할 때까지(Protocol.RESPAWN_TIME) 그 사람을 따라가며 당겨 본다.
## TF2의 데스캠(죽인 사람을 당겨 비추고 이름과 남은 체력을 보인다)과
## Battlefield V의 킬러 카메라(죽인 사람을 따라가며 당겨 보고, 이름을 월드에 띄운다)를 따랐다.
## 벽 뒤에 있어도 보이게 머리 위에 해골과 이름을 깊이 검사 없이 띄운다.
## 아래 static 함수는 계산만 하므로 테스트에서 바로 부른다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
## 쓰러지는 데 걸리는 시간(초)과 쓰러진 눈높이(발에서 m), 그때 기우는 각도(도).
const DROP_TIME := 0.45
const DROP_EYE := 0.55
const ROLL_DEGREES := 9.0
## 죽은 뒤 잠깐 멈췄다가(초) 죽인 사람 쪽으로 도는 데 걸리는 시간(초).
const TURN_DELAY := 0.12
const TURN_TIME := 0.6
## 돈 뒤 따라가는 빠르기(1/초, 클수록 바로 따라간다).
const FOLLOW_RATE := 7.0
## 당겨 볼 때 죽인 사람 둘레로 보이는 세로 높이(m)의 절반과 가장 좁은 세로 시야(도).
const FRAME_HALF_HEIGHT := 4.0
const MIN_FOV := 26.0
## 당기기 시작하는 때와 다 당길 때까지 걸리는 시간(초).
const ZOOM_DELAY := 0.35
const ZOOM_TIME := 0.8
## 죽인 사람의 어디를 볼지(발에서 m, 서 있을 때와 앉았을 때).
const AIM_HEIGHT := 1.2
const LOW_AIM_HEIGHT := 0.75

## 죽고 나서 지난 시간(초).
var elapsed := 0.0

## 죽인 사람(global_position이 있는 것: 플레이어나 원격 아바타).
var _target: Object
var _aim := Vector3.ZERO
var _start_position := Vector3.ZERO
var _start_rotation := Quaternion.IDENTITY
var _follow := Quaternion.IDENTITY
var _feet := Vector3.ZERO
var _base_fov := 75.0
var _skull: Label3D
var _name: Label3D


## 계산: 죽인 사람(발 위치 feet)의 어디를 볼지.
static func aim_point(feet: Vector3, low: bool) -> Vector3:
	return feet + Vector3.UP * (LOW_AIM_HEIGHT if low else AIM_HEIGHT)


## 계산: from에서 to를 보는 회전(카메라는 -Z를 본다). roll은 앞 방향을 축으로 기우는 각(라디안).
## 바로 위나 아래를 보거나 두 점이 같아도 망가지지 않는다.
static func look_rotation(from: Vector3, to: Vector3, roll := 0.0) -> Quaternion:
	var forward := to - from
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.999 else Vector3.BACK
	var basis := Basis.looking_at(forward, up)
	return (basis * Basis(Vector3.BACK, roll)).get_rotation_quaternion()


## 계산: 거리(m)에 맞춰 죽인 사람을 당겨 보는 세로 시야(도). 가까우면 원래 시야(base) 그대로다.
static func zoom_fov(distance: float, base: float) -> float:
	var framed := rad_to_deg(2.0 * atan(FRAME_HALF_HEIGHT / maxf(distance, 0.1)))
	return clampf(framed, minf(MIN_FOV, base), base)


## 계산: 0에서 1로 부드럽게 오르는 진행도. 시작(delay) 전엔 0, 시작에서 length만큼 지나면 1.
static func ramp(time: float, delay: float, length: float) -> float:
	return smoothstep(0.0, 1.0, clampf((time - delay) / length, 0.0, 1.0))


## 계산: 쓰러지는 눈 위치. eye는 죽은 순간의 눈, feet는 발. weight는 0(서 있음)~1(쓰러짐).
static func drop_position(eye: Vector3, feet: Vector3, weight: float) -> Vector3:
	var down := Vector3(eye.x, minf(eye.y, feet.y + DROP_EYE), eye.z)
	return eye.lerp(down, weight)


## 죽은 순간의 눈(eye: 플레이어 카메라의 전역 변환), 발 위치, 원래 시야, 죽인 사람과 그 이름·색으로 시작한다.
func start(
	eye: Transform3D, feet: Vector3, base_fov: float, target: Object, title: String, color: Color
) -> void:
	_start_position = eye.origin
	_start_rotation = eye.basis.get_rotation_quaternion()
	_feet = feet
	_base_fov = base_fov
	_target = target
	_aim = _target_point()
	_follow = look_rotation(_start_position, _aim)
	fov = base_fov
	near = 0.05
	global_transform = eye
	_skull = _marker(UiStyle.glyph("skull"), UiStyle.FONT_ICONS, 44, color)
	# 두 표시는 거리와 상관없이 같은 크기라, 해골은 글자 크기만큼(픽셀) 이름 위로 올린다.
	_skull.offset = Vector2(0.0, 42.0)
	_name = _marker(title.to_upper(), UiStyle.display_font(), 30, color)
	_place_markers()


func _process(delta: float) -> void:
	elapsed += delta
	# 죽인 사람이 나갔거나(아바타가 사라짐) 하면 마지막으로 본 자리를 계속 본다.
	if is_instance_valid(_target) and (not _target is Node or (_target as Node).is_inside_tree()):
		_aim = _target_point()
	var drop := ramp(elapsed, 0.0, DROP_TIME)
	var position_now := drop_position(_start_position, _feet, drop)
	var wanted := look_rotation(position_now, _aim, deg_to_rad(ROLL_DEGREES) * drop)
	_follow = _follow.slerp(wanted, 1.0 - exp(-FOLLOW_RATE * delta))
	var turn := ramp(elapsed, TURN_DELAY, TURN_TIME)
	global_transform = Transform3D(Basis(_start_rotation.slerp(_follow, turn)), position_now)
	var zoom := zoom_fov(position_now.distance_to(_aim), _base_fov)
	fov = lerpf(_base_fov, zoom, ramp(elapsed, ZOOM_DELAY, ZOOM_TIME))
	_place_markers()


## 죽인 사람을 볼 점. 앉아 있으면(아바타의 low, 플레이어의 is_low) 낮춘다.
func _target_point() -> Vector3:
	var low := false
	if _target.has_method("is_low"):
		low = bool(_target.call("is_low"))
	elif _target.get("low") != null:
		low = bool(_target.get("low"))
	return aim_point(_target.global_position, low)


func _place_markers() -> void:
	var head := _aim + Vector3.UP * (HitMath.STAND_HEIGHT - AIM_HEIGHT + 0.55)
	# 표시는 top_level이라 position이 곧 월드 위치다(트리 밖 테스트에서도 경고 없이 돈다).
	_skull.position = head
	_name.position = head


## 죽인 사람 머리 위의 표시(화면에서 늘 같은 크기, 벽에 가려지지 않음).
func _marker(text: String, font: Font, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.top_level = true
	label.text = text
	label.font = font
	label.font_size = size
	label.outline_size = 10
	label.modulate = color
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.75)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)
	return label
