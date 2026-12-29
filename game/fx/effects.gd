extends RefCounted
## 총구 화염, 예광탄, 탄착, 피안개, 폭발, 탄피 같은 짧은 시각 효과의 모양을 정한다.
## 조각을 그리는 일은 game/fx/fx_hub.gd가 한꺼번에 하고, 여기서는 무엇을 얼마나 뿌릴지만 고른다.
## 화면이 없는 서버에서는 아무것도 하지 않는다.

const WorldSound := preload("res://game/audio/world_sound.gd")
const FxHub := preload("res://game/fx/fx_hub.gd")
const ImpactKinds := preload("res://game/fx/impact_kinds.gd")
const TRACER_SPEED := 260.0
const TRACER_LENGTH := 9.0
const HOLE_TIME := 14.0
const SCORCH_TIME := 25.0
## 폭발의 연기: 흙이 섞인 갈색 회색. 불꽃이 꺼진 뒤의 색이라 검지 않다.
const SMOKE_COLOR := Color(0.62, 0.56, 0.50)
## 터진 자리에 깔리는 옅은 재.
const ASH := Color(0.80, 0.77, 0.72)
## 불덩이의 네 갈래(위로 하나, 옆으로 셋)가 뻗는 정도. 끝의 0은 가운데에 남는 덩이다.
const LOBES: Array[float] = [0.85, 0.9, 0.35, 0.6, 0.0]
## 튀어 나가는 잔해가 끌고 가는 연기: 줄기 수, 줄기마다의 덩이 수, 덩이 사이의 시간(초).
const TRAILS := 6
const TRAIL_PUFFS := 13
const TRAIL_STEP := 0.030
const GROUND_LAYER := 1
## 카메라에서 이 거리(m) 안의 총구는 내 총이다. 시야각이 PLAIN_FOV보다 좁으면 배율 있는 조준경이다.
const OWN_MUZZLE := 3.0
const PLAIN_FOV := 45.0

static var _flash_meshes: Array[ArrayMesh] = []
static var _flash_material: ShaderMaterial
static var _brass_material: StandardMaterial3D


## 총구 화염: 총구를 마주 보는 별 한 장과 총열을 따라 뻗는 불길 두 장. 쏠 때마다 show_flash로
## 네 가지 모양과 각도를 바꾼다. size는 배율(다른 병사의 총은 멀리서 보이게 키운다).
static func muzzle_flash(size := 1.0) -> Node3D:
	if _flash_material == null:
		_flash_material = ShaderMaterial.new()
		_flash_material.shader = load(FxHub.SHADERS + "flash.gdshader")
		_flash_material.set_shader_parameter("atlas", load(FxHub.ATLAS))
		for variant in 4:
			_flash_meshes.append(_flash_mesh(variant))
	var root := MeshInstance3D.new()
	root.mesh = _flash_meshes[0]
	root.material_override = _flash_material
	root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.set_meta("size", size)
	root.visible = false
	return root


static func show_flash(flash: Node3D) -> void:
	flash.visible = true
	flash.rotation.z = randf() * TAU
	flash.scale = Vector3.ONE * randf_range(0.8, 1.2) * float(flash.get_meta("size", 1.0))
	(flash as MeshInstance3D).mesh = _flash_meshes.pick_random()
	var hub: FxHub = FxHub.of(flash)
	if hub == null:
		return
	var at := flash.global_position
	# 배율 높은 조준경으로는 제 총구의 화염도 그만큼 커져 표적을 덮는다. 눈에 보이는 크기를 되돌린다.
	var eye := flash.get_viewport().get_camera_3d()
	if eye != null and eye.global_position.distance_to(at) < OWN_MUZZLE:
		flash.scale *= clampf(eye.fov / PLAIN_FOV, 0.3, 1.0)
	var ahead := -flash.global_basis.z.normalized()
	hub.light(at + ahead * 0.3, 4.5, 0.07)
	# 총구에 잠깐 남는 옅은 연기.
	hub.emit(
		at + ahead * 0.06, ahead * 1.3 + Vector3.UP * 0.35, Vector2(0.02, randf_range(0.35, 0.55)),
		Vector2(0.05, 0.3), Vector2i(FxHub.SMOKE, 8), Color(0.8, 0.8, 0.8, 0.22),
		Vector3(0.0, 5.0, randf_range(-1.0, 1.0))
	)


