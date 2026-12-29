extends Control
## 왼쪽 위 미니맵(레이더). 콜 오브 듀티의 고전 방식을 따른다.
## - 나는 늘 가운데에서 위를 본다(지도가 내 시선에 맞춰 돈다). 옅은 부채꼴이 시야.
## - 아군은 늘 파란 화살표로 보이고, 죽은 자리에 잠깐 X가 남는다.
## - 적은 총을 쏠 때만 그 자리에 빨간 점이 떴다가 흐려진다(이 게임에는 소음기가 없다).
## - 점령전 거점은 소유 팀 색 원과 글자. 보이는 범위 밖이면 가장자리에 붙인다.
## - 우리 UAV가 돌면 3초마다 훑으며 적 전원을 빨간 점으로 보인다.
## - 상대 카운터 UAV에 방해받으면 지지직거리는 잡음만 보이고 아무것도 표시하지 않는다.
## - 공습이 들어오면 폭격 줄과 폭탄 자리를 팀 색으로 보인다(떨어지기 직전엔 깜박인다).
## - 킬 컨펌드의 군번줄: 적 것은 호박색, 아군 것은 파란 마름모.
## - 우리 편의 신호: 퍼지는 고리가 달린 점. 보이는 범위 밖이면 가장자리에 붙인다.
## 지도 그림은 arena 그룹의 맵이 기록한 충돌 상자(layout_boxes)를 위에서 본 이미지로 한 번 굽는다.

const UiStyle := preload("res://game/ui/ui_style.gd")
const Turned := preload("res://maps/turned.gd")
const ShapeBatch := preload("res://game/ui/shape_batch.gd")
## 미니맵 한 변이 보여 주는 거리(m).
const VIEW_METERS := 42.0
## 지도 이미지의 해상도(1 m당 픽셀). 휴대폰의 고해상도 화면에서도 번지지 않을 정도.
const IMAGE_PPM := 6.0
const IMAGE_MARGIN := 1.5
const PING_TIME := 2.4
const FRESH_SHOT := 500
const DEATH_TIME := 4.0
const VIEW_CONE := 0.62
const ZONE_INSET := 12.0
const UAV_SWEEP := 3.0
const UAV_PING_TIME := 3.2
const SWEEP_RING_TIME := 0.7
const ZONE_BADGE := 10.0
const ZONE_TEXT := UiStyle.SIZE_XS
const ROOF_BOTTOM := 2.0
const LOW_COVER := 1.6
const GROUND := Color(0.19, 0.21, 0.24, 1.0)
## 바닥의 옅은 격자(GRID_METERS 간격). 거리감을 준다.
const GRID := Color(0.23, 0.25, 0.28, 1.0)
const GRID_METERS := 8.0
const ROOF := Color(0.27, 0.3, 0.33, 1.0)
const COVER := Color(0.4, 0.43, 0.47, 1.0)
const WALL := Color(0.66, 0.69, 0.73, 1.0)
## 땅보다 낮은 바닥(도랑).
const PIT := Color(0.11, 0.13, 0.17, 1.0)

## 네 층: 바탕과 지도 그림, 거점의 원, 글자, 그 위의 표시. 원과 표시는 한 층을 한 번에 그린다(shape_batch.gd).
var _canvas: Control
var _under := ShapeBatch.new()
var _letters := Control.new()
var _marks := ShapeBatch.new()
## 화살표와 군번줄의 모양(길이마다 하나).
var _arrows := {}
var _diamond: Array = []
var _zone_texts: Array = []
var _map: WeakRef = weakref(null)
var _texture: ImageTexture
## 지도 이미지 왼쪽 위 모서리의 월드 좌표(x, z).
var _image_origin := Vector2.ZERO
var _center := Vector2.ZERO
var _yaw := 0.0
var _allies: Array = []
var _pings := {}
var _deaths: Array = []
var _fired_seen := {}
var _ally_alive := {}
var _zones: Array = []
var _enemies := {}
var _uav := false
var _jammed := false
var _sweep_left := 0.0
var _sweep_age := 99.0
var _noise := RandomNumberGenerator.new()
var _strikes: Array = []
var _tags: Array = []
var _calls: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letters.draw.connect(_draw_letters)
	for layer: Control in [_canvas, _under, _letters, _marks]:
		add_child(layer)
	set_side(176.0)


