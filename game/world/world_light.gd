extends Node3D
## 맵 하나의 빛: 해 그림자 지도 두 장과 미리 구운 간접광을 모든 재질의 셰이더에 건넨다
## (game/world/shaders/world_light.gdshaderinc의 global uniform).
##
## - 맵 그림자: 움직이지 않는 구조물은 맵을 연 뒤 한 번만 그린다. 매 프레임 비용이 없어 휴대폰도 쓴다.
## - 병사 그림자: 카메라 둘레만 작은 지도로 매 프레임 그린다(저사양에서는 끈다. 발밑 그림자가 대신한다).
## - 웹은 그리고 있는 그림을 같은 셰이더가 붙들고 있기만 해도(읽지 않아도) 그 그리기를 버린다. 그래서 맵 지도는
##   다 그린 뒤에 건네고, 병사 지도는 옮겨 적은 사본을 건넨다.
## - 간접광: tools/lighting/bake_light.gd가 구운 maps/<맵>/<맵>_light.png. 배치가 바뀌어 낡았으면 쓰지 않는다.
##
## 메뉴 배경처럼 맵이 둘 떠 있으면 나중에 들어온 맵의 빛을 쓰고, 나가면 앞의 것으로 돌아간다.

const Settings := preload("res://game/core/settings.gd")
const Turned := preload("res://maps/turned.gd")
## 그림자 지도 카메라만 보는 층. 게임 카메라의 기본 cull_mask(1~20층) 밖이라 화면에는 영향이 없다.
const STATIC_LAYER := 1 << 20
const ACTOR_LAYER := 1 << 21
const STATIC_SIZE := 2048
const LOW_STATIC_SIZE := 1024
const ACTOR_SIZE := 1024
## 병사 그림자 지도가 덮는 넓이(m)와, 카메라 앞으로 밀어 두는 거리.
const ACTOR_SPAN := 44.0
const ACTOR_AHEAD := 15.0
## world_light.gdshaderinc의 SUN_RANGE와 같아야 한다.
const SUN_RANGE := 160.0
## 간접광 부피: 한 칸의 크기(m), 경기장 둘레의 여유(m), 높이 칸 수.
const VOXEL := 0.5
const VOLUME_MARGIN := 3.0
const VOLUME_LAYERS := 14

static var _stack: Array = []

var arena := Vector2(60.0, 80.0)
var layout_key := 0
## 간접광 부피가 시작하는 높이의 바닥(땅을 판 맵은 0보다 낮다).
var lowest := 0.0
## 튕긴 햇빛의 색과 세기(맵마다 바닥 색에 맞춘다).
var bounce := Color(0.5, 0.48, 0.44)

var _sun: DirectionalLight3D
var _volume: ImageTexture3D
var _static_view: SubViewport
## 맵 그림자 지도를 다 그렸는지. 그 전에는 그림자가 없는 흰 점을 대신 건넨다.
var _static_drawn := false
var _blank: ImageTexture
var _actor_view: SubViewport
var _actor_copy: SubViewport
var _actor_camera: Camera3D
var _sun_frame := Vector4.ZERO


## map의 해를 넘겨받아 켠다. size는 경기장 크기, key는 배치의 해시(layout_hash).
func setup(map: Node3D, size: Vector2, key: int) -> void:
	arena = size
	layout_key = key
	lowest = lowest_floor(map)
	_sun = map.get_node_or_null("Sun") as DirectionalLight3D
	_volume = _load_volume(map.scene_file_path)


func _ready() -> void:
	if _sun == null or DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_sun.shadow_enabled = false
	_build_static_view()
	if not Settings.low_graphics():
		_build_actor_view()
	set_process(_actor_view != null)
	_apply()


func _enter_tree() -> void:
	_stack.append(self)
	if is_node_ready():
		_apply()


func _exit_tree() -> void:
	_stack.erase(self)
	if _stack.is_empty():
		RenderingServer.global_shader_parameter_set("sun_frame", Vector4.ZERO)
		RenderingServer.global_shader_parameter_set("actor_frame", Vector4.ZERO)
		RenderingServer.global_shader_parameter_set("volume_scale", Vector3.ZERO)
	else:
		_stack.back().call("_apply")