## 총구에서 탄착점까지 날아가는 빛줄기.
static func tracer(parent: Node, from: Vector3, to: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub != null and from.distance_to(to) > 2.0:
		hub.streak(from, to, TRACER_SPEED, TRACER_LENGTH)


## 탄착: 맞은 표면에 맞는 탄흔, 먼지, 불꽃, 파편과 소리(kind가 비면 맵의 배치에서 찾는다).
## 내 총알과 다른 사람의 총알이 함께 쓴다. 노드는 만들지 않는다.
static func impact(parent: Node, point: Vector3, normal: Vector3, kind := "") -> void:
	WorldSound.impact(parent, point)
	var hub: FxHub = FxHub.of(parent)
	if hub == null:
		return
	if kind.is_empty():
		kind = surface_at(parent, point, normal)
	var look: Dictionary = ImpactKinds.LOOKS[ImpactKinds.family(kind)]
	var color := ImpactKinds.dust_color(kind)
	hub.mark(
		point, normal, float(look["size"]) * randf_range(0.85, 1.25),
		int(look["hole"][0]) + randi() % int(look["hole"][1]), HOLE_TIME, color,
		randf_range(-0.3, 0.3) if ImpactKinds.family(kind) == "wood" else randf() * TAU
	)
	var share := 0.5 if hub.is_low() else 1.0
	var out := point + normal * 0.05
	for index in ceili(int(look["dust"][0]) * share):
		var size := float(look["dust"][1]) * randf_range(0.7, 1.3)
		hub.emit(
			out, normal * randf_range(1.2, 3.4) + _scatter(0.9), Vector2(0.0, randf_range(0.35, 0.8)),
			Vector2(size * 0.25, size), Vector2i(FxHub.SMOKE, 8),
			Color(color, float(look["dust"][2]) * randf_range(0.6, 1.0)),
			Vector3(0.6, 6.0, randf_range(-2.0, 2.0))
		)
	for index in ceili(int(look["sparks"]) * share):
		hub.emit(
			out, normal * randf_range(2.0, 7.0) + _scatter(4.0), Vector2(0.0, randf_range(0.1, 0.28)),
			Vector2(0.03, 0.012), Vector2i(FxHub.SPARK, 1), Color(1.0, 1.0, 1.0, 1.0),
			Vector3(9.8, 1.5, FxHub.STRETCH + 5.0), 1.3
		)
	for index in ceili(int(look["chunks"][0]) * share):
		var bit := float(look["chunks"][2]) * randf_range(0.6, 1.4)
		hub.emit(
			out, normal * randf_range(1.5, 4.0) + _scatter(1.6), Vector2(0.0, randf_range(0.35, 0.6)),
			Vector2(bit, bit * 0.8), Vector2i(int(look["chunks"][1]) + randi() % 2, 1),
			Color(color.darkened(0.15), 1.0), Vector3(9.8, 0.4, randf_range(-14.0, 14.0))
		)


## 그 자리의 표면 종류(game/world/surfaces.gd의 KINDS 이름). 맵의 배치 상자와 바닥 재질에서 찾는다.
static func surface_at(parent: Node, point: Vector3, normal: Vector3) -> String:
	var map := parent.get_tree().get_first_node_in_group(&"arena")
	if map == null:
		return ""
	var kind := ImpactKinds.kind_at(map.get("layout_boxes"), point - normal * 0.02)
	if kind.is_empty():
		var floor_mesh := map.get_node_or_null("Floor/Mesh") as MeshInstance3D
		if floor_mesh != null and floor_mesh.material_override != null:
			kind = str(floor_mesh.material_override.get_meta("kind", ""))
	return kind


## 사람에게 맞았을 때: 짧은 피안개와 떨어지는 방울.
static func hit_puff(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub == null:
		return
	for index in 3:
		hub.emit(
			point, _scatter(1.1) + Vector3.UP * 0.4, Vector2(index * 0.02, randf_range(0.28, 0.42)),
			Vector2(0.1, randf_range(0.34, 0.5)), Vector2i(FxHub.BLOOD, 4),
			Color(0.5, 0.05, 0.04, 0.85), Vector3(2.0, 5.0, randf_range(-2.0, 2.0))
		)
	for index in 4:
		hub.emit(
			point, _scatter(2.2) + Vector3.UP * 0.8, Vector2(0.0, randf_range(0.3, 0.5)),
			Vector2(0.05, 0.03), Vector2i(FxHub.CHUNK, 1), Color(0.36, 0.02, 0.02, 0.9),
			Vector3(9.8, 0.5, FxHub.STRETCH + 1.8)
		)


## 섬광탄: 작고 흰 속에서 길고 가는 살이 뻗고, 푸르스름한 빛이 번졌다가 연기 고리와 불티를 남긴다.
static func flash_burst(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub == null:
		return
	var share := 0.5 if hub.is_low() else 1.0
	var at := point + Vector3.UP * 0.4
	var puffs := ceili(14 * share)
	for index in puffs:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf() * 0.6) / puffs)
		hub.emit(
			at + way * 0.3, way * randf_range(6.0, 7.5) + Vector3.UP * randf_range(-0.2, 0.5),
			Vector2(0.02, randf_range(0.7, 1.2)), Vector2(0.35, randf_range(1.0, 1.5)),
			Vector2i(FxHub.SMOKE, 8), Color(0.93, 0.95, 1.0, 0.42),
			Vector3(-0.2, 4.2, randf_range(-0.6, 0.6))
		)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.3), Vector2(0.8, 7.0), Vector2i(FxHub.RING, 1),
		Color(0.95, 0.97, 1.0, 0.30)
	)
	for index in ceili(26 * share):
		hub.emit(
			at, _scatter(13.0) + Vector3.UP * 1.5, Vector2(0.0, randf_range(0.25, 0.7)),
			Vector2(0.055, 0.015), Vector2i(FxHub.SPARK, 1), Color.WHITE,
			Vector3(9.0, 1.8, FxHub.STRETCH + 7.0), -1.6
		)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.26), Vector2(6.5, 10.0), Vector2i(FxHub.GLOW, 1),
		Color(1.0, 1.0, 1.0, 0.9), Vector3.ZERO, -0.75
	)
	# 살이 겹치지 않게 조금 뒤에 하나 더 핀다(태어난 시각이 그림의 각도를 정한다).
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.17), Vector2(5.0, 10.0), Vector2i(FxHub.FLARE, FxHub.BIG),
		Color.WHITE, Vector3.ZERO, -1.0
	)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.025, 0.22), Vector2(3.0, 6.0), Vector2i(FxHub.FLARE, FxHub.BIG),
		Color(1.0, 1.0, 1.0, 0.8), Vector3.ZERO, -0.8
	)
	hub.light(at, 17.0, 0.16, true)


