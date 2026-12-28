extends RefCounted
## 명함(Progression.CARDS)의 무늬를 판 위에 그린다. 그림 파일 없이 다각형 몇 개뿐이고, 글자가 잘 읽히게
## 흐리게 깔린다. 사망 카드, 결과 화면의 상위 3명, CAREER의 고르는 줄이 함께 쓴다.

const Progression := preload("res://game/core/progression.gd")
## 글자 뒤에 깔릴 때의 진하기.
const BEHIND_TEXT := 0.55


## node의 그리기 안에서 부른다(_draw나 draw 신호). card가 비어 있으면 그리지 않는다.
static func paint(node: CanvasItem, area: Rect2, card: String, strength := BEHIND_TEXT) -> void:
	if not Progression.CARDS.has(card):
		return
	var look: Array = Progression.CARDS[card]
	node.draw_rect(area, Color(look[2], strength))
	var ink := Color(look[3], strength * 0.5)
	for shape: PackedVector2Array in shapes(look[1], area):
		if shape.size() > 2:
			node.draw_colored_polygon(shape, ink)


## 명함만 보이는 칸(CAREER의 보상 줄과 고르는 단추 안).
static func swatch(card: String) -> Control:
	var patch := Control.new()
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	patch.draw.connect(func() -> void:
		paint(patch, Rect2(Vector2.ZERO, patch.size), card, 1.0))
	return patch


## 무늬의 다각형들. 모두 area 안으로 잘려 있다.
static func shapes(pattern: String, area: Rect2) -> Array:
	var tall := area.size.y
	var made: Array = []
	match pattern:
		"stripes":
			var step := tall * 0.9
			for index in range(-1, ceili(area.size.x / step) + 1):
				var x := index * step
				made.append(PackedVector2Array([Vector2(x, tall), Vector2(x + tall * 0.6, 0.0),
					Vector2(x + tall * 0.6 + step * 0.45, 0.0), Vector2(x + step * 0.45, tall)]))
		"splinter":
			var step := tall * 0.8
			for index in range(-1, ceili(area.size.x / step) + 1):
				var x := index * step
				var lean := 0.25 + 0.5 * fposmod(index * 0.618, 1.0)
				made.append(PackedVector2Array([Vector2(x, 0.0), Vector2(x + step * 0.75, 0.0),
					Vector2(x + step * lean, tall * (0.55 + 0.45 * lean))]))
				made.append(PackedVector2Array([Vector2(x + step * 0.5, tall),
					Vector2(x + step * 1.1, tall), Vector2(x + step * (1.2 - lean), tall * 0.35)]))
		"digital":
			var cell := tall / 5.0
			for column in ceili(area.size.x / cell):
				for line in 5:
					if fposmod(column * 0.754 + line * 0.569 + column * line * 0.137, 1.0) < 0.34:
						made.append(_box(Vector2(column, line) * cell, cell))
		"hex":
			var side := tall * 0.3
			for column in ceili(area.size.x / (side * 1.62)) + 1:
				for line in 3:
					if (column + line * 2) % 3 != 0:
						made.append(_hexagon(Vector2(column * side * 1.62,
							(line + 0.5 * (column % 2)) * side * 1.86), side * 0.86))
		"rays":
			var from := Vector2(area.size.x * 0.5, tall * 1.25)
			for index in 11:
				var turn := PI + PI * (index + 0.25) / 11.0
				var reach := area.size.x
				made.append(PackedVector2Array([from, from + Vector2.from_angle(turn) * reach,
					from + Vector2.from_angle(turn + PI / 22.0) * reach]))
	return _inside(made, area)


static func _box(at: Vector2, side: float) -> PackedVector2Array:
	return PackedVector2Array([at, at + Vector2(side, 0.0), at + Vector2(side, side),
		at + Vector2(0.0, side)])


static func _hexagon(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for corner in 6:
		points.append(center + Vector2.from_angle(TAU * corner / 6.0) * radius)
	return points


## 판 밖으로 나간 부분을 잘라 낸다.
static func _inside(made: Array, area: Rect2) -> Array:
	var frame := PackedVector2Array([Vector2.ZERO, Vector2(area.size.x, 0.0), area.size,
		Vector2(0.0, area.size.y)])
	var kept: Array = []
	for shape: PackedVector2Array in made:
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(shape, frame):
			for at in piece.size():
				piece[at] += area.position
			kept.append(piece)
	return kept
