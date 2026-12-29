extends RefCounted
## 맡은 자리가 없는 봇이 어디로 갈지. 아무 데나 떠돌지 않고, 싸움이 난 쪽으로 통로를 나눠 간다.
## - 최근에 우리 편이 적을 본 곳 가까이를 좋아하고, 다른 봇이 이미 가는 곳은 피한다.
## - 먼 길은 세 통로(왼쪽, 가운데, 오른쪽)와 맵이 고른 옆길 가운데 덜 붐비는 곳으로 돌아간다.
## - 멀리 보는 총(저격총, 기관총)은 전망 좋은 자리에 한동안 자리 잡는다.
## - 산탄총은 싸움이 난 곳 가까이에서 멀리서는 안 보이는 모퉁이를 골라 잠깐씩 기다린다(lurk).

const BotView := preload("res://game/bots/bot_view.gd")
const CoverMap := preload("res://game/bots/cover_map.gd")
const WeaponSense := preload("res://game/bots/weapon_sense.gd")
## 본 적을 기억하는 시간(초)과 좋아하는 거리(m).
const NEWS_TIME := 8.0
const NEWS_REACH := 16.0
const SHORT := 10.0
const FAR := 46.0
## 이보다 멀리 갈 때만 통로를 고른다(m).
const LANE_FROM := 24.0
## 통로의 가운데 지점을 기억해 두는 칸(m).
const LANE_CELL := 6.0
## 네 번째 통로의 번호: 맵이 고른 옆길(maps/arena_base.gd의 byways).
const ASIDE := 3
## 갈 곳을 고를 때 지점을 이만큼 건너뛰며 본다(시작은 아무 데나). 다 보지 않아도 고르는 데 충분하다.
const SAMPLE := 3
const STAY_MIN := 7.0
const STAY_MAX := 15.0
## 산탄총이 모퉁이에서 기다릴 확률과 시간(초), 소식이 있는 곳에서 떨어지는 거리(m).
const LURK_CHANCE := 0.6
const LURK_MIN := 5.0
const LURK_MAX := 10.0
const LURK_GAP := 11.0
## 붙어야 이기는 무기가 멀리서 보이는 지점을 꺼리는 정도.
const SHY := 2.0
## 이보다 넓은 맵(m²)은 먼 싸움이 많다(Harbor부터). 산탄총을 드는 봇을 줄인다.
const WIDE := 4500.0

var _points: Array = []
## 옆길의 지점들과, 먼 총의 자리들(없는 맵이면 비어 있다).
var _byways: Array = []
var _posts: Array = []
var _cover: CoverMap
var _size := Vector2(60.0, 80.0)
## 팀 -> 최근에 본 적의 자리들([위치, 시각]).
var _news := {}
## 봇 id -> 가는 곳, 봇 id -> 통로 번호, 봇 id -> 그 자리를 떠날 시각.
var _going := {}
var _lanes := {}
## [통로, 맵의 세로 칸] -> 그 통로에서 가장 가까운 지점.
var _lane_points := {}
var _until := {}


func use_map(map: Node3D, cover: CoverMap) -> void:
	var graph: Dictionary = map.call("nav_graph") if map.has_method("nav_graph") else {}
	_points = map.call("nav_points")
	_byways = (graph.get("byways", []) as Array).map(func(at: int) -> Vector3: return _points[at])
	_posts = graph.get("posts", [])
	_cover = cover
	var size: Variant = map.get("arena_size")
	_lane_points.clear()
	if size is Vector2 and (size as Vector2).x > 1.0:
		_size = size
	reset()


func is_wide() -> bool:
	return _size.x * _size.y >= WIDE


func reset() -> void:
	_news.clear()
	_going.clear()
	_lanes.clear()
	_until.clear()


func spotted(team: int, at: Vector3, now: float) -> void:
	if not _news.has(team):
		_news[team] = []
	var list: Array = _news[team]
	for row: Array in list:
		if at.distance_to(row[0]) < 6.0:
			row[0] = at
			row[1] = now
			return
	list.append([at, now])
	if list.size() > 8:
		list.pop_front()


## 자리를 잡고 지키는 중인지.
func settled(id: int, now: float) -> bool:
	return now < float(_until.get(id, -1.0))


## 다른 일을 맡아 떠난다.
func leave(id: int) -> void:
	_going.erase(id)
	_lanes.erase(id)
	_until.erase(id)


