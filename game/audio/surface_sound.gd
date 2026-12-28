extends RefCounted
## 어떤 자리의 바닥이나 벽이 무슨 재질인지 알려 준다(발소리와 탄착음을 고를 때).
## 맵이 기록한 상자 목록(arena_base.gd의 layout_boxes: [중심, 크기, 재질 이름])에서 찾으므로
## 맵의 충돌체에는 아무 표시도 필요 없다. 재질 이름은 game/world/surfaces.gd의 것이다.

const Turned := preload("res://maps/turned.gd")
const DEFAULT := "concrete"
## 재질 이름의 앞머리 → 소리 갈래. 가장 긴 앞머리가 이기고, 아무것도 아니면 콘크리트다.
const FAMILIES := {
	"container": "metal", "barrels": "metal", "warehouse": "metal", "roof": "metal",
	"shed": "metal", "shed_glass": "concrete", "deck": "metal", "machine": "metal",
	"tank": "metal", "rack": "metal", "rail": "metal", "column": "metal", "beacon": "metal",
	"radar": "metal", "water_tower": "metal",
	"crate": "wood", "planks": "wood", "ground": "dirt", "snow": "snow", "roof_snow": "snow",
}
## 상자에서 이만큼(m) 떨어진 점까지 그 상자에 닿은 것으로 본다.
const REACH := 0.18
## 발밑은 조금 더 멀리 본다. 비탈은 토막 낸 상자로 적혀 있어 실제 바닥과 높이가 어긋난다.
const FLOOR_REACH := 0.32
const CELL := 4.0

static var _map_id := 0
static var _box_count := 0
static var _cells := {}


## 재질 이름 → concrete, metal, wood, dirt, snow.
static func family(kind: String) -> String:
	var found := DEFAULT
	var longest := 0
	for start: String in FAMILIES:
		if start.length() > longest and kind.begins_with(start):
			found = FAMILIES[start]
			longest = start.length()
	return found


## 맵(arena 그룹)의 point에 있는 재질의 갈래. floor_only면 발밑의 바닥을 찾는다.
static func at(map: Node, point: Vector3, floor_only := false) -> String:
	if map == null or map.get("layout_boxes") == null:
		return DEFAULT
	var boxes: Array = map.get("layout_boxes")
	if map.get_instance_id() != _map_id or boxes.size() != _box_count:
		_index(map, boxes)
	var found := _ground(map)
	var nearest := FLOOR_REACH if floor_only else REACH
	for box: Array in _cells.get(_cell(point), []):
		var gap := _gap(point, box, floor_only)
		if gap < nearest:
			nearest = gap
			found = family(box[2])
	return found


## 점에서 상자 겉면까지의 거리. floor_only면 윗면까지만 잰다.
static func _gap(point: Vector3, box: Array, floor_only: bool) -> float:
	var away := Turned.gap(box, point)
	if floor_only:
		if maxf(away.x, away.z) > REACH:
			return INF
		return absf(point.y - (box[0].y + box[1].y * 0.5))
	var outside := Vector3(maxf(away.x, 0.0), maxf(away.y, 0.0), maxf(away.z, 0.0)).length()
	return outside if outside > 0.0 else absf(maxf(away.x, maxf(away.y, away.z)))


## 상자가 없는 바닥의 재질: 맵 이름마다 정해 둔 것.
static func _ground(map: Node) -> String:
	return {"compound": "dirt", "outpost": "snow"}.get(map_name(map), DEFAULT)


## 맵 장면의 이름("harbor" 등).
static func map_name(map: Node) -> String:
	var script := map.get_script() as Script
	return script.resource_path.get_file().get_basename() if script != null else ""


## 계단과 비탈은 상자에 "ramp"라고만 적혀 있다. 맵의 목록(half_ramps: [낮은 끝, 높은 끝, 너비, 재질, 모양])과
## 그 짝(180도 돌린 것, reflect면 비춘 것) 가운데 가장 가까운 것의 재질을 쓴다.
static func ramp_kind(ramps: Variant, point: Vector3, reflect := false) -> String:
	var twin := Vector3(1.0 if reflect else -1.0, 1.0, -1.0)
	var found := ""
	var nearest := INF
	if not ramps is Array:
		return found
	for ramp: Array in ramps:
		for turn: Vector3 in [Vector3.ONE, twin]:
			var on := Geometry3D.get_closest_point_to_segment(point, ramp[0] * turn, ramp[1] * turn)
			if on.distance_to(point) < nearest:
				nearest = on.distance_to(point)
				found = str(ramp[3])
	return found


static func _index(map: Node, boxes: Array) -> void:
	_map_id = map.get_instance_id()
	_box_count = boxes.size()
	_cells.clear()
	var reflect: bool = map.get("reflect") == true
	for box: Array in boxes:
		if box.size() < 3 or not box[2] is String:
			continue
		var entry := box
		if box[2] == "ramp":
			entry = [box[0], box[1], ramp_kind(map.get("half_ramps"), box[0], reflect)]
		var half := Turned.reach_of(box) + Vector3.ONE * REACH
		var from := _cell(box[0] - half)
		var to := _cell(box[0] + half)
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				var key := Vector2i(x, z)
				if not _cells.has(key):
					_cells[key] = []
				_cells[key].append(entry)


static func _cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.z / CELL))
