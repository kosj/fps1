extends RefCounted
## 총구 화염, 예광탄, 탄착, 피안개, 폭발 같은 짧은 시각 효과의 모양을 정한다.
## 조각을 그리는 일은 game/fx/fx_hub.gd가 한꺼번에 하고, 여기서는 무엇을 얼마나 뿌릴지만 고른다.
## 화면이 없는 서버에서는 아무것도 하지 않는다.

const WorldSound := preload("res://game/audio/world_sound.gd")
const FxHub := preload("res://game/fx/fx_hub.gd")
const ImpactKinds := preload("res://game/fx/impact_kinds.gd")
const MuzzleFlash := preload("res://game/fx/muzzle_flash.gd")
const TRACER_SPEED := 260.0
const TRACER_LENGTH := 9.0
const HOLE_TIME := 14.0
const SCORCH_TIME := 25.0
## 폭발의 연기: 그을음이 섞인 어두운 회색. 흩어지며 하늘빛이 스며 밝아진다.
const SOOT := Color(0.42, 0.39, 0.36)
## 폭발 그림의 폭(m): 처음과 끝(fx_light.py의 --from, --to의 0.64배).
const BLAST_SIZE := Vector2(2.5, 4.9)
## 터진 자리에 깔리는 옅은 재.
const ASH := Color(0.80, 0.77, 0.72)
## 튀어 나가는 잔해가 끌고 가는 연기: 줄기 수, 줄기마다의 덩이 수, 덩이 사이의 시간(초).
const TRAILS := 4
const TRAIL_PUFFS := 6
const TRAIL_STEP := 0.045
const GROUND_LAYER := 1
## 벗겨진 쇠. 칠한 철판의 탄흔은 둘레의 칠이 아니라 이 색이다.
const BARE_METAL := Color(0.60, 0.59, 0.57)
## 표면을 이만큼 넘게 마주 보면(시선과 법선의 내적) 먼지를 위에서 본 그림으로 바꾼다.
const HEAD_ON := 0.80
## 카메라에서 이 거리(m) 안의 총구는 내 총이다. 시야각이 PLAIN_FOV보다 좁으면 배율 있는 조준경이다.
const OWN_MUZZLE := 3.0
const PLAIN_FOV := 45.0
## 시야각이 이보다 좁으면 화면을 다 덮는 배율 조준경이다(side_glow.gd의 SCOPE_FOV와 같다).
const SCOPE_FOV := 35.0


## 총구 화염(game/fx/muzzle_flash.gd). 쏠 때마다 show_flash로 켠다. size는 배율(다른 병사의 총은 멀리서 보이게
## 키운다), data는 그 총.
static func muzzle_flash(size := 1.0, data: Resource = null) -> MuzzleFlash:
	return MuzzleFlash.new(size, data)


static func show_flash(flash: MuzzleFlash) -> void:
	var hub: FxHub = FxHub.of(flash)
	if hub == null:
		flash.fire()
		return
	var at := flash.global_position
	var eye := flash.get_viewport().get_camera_3d()
	var own := eye != null and eye.global_position.distance_to(at) < OWN_MUZZLE
	flash.fire(own and eye.fov < SCOPE_FOV)
	# 배율 높은 조준경으로는 제 총구의 화염도 그만큼 커져 표적을 덮는다. 눈에 보이는 크기를 되돌린다.
	if own:
		flash.scale *= clampf(eye.fov / PLAIN_FOV, 0.3, 1.0)
	var ahead := -flash.global_basis.z.normalized()
	hub.light(at + ahead * 0.3, 4.5, 0.07)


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
	var family := ImpactKinds.family(kind)
	var look: Dictionary = ImpactKinds.LOOKS[family]
	var color := ImpactKinds.dust_color(kind)
	hub.mark(
		point, normal, float(look["size"]) * randf_range(0.85, 1.25),
		(look["hole"] as Array).pick_random(), HOLE_TIME, BARE_METAL if family == "metal" else color,
		randf_range(-0.3, 0.3) if family == "wood" else randf() * TAU
	)
	_dust(hub, point, normal, look, color)
	var share := 0.5 if hub.is_low() else 1.0
	var out := point + normal * 0.03
	if int(look["sparks"]) > 0:
		hub.emit(
			out, Vector3.ZERO, Vector2(0.0, 0.05), Vector2(0.07, 0.17), Vector2i(FxHub.GLOW, 1),
			Color.WHITE, Vector3.ZERO, 0.9
		)
	for index in ceili(int(look["sparks"]) * share):
		# 몇은 빠르고 짧게, 몇은 느리고 길게 포물선을 그린다.
		var slow := index % 3 == 0
		hub.emit(
			out, normal * randf_range(1.0, 4.5) + _scatter(2.6 if slow else 7.0),
			Vector2(0.0, randf_range(0.35, 0.6) if slow else randf_range(0.07, 0.2)),
			Vector2(0.018 if slow else 0.026, 0.008), Vector2i(FxHub.SPARK, 1), Color.WHITE,
			Vector3(9.8, 1.2, FxHub.STRETCH + (3.5 if slow else 7.0)), 1.3
		)
	for index in ceili(int(look["chunks"][0]) * share):
		var bit := float(look["chunks"][2]) * randf_range(0.45, 1.5)
		hub.emit(
			out, normal * randf_range(1.2, 4.6) + _scatter(1.9) + Vector3.UP * 0.5,
			Vector2(0.0, randf_range(0.45, 0.9)), Vector2(bit, bit),
			Vector2i(int(look["chunks"][1]) + randi() % (1 if family == "snow" else 2), 1),
			Color(color.lightened(randf_range(0.0, 0.35)), 1.0),
			Vector3(9.8, 0.25, randf_range(-16.0, 16.0))
		)


