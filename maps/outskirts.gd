extends RefCounted
## 경기장 벽 너머의 마을과 야적장(보이기만 한다). 종류마다 네 방향의 멀티메시로 모아, 수십 채를 놓아도 그리기
## 호출이 적고 등 뒤의 것은 그리지 않는다. 벽보다 높은 것들이라 안에서도 지평선에 보인다.
## 늘 25 m 넘게 떨어져 보이므로 삼각형을 아낀다(나무 하나에 400개 안쪽).
##
## 쓰는 법(맵의 _ready에서): Outskirts.add(self, {"tree": 60, "house": 24}, ARENA * 0.5, 150.0, BACKDROP)

const Sculpt := preload("res://game/world/sculpt.gd")
const Surfaces := preload("res://game/world/surfaces.gd")

const BARK := Color(0.25, 0.19, 0.14)
const LEAF := Color(0.22, 0.29, 0.14)
const PALM := Color(0.27, 0.34, 0.16)
const WALLS := Color(0.70, 0.63, 0.52)
const SHEET := Color(0.50, 0.52, 0.53)
const ROOF := Color(0.33, 0.31, 0.30)
const DARK := Color(0.09, 0.09, 0.10)
const STEEL := Color(0.42, 0.43, 0.45)
const WHITE := Color(0.76, 0.76, 0.73)
## 종류마다 서로 떨어질 거리(m)와 색을 흔드는 폭.
const SPACE := {
	"tree": 4.0, "palm": 5.0, "scrub": 3.0, "house": 13.0, "shed": 17.0, "stack": 14.0, "tank": 16.0,
	"mast": 34.0,
}


## kinds는 {종류: 개수}. 경기장(inner, 절반 크기) 밖 radius 안에 흩어 놓고, avoid의 [중심, 크기] 상자는 비운다.
static func add(
	parent: Node3D, kinds: Dictionary, inner: Vector2, radius: float, avoid: Array
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kinds.keys())
	var taken: Array = []
	for kind: String in kinds:
		var gap: float = SPACE[kind]
		var spots: Array[Transform3D] = []
		for attempt in int(kinds[kind]) * 14:
			if spots.size() >= int(kinds[kind]):
				break
			# 가까운 데 더 많이: 먼 것은 안개에 묻힌다.
			var away := lerpf(minf(inner.x, inner.y), radius, pow(rng.randf(), 1.4))
			var at := Vector3.BACK.rotated(Vector3.UP, rng.randf() * TAU) * away
			if absf(at.x) < inner.x + 5.0 + gap * 0.5 and absf(at.z) < inner.y + 5.0 + gap * 0.5:
				continue
			if not _free(at, gap, avoid, taken):
				continue
			taken.append([at, gap])
			# 집과 창고는 네 방향 가운데 하나, 나무는 아무 쪽이나.
			var square := gap > 10.0
			var turn := float(rng.randi() % 4) * PI * 0.5 if square else rng.randf() * TAU
			var size := rng.randf_range(0.85, 1.2)
			spots.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at))
		_plant(parent, kind, spots, rng)


static func _free(at: Vector3, gap: float, avoid: Array, taken: Array) -> bool:
	for box: Array in avoid:
		var away: Vector3 = (at - box[0]).abs() - (box[1] as Vector3) * 0.5
		if maxf(away.x, away.z) < gap * 0.5 + 1.0:
			return false
	for other: Array in taken:
		if at.distance_to(other[0]) < (gap + float(other[1])) * 0.5:
			return false
	return true


static func _plant(
	parent: Node3D, kind: String, spots: Array[Transform3D], rng: RandomNumberGenerator
) -> void:
	var sides := {}
	for spot in spots:
		var side := (1 if spot.origin.x > 0.0 else 0) + (2 if spot.origin.z > 0.0 else 0)
		if not sides.has(side):
			sides[side] = [] as Array[Transform3D]
		(sides[side] as Array[Transform3D]).append(spot)
	var mesh := _shape(kind)
	for side: int in sides:
		_cluster(parent, "Outskirts_%s_%d" % [kind, side], mesh, sides[side], rng)


## 한쪽 방향에 있는 것들을 멀티메시 하나로 단다.
static func _cluster(
	parent: Node3D, title: String, mesh: ArrayMesh, spots: Array[Transform3D],
	rng: RandomNumberGenerator
) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	multimesh.instance_count = spots.size()
	for index in spots.size():
		multimesh.set_instance_transform(index, spots[index])
		var tone := rng.randf_range(0.78, 1.1)
		var warm := rng.randf_range(0.94, 1.06)
		multimesh.set_instance_color(index, Color(tone * warm, tone, tone / warm))
	var instance := MultiMeshInstance3D.new()
	instance.name = title
	instance.multimesh = multimesh
	instance.material_override = Surfaces.painted(0.9, 0.0, true)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _shape(kind: String) -> ArrayMesh:
	var work := Sculpt.new()
	match kind:
		"tree":
			_tree(work)
		"palm":
			_palm(work)
		"scrub":
			for lump: Vector3 in [Vector3(0, 0.9, 0), Vector3(0.9, 0.6, 0.4), Vector3(-0.6, 0.7, 0.7)]:
				var at := Vector3(lump.x, 0.0, lump.z)
				work.dome(at, lump.y, LEAF.lerp(WALLS, 0.35), Vector3.UP, 7, 3)
		"house":
			_house(work)
		"shed":
			work.box(Vector3(0, 2.6, 0), Vector3(9.0, 5.2, 13.0), SHEET)
			work.box(Vector3(0, 5.9, 0), Vector3(6.6, 1.0, 13.4), ROOF)
			work.box(Vector3(0, 5.4, 0), Vector3(9.4, 0.5, 13.4), ROOF)
			for end: float in [-1.0, 1.0]:
				work.box(Vector3(0, 1.9, end * 6.52), Vector3(4.0, 3.8, 0.1), DARK)
				work.box(Vector3(end * 4.52, 4.1, 0), Vector3(0.1, 0.8, 11.0), DARK)
		"stack":
			_stack(work)
		"tank":
			work.tube(Vector3.ZERO, Vector3(0, 7.5, 0), 5.0, WHITE, -1.0, 18)
			work.tube(Vector3(0, 7.5, 0), Vector3(0, 8.4, 0), 5.0, WHITE, 0.6, 18)
			work.tube(Vector3(0, 6.9, 0), Vector3(0, 7.1, 0), 5.12, STEEL, -1.0, 18)
			for step in 7:
				var angle := step * 0.26
				var at := Vector3(sin(angle) * 5.2, 0.8 + step * 1.0, cos(angle) * 5.2)
				work.box(at, Vector3(1.0, 0.16, 1.0), STEEL, Basis(Vector3.UP, angle))
		"mast":
			work.lattice(Vector3.ZERO, Vector3(0, 17.0, 0), Vector2(2.2, 0.7), 0.16, STEEL, 6)
			for y: float in [12.0, 14.6]:
				work.beam(Vector3(-3.6, y, 0), Vector3(3.6, y, 0), 0.2, STEEL)
				for x: float in [-3.4, 3.4]:
					work.tube(Vector3(x, y - 0.8, 0), Vector3(x, y, 0), 0.1, WHITE, -1.0, 5)
	return work.mesh()


