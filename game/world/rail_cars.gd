extends RefCounted
## 화차와 기관차의 겉모습(보이기만 한다). 몸통 상자는 맵이 놓고, 여기서는 그 겉에 바퀴, 갈비대, 문, 완충기를
## 붙인다. 자리(Sculpt.at)는 부르는 쪽이 정한다: 차의 길이가 z축, 바닥 가운데가 원점이다.

const Sculpt := preload("res://game/world/sculpt.gd")

const DARK := Color(0.12, 0.12, 0.13)
const SHADE := Color(0.05, 0.05, 0.055)
const GREY := Color(0.44, 0.46, 0.47)
const IRON := Color(0.20, 0.19, 0.18)
const WHEEL := Color(0.40, 0.37, 0.34)
const RAIL := Color(0.40, 0.33, 0.28)
const SLEEPER := Color(0.20, 0.17, 0.15)
const GLASS := Color(0.07, 0.10, 0.12)
const PAINT := Color(0.17, 0.25, 0.38)
const CREAM := Color(0.78, 0.73, 0.60)
const LAMP := Color(0.95, 0.93, 0.80)
const HAZARD := Color(0.80, 0.62, 0.14)


## 선로 한 줄: 침목과 레일. from에서 to까지 z축을 따라 놓는다.
static func track(work: Sculpt, from: float, to: float) -> void:
	var middle := (from + to) * 0.5
	for x: float in [-0.72, 0.72]:
		work.box(Vector3(x, 0.022, middle), Vector3(0.09, 0.044, absf(to - from)), RAIL)
	for index in int(absf(to - from) / 0.7):
		work.box(
			Vector3(0.0, 0.008, minf(from, to) + 0.35 + index * 0.7), Vector3(2.3, 0.016, 0.24), SLEEPER
		)


## 차대: 안쪽으로 물린 어두운 몸체(그래서 바퀴 사이로 밑이 비어 보인다), 옆보, 바퀴, 양 끝의 완충기.
## size는 [폭, 옆보의 높이, 길이]. 맵은 이 높이까지의 상자를 보이지 않는 것(_unseen)으로 놓는다.
static func underframe(work: Sculpt, size: Vector3, tint := DARK) -> void:
	var half := size * 0.5
	work.box(Vector3(0, half.y + 0.1, 0), Vector3(size.x - 0.9, size.y - 0.2, size.z - 0.5), SHADE)
	work.box(Vector3(0, size.y - 0.02, 0), Vector3(size.x, 0.12, size.z), SHADE)
	for tank: float in [-0.5, 0.5]:
		var at := Vector3(size.x * tank * 0.62, 0.55, size.z * 0.06 * tank)
		work.tube(at - Vector3(0, 0, 0.8), at + Vector3(0, 0, 0.8), 0.24, GREY.darkened(0.45), -1.0, 10)
	for side: float in [-1.0, 1.0]:
		var face := side * half.x
		work.box(Vector3(face + side * 0.05, size.y + 0.02, 0), Vector3(0.1, 0.2, size.z), tint)
		for end: float in [-1.0, 1.0]:
			var bogie := end * (half.z - 1.7)
			work.box(Vector3(face - side * 0.1, 0.5, bogie), Vector3(0.1, 0.18, 1.9), IRON)
			for shift: float in [-0.62, 0.62]:
				var hub := Vector3(face - side * 0.32, 0.4, bogie + shift)
				var out := Vector3(side, 0, 0)
				# 바퀴의 안쪽 면은 차대에 가려 보이지 않는다.
				work.stub(hub, hub + out * 0.16, 0.40, WHEEL, -1.0, 16)
				work.stub(hub, hub + out * 0.17, 0.30, IRON, -1.0, 12)
				work.stub(hub, hub + out * 0.30, 0.13, WHEEL, -1.0, 8)
	for end: float in [-1.0, 1.0]:
		var z := end * (half.z + 0.015)
		work.box(Vector3(0, 0.84, z), Vector3(size.x - 0.1, 0.24, 0.06), tint)
		for x: float in [-0.75, 0.75]:
			work.stub(Vector3(x, 0.84, z), Vector3(x, 0.84, z + end * 0.2), 0.06, DARK, -1.0, 8)
			work.tube(
				Vector3(x, 0.84, z + end * 0.2), Vector3(x, 0.84, z + end * 0.25), 0.17, DARK, -1.0, 12
			)


