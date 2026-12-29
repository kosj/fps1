extends RefCounted
## 맵의 민짜 상자에 살을 붙인다: 컨테이너에는 스텐실을 찍고, 기계 상자는 발전기나 배전반으로, 따로 선
## 콘크리트 판은 갓돌과 기둥이 있는 담으로, 계단은 옆판과 디딤코가 있는 계단으로 보인다. 맵의 배치 표에서
## 상자를 찾아 붙이므로 맵마다 따로 적을 것이 없고, 상자를 옮기면 살도 따라간다.
## 보이기만 하고 충돌은 없으며, 겉에서 6 cm 넘게 나오지 않는다.

const Sculpt := preload("res://game/world/sculpt.gd")
const ContainerMarks := preload("res://game/world/container_marks.gd")
const Turned := preload("res://maps/turned.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const Masonry := preload("res://game/world/masonry.gd")

const FRAME := Color(0.15, 0.16, 0.17)
const STEEL := Color(0.46, 0.47, 0.48)
const DEEP := Color(0.05, 0.05, 0.055)
const RUST := Color(0.36, 0.22, 0.14)
## 기계의 칠: 상자의 자리로 고른다.
const CABINETS := [Color(0.42, 0.52, 0.56), Color(0.56, 0.58, 0.56), Color(0.40, 0.47, 0.41)]
## 표지는 문짝(2.4 cm) 위에 붙는다.
const SIGN_LIFT := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.024))
## 살을 붙일 기계 상자의 크기 한도(이보다 크면 맵이 따로 꾸민다).
const MACHINE_LIMIT := 6.0
## 따로 선 담으로 볼 재질과 두께, 높이.
const SLABS := ["wall", "plant_wall", "quay_wall", "plaster", "brick"]
## 갓돌과 기둥을 담과 다른 재질로 두는 담.
const SLAB_TRIMS := {"plaster": "plaster_lime", "brick": "plaster_lime"}
const SLAB_THICK := Vector2(0.45, 0.75)
const SLAB_HIGH := Vector2(2.2, 3.7)
const POST_GAP := 2.6


static func dress(map: Node3D) -> void:
	var boxes: Variant = map.get("layout_boxes")
	if not boxes is Array:
		return
	var work := Sculpt.new()
	var marks := ContainerMarks.new()
	# 담의 살(굽, 기둥, 갓돌): 담과 같은 재질의 상자라 함께 합쳐지고 모서리도 함께 깨진다.
	var stones := {}
	for box: Array in boxes:
		var kind := str(box[2])
		var yaw := Turned.yaw_of(box)
		marks.add(box[0], box[1], kind, yaw)
		if kind == "machine":
			_machine(work, marks, box[0], box[1], yaw)
		elif kind in SLABS:
			work.sunk = false
			_slab(work, stones.get_or_add(SLAB_TRIMS.get(kind, kind), []), box)
	work.sunk = false
	for ramp: Array in map.get("half_ramps"):
		if ramp[4] == "steps":
			_stairs(work, ramp[0], ramp[1], ramp[2])
			_stairs(work, map.call("mirror", ramp[0]), map.call("mirror", ramp[1]), ramp[2])
	marks.finish(map)
	if work.triangles() > 0:
		work.finish(map, "Fittings", 0.6)
	for kind: String in stones:
		if not stones[kind].is_empty():
			(load("res://maps/arena_kit.gd") as Script).call(
				"add_box_batch", map, stones[kind], Surfaces.material(kind))


## 상자의 긴 쪽이 앞이 되게 돌린 자리. 그 안에서 x가 폭, z가 두께다.
static func _facing(center: Vector3, size: Vector3, yaw: float) -> Transform3D:
	var turn := deg_to_rad(yaw) + (0.0 if size.x >= size.z else PI * 0.5)
	return Transform3D(Basis(Vector3.UP, turn), center - Vector3.UP * size.y * 0.5)


