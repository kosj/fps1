extends RefCounted
## 하드포인트 화면 표시(game/net/match_view.gd가 쓴다). Hardpoint.status_for 결과를 받아
## - 바닥 표시: 열린 하드포인트는 점수를 얻는 팀 색으로 진하게, 예고된 다음 자리는 흐리게
## - 점수 막대 아래 하드포인트 칸(hud.hill)과 미니맵. 번호가 아니라 구역 이름(콜아웃)으로 말한다.
## - 알림과 효과음: 열림, 옮김 예고, 확보, 빼앗김, 경합(같은 알림은 몇 초 안에 반복하지 않는다)
## - 하드포인트 위에서 점수를 얻은 시간 XP_EVERY초마다 경험치

const ZoneMarker := preload("res://game/match/zone_marker.gd")
const Hardpoint := preload("res://game/match/hardpoint.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const XP_EVERY := 5
const NOTICE_GAP_MS := 4000

## 지금 하드포인트 판인지(상태를 받고 있는지).
var active := false
var _markers: Array = []
var _last: Array = []
var _said := {}


## data: [열린 거점(-1), 다음 거점, 남은 시간, 점수 얻는 팀, 경합인지, 내 점령 시간(초)].
## view는 MatchView(팀 색, 경험치, 아나운서). data가 비어 있으면 하드포인트 판이 아니다.
func show(view, parent: Node, hud, map: Node, data: Array) -> void:
	if data.size() < 6:
		if active:
			leave(view, hud)
		return
	var zones: Array = Hardpoint.zones_of(map) if map != null else []
	if zones.is_empty():
		return
	active = true
	if view.announcer != null:
		view.announcer.domination = true
	var current := int(data[0])
	var next := int(data[1])
	var left := float(data[2])
	var holder := int(data[3])
	var contested := bool(data[4])
	_place_markers(view, parent, zones, current, next, holder, contested, left)
	if hud != null:
		_show_hud(view, hud, map, zones, data)
	if not _last.is_empty():
		_announce(view, hud, map, zones, data)
	_last = data.duplicate()


## 하드포인트 판이 끝났을 때(서버가 판마다 방식을 바꾼다).
func leave(view, hud) -> void:
	active = false
	_last = []
	if view.announcer != null:
		view.announcer.domination = false
	for marker: Node in _markers:
		marker.queue_free()
	_markers.clear()
	if hud != null:
		if hud.get("hill") != null:
			hud.hill.visible = false
		if hud.minimap != null:
			hud.minimap.set_zones([])


## 맵이 바뀌면 바닥 표시를 지운다(다음 상태에서 새 맵 것으로 다시 만든다).
func clear_markers() -> void:
	for marker: Node in _markers:
		marker.queue_free()
	_markers.clear()


## 상태 문구와 글자 칸 색: 점수를 얻는 팀(아군/적), 경합, 비어 있음, 열리기 전.
static func describe(current: int, holder: int, contested: bool, own_team: int) -> Array:
	if current < 0:
		return ["STARTING", Color(0.0, 0.0, 0.0, 0.55)]
	if contested:
		return ["CONTESTED", UiStyle.ACCENT]
	if holder < 0:
		return ["NEUTRAL", Color(0.0, 0.0, 0.0, 0.55)]
	if holder == own_team:
		return ["SECURED", Color(UiStyle.ally(), 0.75)]
	return ["ENEMY HOLDS", Color(UiStyle.enemy(), 0.75)]


func _place_markers(
	view, parent: Node, zones: Array, current: int, next: int, holder: int, contested: bool,
	left: float
) -> void:
	while parent != null and _markers.size() < zones.size():
		var zone: Array = zones[_markers.size()]
		var marker := ZoneMarker.new(str(zone[0]))
		marker.position = zone[1]
		parent.add_child(marker)
		_markers.append(marker)
	var revealing := current < 0 or left <= Hardpoint.REVEAL_TIME
	for index in _markers.size():
		var marker: Node3D = _markers[index]
		marker.visible = index == current or (revealing and index == next and next != current)
		if index == current:
			var color: Color = UiStyle.ACCENT if contested else view.relative_color(holder)
			marker.set_state(color, 0.6)
		else:
			marker.set_state(Color(0.85, 0.87, 0.9), 0.0)


## 자리의 이름: 맵의 구역 이름(N WAREHOUSE), 이름이 없으면 번호나 글자.
static func place_name(map: Node, zone: Array) -> String:
	var named := ""
	if map != null and map.has_method("callout_at"):
		named = map.call("callout_at", zone[1])
	return named if not named.is_empty() else str(zone[0])


func _show_hud(view, hud, map: Node, zones: Array, data: Array) -> void:
	var current := int(data[0])
	var next := int(data[1])
	var left := float(data[2])
	var info := describe(current, int(data[3]), bool(data[4]), view.own_team)
	var letter := str(zones[current][0]) if current >= 0 else ""
	var revealing := current < 0 or left <= Hardpoint.REVEAL_TIME
	var next_letter := str(zones[next][0]) if revealing and next != current else ""
	var span := Hardpoint.START_DELAY if current < 0 else Hardpoint.HILL_TIME
	if hud.get("hill") != null:
		hud.hill.visible = true
		var place := place_name(map, zones[current]) if current >= 0 else ""
		var coming := place_name(map, zones[next]) if not next_letter.is_empty() else ""
		hud.hill.set_state(letter, info[0], info[1], bool(data[4]), ceili(maxf(left, 0.0)),
			left / span, coming, place)
	if hud.minimap != null:
		var spots: Array = []
		if current >= 0:
			var color: Color = UiStyle.ACCENT if bool(data[4]) else view.hud_color(int(data[3]))
			spots.append([letter, zones[current][1], color, int(data[3]) >= 0])
		if not next_letter.is_empty():
			spots.append([next_letter, zones[next][1], UiStyle.NEUTRAL, false])
		hud.minimap.set_zones(spots)


## 지난 상태와 비교해 바뀐 것을 알린다. 첫 상태(접속 직후)는 기준으로만 삼는다.
func _announce(view, hud, map: Node, zones: Array, data: Array) -> void:
	var current := int(data[0])
	var before := int(_last[0])
	if current >= 0 and current != before:
		_notice(hud, "HARDPOINT ONLINE  ·  %s" % place_name(map, zones[current]), "uav")
	elif current >= 0 and float(_last[2]) > Hardpoint.REVEAL_TIME \
			and float(data[2]) <= Hardpoint.REVEAL_TIME:
		var coming := place_name(map, zones[int(data[1])])
		_notice(hud, "HARDPOINT MOVING  ·  NEXT: %s" % coming, "uav")
	var holder := int(data[3])
	var contested := bool(data[4])
	if contested and not bool(_last[4]):
		_notice(hud, "HARDPOINT CONTESTED", "alarm")
	elif not contested and holder >= 0 and holder != int(_last[3]):
		if holder == view.own_team:
			_notice(hud, "HARDPOINT SECURED", "ready")
		else:
			_notice(hud, "ENEMY HAS THE HARDPOINT", "jam")
	# 하드포인트 위에서 점수를 얻은 시간이 XP_EVERY초 쌓일 때마다 경험치.
	var chunks := floori(float(data[5]) / XP_EVERY) - floori(float(_last[5]) / XP_EVERY)
	if view.xp != null:
		for chunk in maxi(chunks, 0):
			view.xp.on_hill()


func _notice(hud, text: String, cue: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_said.get(text.get_slice(" ", 1), -100000)) < NOTICE_GAP_MS:
		return
	_said[text.get_slice(" ", 1)] = now
	if hud == null:
		return
	hud.show_notice(text)
	if hud.streaks != null:
		hud.streaks.cue(cue)