## 맞은 자리에서 터져 나오는 먼지. 옆에서 보면 표면에서 솟는 기둥을, 마주 보면 둘레로 퍼지는 것을 그린다.
static func _dust(
	hub: FxHub, point: Vector3, normal: Vector3, look: Dictionary, color: Color
) -> void:
	var size := float(look["dust"][0]) * randf_range(0.8, 1.2)
	var life := float(look["dust"][2]) * randf_range(0.85, 1.2)
	var eye := hub.get_viewport().get_camera_3d()
	var facing := 0.0 if eye == null else absf(
		(eye.global_position - point).normalized().dot(normal))
	var tint := Color(color, float(look["dust"][1]) * randf_range(0.8, 1.0))
	if facing < HEAD_ON:
		hub.volume(
			point, normal * 0.02, Vector2(0.0, life), Vector2(0.50, 0.92) * size, FxHub.DUST, tint,
			Vector3(0.0, 1.0, FxHub.ALONG * (1 + randi() % 2))
		)
	else:
		hub.volume(
			point + normal * 0.06 * size, normal * 0.5 * size, Vector2(0.0, life),
			Vector2(0.52, 0.92) * size, FxHub.DUST_TOP, tint, Vector3(0.0, 3.0, 0.0)
		)
	if hub.is_low() or float(look["haze"][0]) <= 0.0:
		return
	hub.volume(
		point + normal * 0.12, normal * 0.5 + _scatter(0.15), Vector2(0.06, randf_range(1.0, 1.6)),
		Vector2(0.35, 1.0) * float(look["haze"][0]), FxHub.PUFF,
		Color(color, float(look["haze"][1])), Vector3(0.05, 2.5, randf_range(-0.4, 0.4))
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


## 섬광탄: 눈부신 흰 섬광이 한순간 터지고, 마그네슘 불티가 사방으로 튀고, 옅은 흰 연기가 남는다.
static func flash_burst(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub == null:
		return
	var share := 0.5 if hub.is_low() else 1.0
	var at := point + Vector3.UP * 0.4
	var puffs := ceili(9 * share)
	for index in puffs:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf() * 0.6) / puffs)
		hub.volume(
			at + way * 0.25, way * randf_range(3.2, 5.0) + Vector3.UP * randf_range(-0.1, 0.9),
			Vector2(0.02, randf_range(1.5, 2.6)), Vector2(0.45, randf_range(1.2, 1.9)),
			FxHub.PUFF, Color(0.90, 0.91, 0.93, 0.55), Vector3(-0.12, 3.4, randf_range(-0.5, 0.5))
		)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.16), Vector2(0.8, 6.5), Vector2i(FxHub.RING, 1),
		Color(0.95, 0.97, 1.0, 0.16)
	)
	for index in ceili(34 * share):
		var slow := index % 3 == 0
		hub.emit(
			at, _scatter(6.0 if slow else 15.0) + Vector3.UP * 1.8,
			Vector2(0.0, randf_range(0.6, 1.1) if slow else randf_range(0.18, 0.5)),
			Vector2(0.045, 0.022), Vector2i(FxHub.SPARK, 1), Color.WHITE,
			Vector3(9.0, 1.8, FxHub.STRETCH + (4.0 if slow else 7.0)), -1.6
		)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.20), Vector2(6.0, 9.0), Vector2i(FxHub.GLOW, 1),
		Color(1.0, 1.0, 1.0, 0.75), Vector3.ZERO, -0.7
	)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.10), Vector2(2.4, 4.4), Vector2i(FxHub.GLOW, 1),
		Color.WHITE, Vector3.ZERO, -2.6
	)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.07), Vector2(3.0, 6.0), Vector2i(FxHub.FLARE, FxHub.BIG),
		Color(1.0, 1.0, 1.0, 0.7), Vector3.ZERO, -0.8
	)
	hub.light(at, 17.0, 0.16, true)


