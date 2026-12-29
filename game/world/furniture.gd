extends RefCounted
## 방 안의 가구 한 벌: 침상, 난로, 화덕, 탁자, 선반, 벽에 접어 올린 침대, 방석, 옷걸이, 매단 등.
## 충돌을 바꾸지 않는 두 가지 방법으로만 놓는다. 하나는 맵에 이미 선 상자의 겉모습을 대신하는 것이고(그 상자의
## 원래 모습은 maps/<맵>/decor_<맵>.gd의 PAINTS에서 ""로 감춘다), 다른 하나는 벽에서 25 cm 안쪽에 붙이는 것이다.
##
## 모두 work의 지금 자리(Sculpt.at)에 짓는다. 상자를 대신하는 것은 바닥 가운데가 원점이고 size가 상자의 크기,
## 벽에 붙는 것은 벽면의 바닥이 원점이고 +z가 방 안쪽이다.

const Sculpt := preload("res://game/world/sculpt.gd")

const WOOD := Color(0.34, 0.24, 0.16)
const PALE := Color(0.54, 0.42, 0.29)
const SHADE := Color(0.05, 0.045, 0.04)
const IRON := Color(0.15, 0.15, 0.16)
const STEEL := Color(0.45, 0.46, 0.47)
const TICKING := Color(0.72, 0.69, 0.62)
const LINEN := Color(0.86, 0.84, 0.79)
const BRICK := Color(0.46, 0.27, 0.20)
const CLAY := Color(0.60, 0.40, 0.27)
const EMBER := Color(1.0, 0.52, 0.16)
const GLOW := Color(1.3, 1.16, 0.86)
const BARK := Color(0.36, 0.27, 0.20)
const GOODS := [
	Color(0.50, 0.34, 0.20), Color(0.30, 0.36, 0.24), Color(0.62, 0.55, 0.42),
	Color(0.44, 0.20, 0.15), Color(0.34, 0.40, 0.46),
]


## 나란히 붙인 이층 침상 둘(높이 1.2 m). 아래층은 궤와 그늘이라, 상자처럼 속이 막혀 보인다.
static func bunk(work: Sculpt, size: Vector3, blankets: Array) -> void:
	var half := size * 0.5
	var bed := half.x - 0.05
	work.box(Vector3(0, 0.5, 0), Vector3(size.x - 0.16, 0.9, size.z - 0.24), SHADE)
	for x: float in [-half.x + 0.04, 0.0, half.x - 0.04]:
		for z: float in [-half.z + 0.04, half.z - 0.04]:
			work.box(Vector3(x, half.y, z), Vector3(0.08, size.y, 0.08), WOOD)
	for index in 2:
		var x := (index - 0.5) * half.x
		var wool: Color = blankets[index % blankets.size()]
		work.box(Vector3(x, 0.2, 0), Vector3(bed - 0.04, 0.34, size.z - 0.1), WOOD.darkened(0.2))
		work.box(Vector3(x, 0.46, 0), Vector3(bed, 0.12, size.z - 0.1), TICKING)
		work.box(Vector3(x, 0.84, 0), Vector3(bed, 0.08, size.z - 0.04), PALE)
		work.bevelled(Vector3(x, 0.95, 0), Vector3(bed - 0.04, 0.15, size.z - 0.12), 0.03, TICKING)
		work.bevelled(Vector3(x, 0.98, 0.2), Vector3(bed, 0.17, size.z - 0.5), 0.03, wool)
		work.box(Vector3(x, 1.0, -half.z + 0.52), Vector3(bed + 0.004, 0.14, 0.16), LINEN)
		work.bevelled(Vector3(x, 1.08, -half.z + 0.24), Vector3(bed * 0.72, 0.12, 0.28), 0.04, LINEN)
		for side: float in [-1.0, 1.0]:
			var out := side * (half.z - 0.042)
			for knob: float in [-0.2, 0.2]:
				work.box(Vector3(x + knob, 0.24, out), Vector3(0.1, 0.03, 0.03), STEEL)


