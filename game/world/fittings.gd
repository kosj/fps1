extends RefCounted
## 맵의 민짜 상자에 살을 붙인다: 기계 상자는 발전기나 배전반으로, 따로 선 콘크리트 판은 갓돌과 기둥이
## 있는 담으로, 계단은 옆판과 디딤코가 있는 계단으로 보인다. 맵의 배치 표에서 상자를 찾아 붙이므로
## 맵마다 따로 적을 것이 없고, 상자를 옮기면 살도 따라간다.
## 맵 하나에 메시 하나다. 보이기만 하고 충돌은 없으며, 겉에서 6 cm 넘게 나오지 않는다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Turned := preload("res://maps/turned.gd")

const FRAME := Color(0.15, 0.16, 0.17)
const STEEL := Color(0.46, 0.47, 0.48)
const DEEP := Color(0.05, 0.05, 0.055)
const PLATE := Color(0.78, 0.62, 0.16)
const RUST := Color(0.36, 0.22, 0.14)
const CONCRETE := Color(0.50, 0.49, 0.47)
const DIAL := Color(0.82, 0.83, 0.80)
## 문짝의 칠: 상자의 자리로 고른다.
const DOORS := [Color(0.26, 0.34, 0.32), Color(0.34, 0.35, 0.36), Color(0.38, 0.33, 0.22)]
## 살을 붙일 기계 상자의 크기 한도(이보다 크면 맵이 따로 꾸민다).
const MACHINE_LIMIT := 6.0
## 따로 선 담으로 볼 재질과 두께, 높이.
const SLABS := ["wall", "plant_wall", "quay_wall", "plaster", "brick"]
const SLAB_THICK := Vector2(0.45, 0.75)
const SLAB_HIGH := Vector2(2.2, 3.7)
const POST_GAP := 2.6


static func dress(map: Node3D) -> void:
	var boxes: Variant = map.get("layout_boxes")
	if not boxes is Array:
		return
	var work := Sculpt.new()
	for box: Array in boxes:
		var kind := str(box[2])
		if kind == "machine":
			_machine(work, box[0], box[1], Turned.yaw_of(box))
		elif kind in SLABS:
			_slab(work, box[0], box[1], Turned.yaw_of(box))
	for ramp: Array in map.get("half_ramps"):
		if ramp[4] == "steps":
			_stairs(work, ramp[0], ramp[1], ramp[2])
			_stairs(work, map.call("mirror", ramp[0]), map.call("mirror", ramp[1]), ramp[2])
	if work.triangles() > 0:
		work.finish(map, "Fittings", 0.6)


## 상자의 긴 쪽이 앞이 되게 돌린 자리. 그 안에서 x가 폭, z가 두께다.
static func _facing(center: Vector3, size: Vector3, yaw: float) -> Transform3D:
	var turn := deg_to_rad(yaw) + (0.0 if size.x >= size.z else PI * 0.5)
	return Transform3D(Basis(Vector3.UP, turn), center - Vector3.UP * size.y * 0.5)


## 발전기나 배전반: 받침 틀, 모서리 기둥, 앞뒤의 살창과 문짝, 위의 배기통.
static func _machine(work: Sculpt, center: Vector3, size: Vector3, yaw: float) -> void:
	var wide := maxf(size.x, size.z)
	var deep := minf(size.x, size.z)
	var high := size.y
	if wide > MACHINE_LIMIT or high < 0.8:
		return
	work.at(_facing(center, size, yaw))
	var pick := absi(int(center.x * 3.0) + int(center.z * 5.0))
	work.box(Vector3(0, 0.07, 0), Vector3(wide + 0.08, 0.14, deep + 0.08), FRAME)
	work.box(Vector3(0, high - 0.04, 0), Vector3(wide + 0.07, 0.09, deep + 0.07), FRAME)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := Vector3(x * (wide * 0.5 - 0.02), high * 0.5, z * (deep * 0.5 - 0.02))
			work.box(corner, Vector3(0.09, high, 0.09), FRAME)
	# 옆 끝: 전선관
	for x: float in [-1.0, 1.0]:
		var spot := Vector3(x * (wide * 0.5 + 0.025), 0.14, deep * 0.16)
		work.tube(spot, spot + Vector3.UP * high * 0.62, 0.03, STEEL, -1.0, 6)
	for side: float in [-1.0, 1.0]:
		_machine_face(work, side * (deep * 0.5 + 0.012), Vector2(wide, high), pick + int(side))
	if high > 2.3:
		var stack := Vector3(wide * 0.28, high, 0.0)
		work.tube(stack, stack + Vector3.UP * 0.5, 0.09, FRAME, -1.0, 10)
		work.tube(stack + Vector3.UP * 0.5, stack + Vector3(0.14, 0.62, 0.0), 0.09, FRAME, -1.0, 10)
		work.box(Vector3(-wide * 0.18, high + 0.09, 0), Vector3(wide * 0.4, 0.14, deep * 0.6), STEEL)