## 유개화차. size는 몸통 상자의 크기, floor는 바닥 높이. gaps는 옆(-1, 1)마다 열린 문의 [시작 z, 끝 z]
## (없으면 닫힌 미닫이문을 단다).
static func boxcar(work: Sculpt, size: Vector3, floor_at: float, tint: Color, gaps := {}) -> void:
	underframe(work, Vector3(size.x, floor_at - 0.25, size.z), DARK)
	var half := size * 0.5
	var tall := size.y - floor_at
	var ribs := roundi(size.z / 1.05)
	for side: float in [-1.0, 1.0]:
		var face := side * half.x
		var gap: Array = gaps.get(side, [])
		for rib in ribs + 1:
			var z := (size.z - 0.12) * (float(rib) / ribs - 0.5)
			if not gap.is_empty() and z > float(gap[0]) - 0.05 and z < float(gap[1]) + 0.05:
				continue
			work.box(
				Vector3(face + side * 0.03, floor_at + tall * 0.5, z), Vector3(0.07, tall, 0.1), tint
			)
		work.box(Vector3(face + side * 0.04, size.y - 0.08, 0), Vector3(0.09, 0.14, size.z), tint)
		# 미닫이문과 문틀의 레일. 열린 화차의 문짝은 옆으로 밀려나 있다.
		var door := 0.0
		var wide := 2.0
		if not gap.is_empty():
			wide = float(gap[1]) - float(gap[0])
			door = float(gap[0]) - wide * 0.5 - 0.1
			for z: float in gap:
				work.box(Vector3(face + side * 0.05, floor_at + 1.1, z), Vector3(0.1, 2.3, 0.1), DARK)
		var leaf := Vector3(face + side * 0.05, floor_at + tall * 0.47, door)
		work.box(leaf, Vector3(0.08, tall * 0.9, wide), tint.lightened(0.12))
		for bar: float in [-0.32, 0.0, 0.32]:
			work.box(leaf + Vector3(side * 0.045, tall * bar, 0), Vector3(0.03, 0.07, wide), DARK)
		work.box(leaf + Vector3(side * 0.05, -0.2, wide * 0.4), Vector3(0.05, 0.5, 0.06), GREY)
		var slide := Vector3(face + side * 0.1, floor_at + tall * 0.95, door * 0.5)
		work.box(slide, Vector3(0.1, 0.07, wide * 2.2), DARK)
	for end: float in [-1.0, 1.0]:
		for x: float in [-0.5, 0.5]:
			var post := Vector3(x * size.x * 0.96, floor_at + tall * 0.5, end * half.z)
			work.box(post, Vector3(0.1, tall, 0.08), tint)
		for bar in 3:
			var y := floor_at + tall * (0.25 + bar * 0.25)
			work.box(Vector3(0, y, end * (half.z + 0.02)), Vector3(size.x, 0.1, 0.07), tint)
	# 지붕의 발판
	work.box(Vector3(0, size.y + 0.05, 0), Vector3(0.5, 0.05, size.z - 0.4), DARK)


## 평판화차의 옆 기둥.
static func flatcar(work: Sculpt, size: Vector3, tint: Color) -> void:
	underframe(work, Vector3(size.x, size.y - 0.32, size.z), DARK)
	for side: float in [-1.0, 1.0]:
		work.box(Vector3(side * size.x * 0.5, size.y - 0.15, 0), Vector3(0.12, 0.28, size.z), tint)
		for stake in 5:
			var z := (size.z - 0.8) * (stake / 4.0 - 0.5)
			var at := Vector3(side * (size.x * 0.5 + 0.08), size.y - 0.18, z)
			work.box(at, Vector3(0.06, 0.24, 0.1), DARK)