## 무쇠 난로: 벽돌 받침, 문틈의 불빛, 주전자, 옆에 쌓은 장작. pipe는 연통이 닿는 천장까지의 높이.
static func stove(work: Sculpt, size: Vector3, pipe: float) -> void:
	var half := size * 0.5
	work.bevelled(Vector3(0, 0.07, 0), Vector3(size.x, 0.14, size.z), 0.02, BRICK)
	var body := Vector3(half.x - 0.46, 0.0, 0.0)
	work.bevelled(body + Vector3(0, 0.52, 0), Vector3(0.74, 0.54, 0.9), 0.05, IRON)
	work.bevelled(body + Vector3(0, 0.82, 0), Vector3(0.84, 0.07, 1.0), 0.02, IRON.lightened(0.08))
	for x: float in [-0.3, 0.3]:
		for z: float in [-0.38, 0.38]:
			work.beam(body + Vector3(x, 0.12, z), body + Vector3(x, 0.28, z), 0.07, IRON)
	for side: float in [-1.0, 1.0]:
		var door := body + Vector3(0, 0.52, side * 0.455)
		work.box(door, Vector3(0.44, 0.34, 0.03), IRON.lightened(0.12))
		work.box(door + Vector3(0, -0.09, side * 0.012), Vector3(0.32, 0.035, 0.02), EMBER)
		work.box(door + Vector3(0, -0.02, side * 0.012), Vector3(0.32, 0.02, 0.02), EMBER)
		work.box(door + Vector3(0.17, 0.05, side * 0.03), Vector3(0.03, 0.12, 0.03), STEEL)
	var kettle := body + Vector3(-0.14, 0.855, 0.22)
	work.tube(kettle, kettle + Vector3.UP * 0.11, 0.11, STEEL, 0.07, 10)
	work.beam(kettle + Vector3(0.08, 0.04, 0), kettle + Vector3(0.18, 0.11, 0), 0.03, STEEL)
	var foot := body + Vector3(0.18, 0.84, -0.3)
	work.tube(foot, Vector3(foot.x, pipe, foot.z), 0.075, IRON, -1.0, 10)
	for y: float in [1.5, 2.9, 4.2]:
		if y < pipe:
			work.tube(Vector3(foot.x, y, foot.z), Vector3(foot.x, y + 0.05, foot.z), 0.09, STEEL, -1.0, 10)
	# 장작: 끝이 보이게 눕혀 쌓는다
	for row in 5:
		for column in 3 - row % 2:
			var x := -half.x + 0.14 + 0.17 * column + 0.085 * (row % 2)
			var y := 0.21 + row * 0.145
			var tint := BARK.lightened(0.1 * float((row + column) % 3))
			work.tube(Vector3(x, y, -half.z + 0.08), Vector3(x, y, half.z - 0.08), 0.082, tint, -1.0, 7)
			for side: float in [-1.0, 1.0]:
				var end := Vector3(x, y, side * (half.z - 0.075))
				work.tube(end - Vector3(0, 0, 0.004), end + Vector3(0, 0, 0.004), 0.066, PALE, -1.0, 7)


## 빵 굽는 진흙 화덕: 벽돌 단 위의 오므린 진흙 통과 그 속의 잉걸불.
static func oven(work: Sculpt, size: Vector3) -> void:
	var wide := size.x * 0.5
	work.bevelled(Vector3(0, 0.17, 0), Vector3(size.x, 0.34, size.z), 0.03, BRICK)
	work.tube(Vector3(0, 0.34, 0), Vector3(0, 0.66, 0), wide * 0.96, CLAY, wide * 0.9, 18)
	work.tube(Vector3(0, 0.66, 0), Vector3(0, 0.94, 0), wide * 0.9, CLAY, wide * 0.52, 18)
	work.ring(Vector3(0, 0.94, 0), Vector3.UP, wide * 0.5, 0.06, CLAY.lightened(0.12))
	work.tube(Vector3(0, 0.94, 0), Vector3(0, 0.946, 0), wide * 0.46, SHADE, -1.0, 14)
	work.tube(Vector3(0, 0.946, 0), Vector3(0, 0.95, 0), wide * 0.3, EMBER.darkened(0.25), -1.0, 9)
	for turn: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		var out := Basis(Vector3.UP, turn)
		work.box(out * Vector3(0, 0.44, wide * 0.93), Vector3(0.3, 0.16, 0.08), SHADE, out)
		work.box(out * Vector3(0, 0.41, wide * 0.94), Vector3(0.22, 0.05, 0.08), EMBER, out)