## 한 변의 길이(캔버스 단위).
func set_side(side: float) -> void:
	custom_minimum_size = Vector2(side, side)
	size = custom_minimum_size


## 내 위치와 바라보는 방향(rotation.y).
func set_view(at: Vector3, yaw: float) -> void:
	_center = Vector2(at.x, at.z)
	_yaw = yaw


## 다른 참가자. 각 항목은 [id, 위치(Vector3), yaw, 아군인지, 살아 있는지, 마지막으로 쏜 시각(ms)].
func set_others(rows: Array) -> void:
	_allies.clear()
	for row: Array in rows:
		var id: int = row[0]
		var at: Vector3 = row[1]
		var flat := Vector2(at.x, at.z)
		var alive: bool = row[4]
		if row[3]:
			if alive:
				_allies.append([flat, float(row[2])])
			elif _ally_alive.get(id, false):
				_deaths.append([flat, DEATH_TIME])
			_ally_alive[id] = alive
			continue
		var fired := int(row[5])
		# 처음 보는 적(서버는 보이거나 들리는 적만 보낸다)은 방금 쏜 것만 센다.
		if alive and fired > int(_fired_seen.get(id, Time.get_ticks_msec() - FRESH_SHOT)):
			_pings[id] = [flat, PING_TIME]
		elif not alive:
			_pings.erase(id)
		_fired_seen[id] = fired
		if alive:
			_enemies[id] = flat
		else:
			_enemies.erase(id)


## 킬스트릭 효과: 우리 UAV가 도는지, 상대 카운터 UAV에 방해받는지.
func set_radar(uav: bool, jammed: bool) -> void:
	if uav and not _uav:
		_sweep_left = 0.0
	_uav = uav
	_jammed = jammed


## 군번줄 표시. 각 항목은 [위치(Vector3), 아군 것인지].
func set_tags(tags: Array) -> void:
	_tags = tags


## 우리 편의 신호(call_marks.gd). 각 항목은 [위치(Vector3), 색, 적을 가리킨 것인지].
func set_calls(calls: Array) -> void:
	_calls = calls


## 공습 표시. 각 항목은 [폭탄 지점들(Vector3), 우리 편인지, 첫 폭탄까지 남은 시간].
func set_strikes(strikes: Array) -> void:
	_strikes = strikes


## 점령전 거점. 각 항목은 [글자, 위치(Vector3), 색, 차지됐는지].
func set_zones(zones: Array) -> void:
	_zones = zones


## 화면에 겹쳐 그리는 거점 표시(objective_markers.gd)도 같은 것을 쓴다.
func zones() -> Array:
	return _zones


## 월드 좌표(x, z)를 미니맵 위 좌표로. 나는 가운데(half)에 있고 앞쪽이 위다.
static func to_screen(
	world: Vector2, center: Vector2, yaw: float, px_per_m: float, half: Vector2
) -> Vector2:
	return half + ((world - center) * px_per_m).rotated(yaw)


func _process(delta: float) -> void:
	_sync_map()
	visible = _texture != null
	for id: int in _pings.keys():
		var ping: Array = _pings[id]
		ping[1] = float(ping[1]) - delta
		if float(ping[1]) <= 0.0:
			_pings.erase(id)
	for death: Array in _deaths:
		death[1] = float(death[1]) - delta
	_deaths = _deaths.filter(func(death: Array) -> bool: return float(death[1]) > 0.0)
	_sweep_age += delta
	if _uav:
		_sweep_left -= delta
		if _sweep_left <= 0.0:
			_sweep_left = UAV_SWEEP
			_sweep_age = 0.0
			for id: int in _enemies:
				_pings[id] = [_enemies[id], UAV_PING_TIME]
	_canvas.queue_redraw()


## 맵이 바뀌면 지도 이미지를 새로 굽는다.
func _sync_map() -> void:
	if not is_inside_tree():
		return
	var map: Node = get_tree().get_first_node_in_group(&"arena")
	if map == _map.get_ref():
		return
	_map = weakref(map)
	_texture = null
	_deaths.clear()
	_pings.clear()
	if map != null:
		_bake(map.get("arena_size"), map.get("layout_boxes"))


func _bake(arena: Vector2, boxes: Array) -> void:
	_image_origin = image_origin(arena)
	_texture = ImageTexture.create_from_image(layout_image(arena, boxes))


