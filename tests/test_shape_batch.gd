extends RefCounted
## 도형을 모아 한 번에 그리는 층(game/ui/shape_batch.gd): 점과 색과 잇는 차례가 서로 맞는지, 모양의 크기.

const ShapeBatch := preload("res://game/ui/shape_batch.gd")


func test_every_corner_drawn_exists() -> String:
	var shapes := ShapeBatch.new()
	var failure := ""
	# 두 번째 차례에는 도형의 종류가 달라져 잇는 차례를 새로 짜야 한다.
	for turn in 2:
		shapes.begin()
		shapes.disc(Vector2(50.0, 50.0), 30.0, Color.RED)
		if turn == 1:
			shapes.line(Vector2.ZERO, Vector2(9.0, 4.0), 2.0, Color.WHITE)
		shapes.ring(Vector2(50.0, 50.0), 5.0, 2.0, Color.WHITE)
		shapes.box(Rect2(0.0, 0.0, 20.0, 10.0), Color.BLUE, Color.WHITE, 2.0, 6.0)
		shapes.box(Rect2(0.0, 0.0, 20.0, 1.0), Color.BLUE)
		shapes.flush()
		var points := shapes._points
		if points.size() != shapes._colors.size():
			failure = "%d points, %d colors" % [points.size(), shapes._colors.size()]
		var used := {}
		for index in shapes._index:
			used[index] = true
		if used.size() != points.size() or used.has(points.size()):
			failure = "turn %d: %d of %d points are used" % [turn, used.size(), points.size()]
	shapes.free()
	return failure


func test_shapes_have_the_size_asked_for() -> String:
	var shapes := ShapeBatch.new()
	shapes.begin()
	shapes.disc(Vector2(50.0, 50.0), 30.0, Color.RED)
	var disc := _extent(shapes._points)
	shapes.begin()
	shapes.box(Rect2(10.0, 20.0, 40.0, 30.0), Color.BLUE, Color.WHITE, 2.0, 6.0)
	var box := _extent(shapes._points)
	shapes.free()
	# 가장자리의 반투명한 띠만큼은 더 크다.
	if absf(disc.size.x - 60.0) > 1.5 or not disc.get_center().is_equal_approx(Vector2(50.0, 50.0)):
		return "the disc covers %s" % disc
	if not box.grow(0.5).encloses(Rect2(10.0, 20.0, 40.0, 30.0)) or box.size.x > 41.5:
		return "the box covers %s" % box
	return ""


func test_an_outline_grows_outwards() -> String:
	var square := PackedVector2Array(
		[Vector2(-2, -2), Vector2(2, -2), Vector2(2, 2), Vector2(-2, 2)])
	var loops := ShapeBatch.outline_of(square, 1.0, 0.5)
	var grown: PackedVector2Array = loops[1]
	return "" if grown[2].is_equal_approx(Vector2(3, 3)) else "the corner went to %s" % grown[2]


func _extent(points: PackedVector2Array) -> Rect2:
	var all := Rect2(points[0], Vector2.ZERO)
	for point in points:
		all = all.expand(point)
	return all
