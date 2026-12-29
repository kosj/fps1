extends RefCounted
## 병사의 움직임을 1초 60장(또는 --every=N장마다 하나)의 연속 그림으로 찍는다(soldier_shots.gd의 --sequence).
## 한 장에 옆모습과 앞모습이 나란히 있다: 같은 움직임을 하는 두 사람을 카메라 둘이 저마다 따라간다. 바닥의 0.5 m
## 격자로 발이 미끄러지는지 본다. 결과: <out>/seq_<이름>/0001.png ... (ffmpeg -framerate 60 -i ... 으로 mp4가 된다)

const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const RIFLE := 0
const TICK := 1.0 / 60.0
## 이름 -> [길이(초), 무기 번호, 매 프레임 부를 함수의 이름, 그 인수].
const SCENES := {
	"walk_aim": [1.8, 0, "_go", [Vector2(0.0, -2.8), true, false]],
	"run": [1.6, 0, "_go", [Vector2(0.0, -5.0), false, false]],
	"sprint": [1.4, 0, "_go", [Vector2(0.0, -7.5), false, false]],
	"back": [1.6, 0, "_go", [Vector2(0.0, 4.0), true, false]],
	"strafe": [1.8, 0, "_weave", [4.6]],
	"diagonal": [1.6, 1, "_go", [Vector2(3.5, -3.5), false, false]],
	"crouch": [1.8, 0, "_go", [Vector2(0.0, -2.8), false, true]],
	"start_stop": [2.4, 0, "_dash", [5.0]],
	"turn": [2.2, 0, "_turn", []],
	"jump": [1.5, 0, "_leap", []],
	"fire": [1.6, 0, "_shoot", [0.1]],
	"fire_sniper": [1.6, 3, "_shoot", [1.3]],
	"reload_rifle": [2.8, 0, "_load", []],
	"reload_pistol": [2.2, 4, "_load", []],
	"reload_shotgun": [2.6, 2, "_load", []],
	"reload_lmg": [5.2, 7, "_load", []],
	"flinch": [2.4, 0, "_hurt", []],
	"fall_back": [2.6, 0, "_die", [Vector3.BACK, false, 0.0]],
	"fall_front": [2.6, 1, "_die", [Vector3.FORWARD, false, 0.0]],
	"fall_left": [2.6, 2, "_die", [Vector3.LEFT, false, 0.0]],
	"fall_right": [2.6, 0, "_die", [Vector3.RIGHT, false, 0.0]],
	"fall_head": [2.6, 3, "_die", [Vector3.BACK, true, 0.0]],
	"fall_run": [2.8, 0, "_die", [Vector3.FORWARD, false, 6.0]],
	"fall_wall": [2.6, 0, "_die", [Vector3.BACK, false, 0.0]],
	"fall_slope": [2.6, 0, "_die", [Vector3.BACK, false, 0.0]],
	"fall_step": [2.6, 0, "_die", [Vector3.BACK, false, 0.0]],
}
## 옆모습과 앞모습을 찍는 사람이 서는 자리와, 카메라가 보는 높이.
const PLACES := [Vector3(-20.0, 0.0, 0.0), Vector3(20.0, 0.0, 0.0)]
const LOOK_AT := 0.92
const AWAY := 5.2

var _root: Node
var _people: Array[RemoteAvatar] = []
var _cameras: Array[Camera3D] = []
var _props: Node3D
var _names: PackedStringArray = []
var _out := ""
var _every := 1
var _now := -1
var _frame := 0


func _init(root: Node, names: PackedStringArray, out: String, every: int) -> void:
	_root = root
	_out = out
	_every = every
	_names = names if names.size() > 0 and names[0] != "all" else PackedStringArray(SCENES.keys())
	for index in 2:
		var person := RemoteAvatar.new()
		person.close_up = true
		root.add_child(person)
		_people.append(person)
	_build_floor()


## 화면을 둘로 나눈다. 창의 크기는 첫 프레임에야 정해진다.
func _split_screen() -> void:
	var pixels := Vector2(_root.get_viewport().get_texture().get_size())
	var canvas: Vector2 = (_root as Window).get_visible_rect().size
	for index in 2:
		var view := SubViewport.new()
		view.size = Vector2i(int(pixels.x) / 2 - 1, int(pixels.y))
		view.msaa_3d = Viewport.MSAA_2X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_root.add_child(view)
		var camera := Camera3D.new()
		camera.fov = 30.0
		view.add_child(camera)
		_cameras.append(camera)
		var frame := TextureRect.new()
		frame.texture = view.get_texture()
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.position = Vector2(canvas.x * 0.5 * index, 0.0)
		frame.size = Vector2(canvas.x * 0.5 - 2.0, canvas.y)
		_root.add_child(frame)


func _build_floor() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = "shader_type spatial; varying vec3 at;" \
		+ " void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }" \
		+ " void fragment() { vec2 g = abs(fract(at.xz * 2.0) - 0.5);" \
		+ " float l = smoothstep(0.475, 0.49, max(g.x, g.y));" \
		+ " ALBEDO = mix(vec3(0.42, 0.43, 0.42), vec3(0.24), l); ROUGHNESS = 0.95; }"
	_box(_root, Vector3(0.0, -0.5, 0.0), Vector3(160.0, 1.0, 160.0), Vector3.ZERO, paint)
	_props = Node3D.new()
	_root.add_child(_props)


func _box(parent: Node, at: Vector3, size: Vector3, turn: Vector3, paint: Material) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = size
	mesh.material_override = paint
	body.add_child(mesh)
	body.position = at
	body.rotation = turn
	parent.add_child(body)