## 수류탄 폭발: 섬광, 검은 연기로 식는 불덩이, 땅을 따라 퍼지는 먼지, 불티와 파편, 그을음.
static func explosion(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub != null:
		_blast(parent, hub, point, 1.2)


## 공습 폭탄: 수류탄보다 훨씬 크고, 흙이 여러 줄기로 솟구쳤다가 무너지며 퍼진다.
static func bomb(parent: Node, point: Vector3) -> void:
	var hub: FxHub = FxHub.of(parent)
	if hub == null:
		return
	var ground := _ground_below(parent, point)
	var color := ImpactKinds.dust_color(surface_at(parent, ground[0], Vector3.UP)).lerp(
		Color(0.50, 0.44, 0.37), 0.6)
	for index in 1 if hub.is_low() else 2:
		hub.volume(
			(ground[0] as Vector3) + _scatter(0.8) * Vector3(1.0, 0.0, 1.0), Vector3.ZERO,
			Vector2(0.03 + index * 0.05, randf_range(3.8, 4.6)),
			Vector2(3.2, 10.5) * (1.12 - index * 0.25), FxHub.DIRT, Color(color, 0.97),
			Vector3(0.0, 1.0, FxHub.STAND * (1 + (index + randi()) % 2)), 0.0
		)
	_blast(parent, hub, point, 2.1)


## 뒤에 뿌린 것이 앞에 그려진다: 뒤쪽 불덩이, 땅의 먼지, 앞쪽 불덩이, 남는 연기 차례.
static func _blast(parent: Node, hub: FxHub, point: Vector3, size: float) -> void:
	var share := 0.5 if hub.is_low() else 1.0
	var at := point + Vector3.UP * 0.6 * size
	var ground := _ground_below(parent, point)
	var foot: Vector3 = ground[0] if ground[1] else point + Vector3.DOWN * 0.45 * size
	var side := randi() % 2
	if not hub.is_low():
		hub.volume(
			foot + _scatter(0.55 * size) * Vector3(1.0, 0.0, 1.0), Vector3.ZERO,
			Vector2(0.03, randf_range(2.7, 3.3)), BLAST_SIZE * 0.78 * size, FxHub.BLAST,
			Color(SOOT, 0.95), Vector3(0.0, 1.0, FxHub.STAND * (2 - side)), 0.95
		)
	if ground[1]:
		var color := ImpactKinds.dust_color(surface_at(parent, foot, Vector3.UP))
		_ground_burst(hub, foot, color, size, share)
	hub.volume(
		foot, Vector3.ZERO, Vector2(0.0, randf_range(3.0, 3.5)), BLAST_SIZE * size, FxHub.BLAST,
		Color(SOOT, 1.0), Vector3(0.0, 1.0, FxHub.STAND * (1 + side)), 1.05
	)
	# 불이 꺼진 뒤에도 낮게 말리며 남는 연기.
	for index in ceili(5 * share):
		hub.volume(
			foot + _scatter(0.9 * size) * Vector3(1.0, 0.4, 1.0) + Vector3.UP * 0.7 * size,
			_scatter(0.5) + Vector3.UP * randf_range(0.4, 0.9),
			Vector2(randf_range(0.25, 0.6), randf_range(2.6, 4.0)),
			Vector2(1.1, randf_range(2.2, 3.0)) * size, FxHub.PUFF,
			Color(SOOT.lightened(randf_range(0.05, 0.25)), 0.42),
			Vector3(-0.10, 0.9, randf_range(-0.25, 0.25))
		)
	_debris(hub, at, size, share)
	for index in ceili(26 * share):
		var slow := index % 3 == 0
		hub.emit(
			at, _scatter((6.0 if slow else 15.0) * sqrt(size)) + Vector3.UP * (4.5 if slow else 2.5),
			Vector2(0.0, randf_range(0.9, 1.7) if slow else randf_range(0.15, 0.5)),
			Vector2(0.042 if slow else 0.062, 0.026) * size, Vector2i(FxHub.SPARK, 1), Color.WHITE,
			Vector3(9.8, 1.3, FxHub.STRETCH + (2.5 if slow else 7.0)), 1.3
		)
	# 충격파는 한두 화면만 스치고, 섬광은 둘레를 물들이고 바로 꺼진다.
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.11), Vector2(1.0, 8.0) * size, Vector2i(FxHub.RING, 1),
		Color(0.95, 0.95, 0.96, 0.15)
	)
	hub.emit(
		at, Vector3.ZERO, Vector2(0.0, 0.22), Vector2(4.5, 6.5) * size, Vector2i(FxHub.GLOW, 1),
		Color(1.0, 1.0, 1.0, 0.45), Vector3.ZERO, 0.65
	)
	hub.emit(
		at + Vector3.DOWN * 0.25 * size, Vector3.ZERO, Vector2(0.0, 0.055),
		Vector2(1.9, 3.0) * size, Vector2i(FxHub.GLOW, 1), Color.WHITE, Vector3.ZERO, 1.15
	)
	hub.light(at, 14.0 * sqrt(size), 0.45)


