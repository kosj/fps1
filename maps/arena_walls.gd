extends RefCounted
## 문과 창이 뚫린 벽을 상자들로 나눈다. 맵이 건물을 "벽 하나 + 구멍 목록"으로 적을 수 있게 한다.
## 순수 계산이라 단위 테스트할 수 있다(tests/test_nav.gd).

const THICKNESS := 0.4


## 벽 하나를 [중심, 크기, 종류] 상자들로. 벽은 axis("x" 또는 "z") 방향으로 from에서 to까지 뻗고
## 다른 축의 자리는 at이다. y는 [아래, 위]. 구멍은 [시작, 끝, 아래, 위](축 방향 자리와 높이)이고
## 같은 구간에 위아래로 여럿 뚫어도 된다(문 위의 창).
static func wall(
	axis: String, at: float, from: float, to: float, y: Vector2, kind: String, holes: Array = [],
	thickness := THICKNESS
) -> Array:
	var cuts := [from, to]
	for hole: Array in holes:
		cuts.append_array([clampf(hole[0], from, to), clampf(hole[1], from, to)])
	cuts.sort()
	var boxes: Array = []
	var start := from
	var profile: Array = _solid_parts((float(cuts[0]) + float(cuts[1])) * 0.5, y, holes)
	for index in range(1, cuts.size()):
		var next: Array = []
		if index < cuts.size() - 1:
			if is_equal_approx(cuts[index], cuts[index + 1]):
				continue
			next = _solid_parts((float(cuts[index]) + float(cuts[index + 1])) * 0.5, y, holes)
			if next == profile:
				continue
		for part: Vector2 in profile:
			boxes.append(_box(axis, at, start, cuts[index], part, kind, thickness))
		start = cuts[index]
		profile = next
	return boxes


## 벽의 한 자리에서 막혀 있는 높이 구간들.
static func _solid_parts(spot: float, y: Vector2, holes: Array) -> Array:
	var here := holes.filter(
		func(hole: Array) -> bool: return spot > float(hole[0]) and spot < float(hole[1])
	)
	here.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) < float(b[2]))
	var parts: Array = []
	var bottom := y.x
	for hole: Array in here:
		if float(hole[2]) - bottom > 0.01:
			parts.append(Vector2(bottom, hole[2]))
		bottom = maxf(bottom, hole[3])
	if y.y - bottom > 0.01:
		parts.append(Vector2(bottom, y.y))
	return parts


static func _box(
	axis: String, at: float, from: float, to: float, y: Vector2, kind: String, thickness: float
) -> Array:
	var middle := (from + to) * 0.5
	var height := (y.x + y.y) * 0.5
	if axis == "x":
		return [Vector3(middle, height, at), Vector3(to - from, y.y - y.x, thickness), kind]
	return [Vector3(at, height, middle), Vector3(thickness, y.y - y.x, to - from), kind]
