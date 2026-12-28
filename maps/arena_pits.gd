extends RefCounted
## 땅을 판 맵의 바닥을 상자들로 나눈다: 구덩이를 뺀 바닥판, 구덩이 바닥, 구덩이 벽에 두른 판.
## 순수 계산이라 단위 테스트할 수 있다(tests/test_layout.gd).


## area는 바닥 전체 크기(x, z), pits는 [가운데, 크기(x, z), 깊이] 목록이다. 구덩이끼리 닿거나 겹치면 이어진다
## (겹친 자리는 깊은 쪽). thick은 바닥판 두께, lining은 벽판 두께.
## 돌려주는 값: ground, bottom, lining 목록. 각 항목은 [중심, 크기].
static func dig(area: Vector2, pits: Array, thick: float, lining: float) -> Dictionary:
	var xs := [-area.x * 0.5, area.x * 0.5]
	var zs := [-area.y * 0.5, area.y * 0.5]
	for pit: Array in pits:
		var at: Vector3 = pit[0]
		var size: Vector2 = pit[1]
		xs.append_array([at.x - size.x * 0.5, at.x + size.x * 0.5])
		zs.append_array([at.z - size.y * 0.5, at.z + size.y * 0.5])
	xs = _sorted(xs)
	zs = _sorted(zs)
	var found := {"ground": [], "bottom": [], "lining": []}
	for row in zs.size() - 1:
		var z := Vector2(zs[row], zs[row + 1])
		var start := 0
		var depth := depth_at(pits, _middle(xs, 0), (z.x + z.y) * 0.5)
		for column in range(1, xs.size()):
			var next := -1.0
			if column < xs.size() - 1:
				next = depth_at(pits, _middle(xs, column), (z.x + z.y) * 0.5)
			if is_equal_approx(next, depth):
				continue
			var x := Vector2(xs[start], xs[column])
			var size := Vector3(x.y - x.x, thick - depth, z.y - z.x)
			var middle := Vector3((x.x + x.y) * 0.5, -(thick + depth) * 0.5, (z.x + z.y) * 0.5)
			found["bottom" if depth > 0.0 else "ground"].append([middle, size])
			start = column
			depth = next
	_line(found["lining"], pits, xs, zs, lining)
	return found


## 이 자리의 구덩이 깊이. 구덩이가 아니면 0.
static func depth_at(pits: Array, x: float, z: float) -> float:
	var deepest := 0.0
	for pit: Array in pits:
		var at: Vector3 = pit[0]
		var size: Vector2 = pit[1]
		if absf(x - at.x) < size.x * 0.5 and absf(z - at.z) < size.y * 0.5:
			deepest = maxf(deepest, pit[2])
	return deepest


## 이웃 칸보다 낮은 칸의 가장자리에 벽판을 세운다. 윗면은 높은 쪽 바닥과 같다.
static func _line(list: Array, pits: Array, xs: Array, zs: Array, thick: float) -> void:
	for column in xs.size() - 1:
		for row in zs.size() - 1:
			var at := Vector2(_middle(xs, column), _middle(zs, row))
			var depth := depth_at(pits, at.x, at.y)
			if depth <= 0.0:
				continue
			var size := Vector2(xs[column + 1] - xs[column], zs[row + 1] - zs[row])
			for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				var over := at + way * (size * 0.5 + Vector2.ONE * 0.01)
				var top := -depth_at(pits, over.x, over.y)
				if top <= -depth + 0.01:
					continue
				var edge := at + way * (size * 0.5 - Vector2.ONE * thick * 0.5)
				var plate := Vector3(thick, top + depth, size.y)
				if way.x == 0.0:
					plate = Vector3(size.x, top + depth, thick)
				list.append([Vector3(edge.x, (top - depth) * 0.5, edge.y), plate])


static func _middle(list: Array, index: int) -> float:
	return (float(list[index]) + float(list[index + 1])) * 0.5


static func _sorted(list: Array) -> Array:
	list.sort()
	var kept: Array = []
	for value: float in list:
		if kept.is_empty() or value - float(kept[-1]) > 0.001:
			kept.append(value)
	return kept