## 지도 이미지 왼쪽 위 모서리의 월드 좌표(x, z). 경기장 가운데가 원점이다.
static func image_origin(arena: Vector2) -> Vector2:
	return -(arena + Vector2.ONE * IMAGE_MARGIN * 2.0) / 2.0


## 경기장을 위에서 본 지도 이미지. 바닥, 지붕(옅게), 낮은 엄폐물, 높은 벽 순으로 칠한다.
static func layout_image(arena: Vector2, boxes: Array) -> Image:
	var origin := image_origin(arena)
	var extent := -origin * 2.0
	var image := Image.create_empty(
		ceili(extent.x * IMAGE_PPM), ceili(extent.y * IMAGE_PPM), false, Image.FORMAT_RGBA8
	)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	image.fill_rect(_image_rect(origin, -arena / 2.0, arena), GROUND)
	var line := 1.0 / IMAGE_PPM
	for index in range(-int(arena.x / GRID_METERS / 2.0), int(arena.x / GRID_METERS / 2.0) + 1):
		var x := index * GRID_METERS
		image.fill_rect(_image_rect(origin, Vector2(x, -arena.y / 2.0), Vector2(line, arena.y)), GRID)
	for index in range(-int(arena.y / GRID_METERS / 2.0), int(arena.y / GRID_METERS / 2.0) + 1):
		var z := index * GRID_METERS
		image.fill_rect(_image_rect(origin, Vector2(-arena.x / 2.0, z), Vector2(arena.x, line)), GRID)
	# 낮은 것부터 그려 높은 벽이 위에 오게 한다. 지붕과 문 위 상인방은 건물 바닥처럼 옅게.
	var sorted := boxes.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return _top(a) < _top(b))
	for pass_roofs: bool in [true, false]:
		for box: Array in sorted:
			var center: Vector3 = box[0]
			var box_size: Vector3 = box[1]
			var bottom := center.y - box_size.y / 2.0
			if (bottom >= ROOF_BOTTOM) != pass_roofs:
				continue
			var color := ROOF
			if not pass_roofs:
				color = COVER if _top(box) < LOW_COVER else WALL
				color = PIT if _top(box) < 0.0 else color
			if Turned.yaw_of(box) != 0.0:
				_fill_turned(image, origin, box, color)
				continue
			var corner := Vector2(center.x - box_size.x / 2.0, center.z - box_size.z / 2.0)
			image.fill_rect(_image_rect(origin, corner, Vector2(box_size.x, box_size.z)), color)
	return image


## 비스듬히 놓인 상자: 가운데가 상자 안에 드는 점만 칠한다.
static func _fill_turned(image: Image, origin: Vector2, box: Array, color: Color) -> void:
	var center: Vector3 = box[0]
	var reach := Turned.reach_of(box)
	var spots := _image_rect(origin, Vector2(center.x - reach.x, center.z - reach.z),
		Vector2(reach.x, reach.z) * 2.0).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y in range(spots.position.y, spots.end.y):
		for x in range(spots.position.x, spots.end.x):
			var at := origin + (Vector2(x, y) + Vector2.ONE * 0.5) / IMAGE_PPM
			var gap := Turned.gap(box, Vector3(at.x, center.y, at.y))
			if maxf(gap.x, gap.z) <= 0.0:
				image.set_pixel(x, y, color)


static func _top(box: Array) -> float:
	var center: Vector3 = box[0]
	var box_size: Vector3 = box[1]
	return center.y + box_size.y / 2.0


static func _image_rect(origin: Vector2, corner: Vector2, extent: Vector2) -> Rect2i:
	var start := (corner - origin) * IMAGE_PPM
	var finish := (corner + extent - origin) * IMAGE_PPM
	return Rect2i(Vector2i(start.round()), Vector2i((finish - start).round()).maxi(1))


func _draw_canvas() -> void:
	_under.begin()
	_marks.begin()
	_zone_texts.clear()
	_draw_layers()
	_under.flush()
	_marks.flush()
	_letters.queue_redraw()