## 수류탄 폭발: 섬광, 불덩이, 불티, 파편, 피어오르는 연기, 바닥에 퍼지는 먼지와 그을음.
static func explosion(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub != null:
		_blast(parent, hub, point, 1.35)


## 공습 폭탄: 수류탄보다 훨씬 크고, 흙먼지 기둥이 솟고 땅을 따라 먼지 고리가 퍼진다.
static func bomb(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub == null:
		return
	var ground := _ground_below(parent, point)
	var color := ImpactKinds.dust_color(surface_at(parent, ground[0], Vector3.UP)).lerp(
		Color(0.62, 0.56, 0.48), 0.5)
	# 기둥은 땅에 박혀 위로만 자란다. 밑동이 떠오르면 공중에 잘린 자리가 보인다.
	for index in 2:
		hub.emit(
			ground[0], Vector3.ZERO, Vector2(0.03 + index * 0.08, randf_range(2.6, 3.4)),
			Vector2(5.0, 12.5 - index * 2.5), Vector2i(FxHub.COLUMN, FxHub.BIG),
			Color(color, 0.95), Vector3(0.0, 1.0, FxHub.UPRIGHT)
		)
	# 기둥이 서 있는 동안 밑동을 감싸고 도는 낮은 먼지.
	var skirt := 5 if hub.is_low() else 9
	for index in skirt:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf() * 0.5) / skirt)
		hub.emit(
			(ground[0] as Vector3) + way * randf_range(0.4, 1.4) + Vector3.UP * 0.7,
			way * randf_range(1.2, 2.4), Vector2(0.12, randf_range(3.2, 4.2)),
			Vector2(1.8, randf_range(3.4, 4.8)), Vector2i(FxHub.SMOKE, 8), Color(color, 0.8),
			Vector3(0.0, 1.6, randf_range(-0.25, 0.25))
		)
	_blast(parent, hub, point, 2.2)