## 발전기나 배전반: 얇은 받침과 덮개, 칠한 문짝들, 가는 살창, 옆의 전선관. 높은 것은 위에 배기통이 있다.
static func _machine(
	work: Sculpt, marks: ContainerMarks, center: Vector3, size: Vector3, yaw: float
) -> void:
	var wide := maxf(size.x, size.z)
	var deep := minf(size.x, size.z)
	var high := size.y
	if wide > MACHINE_LIMIT or high < 0.8:
		return
	var place := _facing(center, size, yaw)
	var pick := absi(int(center.x * 3.0) + int(center.z * 5.0))
	var paint: Color = CABINETS[pick % CABINETS.size()]
	work.sunk = place.origin.y < -0.05
	work.at(place)
	work.box(Vector3(0, 0.05, 0), Vector3(wide + 0.05, 0.1, deep + 0.05), FRAME)
	work.box(Vector3(0, high - 0.02, 0), Vector3(wide + 0.09, 0.05, deep + 0.09), paint.darkened(0.1))
	for side: float in [-1.0, 1.0]:
		var end := Vector3(side * (wide * 0.5 + 0.004), high * 0.5 + 0.03, 0)
		work.box(end, Vector3(0.016, high - 0.2, deep - 0.05), paint)
		_conduit(work, Vector3(side * (wide * 0.5 + 0.034), 0.1, deep * 0.24), high)
		var turn := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		var front := Transform3D(turn, Vector3(0, 0, side * deep * 0.5))
		work.at(place * front)
		_machine_face(work, marks, place * front, [Vector2(wide, high), pick + int(side), paint])
		work.at(place)
	if high > 2.3 and wide > 1.2:
		var stack := Vector3(wide * 0.3, high, 0.0)
		work.tube(stack, stack + Vector3.UP * 0.08, 0.13, paint.darkened(0.2), 0.10, 12)
		work.tube(stack, stack + Vector3.UP * 0.5, 0.075, FRAME, -1.0, 12)
		work.tube(stack + Vector3.UP * 0.5, stack + Vector3(0.12, 0.6, 0.0), 0.075, FRAME, -1.0, 12)
		work.box(Vector3(-wide * 0.18, high + 0.06, 0), Vector3(wide * 0.36, 0.09, deep * 0.55), STEEL)


## 옆면을 오르는 전선관과 고정쇠, 위의 접속함.
static func _conduit(work: Sculpt, foot: Vector3, high: float) -> void:
	var top := foot + Vector3.UP * high * 0.58
	work.tube(foot, top, 0.02, STEEL, -1.0, 6)
	work.box(top + Vector3.UP * 0.07, Vector3(0.05, 0.16, 0.13), STEEL)
	for share: float in [0.2, 0.7]:
		work.box(foot.lerp(top, share), Vector3(0.03, 0.03, 0.08), FRAME)


## 기계의 한 면(z가 바깥, 원점은 바닥 가운데). look은 [폭과 높이, 고를 수, 칠 색]이다.
## 폭 0.8 m쯤마다 문짝이 하나씩이고, 넓은 기계는 한 칸이 통째로 살창이다.
static func _machine_face(
	work: Sculpt, marks: ContainerMarks, face: Transform3D, look: Array
) -> void:
	var size: Vector2 = look[0]
	var pick: int = look[1]
	var paint: Color = look[2]
	var tall := size.y - 0.17
	var middle := 0.1 + tall * 0.5
	work.face(Vector3(0, middle, 0.003), Vector2(size.x - 0.03, tall), DEEP)
	var doors := clampi(roundi(size.x / 0.8), 1, 6)
	var step := (size.x - 0.05) / doors
	var open := (0 if pick % 2 == 0 else doors - 1) if doors > 1 or size.y < 1.4 else -1
	for index in doors:
		var x := (index + 0.5 - doors * 0.5) * step
		var leaf := Vector2(step - 0.022, tall - 0.03)
		if index == open:
			_frame(work, Vector3(x, middle, 0.012), leaf, paint)
			_louvre(work, Vector3(x, middle, 0.008), leaf - Vector2(0.1, 0.1), 0.075)
			continue
		var hand := 1.0 if (index + pick) % 2 == 0 else -1.0
		_door(work, Vector3(x, middle, 0.012), leaf, [paint, hand])
		if size.y < 1.4:
			marks.stick(face, Vector2(x, middle + tall * 0.2), 0.14, "volt")
			continue
		marks.stick(face * SIGN_LIFT, Vector2(x, 1.62), 0.19, "volt" if index % 2 == 0 else "label")
		if doors > 1 and (index + pick) % 3 != 1:
			for side: float in [-0.09, 0.09]:
				marks.stick(face * SIGN_LIFT, Vector2(x + side, 1.40), 0.13, "gauge")


## 문짝 한 장: 위아래의 좁은 살창, 손잡이, 경첩. look은 [칠 색, 손잡이 쪽]이다.
static func _door(work: Sculpt, at: Vector3, size: Vector2, look: Array) -> void:
	var hand: float = look[1]
	work.plate(at, Vector3(size.x, size.y, 0.024), look[0])
	var front := at + Vector3(0, 0, 0.013)
	var vent := Vector2(size.x * 0.56, 0.2)
	for side: float in [-1.0, 1.0] if size.y > 1.2 else [-1.0]:
		_louvre(work, front + Vector3(0, side * (size.y * 0.5 - 0.2), 0), vent, 0.05)
	var grip := front + Vector3(hand * (size.x * 0.5 - 0.08), -0.04, 0)
	work.face(grip + Vector3(0, 0, 0.004), Vector2(0.045, 0.22), FRAME)
	work.plate(grip + Vector3(0, 0.02, 0.012), Vector3(0.02, 0.13, 0.018), STEEL)
	for share: float in [-0.36, 0.36]:
		var hinge := front + Vector3(-hand * (size.x * 0.5 - 0.012), share * size.y, 0.004)
		work.face(hinge, Vector2(0.022, 0.09), STEEL)