func _draw_layers() -> void:
	var half := size / 2.0
	var scale_m := size.x / VIEW_METERS
	_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.015, 0.86))
	if _jammed:
		_draw_jammed(half)
		return
	if _texture != null:
		var image_scale := scale_m / IMAGE_PPM
		_canvas.draw_set_transform(half, _yaw, Vector2(image_scale, image_scale))
		_canvas.draw_texture(_texture, (_image_origin - _center) * IMAGE_PPM)
		_canvas.draw_set_transform(Vector2.ZERO)
	_draw_view_cone(half)
	if _uav and _sweep_age < SWEEP_RING_TIME:
		var grow := _sweep_age / SWEEP_RING_TIME
		_under.ring(half, size.x * 0.75 * grow, 2.0, Color(UiStyle.enemy(), 0.5 * (1.0 - grow)))
	var points: Array = []
	for zone: Array in _zones:
		var world: Vector3 = zone[1]
		points.append(to_screen(Vector2(world.x, world.z), _center, _yaw, scale_m, half))
	var spots := badge_spots(points, size, ZONE_INSET, ZONE_BADGE,
		_tag_rect("UAV") if _uav else Rect2())
	for index in _zones.size():
		_draw_zone(_zones[index], spots[index], scale_m)
	for strike: Array in _strikes:
		_draw_strike(strike, half, scale_m)
	for tag: Array in _tags:
		var world: Vector3 = tag[0]
		var spot := to_screen(Vector2(world.x, world.z), _center, _yaw, scale_m, half)
		var color: Color = UiStyle.ally() if tag[1] else UiStyle.ACCENT
		if _diamond.is_empty():
			_diamond = ShapeBatch.outline_of(PackedVector2Array([
				Vector2(0, -4.5), Vector2(4.5, 0), Vector2(0, 4.5), Vector2(-4.5, 0)]), 0.6, 0.8)
		_marks.stamp(_diamond, Transform2D(0.0, spot), color, Color(0.0, 0.0, 0.0, 0.7))
	for death: Array in _deaths:
		var at := to_screen(death[0], _center, _yaw, scale_m, half)
		var fade := clampf(float(death[1]) / 1.0, 0.0, 1.0)
		_draw_cross(at, 4.0, Color(UiStyle.ally(), 0.9 * fade))
	for ally: Array in _allies:
		var at := to_screen(ally[0], _center, _yaw, scale_m, half)
		_draw_arrow(at, _yaw - float(ally[1]), 5.5, UiStyle.ally())
	for id: int in _pings:
		var ping: Array = _pings[id]
		var at := to_screen(ping[0], _center, _yaw, scale_m, half)
		var left := float(ping[1])
		var fade := clampf(left / (PING_TIME * 0.6), 0.0, 1.0)
		var fresh := clampf((left - PING_TIME + 0.35) / 0.35, 0.0, 1.0)
		if fresh > 0.0:
			_marks.ring(at, 4.0 + (1.0 - fresh) * 9.0, 1.5, Color(UiStyle.enemy(), fresh * 0.8))
		_marks.disc(at, 5.0, Color(0.0, 0.0, 0.0, 0.5 * fade))
		_marks.disc(at, 3.8, Color(UiStyle.enemy(), fade))
	for call: Array in _calls:
		_draw_call(call, half, scale_m)
	_draw_arrow(half, 0.0, 7.0, UiStyle.own())
	if _uav:
		_draw_tag("UAV", UiStyle.ACCENT)
	_draw_frame()


## 신호: 1초마다 퍼지는 고리와, 적이면 속이 찬 점, 갈 곳이면 고리만.
func _draw_call(call: Array, half: Vector2, scale_m: float) -> void:
	var world: Vector3 = call[0]
	var inset := Vector2.ONE * ZONE_INSET
	var at := to_screen(Vector2(world.x, world.z), _center, _yaw, scale_m, half).clamp(
		inset, size - inset)
	var beat := fposmod(Time.get_ticks_msec() / 1000.0, 1.0)
	_marks.ring(at, 5.0 + beat * 8.0, 1.5, Color(call[1], 1.0 - beat))
	_marks.disc(at, 6.5, Color(0.0, 0.0, 0.0, 0.7))
	if call[2]:
		_marks.disc(at, 5.0, call[1])
	else:
		_marks.ring(at, 4.5, 2.5, call[1])


func _draw_frame() -> void:
	var line := UiStyle.LINE_STRONG
	_marks.box(Rect2(0.0, 0.0, size.x, 1.0), line)
	_marks.box(Rect2(0.0, size.y - 1.0, size.x, 1.0), line)
	_marks.box(Rect2(0.0, 1.0, 1.0, size.y - 2.0), line)
	_marks.box(Rect2(size.x - 1.0, 1.0, 1.0, size.y - 2.0), line)
	_draw_corners()