## 튀어 나가는 잔해와, 그 가운데 몇이 끄는 가는 연기. 연기는 저마다 그 시각의 자리에서 피어난다.
static func _debris(hub: FxHub, at: Vector3, size: float, share: float) -> void:
	for index in ceili(12 * share):
		var bit := randf_range(0.03, 0.10) * size
		hub.emit(
			at + Vector3.DOWN * 0.3, _scatter(6.5 * sqrt(size)) + Vector3.UP * randf_range(3.5, 9.0),
			Vector2(0.0, randf_range(0.9, 1.7)), Vector2(bit, bit), Vector2i(FxHub.CHUNK + index % 3, 1),
			Color(0.20, 0.18, 0.16, 1.0), Vector3(11.0, 0.3, randf_range(-14.0, 14.0))
		)
	if hub.is_low():
		return
	for index in TRAILS:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf()) / TRAILS)
		var speed := (way * randf_range(4.0, 8.0) + Vector3.UP * randf_range(5.0, 9.0)) * sqrt(size)
		for puff in TRAIL_PUFFS:
			var time := 0.05 + puff * TRAIL_STEP
			var left := 1.0 - float(puff) / TRAIL_PUFFS
			hub.volume(
				at + speed * time + Vector3.DOWN * 4.9 * time * time,
				(speed + Vector3.DOWN * 9.8 * time) * 0.08, Vector2(time, 0.55 + 0.9 * left),
				Vector2(0.14, 0.34 + 0.50 * left) * size, FxHub.PUFF,
				Color(SOOT.darkened(0.45), 0.42 * left + 0.08),
				Vector3(0.0, 2.0, randf_range(-0.5, 0.5))
			)


## 땅에서 터졌을 때: 낮게 퍼지는 먼지와 그을음.
static func _ground_burst(
	hub: FxHub, at: Vector3, color: Color, size: float, share: float
) -> void:
	# 먼지는 바닥보다 밝고 흙빛이다: 검은 아스팔트 위에서도 퍼지는 것이 보인다.
	var dust := color.lerp(Color(0.60, 0.55, 0.48), 0.5)
	# 그을음 밑에 옅은 재를 먼저 깐다. 검은 아스팔트에서는 이 밝은 테두리로 터진 자리가 보인다.
	hub.mark(
		at, Vector3.UP, 4.4 * size * randf_range(0.9, 1.1), FxHub.CINDER, SCORCH_TIME,
		Color(color.lerp(ASH, 0.75), 0.6), randf() * TAU
	)
	hub.mark(
		at, Vector3.UP, 3.0 * size * randf_range(0.9, 1.1), FxHub.SCORCH, SCORCH_TIME,
		Color(0.5, 0.48, 0.46, 1.0), randf() * TAU, true
	)
	var count := ceili(11 * share)
	for index in count:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (index + randf() * 0.8) / count)
		hub.volume(
			at + way * 0.5 * size + Vector3.UP * 0.40 * size,
			way * randf_range(4.5, 9.0) * size + Vector3.UP * randf_range(0.4, 1.8),
			Vector2(0.01, randf_range(1.6, 2.8)), Vector2(0.55, randf_range(1.5, 2.3)) * size,
			FxHub.PUFF, Color(dust, randf_range(0.45, 0.7)),
			Vector3(-0.03, 3.8, randf_range(-0.6, 0.6))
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


## 한쪽으로 치우치지 않은 무작위 방향, 길이는 reach까지.
static func _scatter(reach: float) -> Vector3:
	var way := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	return way.normalized() * reach * randf_range(0.35, 1.0)