static func _blast(parent: Node, hub: FxHub, point: Vector3, size: float) -> void:
	var share := 0.5 if hub.is_low() else 1.0
	# 불덩이가 바닥에 반쯤 묻히면 아래가 칼로 자른 듯 끊긴다. 조금 띄우고 위로 솟게 한다.
	var at := point + Vector3.UP * 0.75 * size
	var ground := _ground_below(parent, point)
	var color := ImpactKinds.dust_color(surface_at(parent, ground[0], Vector3.UP))
	# 뒤에 뿌린 것이 앞에 그려진다: 연기, 먼지, 불덩이, 섬광 차례.
	for index in ceili(9 * share):
		hub.emit(
			at + _scatter(0.5 * size), _scatter(1.6 * size) + Vector3.UP * randf_range(0.8, 2.6) * size,
			Vector2(randf_range(0.06, 0.2), randf_range(1.5, 2.6)),
			Vector2(0.9, randf_range(2.2, 3.4)) * size, Vector2i(FxHub.SMOKE, 8),
			Color(SMOKE_COLOR.darkened(randf_range(0.0, 0.3)), 0.85),
			Vector3(-0.35, 1.6, randf_range(-0.5, 0.5))
		)
	_trails(hub, at, size, share)
	if ground[1]:
		_ground_burst(hub, ground[0], color, size, share)
	# 불덩이는 공이 아니라 크기가 다른 네 갈래로 터진다: 하나는 위로, 셋은 옆으로. 다섯째 덩이는 속을 메운다.
	var spun := randf() * TAU
	for index in ceili(12 * share):
		var lobe := index % LOBES.size()
		var reach: float = LOBES[lobe]
		var way := Vector3.UP
		if lobe > 0:
			way = Vector3(1.0, 0.35, 0.0).rotated(Vector3.UP, spun + TAU * lobe / 3.0)
		hub.emit(
			at + way * 0.5 * reach * size + _scatter(0.3 * size),
			way * 5.2 * reach * size + _scatter(1.6 * size) + Vector3.UP * 1.8 * size,
			Vector2(randf_range(0.0, 0.05), randf_range(0.45, 0.85)),
			Vector2(0.75, lerpf(1.3, 2.3, reach) * randf_range(0.8, 1.2)) * size,
			Vector2i(FxHub.FIRE, 8), Color(0.36, 0.31, 0.27, 1.0),
			Vector3(-0.5, 5.0, randf_range(-1.0, 1.0)), 1.35
		)
	for index in ceili(18 * share):
		hub.emit(
			at, _scatter(13.0 * sqrt(size)) + Vector3.UP * 3.0, Vector2(0.0, randf_range(0.3, 0.75)),
			Vector2(0.09, 0.02) * size, Vector2i(FxHub.SPARK, 1), Color.WHITE,
			Vector3(12.0, 1.4, FxHub.STRETCH + 7.0), 1.3
		)
	# 둘레를 물들이는 불빛, 아주 밝은 속, 뾰족한 섬광.
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.34), Vector2(6.0, 9.0) * size, Vector2i(FxHub.GLOW, 1),
		Color(1.0, 1.0, 1.0, 0.55), Vector3.ZERO, 0.75
	)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.18), Vector2(2.2, 3.4) * size, Vector2i(FxHub.GLOW, 1),
		Color.WHITE, Vector3.ZERO, 2.4
	)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.13), Vector2(2.8, 5.4) * size,
		Vector2i(FxHub.STAR, FxHub.BIG), Color.WHITE, Vector3.ZERO, 1.5
	)
	hub.light(at, 14.0 * sqrt(size), 0.45)