## 폭격 줄: 지점을 잇는 굵은 선과 지점마다 고리. 떨어지기 1초 전부터 깜박이고, 떨어진 뒤 흐려진다.
func _draw_strike(strike: Array, half: Vector2, scale_m: float) -> void:
	var color: Color = UiStyle.ally() if strike[1] else UiStyle.enemy()
	var left := float(strike[2])
	var alpha := clampf(1.0 + left, 0.0, 1.0)
	if left > 0.0 and left < 1.0:
		alpha = 0.45 + 0.55 * absf(sin(left * 14.0))
	var line := PackedVector2Array()
	for point: Vector3 in strike[0]:
		line.append(to_screen(Vector2(point.x, point.z), _center, _yaw, scale_m, half))
	for index in line.size() - 1:
		_marks.line(line[index], line[index + 1], 5.0, Color(color, 0.35 * alpha))
	for at: Vector2 in line:
		_marks.ring(at, 4.0, 1.5, Color(color, alpha))
		_draw_cross(at, 2.5, Color(color, alpha))


## 방해받는 중: 흔들리는 잡음 줄과 JAMMED 글자. 내 화살표만 남긴다.
func _draw_jammed(half: Vector2) -> void:
	_noise.seed = int(Engine.get_process_frames() / 3.0)
	for _line in 34:
		var y := _noise.randf_range(0.0, size.y)
		var x := _noise.randf_range(-size.x * 0.3, size.x * 0.8)
		var width := _noise.randf_range(size.x * 0.1, size.x * 0.6)
		var shade := _noise.randf_range(0.18, 0.5)
		_canvas.draw_rect(Rect2(x, y, width, _noise.randf_range(1.0, 3.0)),
			Color(shade, shade, shade * 1.05, 0.55))
	_draw_arrow(half, 0.0, 7.0, Color(UiStyle.own(), 0.6))
	_draw_tag("JAMMED", UiStyle.enemy())
	_draw_frame()


func _tag_rect(text: String) -> Rect2:
	var width := UiStyle.FONT_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiStyle.SIZE_XS).x
	return Rect2(Vector2(6.0, 6.0), Vector2(width + 10.0, 19.0))


## 왼쪽 위 안쪽의 작은 글자 표(UAV, JAMMED). 드물게만 떠서 바탕 층에 바로 그린다.
func _draw_tag(text: String, color: Color) -> void:
	var rect := _tag_rect(text)
	_canvas.draw_style_box(UiStyle.box(Color(0.0, 0.0, 0.0, 0.7), color, 1, 3), rect)
	_canvas.draw_string(UiStyle.FONT_BOLD, rect.position + Vector2(5.0, 15.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.SIZE_XS, color)


func _draw_view_cone(half: Vector2) -> void:
	var reach := size.y * 0.42
	var left := half + Vector2(0.0, -reach).rotated(-VIEW_CONE)
	var right := half + Vector2(0.0, -reach).rotated(VIEW_CONE)
	var inner := Color(1.0, 1.0, 1.0, 0.16)
	var outer := Color(1.0, 1.0, 1.0, 0.0)
	_canvas.draw_polygon(
		PackedVector2Array([half, left, right]), PackedColorArray([inner, outer, outer])
	)


## 거점 표식 자리. 각 항목은 [자리, 범위 안인지]. 범위 밖이면 가장자리(inset 안쪽)에 붙이고,
## 가까운 거점부터 놓아 가장자리에서 겹치는 표식은 가장자리를 따라 옆으로 비킨다. keep_out은 비워 둘 자리(UAV 글자).
static func badge_spots(
	points: Array, area: Vector2, inset: float, radius: float, keep_out := Rect2()
) -> Array:
	var low := Vector2.ONE * inset
	var high := area - Vector2.ONE * inset
	var distances: Array = points.map(func(point: Vector2) -> float:
		return point.distance_to(area / 2.0))
	var order := range(points.size())
	order.sort_custom(func(a: int, b: int) -> bool: return distances[a] < distances[b])
	var spots: Array = []
	spots.resize(points.size())
	var placed: Array = []
	var taken := keep_out.grow(radius) if keep_out.has_area() else Rect2()
	for index: int in order:
		var raw: Vector2 = points[index]
		var inside := Rect2(low, high - low).has_point(raw)
		var at := raw
		if not inside:
			at = _free_edge(raw, Rect2(low, high - low), placed, radius * 2.0 + 1.0, taken)
		placed.append(at)
		spots[index] = [at, inside]
	return spots


## 가장자리(edge의 둘레)에서 raw에 가장 가까운 빈자리. 구석에서는 두 변을 모두 찾아본다.
static func _free_edge(
	raw: Vector2, edge: Rect2, placed: Array, gap: float, taken: Rect2
) -> Vector2:
	var home := raw.clamp(edge.position, edge.end)
	var best := home
	var nearest := INF
	for step in range(-6, 7):
		for way: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			var at := (home + way * step * (gap + 1.0) * 0.5).clamp(edge.position, edge.end)
			var on_edge := (is_equal_approx(at.x, edge.position.x) or is_equal_approx(at.x, edge.end.x)
				or is_equal_approx(at.y, edge.position.y) or is_equal_approx(at.y, edge.end.y))
			if not on_edge or taken.has_point(at) or _crowded(placed, at, gap):
				continue
			var away := at.distance_squared_to(home) + at.distance_to(raw) * 0.001
			if away < nearest:
				nearest = away
				best = at
	return best


static func _crowded(placed: Array, at: Vector2, gap: float) -> bool:
	for other: Vector2 in placed:
		if other.distance_to(at) < gap:
			return true
	return false


## 거점 원과 글자. 범위 안이면 실제 크기의 원, 밖이면 가장자리의 작은 표식.
func _draw_zone(zone: Array, spot: Array, scale_m: float) -> void:
	var color: Color = zone[2]
	var at: Vector2 = spot[0]
	var radius := ZONE_BADGE
	if spot[1]:
		radius = maxf(4.0 * scale_m, ZONE_BADGE)
		_under.disc(at, radius, Color(color, 0.22 if zone[3] else 0.12))
		_under.ring(at, radius, 1.5, Color(color, 0.85))
	else:
		_under.disc(at, radius, Color(0.0, 0.0, 0.0, 0.6))
		_under.ring(at, radius, 1.5, Color(color, 0.9))
	var font := UiStyle.FONT_BOLD
	var text := str(zone[0])
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ZONE_TEXT).x
	_zone_texts.append(
		[at + Vector2(-width / 2.0, font.get_ascent(ZONE_TEXT) * 0.5 - 1.0), text, color])