## 디젤 입환 기관차. size 상자를 가득 채운다(충돌이 상자라서). 운전실은 -z 끝, 보닛은 +z 쪽이다.
static func engine(work: Sculpt, size: Vector3) -> void:
	underframe(work, Vector3(size.x, 0.72, size.z), DARK)
	var half := size * 0.5
	var cab := 2.3
	var deck := 1.02
	work.box(Vector3(0, deck - 0.06, 0), Vector3(size.x + 0.06, 0.14, size.z), DARK)
	# 보닛: 몸통, 띠, 살창, 배기통
	var hood := size.z - cab
	var middle := half.z - hood * 0.5
	var top := size.y - 0.55
	var body := Vector3(size.x - 0.16, top - deck, hood - 0.1)
	work.box(Vector3(0, (deck + top) * 0.5, middle), body, PAINT)
	var lid := Vector3(size.x - 0.6, 0.16, hood - 0.5)
	work.box(Vector3(0, top + 0.06, middle), lid, PAINT.darkened(0.25))
	work.box(Vector3(0, deck + 0.42, middle), Vector3(size.x - 0.13, 0.2, hood - 0.08), CREAM)
	for index in 2:
		var z := middle + (index - 0.5) * hood * 0.42
		work.tube(Vector3(0, top, z), Vector3(0, top + 0.42, z), 0.13, DARK, 0.11, 10)
	for side: float in [-1.0, 1.0]:
		var x := side * (half.x - 0.07)
		for panel in 3:
			var z := middle + (panel - 1) * hood * 0.3
			work.box(Vector3(x, (deck + top) * 0.5 + 0.42, z), Vector3(0.03, 1.1, hood * 0.24), SHADE)
			for slat in 5:
				work.box(
					Vector3(x + side * 0.015, (deck + top) * 0.5 + slat * 0.21, z),
					Vector3(0.03, 0.1, hood * 0.24), PAINT.lightened(0.08)
				)
		# 난간
		work.beam(Vector3(x + side * 0.06, deck + 1.0, middle - hood * 0.45),
			Vector3(x + side * 0.06, deck + 1.0, middle + hood * 0.45), 0.045, HAZARD)
		for post in 4:
			var z := middle + hood * 0.45 * (post / 1.5 - 1.0)
			var foot := Vector3(x + side * 0.06, deck, z)
			work.beam(foot, foot + Vector3.UP, 0.04, HAZARD)
	_engine_cab(work, size, cab, deck)
	# 앞뒤의 빗금 판과 등
	for end: float in [-1.0, 1.0]:
		var z := end * (half.z + 0.02)
		for stripe in 6:
			work.box(
				Vector3((stripe - 2.5) * 0.46, 1.22, z), Vector3(0.23, 0.34, 0.05), HAZARD,
				Basis(Vector3.BACK, 0.45)
			)
		for x: float in [-0.95, 0.95]:
			var lamp := Vector3(x, 1.7, z)
			work.tube(lamp, lamp + Vector3(0, 0, end * 0.05), 0.15, LAMP, -1.0, 12)


static func _engine_cab(work: Sculpt, size: Vector3, cab: float, deck: float) -> void:
	var half := size * 0.5
	var center := Vector3(0, 0, -half.z + cab * 0.5)
	work.box(center + Vector3(0, deck + 0.6, 0), Vector3(size.x, 1.2, cab), PAINT)
	work.box(center + Vector3(0, deck + 0.42, 0), Vector3(size.x + 0.03, 0.2, cab + 0.03), CREAM)
	work.pane(center + Vector3(0, deck + 1.72, 0), Vector3(size.x - 0.1, 1.06, cab - 0.1), GLASS)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 0.0, 1.0]:
			work.box(
				center + Vector3(x * (half.x - 0.07), deck + 1.72, z * (cab * 0.5 - 0.07)),
				Vector3(0.14, 1.08, 0.14), PAINT
			)
	var roof := deck + 2.24
	work.box(
		center + Vector3(0, (roof + size.y) * 0.5, 0),
		Vector3(size.x + 0.1, size.y - roof, cab + 0.16), PAINT.darkened(0.3)
	)
