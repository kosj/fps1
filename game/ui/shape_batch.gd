extends Control
## 원, 고리, 둥근 상자, 화살표를 모아 한 번의 드로우 콜로 그리는 층. draw_circle, draw_arc, draw_style_box는
## 하나하나가 드로우 콜이다: 터치 단추만 90번이었다. 여기서는 점과 색을 한 배열에 쌓아 한 번에 보낸다.
## 가장자리는 투명해지는 띠(FEATHER)로 부드럽게 한다.
##
##   var shapes := ShapeBatch.new()      # 그림이 놓일 차례에 자식으로 붙인다
##   shapes.begin(); shapes.disc(...); shapes.ring(...); shapes.flush()
##
## 도형은 모두 같은 틀이다: 점의 수가 같은 닫힌 고리 몇 겹을 띠로 잇고, 속이 찼으면 가운데 점에서 부챗살로 메운다.
## 고리는 단위 도형을 옮기고 늘려 한 번에 만든다(점마다 셈하지 않는다). 잇는 차례(_index)는 도형의 종류가
## 앞과 달라졌을 때만 새로 짠다.

const FEATHER := 0.6
## 원의 점의 수: 작은 것과 큰 것(반지름 SMALL이 경계).
const FEW := 16
const MANY := 40
const SMALL := 14.0
## 둥근 모서리 하나의 점의 수.
const CORNER := 5

static var _circles := {}
static var _quarters: Array = []

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()
## 도형마다 [점의 수, 겹의 수, 속이 찼는지]를 한 수로. _woven은 _index를 짠 때의 것.
var _kinds := PackedInt32Array()
var _woven := PackedInt32Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func begin() -> void:
	_points.clear()
	_colors.clear()
	_kinds.clear()


func disc(center: Vector2, radius: float, color: Color) -> void:
	var sides := FEW if radius < SMALL else MANY
	_begin_shape(sides, 2, center, color)
	_circle(center, radius - FEATHER, sides, color)
	_circle(center, radius + FEATHER, sides, Color(color, 0.0))


## width 두께의 고리. radius는 두께의 가운데까지다(draw_arc와 같다).
func ring(center: Vector2, radius: float, width: float, color: Color) -> void:
	var sides := FEW if radius < SMALL else MANY
	var clear := Color(color, 0.0)
	var half := width * 0.5
	_begin_shape(sides, 4)
	_circle(center, maxf(radius - half - FEATHER, 0.0), sides, clear)
	_circle(center, maxf(radius - half + FEATHER, 0.0), sides, color)
	_circle(center, radius + half - FEATHER, sides, color)
	_circle(center, radius + half + FEATHER, sides, clear)


## 테두리가 있는 상자. 테두리는 안쪽으로 border만큼이다(StyleBoxFlat과 같다).
func box(rect: Rect2, color: Color, edge := Color.WHITE, border := 0.0, corner := 0.0) -> void:
	if border <= 0.0 and corner <= 0.0:
		_begin_shape(4, 1, rect.get_center(), color)
		_points.append_array(PackedVector2Array([rect.position,
			Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]))
		_fill(4, color)
		return
	var inner := rect.grow(-border)
	_begin_shape(CORNER * 4, 1, rect.get_center(), color)
	_rounded(inner, maxf(corner - border, 0.0), color)
	if border <= 0.0:
		return
	_begin_shape(CORNER * 4, 3)
	_rounded(inner, maxf(corner - border, 0.0), edge)
	_rounded(rect.grow(-FEATHER * 0.5), maxf(corner - FEATHER * 0.5, 0.0), edge)
	_rounded(rect.grow(FEATHER * 0.5), corner + FEATHER * 0.5, Color(edge, 0.0))


func line(from: Vector2, to: Vector2, width: float, color: Color) -> void:
	var along := (to - from).normalized() * FEATHER
	var across := (to - from).normalized().orthogonal()
	_begin_shape(4, 2, (from + to) * 0.5, color)
	for side: float in [width * 0.5 - FEATHER * 0.5, width * 0.5 + FEATHER]:
		var out := across * maxf(side, 0.0)
		var tip := along if side > width * 0.5 else Vector2.ZERO
		_points.append_array(PackedVector2Array([
			from - tip + out, to + tip + out, to + tip - out, from - tip - out]))
		_fill(4, color if tip == Vector2.ZERO else Color(color, 0.0))