## 네모 테두리(폭 5 cm).
static func _frame(work: Sculpt, at: Vector3, size: Vector2, paint: Color) -> void:
	for side: float in [-1.0, 1.0]:
		var rail := Vector3(0, side * (size.y * 0.5 - 0.025), 0)
		work.plate(at + rail, Vector3(size.x, 0.05, 0.024), paint)
		var post := Vector3(side * (size.x * 0.5 - 0.025), 0, 0)
		work.plate(at + post, Vector3(0.05, size.y - 0.1, 0.024), paint)


## 살창: 어두운 바탕 앞에 아래로 기운 얇은 살을 gap 간격으로 늘어놓는다.
static func _louvre(work: Sculpt, at: Vector3, size: Vector2, gap: float) -> void:
	work.face(at, size, DEEP)
	var count := maxi(roundi(size.y / gap), 2)
	var tilt := Basis(Vector3.RIGHT, -0.62)
	for index in count:
		var y := ((index + 0.5) / count - 0.5) * size.y
		var slat := Vector2(size.x, size.y / count * 0.74)
		work.face(at + Vector3(0, y, 0.004 + slat.y * 0.29), slat, STEEL, tilt)


## 따로 선 콘크리트 판: 밑동, 기둥, 갓돌. 한쪽 끝은 갓돌이 떨어져 나가 철근이 드러난다.
static func _slab(work: Sculpt, stones: Array, box: Array) -> void:
	var center: Vector3 = box[0]
	var size: Vector3 = box[1]
	var wide := maxf(size.x, size.z)
	var deep := minf(size.x, size.z)
	var high := size.y
	var free := deep >= SLAB_THICK.x and deep <= SLAB_THICK.y
	if not free or high < SLAB_HIGH.x or high > SLAB_HIGH.y or wide < 2.2:
		return
	var place := _facing(center, size, Turned.yaw_of(box))
	var yaw := rad_to_deg(place.basis.get_euler().y)
	var add := func(at: Vector3, part: Vector3) -> void:
		stones.append([place * at, part, yaw])
	add.call(Vector3(0, 0.11, 0), Vector3(wide + 0.1, 0.22, deep + 0.12))
	var posts := maxi(roundi(wide / POST_GAP), 1)
	for index in posts + 1:
		var x := (wide - 0.24) * (float(index) / posts - 0.5)
		add.call(Vector3(x, high * 0.5, 0), Vector3(0.26, high, deep + 0.1))
	var broken := 0.7
	var end := -1.0 if int(absf(center.x) + absf(center.z)) % 2 == 0 else 1.0
	var row := Vector3(wide - broken + 0.1, 0.15, deep + 0.16)
	stones.append_array(
		Masonry.coping([place * Vector3(-end * broken * 0.5, high + 0.03, 0), row, yaw]))
	# 떨어져 나간 자리의 휜 철근
	work.at(place)
	var gap := end * (wide * 0.5 - broken * 0.62)
	for index in 3:
		var root := Vector3(gap + end * (0.08 + index * 0.13), high - 0.02, (index - 1) * deep * 0.3)
		var bend := root + Vector3(0.03 * (index - 1), 0.2 + 0.07 * index, 0.02)
		work.tube(root, bend, 0.012, RUST, -1.0, 5)
		work.tube(bend, bend + Vector3(end * 0.1, 0.1, 0.03 * (index - 1)), 0.012, RUST, -1.0, 5)


## 계단: 양옆의 비스듬한 옆판과 디딤코.
static func _stairs(work: Sculpt, low: Vector3, high: Vector3, width: float) -> void:
	var run := Vector3(high.x - low.x, 0.0, high.z - low.z)
	var along := run.normalized()
	var side := Vector3(-along.z, 0.0, along.x)
	var rise := high.y - low.y
	work.at(Transform3D.IDENTITY)
	for hand: float in [-1.0, 1.0]:
		var edge := side * hand * (width * 0.5 + 0.02)
		work.beam(low + edge + Vector3.UP * 0.02, high + edge - Vector3.UP * 0.06, 0.05, FRAME, 0.3)
	var count := maxi(roundi(rise / 0.2), 1)
	for step in count:
		var at := low + run * (float(step) / count) + Vector3.UP * rise * (step + 0.5) / count
		var size := side.abs() * width + along.abs() * 0.05 + Vector3.UP * 0.035
		work.box(at + along * 0.015 - Vector3.UP * 0.005, size, STEEL)