func _process(_delta: float) -> void:
	if _stack.is_empty() or _stack.back() != self:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or _actor_camera == null:
		return
	var ahead := -camera.global_basis.z
	ahead.y = 0.0
	var at := camera.global_position + ahead.normalized() * ACTOR_AHEAD
	at.y = 1.0
	# 지도의 칸에 맞춰 움직여서, 걸을 때 그림자 가장자리가 떨리지 않게 한다.
	var axes := _sun.global_basis.orthonormalized()
	var cell := ACTOR_SPAN / ACTOR_SIZE
	var local := axes.inverse() * at
	local.x = snappedf(local.x, cell)
	local.y = snappedf(local.y, cell)
	at = axes * local
	_actor_camera.global_transform = Transform3D(axes, at + axes.z * SUN_RANGE * 0.5)
	RenderingServer.global_shader_parameter_set(
		"actor_frame", Vector4(at.x, at.y, at.z, ACTOR_SPAN)
	)


## 그림자를 드리우는 맵 메시로 등록한다(맵 그림자 지도에 한 번 그려진다).
static func cast_static(instance: GeometryInstance3D) -> void:
	instance.layers |= STATIC_LAYER


## 그림자를 드리우는 병사와 그 총.
static func cast_actor(instance: GeometryInstance3D) -> void:
	instance.layers |= ACTOR_LAYER


## 맵 구조물이 다 놓인 뒤 부른다: 다음 프레임에 맵 그림자를 한 번 그린다.
func redraw() -> void:
	if _static_view == null:
		return
	_static_drawn = false
	_apply_if_shown()
	_static_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if not RenderingServer.frame_post_draw.is_connected(_on_static_drawn):
		RenderingServer.frame_post_draw.connect(_on_static_drawn, CONNECT_ONE_SHOT)


func _on_static_drawn() -> void:
	_static_drawn = true
	_apply_if_shown()


func _apply_if_shown() -> void:
	if not _stack.is_empty() and _stack.back() == self:
		_apply()


## 배치(상자 목록)와 해의 방향으로 만든 값. 구운 간접광이 지금 배치의 것인지 확인한다.
static func layout_hash(boxes: Array, sun_back: Vector3) -> int:
	var text := "%.2f,%.2f,%.2f" % [sun_back.x, sun_back.y, sun_back.z]
	for box: Array in boxes:
		var center: Vector3 = box[0]
		var size: Vector3 = box[1]
		text += "|%.2f,%.2f,%.2f/%.2f,%.2f,%.2f" % [
			center.x, center.y, center.z, size.x, size.y, size.z
		]
		if Turned.yaw_of(box) != 0.0:
			text += "@%.1f" % Turned.yaw_of(box)
	return text.hash() & 0xffffff


static func volume_path(scene_path: String) -> String:
	return "%s/%s_light.png" % [scene_path.get_base_dir(), scene_path.get_file().get_basename()]


## 부피의 칸 수(x, 높이, z).
static func volume_cells(size: Vector2) -> Vector3i:
	return Vector3i(
		ceili((size.x + VOLUME_MARGIN * 2.0) / VOXEL), VOLUME_LAYERS,
		ceili((size.y + VOLUME_MARGIN * 2.0) / VOXEL)
	)


## 부피가 시작하는 모서리. 땅을 판 맵은 판 바닥(lowest, 0보다 낮다)부터 시작한다.
static func volume_origin(size: Vector2, lowest := 0.0) -> Vector3:
	var cells := volume_cells(size)
	var low := floorf(lowest / VOXEL) * VOXEL
	return Vector3(-cells.x * VOXEL * 0.5, low, -cells.z * VOXEL * 0.5)


## 맵에서 가장 낮은 바닥의 높이(땅을 파지 않은 맵은 0).
static func lowest_floor(map: Node) -> float:
	var deepest := 0.0
	for list: String in ["half_pits", "center_pits"]:
		var pits: Variant = map.get(list)
		for pit: Array in pits if pits is Array else []:
			deepest = maxf(deepest, float(pit[2]))
	return -deepest


## 구운 그림(높이 칸마다 위에서 내려다본 평면을 아래로 이어 붙인 것)을 3D 텍스처로 읽는다.
## 마지막 줄의 첫 점은 배치 해시다. 크기나 해시가 다르면 배치가 바뀐 것이라 쓰지 않는다.
func _load_volume(scene_path: String) -> ImageTexture3D:
	var path := volume_path(scene_path)
	if DisplayServer.get_name() == "headless" or not ResourceLoader.exists(path):
		return null
	var cells := volume_cells(arena)
	var image := (load(path) as Texture2D).get_image()
	image.convert(Image.FORMAT_RGBA8)
	if not is_current(image, arena, layout_key):
		push_warning("%s is out of date, bake it again (tools/lighting)" % path)
		return null
	var slices: Array[Image] = []
	for layer in cells.y:
		slices.append(image.get_region(Rect2i(0, layer * cells.z, cells.x, cells.z)))
	var volume := ImageTexture3D.new()
	volume.create(Image.FORMAT_RGBA8, cells.x, cells.z, cells.y, false, slices)
	return volume