## 미리 만든 도형(outline_of의 결과)을 옮기고 돌리고 늘려 찍는다: 속과 테두리.
func stamp(loops: Array, where: Transform2D, color: Color, edge: Color) -> void:
	var count: int = loops[0].size()
	_begin_shape(count, 1, where.origin, color)
	_points.append_array(where * (loops[0] as PackedVector2Array))
	_fill(count, color)
	_begin_shape(count, 3)
	for at in 3:
		_points.append_array(where * (loops[at] as PackedVector2Array))
		_fill(count, edge if at < 2 else Color(edge, 0.0))


## stamp에 쓸 도형: 닫힌 꼭짓점(시계 방향)과, 그것을 밖으로 width, width + soft만큼 넓힌 것.
static func outline_of(points: PackedVector2Array, width: float, soft: float) -> Array:
	var loops: Array = [points]
	for far: float in [width, width + soft]:
		var grown := PackedVector2Array()
		for index in points.size():
			var before := (points[index] - points[index - 1]).normalized()
			var after := (points[(index + 1) % points.size()] - points[index]).normalized()
			var normal := (before + after).normalized().orthogonal()
			# 뾰족한 모서리가 바늘처럼 길어지지 않게 끝을 둔다.
			var reach := far / maxf(normal.dot(before.orthogonal()), 0.45)
			grown.append(points[index] + normal * reach)
		loops.append(grown)
	return loops


## 모은 것을 화면에 올린다.
func flush() -> void:
	if _kinds != _woven:
		_weave()
	queue_redraw()


## 모은 도형의 수(검사와 도구가 읽는다).
func count() -> int:
	return _kinds.size()


func _draw() -> void:
	if not _index.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _index, _points, _colors)


## 도형 하나를 시작한다. 가운데 점을 주면 속을 메운다.
func _begin_shape(sides: int, loops: int, center := Vector2.INF, color := Color.WHITE) -> void:
	var solid := center != Vector2.INF
	_kinds.append(sides * 100 + loops * 10 + int(solid))
	if solid:
		_points.append(center)
		_colors.append(color)


func _circle(center: Vector2, radius: float, sides: int, color: Color) -> void:
	if not _circles.has(sides):
		var made := PackedVector2Array()
		for side in sides:
			made.append(Vector2.RIGHT.rotated(TAU * side / sides))
		_circles[sides] = made
	var circle: PackedVector2Array = _circles[sides]
	_points.append_array(Transform2D(Vector2(radius, 0.0), Vector2(0.0, radius), center) * circle)
	_fill(sides, color)


func _rounded(rect: Rect2, corner: float, color: Color) -> void:
	if _quarters.is_empty():
		for quarter in 4:
			var made := PackedVector2Array()
			for step in CORNER:
				made.append(Vector2.LEFT.rotated((quarter + step / (CORNER - 1.0)) * PI * 0.5))
			_quarters.append(made)
	var low := rect.position + Vector2.ONE * corner
	var high := rect.end - Vector2.ONE * corner
	var round_by := Transform2D(Vector2(corner, 0.0), Vector2(0.0, corner), low)
	for quarter in 4:
		round_by.origin = Vector2(
			low.x if quarter == 0 or quarter == 3 else high.x, low.y if quarter < 2 else high.y)
		_points.append_array(round_by * (_quarters[quarter] as PackedVector2Array))
	_fill(CORNER * 4, color)


func _fill(count_of: int, color: Color) -> void:
	var colors := PackedColorArray()
	colors.resize(count_of)
	colors.fill(color)
	_colors.append_array(colors)


func _weave() -> void:
	_woven = _kinds.duplicate()
	_index.clear()
	var first := 0
	for kind in _kinds:
		var sides := kind / 100
		if kind % 10 == 1:
			for side in sides:
				_index.append_array([first, first + 1 + side, first + 1 + (side + 1) % sides])
			first += 1
		for loop in kind / 10 % 10 - 1:
			for side in sides:
				var a := first + loop * sides + side
				var b := first + loop * sides + (side + 1) % sides
				_index.append_array([a, a + sides, b, b, a + sides, b + sides])
		first += kind / 10 % 10 * sides