## 문짝을 단 높은 탁자(작업대, 가게의 계산대). cloth의 천을 가운데에 걸치고 그 위에 그릇을 둔다.
static func counter(work: Sculpt, size: Vector3, cloth: Color) -> void:
	var half := size * 0.5
	work.box(Vector3(0, 0.05, 0), Vector3(size.x - 0.12, 0.1, size.z - 0.12), SHADE)
	work.box(Vector3(0, 0.6, 0), Vector3(size.x - 0.05, 1.02, size.z - 0.05), WOOD)
	var lid := Vector3(size.x + 0.05, 0.08, size.z + 0.05)
	work.bevelled(Vector3(0, size.y - 0.04, 0), lid, 0.02, PALE)
	for side in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * side)
		var long := size.x if side % 2 == 0 else size.z
		var out := half.z if side % 2 == 0 else half.x
		var doors := maxi(roundi(long / 0.75), 1)
		for door in doors:
			var x := ((door + 0.5) / doors - 0.5) * (long - 0.1)
			var leaf := Vector3(x, 0.6, out - 0.02)
			var wide := long / doors - 0.1
			work.plate(turn * leaf, Vector3(wide, 0.88, 0.04), WOOD.lightened(0.10), turn)
			leaf.z += 0.021
			work.face(turn * leaf, Vector2(wide - 0.18, 0.66), WOOD.darkened(0.22), turn)
			var knob := leaf + Vector3(wide * 0.5 - 0.05, 0.12, 0.012)
			work.box(turn * knob, Vector3(0.03, 0.07, 0.03), STEEL, turn)
	var top := size.y + 0.006
	var strip := minf(size.x, 1.0) * 0.62
	work.box(Vector3(0, top - 0.004, 0), Vector3(strip, 0.012, size.z + 0.07), cloth)
	for side: float in [-1.0, 1.0]:
		var hang := Vector3(0, top - 0.17, side * (half.z + 0.034))
		work.box(hang, Vector3(strip, 0.34, 0.012), cloth)
		work.box(hang - Vector3(0, 0.13, 0), Vector3(strip + 0.004, 0.05, 0.016), LINEN)
	# 그릇과 주전자
	var pot := Vector3(-0.1, top, half.z * 0.35)
	work.tube(pot, pot + Vector3.UP * 0.1, 0.07, STEEL, 0.1, 10)
	work.tube(pot + Vector3.UP * 0.1, pot + Vector3.UP * 0.16, 0.1, STEEL, 0.03, 10)
	for index in 3:
		var bowl := Vector3(-0.14 + index * 0.17, top, -half.z * 0.3 + 0.1 * float(index % 2))
		work.tube(bowl, bowl + Vector3.UP * 0.05, 0.04, GOODS[index], 0.075, 9)


## 짐이 놓인 선반 두 면. 벽처럼 선 상자(size의 x가 길이)의 앞뒤에 6 cm 안쪽으로 붙인다.
static func shelving(work: Sculpt, size: Vector3) -> void:
	var levels := maxi(roundi(size.y / 0.5), 2)
	for side: float in [-1.0, 1.0]:
		var turn := Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP, PI)
		var z := size.z * 0.5
		var middle := size.y * 0.5
		work.face(turn * Vector3(0, middle, z + 0.004), Vector2(size.x, size.y), SHADE, turn)
		for post in 3:
			var x := (post - 1) * (size.x * 0.5 - 0.05)
			work.plate(turn * Vector3(x, middle, z + 0.026), Vector3(0.1, size.y, 0.052), PALE, turn)
		for level in levels + 1:
			var y := clampf(size.y * level / levels, 0.03, size.y - 0.03)
			work.plate(turn * Vector3(0, y, z + 0.024), Vector3(size.x, 0.05, 0.048), PALE, turn)
			if level < levels:
				for bay in 2:
					var left := (bay - 1) * (size.x * 0.5 - 0.05) + 0.07
					_goods(work, turn, Vector3(left, y + 0.03, z), size.x * 0.5 - 0.15, level * 2 + bay)