## 기계의 한 면: 왼쪽은 살창, 오른쪽은 손잡이와 계기, 노란 경고판이 달린 문짝.
static func _machine_face(work: Sculpt, z: float, size: Vector2, pick: int) -> void:
	var out := signf(z)
	var flip := 1.0 if pick % 2 == 0 else -1.0
	var tall := size.y - 0.42
	var middle := 0.18 + tall * 0.5
	var vent := size.x * 0.44
	var at := Vector3(-flip * size.x * 0.235, middle, z)
	work.box(at, Vector3(vent, tall, 0.03), DEEP)
	var slats := clampi(int(tall / 0.2), 3, 9)
	for slat in slats:
		var y := middle - tall * 0.5 + (slat + 0.5) * tall / slats
		work.box(
			Vector3(at.x, y, z + out * 0.02), Vector3(vent, tall / slats * 0.55, 0.02), STEEL,
			Basis(Vector3.RIGHT, -out * 0.5)
		)
	var door := Vector3(flip * size.x * 0.235, middle, z)
	work.box(door, Vector3(size.x * 0.42, tall, 0.03), DOORS[pick % DOORS.size()])
	if size.y < 1.4:
		return
	work.box(
		door + Vector3(-flip * size.x * 0.16, -0.05, out * 0.03), Vector3(0.05, 0.26, 0.04), STEEL
	)
	work.box(door + Vector3(0, tall * 0.28, out * 0.018), Vector3(0.34, 0.24, 0.01), PLATE)
	for dial in 2:
		var hub := door + Vector3((dial - 0.5) * 0.26, tall * 0.04, 0.0)
		work.tube(hub, hub + Vector3(0, 0, out * 0.045), 0.085, FRAME, -1.0, 10)
		work.tube(hub, hub + Vector3(0, 0, out * 0.05), 0.065, DIAL, -1.0, 10)


## 따로 선 콘크리트 판: 밑동, 기둥, 갓돌. 한쪽 끝은 갓돌이 떨어져 나가 철근이 드러난다.
static func _slab(work: Sculpt, center: Vector3, size: Vector3, yaw: float) -> void:
	var wide := maxf(size.x, size.z)
	var deep := minf(size.x, size.z)
	var high := size.y
	var free := deep >= SLAB_THICK.x and deep <= SLAB_THICK.y
	if not free or high < SLAB_HIGH.x or high > SLAB_HIGH.y or wide < 2.2:
		return
	work.at(_facing(center, size, yaw))
	var tone := CONCRETE.darkened(0.12 * absf(sin(center.x * 1.7 + center.z)))
	work.box(Vector3(0, 0.11, 0), Vector3(wide + 0.1, 0.22, deep + 0.12), tone.darkened(0.18))
	var posts := maxi(roundi(wide / POST_GAP), 1)
	for index in posts + 1:
		var x := (wide - 0.24) * (float(index) / posts - 0.5)
		work.box(Vector3(x, high * 0.5, 0), Vector3(0.26, high, deep + 0.1), tone)
	var broken := 0.7
	var end := -1.0 if int(absf(center.x) + absf(center.z)) % 2 == 0 else 1.0
	work.box(
		Vector3(-end * broken * 0.5, high + 0.05, 0), Vector3(wide - broken + 0.1, 0.12, deep + 0.16),
		tone.lightened(0.08)
	)
	# 떨어져 나간 자리: 비스듬한 조각과 휜 철근
	var gap := end * (wide * 0.5 - broken * 0.62)
	work.box(
		Vector3(gap, high + 0.02, 0), Vector3(0.42, 0.1, deep * 0.7), tone.darkened(0.3),
		Basis(Vector3.BACK, end * 0.22)
	)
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