## 한 프레임 나아간다. 다 찍었으면 참.
func advance() -> bool:
	if _cameras.is_empty():
		_split_screen()
	if _now >= 0 and _frame > 0 and (_frame - 1) % _every == 0:
		_save()
	var length := 0 if _now < 0 else roundi(float(SCENES[_names[_now]][0]) / TICK)
	if _now < 0 or _frame >= length:
		_now += 1
		if _now >= _names.size():
			return true
		_frame = -40
		_set_up(_names[_now])
	_frame += 1
	var since := maxf(_frame * TICK, 0.0)
	var scene: Array = SCENES[_names[_now]]
	for index in 2:
		callv(scene[2], [_people[index], index, since] + (scene[3] as Array))
		_follow(index)
	return false


func _save() -> void:
	var folder := "%s/seq_%s" % [_out, _names[_now]]
	DirAccess.make_dir_recursive_absolute(folder)
	var picture := _root.get_viewport().get_texture().get_image()
	picture.save_png("%s/%04d.png" % [folder, (_frame - 1) / _every + 1])


func wants_picture() -> bool:
	return _frame >= 0 and _frame % _every == 0


func _set_up(name: String) -> void:
	for child in _props.get_children():
		child.free()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.5, 0.47, 0.43)
	for index in 2:
		var person := _people[index]
		var turn := _facing(index)
		person.set_pose(false, true)
		person._stand_up()
		person.position = PLACES[index]
		person.rotation.y = turn
		person.set_color(UiStyle.cloth(-1 if index == 0 else 1))
		person.set_weapon(SCENES[name][1])
		person.pitch = 0.0
		person.aiming = false
		person.set_reloading(false)
		person._has_last = false
		# 등 뒤의 벽, 비탈, 계단.
		var frame := Transform3D(Basis(Vector3.UP, turn), PLACES[index])
		var put := func(at: Vector3, size: Vector3, lean: float) -> void:
			var place := frame * at
			_box(_props, place, size, Vector3(lean, turn, 0.0), paint)
		if name == "fall_wall":
			put.call(Vector3(0.0, 1.0, 0.95), Vector3(3.0, 2.0, 0.2), 0.0)
		elif name == "fall_slope":
			put.call(Vector3(0.0, -0.02, 2.05), Vector3(3.0, 1.0, 4.2), -0.38)
		elif name == "fall_step":
			for step in 4:
				put.call(Vector3(0.0, 0.09 + step * 0.18, 1.75 + step * 0.3),
					Vector3(2.4, 0.18 + step * 0.36, 2.0), 0.0)


## 옆모습은 화면 왼쪽을, 앞모습은 카메라 쪽에서 조금 비껴 본다.
func _facing(index: int) -> float:
	return PI * 0.5 if index == 0 else PI + 0.35


func _follow(index: int) -> void:
	# 쓰러지는 몸은 자리를 벗어나므로 골반을 따라간다.
	var skeleton: Skeleton3D = _people[index]._skeleton
	var hips := skeleton.global_transform * skeleton.get_bone_global_pose(
		skeleton.find_bone("Hips")).origin
	var at := Vector3(hips.x, LOOK_AT, hips.z)
	_cameras[index].look_at_from_position(at + Vector3(0.0, 0.35, AWAY), at)


func _move(person: RemoteAvatar, local: Vector2) -> void:
	person.position += person.global_transform.basis * Vector3(local.x, 0.0, local.y) * TICK


func _go(
	person: RemoteAvatar, _index: int, _since: float, local: Vector2, aiming: bool, low: bool
) -> void:
	person.aiming = aiming
	person.set_pose(low, true)
	_move(person, local)


func _weave(person: RemoteAvatar, _index: int, since: float, speed: float) -> void:
	_move(person, Vector2(speed * clampf((0.9 - since) * 8.0, -1.0, 1.0), 0.0))


func _dash(person: RemoteAvatar, _index: int, since: float, speed: float) -> void:
	var share := clampf((since - 0.4) * 9.0, 0.0, 1.0) * clampf((1.5 - since) * 9.0, 0.0, 1.0)
	_move(person, Vector2(0.0, -speed * share))


func _turn(person: RemoteAvatar, index: int, since: float) -> void:
	person.aiming = true
	person.rotation.y = _facing(index) + PI * smoothstep(0.3, 1.5, since)


func _leap(person: RemoteAvatar, _index: int, since: float) -> void:
	var up := maxf(since - 0.3, 0.0)
	person.position.y = maxf(5.0 * up - 9.0 * up * up, 0.0)
	_move(person, Vector2(0.0, -4.0))


func _shoot(person: RemoteAvatar, _index: int, since: float, every: float) -> void:
	person.aiming = true
	if since > 0.25 and since < 1.3 and fmod(since - 0.25, every) < TICK * 0.99:
		person.play_shot()


func _load(person: RemoteAvatar, _index: int, since: float) -> void:
	person.set_reloading(since > 0.1 and since < float(SCENES[_names[_now]][0]) - 0.5)


func _hurt(person: RemoteAvatar, _index: int, since: float) -> void:
	person.aiming = true
	for hit in 4:
		if absf(since - 0.2 - hit * 0.55) < TICK * 0.5:
			var push: Vector3 = [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD][hit]
			person.hit_from(person.global_transform.basis * push, false, false)


func _die(
	person: RemoteAvatar, _index: int, since: float, push: Vector3, headshot: bool, speed: float
) -> void:
	person.aiming = speed == 0.0
	if since <= 0.2:
		_move(person, Vector2(0.0, -speed))
	elif person.alive:
		person.hit_from(person.global_transform.basis * push, headshot, true)
		person.set_pose(false, false)