## 구운 그림이 지금 경기장의 크기와 배치 해시에 맞는지. 맞지 않으면 다시 구워야 한다.
static func is_current(image: Image, size: Vector2, key: int) -> bool:
	var cells := volume_cells(size)
	if image.get_size() != Vector2i(cells.x, cells.z * cells.y + 1):
		return false
	return image.get_pixel(0, cells.z * cells.y).to_rgba32() >> 8 == key


func has_volume() -> bool:
	return _volume != null


func _build_static_view() -> void:
	var low := Settings.low_graphics()
	_static_view = _shadow_view(LOW_STATIC_SIZE if low else STATIC_SIZE, STATIC_LAYER)
	_static_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var white := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	_blank = ImageTexture.create_from_image(white)
	# 경기장 상자의 여덟 꼭짓점이 모두 들어가는 가장 작은 정사각형.
	var axes := _sun.global_basis.orthonormalized()
	var box := AABB()
	for index in 8:
		var corner := Vector3(
			(arena.x * 0.5 + 2.0) * (1.0 if index & 1 else -1.0),
			5.0 if index & 2 else -0.2,
			(arena.y * 0.5 + 2.0) * (1.0 if index & 4 else -1.0)
		)
		var local := axes.inverse() * corner
		box = AABB(local, Vector3.ZERO) if index == 0 else box.expand(local)
	var span := maxf(box.size.x, box.size.y)
	var center := axes * box.get_center()
	var camera := _static_view.get_child(0) as Camera3D
	camera.size = span
	camera.global_transform = Transform3D(axes, center + axes.z * SUN_RANGE * 0.5)
	_sun_frame = Vector4(center.x, center.y, center.z, span)


func _build_actor_view() -> void:
	_actor_view = _shadow_view(ACTOR_SIZE, ACTOR_LAYER)
	_actor_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_actor_camera = _actor_view.get_child(0) as Camera3D
	_actor_camera.size = ACTOR_SPAN
	# 형제 화면은 붙인 차례대로 그려진다: 같은 프레임에 병사 지도 다음, 게임 화면보다 먼저.
	_actor_copy = SubViewport.new()
	_actor_copy.size = _actor_view.size
	_actor_copy.disable_3d = true
	_actor_copy.gui_disable_input = true
	_actor_copy.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var page := Sprite2D.new()
	page.texture = _actor_view.get_texture()
	page.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	page.centered = false
	_actor_copy.add_child(page)
	add_child(_actor_copy)


## 해 쪽에서 직교 투영으로 내려다보며 깊이를 색으로 담는 화면.
func _shadow_view(size: int, layer: int) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(size, size)
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.positional_shadow_atlas_size = 0
	view.gui_disable_input = true
	var plain := Environment.new()
	plain.background_mode = Environment.BG_COLOR
	plain.background_color = Color.WHITE
	plain.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	plain.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	plain.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = SUN_RANGE
	camera.cull_mask = layer
	camera.environment = plain
	view.add_child(camera)
	add_child(view)
	camera.current = true
	return view


## 공기 중의 흰 물체(연기, 먼지)가 받는 밝기(sRGB): 해의 절반과 하늘빛.
func _air_light() -> Vector3:
	var holder := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	var ambient := holder.environment.ambient_light_energy if holder != null else 1.0
	var color := _sun.light_color.srgb_to_linear() * _sun.light_energy * 0.42
	color += Color(0.5, 0.55, 0.62) * ambient * 0.55
	color = color.linear_to_srgb()
	return Vector3(minf(color.r, 1.1), minf(color.g, 1.1), minf(color.b, 1.1))


func _apply() -> void:
	if _static_view == null:
		return
	var axes := _sun.global_basis.orthonormalized()
	var values := {
		"sun_right": axes.x, "sun_up": axes.y, "sun_back": axes.z, "sun_frame": _sun_frame,
		"sun_map": (_static_view.get_texture() if _static_drawn else _blank).get_rid(),
		"bounce_light": Vector3(bounce.r, bounce.g, bounce.b),
		"actor_frame": Vector4.ZERO, "air_light": _air_light(),
	}
	if _actor_view != null:
		values["actor_map"] = _actor_copy.get_texture().get_rid()
	var cells := volume_cells(arena)
	values["volume_scale"] = Vector3.ZERO
	if _volume != null:
		values["light_volume"] = _volume.get_rid()
		values["volume_origin"] = volume_origin(arena, lowest)
		values["volume_scale"] = Vector3.ONE / (Vector3(cells) * VOXEL)
	for key: String in values:
		RenderingServer.global_shader_parameter_set(key, values[key])