## 선반 한 칸의 짐: 상자, 깡통 줄, 접은 담요. 납작하게 눌러 6 cm를 넘지 않는다.
static func _goods(work: Sculpt, turn: Basis, at: Vector3, long: float, pick: int) -> void:
	var x := 0.0
	var index := pick * 3
	while x < long - 0.2:
		var color: Color = GOODS[(index * 2 + pick) % GOODS.size()]
		match index % 3:
			0:
				var size := Vector3(minf(0.36, long - x), 0.24 + 0.05 * (index % 2), 0.04)
				work.plate(turn * (at + Vector3(x + size.x * 0.5, size.y * 0.5, 0.022)), size, color, turn)
				x += size.x + 0.04
			1:
				for can in 3:
					if x < long - 0.1:
						var spot := at + Vector3(x + 0.05, 0.075, 0.02)
						work.plate(turn * spot, Vector3(0.095, 0.15, 0.035), color.lerp(STEEL, 0.35), turn)
						work.face(turn * (spot + Vector3(0, 0, 0.018)), Vector2(0.095, 0.07), LINEN, turn)
						x += 0.115
				x += 0.03
			_:
				for fold in 2:
					var size := Vector3(minf(0.42, long - x), 0.085, 0.045)
					var spot := at + Vector3(x + size.x * 0.5, 0.045 + fold * 0.09, 0.024)
					work.plate(turn * spot, size, color.lightened(0.12 * fold), turn)
				x += 0.46
		index += 1


## 벽에 접어 올린 두 층 침대: 틀, 끈으로 묶은 매트리스와 담요. 벽에서 22 cm 나온다.
static func wall_bunk(work: Sculpt, wool: Color) -> void:
	for y: float in [0.86, 1.66]:
		work.box(Vector3(0, y, 0.05), Vector3(1.92, 0.7, 0.08), WOOD)
		work.bevelled(Vector3(0, y, 0.13), Vector3(1.8, 0.58, 0.1), 0.035, TICKING)
		work.bevelled(Vector3(-0.2, y - 0.04, 0.165), Vector3(1.2, 0.44, 0.09), 0.035, wool)
		for x: float in [-0.62, 0.62]:
			work.box(Vector3(x, y, 0.155), Vector3(0.05, 0.72, 0.115), SHADE)
		work.box(Vector3(0, y - 0.35, 0.05), Vector3(1.96, 0.05, 0.1), STEEL)


## 못이 박힌 널과 거기 걸린 외투들. 벽에서 16 cm 나온다.
static func coats(work: Sculpt, tints: Array) -> void:
	var wide := tints.size() * 0.42
	work.box(Vector3(0, 1.78, 0.02), Vector3(wide + 0.1, 0.12, 0.04), PALE)
	for index in tints.size():
		var x := (index - (tints.size() - 1) * 0.5) * 0.42
		var tint: Color = tints[index]
		work.box(Vector3(x, 1.76, 0.07), Vector3(0.03, 0.03, 0.1), STEEL)
		work.bevelled(Vector3(x, 1.56, 0.08), Vector3(0.34, 0.26, 0.12), 0.05, tint)
		work.bevelled(Vector3(x, 1.18, 0.09), Vector3(0.38, 0.6, 0.13), 0.04, tint)
		work.box(Vector3(x, 1.2, 0.157), Vector3(0.015, 0.54, 0.006), tint.darkened(0.45))
		for side: float in [-1.0, 1.0]:
			var arm := Vector3(x + side * 0.17, 1.6, 0.08)
			work.beam(arm, arm + Vector3(side * 0.03, -0.55, 0.0), 0.09, tint.darkened(0.15))


## 벽을 따라 놓은 방석과 등받이. 무릎 아래 높이이고 벽에서 25 cm 나온다.
static func cushions(work: Sculpt, count: int, tints: Array) -> void:
	for index in count:
		var x := (index - (count - 1) * 0.5) * 0.64
		var tint: Color = tints[index % tints.size()]
		work.bevelled(Vector3(x, 0.07, 0.125), Vector3(0.6, 0.14, 0.25), 0.035, tint)
		work.bevelled(
			Vector3(x, 0.3, 0.075), Vector3(0.54, 0.32, 0.12), 0.05, tints[(index + 1) % tints.size()],
			Basis(Vector3.RIGHT, -0.12)
		)


## 천장에 매단 갓등. 원점은 전구의 자리다.
static func lamp(work: Sculpt, drop: float) -> void:
	work.tube(Vector3(0, 0.12, 0), Vector3(0, drop, 0), 0.01, SHADE, -1.0, 5)
	work.tube(Vector3.ZERO, Vector3(0, 0.14, 0), 0.24, IRON, 0.05, 12)
	work.dome(Vector3(0, -0.004, 0), 0.07, GLOW, Vector3.DOWN, 10, 3)