## 활엽수: 줄기 하나와 엇갈린 잎 덩이 다섯.
static func _tree(work: Sculpt) -> void:
	work.tube(Vector3.ZERO, Vector3(0.2, 3.4, 0.0), 0.26, BARK, 0.16, 6)
	for lump: Array in [
		[Vector3(0.1, 4.4, 0.0), 2.1, 0.0], [Vector3(1.5, 3.9, 0.7), 1.5, 0.08],
		[Vector3(-1.3, 4.1, 0.8), 1.6, 0.05], [Vector3(-0.3, 3.9, -1.5), 1.5, 0.1],
		[Vector3(0.4, 5.9, 0.2), 1.5, -0.08],
	]:
		var tint := LEAF.darkened(lump[2]) if lump[2] >= 0.0 else LEAF.lightened(-float(lump[2]))
		work.dome(lump[0], lump[1], tint, Vector3(0.1, 1.0, 0.05), 7, 3)
		work.dome(lump[0], lump[1], tint.darkened(0.35), Vector3(0.1, -1.0, 0.05), 7, 2)


## 야자수: 휜 줄기와 늘어진 잎 아홉.
static func _palm(work: Sculpt) -> void:
	var last := Vector3.ZERO
	for step in range(1, 6):
		var next := Vector3(0.05 * step * step, 1.45 * step, 0.0)
		work.tube(last, next, 0.24 - step * 0.02, BARK.lightened(0.12), 0.22 - step * 0.02, 6)
		last = next
	for leaf in 9:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * leaf / 9.0)
		var lift := 0.9 if leaf % 2 == 0 else 0.35
		var middle := last + way * 1.5 + Vector3.UP * lift
		var tip := last + way * 3.0 + Vector3.UP * (lift - 1.5)
		work.beam(last, middle, 0.5, PALM, 0.05)
		work.beam(middle, tip, 0.34, PALM.darkened(0.12), 0.04)


## 평지붕 집: 난간, 창과 문, 옥상의 물통과 방.
static func _house(work: Sculpt) -> void:
	work.box(Vector3(0, 2.9, 0), Vector3(8.0, 5.8, 7.0), WALLS)
	work.box(Vector3(0, 6.05, 0), Vector3(8.2, 0.5, 7.2), WALLS.lightened(0.06))
	work.box(Vector3(-2.2, 6.9, 1.4), Vector3(2.8, 1.8, 2.8), WALLS.darkened(0.08))
	work.tube(Vector3(2.4, 6.3, -1.8), Vector3(2.4, 7.5, -1.8), 0.6, WHITE, -1.0, 9)
	for side: float in [-1.0, 1.0]:
		for x: float in [-2.6, 0.0, 2.6]:
			work.box(Vector3(x, 4.4, side * 3.52), Vector3(1.0, 1.2, 0.08), DARK)
		work.box(Vector3(-2.6, 1.5, side * 3.52), Vector3(1.0, 1.2, 0.08), DARK)
		work.box(Vector3(1.2, 1.1, side * 3.52), Vector3(1.2, 2.2, 0.08), DARK)
		for z: float in [-1.8, 1.8]:
			work.box(Vector3(side * 4.02, 4.4, z), Vector3(0.08, 1.2, 1.0), DARK)


## 두세 단으로 쌓은 컨테이너.
static func _stack(work: Sculpt) -> void:
	const PAINTS := [
		Color(0.40, 0.22, 0.15), Color(0.19, 0.27, 0.36), Color(0.22, 0.31, 0.22),
		Color(0.50, 0.46, 0.38), Color(0.36, 0.19, 0.14), Color(0.24, 0.30, 0.36),
	]
	for index in 6:
		var level := index / 2 if index < 4 else 2
		var row := index % 2
		if index == 5:
			break
		var center := Vector3((row - 0.5) * 2.6, 1.3 + level * 2.6, 0.4 * level - 0.4)
		work.box(center, Vector3(2.44, 2.56, 12.0), PAINTS[index])
		for rib in 5:
			for side: float in [-1.0, 1.0]:
				work.box(
					center + Vector3(side * 1.23, 0, (rib - 2) * 2.5), Vector3(0.06, 2.4, 0.7),
					(PAINTS[index] as Color).darkened(0.14)
				)