## 다음에 갈 곳: {spot, via(없으면 INF), hold(자리를 지킬지)}.
func plan(id: int, team: int, view: BotView, courage: float, now: float) -> Dictionary:
	leave(id)
	if _points.is_empty():
		return {"spot": view.feet, "via": Vector3.INF, "hold": false}
	var sense: WeaponSense = WeaponSense.of(view.primary)
	var news := _fresh_news(team, now)
	if sense.holds_angles() and randf() < 0.75:
		_until[id] = now + randf_range(STAY_MIN, STAY_MAX) + 6.0
		var toward: Vector3 = news[0] if not news.is_empty() else -view.feet
		var spot := perch(id, toward)
		_going[id] = spot
		return {"spot": spot, "via": Vector3.INF, "hold": true}
	if sense.style == WeaponSense.Style.SCATTER and _cover != null and randf() < LURK_CHANCE:
		_until[id] = now + randf_range(LURK_MIN, LURK_MAX) + 4.0
		var ambush := lurk(id, view.feet, news[0] if not news.is_empty() else Vector3.ZERO)
		_going[id] = ambush
		return {"spot": ambush, "via": Vector3.INF, "hold": true}
	var best: Vector3 = _points[0]
	var best_value := -INF
	for index in range(randi() % SAMPLE, _points.size(), SAMPLE):
		var point: Vector3 = _points[index]
		var value := _value(id, point, view.feet, news, courage) + randf() * 14.0
		if sense.wants_close() and _cover != null:
			# 붙어야 이기는 무기는 멀리서 보이는 빈터를 피해 다닌다.
			value -= _cover.exposure(index) * SHY
		if value > best_value:
			best = point
			best_value = value
	_going[id] = best
	return {"spot": best, "via": lane_point(id, view.feet, best), "hold": false}


## 저격 자리: 전망 좋은 곳과 긴 길의 끝 가운데 toward에서 알맞게 떨어지고 다른 봇이 없는 곳.
func perch(id: int, toward: Vector3) -> Vector3:
	var choices: Array = _cover.overlooks(10) + _posts if _cover != null else _points
	var best: Vector3 = choices[0] if not choices.is_empty() else toward
	var best_value := -INF
	for point: Vector3 in choices:
		var gap := point.distance_to(toward)
		var value := -absf(gap - 28.0) + randf() * 12.0 - _crowd(id, point)
		if value > best_value:
			best = point
			best_value = value
	return best


## 산탄총이 기다릴 모퉁이: 싸움이 난 곳(toward) 가까이에 있고 멀리서는 안 보이는 벽 옆.
func lurk(id: int, feet: Vector3, toward: Vector3) -> Vector3:
	var best := feet
	var best_value := -INF
	for index in range(randi() % SAMPLE, _points.size(), SAMPLE):
		var point: Vector3 = _points[index]
		var value := -absf(point.distance_to(toward) - LURK_GAP) - _cover.exposure(index) * SHY \
			- feet.distance_to(point) * 0.3 - _crowd(id, point) + randf() * 8.0
		if value > best_value:
			best = point
			best_value = value
	var walls := _cover.posts(best, 0.0, 3.5)
	return walls[randi() % walls.size()] if not walls.is_empty() else best


## from에서 to로 멀리 갈 때 지나갈 통로의 가운데 지점. 가깝거나 너무 돌아가면 INF.
func lane_point(id: int, from: Vector3, to: Vector3) -> Vector3:
	var straight := from.distance_to(to)
	if straight < LANE_FROM or _points.is_empty():
		return Vector3.INF
	var counts := [0, 0, 0, 0]
	for other: int in _lanes:
		if other != id:
			counts[_lanes[other]] += 1
	var best := Vector3.INF
	var best_cost := INF
	for lane in (counts.size() if not _byways.is_empty() else ASIDE):
		var point := _lane_middle(lane, (from.z + to.z) * 0.5) if lane < ASIDE else \
			_byways[randi() % _byways.size()] as Vector3
		var detour := (from.distance_to(point) + point.distance_to(to)) / maxf(straight, 1.0)
		if detour > 1.7:
			continue
		var cost: float = counts[lane] * 1.2 + detour * 2.0 + randf() * 1.6
		if cost < best_cost:
			best_cost = cost
			best = point
			_lanes[id] = lane
	return best


func _value(id: int, point: Vector3, feet: Vector3, news: Array, courage: float) -> float:
	var distance := feet.distance_to(point)
	var value := 0.0
	if distance < SHORT:
		value -= (SHORT - distance) * 3.0
	elif distance > FAR:
		value -= distance - FAR
	for at: Vector3 in news:
		var gap := point.distance_to(at)
		if gap < NEWS_REACH:
			value += (NEWS_REACH - gap) * lerpf(0.5, 1.1, courage)
			break
	return value - _crowd(id, point)


func _crowd(id: int, point: Vector3) -> float:
	var cost := 0.0
	for other: int in _going:
		if other != id and point.distance_to(_going[other]) < 9.0:
			cost += 9.0
	return cost


## 아직 쓸 만한 소식(새것부터).
func _fresh_news(team: int, now: float) -> Array:
	var list: Array = _news.get(team, [])
	list = list.filter(func(row: Array) -> bool: return now - float(row[1]) < NEWS_TIME)
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) > float(b[1]))
	_news[team] = list
	return list.map(func(row: Array) -> Vector3: return row[0])


func _lane_middle(lane: int, z: float) -> Vector3:
	var cell := Vector2i(lane, roundi(z / LANE_CELL))
	if not _lane_points.has(cell):
		_lane_points[cell] = _closest(
			Vector3((lane - 1) * _size.x * 0.33, 0.0, cell.y * LANE_CELL))
	return _lane_points[cell]


func _closest(at: Vector3) -> Vector3:
	var best: Vector3 = _points[0]
	for point: Vector3 in _points:
		if Vector2(point.x - at.x, point.z - at.z).length_squared() \
				< Vector2(best.x - at.x, best.z - at.z).length_squared():
			best = point
	return best