## 잔해가 날아가며 끄는 연기 줄기. 줄기의 덩이는 저마다 그 시각의 자리에서 피어나고, 길을 따라 길게
## 늘어져 서로 겹친다(점점이 떨어져 보이지 않는다). 끝으로 갈수록 가늘고 먼저 사라진다.
static func _trails(hub: FxHub, at: Vector3, size: float, share: float) -> void:
	var count := ceili(TRAILS * share)
	for index in count:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf()) / count)
		var speed := (way * randf_range(3.5, 6.5) + Vector3.UP * randf_range(5.0, 8.5)) * sqrt(size)
		for puff in TRAIL_PUFFS:
			var time := 0.04 + puff * TRAIL_STEP
			var share_left := 1.0 - float(puff) / TRAIL_PUFFS
			var wide := (0.16 + 0.34 * share_left) * size
			var flying := speed + Vector3.DOWN * 9.8 * time
			hub.emit(
				at + speed * time + Vector3.DOWN * 4.9 * time * time, flying * 0.05,
				Vector2(time, 0.38 + 0.5 * share_left + randf_range(0.0, 0.12)),
				Vector2(wide * 0.55, wide), Vector2i(FxHub.SMOKE, 8),
				Color(SMOKE_COLOR, 0.35 + 0.35 * share_left), Vector3(0.0, 2.0, FxHub.STRETCH + 2.1)
			)
		hub.emit(
			at, speed, Vector2(0.0, 0.05 + TRAIL_PUFFS * TRAIL_STEP), Vector2(0.16, 0.05) * size,
			Vector2i(FxHub.EMBER, 1), Color.WHITE, Vector3(9.8, 0.05, 0.0), 1.4
		)


## 땅에서 터졌을 때: 낮게 퍼지는 먼지, 튀는 파편, 그을음.
static func _ground_burst(
	hub: FxHub, at: Vector3, color: Color, size: float, share: float
) -> void:
	# 먼지는 바닥보다 밝고 흙빛이다: 검은 아스팔트 위에서도 퍼지는 것이 보인다.
	var dust := color.lerp(Color(0.68, 0.63, 0.56), 0.55)
	# 그을음 밑에 옅은 재를 먼저 깐다. 검은 아스팔트에서는 이 밝은 테두리로 터진 자리가 보인다.
	hub.mark(
		at, Vector3.UP, 4.4 * size * randf_range(0.9, 1.1), FxHub.CINDER, SCORCH_TIME,
		Color(color.lerp(ASH, 0.75), 0.5), randf() * TAU
	)
	hub.mark(
		at, Vector3.UP, 3.0 * size * randf_range(0.9, 1.1), FxHub.SCORCH, SCORCH_TIME,
		Color(0.75, 0.72, 0.68, 0.9), randf() * TAU, true
	)
	var count := ceili(12 * share)
	for index in count:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf()) / count)
		hub.emit(
			at + way * 0.4 * size + Vector3.UP * 0.25 * size, way * randf_range(5.0, 8.0) * size,
			Vector2(0.02, randf_range(0.7, 1.3)), Vector2(0.5, randf_range(1.2, 1.9)) * size,
			Vector2i(FxHub.SMOKE, 8), Color(dust, 0.6), Vector3(-0.2, 3.6, randf_range(-1.0, 1.0))
		)
	for index in ceili(10 * share):
		var bit := randf_range(0.05, 0.14) * size
		hub.emit(
			at + Vector3.UP * 0.2, _scatter(6.0 * sqrt(size)) + Vector3.UP * randf_range(4.0, 9.0),
			Vector2(0.0, randf_range(0.8, 1.4)), Vector2(bit, bit), Vector2i(FxHub.CHUNK + index % 3, 1),
			Color(color.darkened(0.35), 1.0), Vector3(13.0, 0.3, randf_range(-12.0, 12.0))
		)