## 거점의 글자: 테두리를 모두 그린 다음 글자를 그린다.
func _draw_letters() -> void:
	for text: Array in _zone_texts:
		_letters.draw_string_outline(UiStyle.FONT_BOLD, text[0], text[1],
			HORIZONTAL_ALIGNMENT_LEFT, -1, ZONE_TEXT, 3, Color(0.0, 0.0, 0.0, 0.7))
	for text: Array in _zone_texts:
		_letters.draw_string(UiStyle.FONT_BOLD, text[0], text[1],
			HORIZONTAL_ALIGNMENT_LEFT, -1, ZONE_TEXT, text[2])


## 위(0)에서 시계 방향으로 angle만큼 돈 화살표.
func _draw_arrow(at: Vector2, angle: float, length: float, color: Color) -> void:
	if not _arrows.has(length):
		_arrows[length] = ShapeBatch.outline_of(PackedVector2Array([
			Vector2(0.0, -length), Vector2(length * 0.72, length * 0.7),
			Vector2(0.0, length * 0.28), Vector2(-length * 0.72, length * 0.7)]), 0.7, 0.8)
	_marks.stamp(_arrows[length], Transform2D(angle, at), color, Color(0.0, 0.0, 0.0, 0.75))


func _draw_cross(at: Vector2, arm: float, color: Color) -> void:
	_marks.line(at + Vector2(-arm, -arm), at + Vector2(arm, arm), 2.0, color)
	_marks.line(at + Vector2(-arm, arm), at + Vector2(arm, -arm), 2.0, color)


## 모서리마다 짧은 호박색 꺾쇠(HUD 패널과 같은 느낌).
func _draw_corners() -> void:
	var arm := 10.0
	var color := Color(UiStyle.ACCENT, 0.9)
	for corner: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
		var inward := Vector2(1.0 if corner.x == 0.0 else -1.0, 1.0 if corner.y == 0.0 else -1.0)
		_marks.box(Rect2(corner, Vector2(arm * inward.x, 2.0 * inward.y)).abs(), color)
		_marks.box(Rect2(corner + Vector2(0.0, 2.0 * inward.y),
			Vector2(2.0 * inward.x, (arm - 2.0) * inward.y)).abs(), color)