## point 아래 가까운 땅: [자리, 1.5 m 안에 땅이 있는지].
static func _ground_below(parent: Node, point: Vector3) -> Array:
	var holder := parent as Node3D
	if holder == null:
		return [point, true]
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.3, point + Vector3.DOWN * 1.5, GROUND_LAYER
	)
	var hit := holder.get_world_3d().direct_space_state.intersect_ray(query)
	return [point, false] if hit.is_empty() else [hit["position"], true]


## 탄피 배출: 쏘는 동안만 emitting을 켜서 쓴다. 총 모델의 오른쪽 배출구에 붙인다.
static func shell_ejector() -> CPUParticles3D:
	if _brass_material == null:
		_brass_material = StandardMaterial3D.new()
		_brass_material.albedo_color = Color(0.5, 0.36, 0.16)
		_brass_material.metallic = 0.35
		_brass_material.roughness = 0.4
	var shell := CylinderMesh.new()
	shell.bottom_radius = 0.0045
	shell.top_radius = 0.0036
	shell.height = 0.024
	shell.radial_segments = 10
	shell.rings = 1
	shell.material = _brass_material
	var particles := CPUParticles3D.new()
	particles.mesh = shell
	particles.emitting = false
	particles.amount = 8
	particles.lifetime = 0.7
	particles.local_coords = false
	particles.direction = Vector3(1.0, 0.7, 0.2)
	particles.spread = 14.0
	particles.initial_velocity_min = 1.4
	particles.initial_velocity_max = 2.1
	particles.particle_flag_rotate_y = true
	particles.angle_min = -180.0
	particles.angle_max = 180.0
	particles.angular_velocity_min = -720.0
	particles.angular_velocity_max = 720.0
	particles.gravity = Vector3(0.0, -9.8, 0.0)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


## 한쪽으로 치우치지 않은 무작위 방향, 길이는 reach까지.
static func _scatter(reach: float) -> Vector3:
	var way := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	return way.normalized() * reach * randf_range(0.35, 1.0)


## 총구 화염 메시 하나: variant에 따라 별과 불길의 그림이 다르다. 총구는 원점, 앞은 -Z.
static func _flash_mesh(variant: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_flash_plate(tool, FxHub.FLASH + variant, Vector3(0.0, 0.0, -0.05),
		Vector3.RIGHT * 0.20, Vector3.UP * 0.20)
	for turn in 2:
		var across := Vector3.UP.rotated(Vector3.FORWARD, turn * PI * 0.5) * 0.12
		_flash_plate(tool, FxHub.FLASH_SIDE + (variant + turn) % 4, Vector3(0.0, 0.0, -0.22),
			Vector3.FORWARD * 0.25, across)
	return tool.commit()


## 그림 한 칸을 입힌 사각형. right 쪽이 그림의 오른쪽이다.
static func _flash_plate(
	tool: SurfaceTool, cell: int, center: Vector3, right: Vector3, up: Vector3
) -> void:
	var from := Vector2(cell % 8, cell / 8) / 8.0
	for corner: Vector2 in [
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
	]:
		tool.set_uv(from + (corner * 0.96 + Vector2.ONE * 0.02) / 8.0)
		tool.add_vertex(center + right * (corner.x * 2.0 - 1.0) - up * (corner.y * 2.0 - 1.0))
