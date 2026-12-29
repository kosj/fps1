extends Node3D
## 대칭 경기장 맵의 공통 부분. 맵은 절반(z > 0)만 정의하고, 여기서 짝을 복사해 두 팀의 조건을 같게
## 만든다. 스폰, 거점, 봇 이동 그래프도 같은 방식으로 펼친다. 짝을 만드는 방법은 둘이다:
## - 돌리기(기본): 180도 돌린다. 왼쪽 길이 상대의 왼쪽 길이라, 두 팀이 서로 다른 옆길에서 유리하다.
## - 비추기(reflect): z = 0 선에 비춘다. 두 팀이 같은 쪽 옆길을 두고 다투고, 거점 B를 옆으로 옮길 수 있다.
##
## 맵 스크립트는 _init에서 아래 변수들을 채우고 _ready에서 build_arena를 부른다. 충돌이 있는 것은
## 모두 이 목록들에 있으므로, 꾸밈은 목록을 읽어 충돌을 건드리지 않고 얹을 수 있다.
## - 배치를 고치면 tests/smoke/nav_bake로 이동 그래프의 연결(<맵>_nav.gd)을 다시 굽고
##   tests/smoke/map_check로 검사한다.
## - 바닥을 파면(half_pits, center_pits) 씬의 평평한 바닥 대신 구덩이를 뺀 바닥판을 놓는다.
## - 짝의 종류를 따로 주면(half_boxes, half_rounds) 충돌은 같고 모양만 다르다: 남쪽과 북쪽을 구분하는 표지물.
## - 상자의 맨 끝에 숫자를 적으면 그 각도(도)만큼 비스듬히 놓는다(maps/turned.gd). 무심코 세워 둔 것처럼
##   보여야 하는 컨테이너, 상자, 차에 쓴다. 벽과 바닥판은 돌리지 않는다.

const Surfaces := preload("res://game/world/surfaces.gd")
const Crates := preload("res://game/world/crates.gd")
const Dressing := preload("res://maps/dressing.gd")
const Ambience := preload("res://game/audio/ambience.gd")
const Kit := preload("res://maps/arena_kit.gd")
const MapLook := preload("res://game/world/map_look.gd")
const Pits := preload("res://maps/arena_pits.gd")
const Turned := preload("res://maps/turned.gd")
const CONTAINER_KINDS := ["container", "container_blue", "container_rust"]
const CONTAINER := "container"
## 2단으로 쌓은 컨테이너(위 칸도 총알을 막는다). 크기와 중심은 아래 칸 것을 적는다.
const STACK := "stack"
## 종류 이름이 이렇게 끝나는 상자는 충돌만 있고 보이지 않는다. 겉모양은 맵의 decor가 따로 짓는다(트럭, 바위).
const UNSEEN := "_unseen"
## 구덩이가 있는 맵의 바닥판 두께와, 구덩이 벽에 두르는 판의 두께(m).
const FLOOR_THICK := 4.0
const LINING := 0.02

## 짝을 만드는 방법: false면 180도 돌리고, true면 z = 0 선에 비춘다.
var reflect := false

## 바닥을 판 곳: [가운데(x, z), 크기(x, z), 깊이]. 바닥 재질과 벽 재질은 pit_kinds가 정한다.
var half_pits: Array = []
var center_pits: Array = []
var pit_kinds := ["floor", "slab"]
## 절반의 구조물: [중심, 크기, 재질 종류, (선택) 돌린 짝의 종류, (선택) 비스듬히 놓는 각도(도)].
var half_boxes: Array = []
## 가운데 한 번만 놓는 구조물(짝이 자기 자신이다): [중심, 크기, 재질 종류, (선택) 각도(도)].
var center_boxes: Array = []
## 둥근 구조물(탱크, 탑): [바닥 중심, 반지름, 높이, 재질 종류, (선택) 돌린 짝의 종류].
var half_rounds: Array = []
## 걸어 오르는 계단과 비탈: [낮은 끝 가운데, 높은 끝 가운데, 너비, 재질 종류, "steps" 또는 "slope"].
## 종류가 _unseen으로 끝나면 충돌만 있다(Outpost의 눈 비탈).
var half_ramps: Array = []
## 난간: [시작, 끝](바닥판 높이의 점). 사람만 막고 총알과 시야는 지나간다.
var half_rails: Array = []
var center_rails: Array = []
## 보이지 않는 사람 막이: [중심, 크기]. 올라가면 안 되는 지붕에 쓴다.
var half_clips: Array = []
var center_clips: Array = []
## 벽에 칠한 큰 글자: [자리, 글자가 바라보는 방향(도), 글자, 돌린 짝의 글자, 글자 높이(m)].
var half_signs: Array = []
## 이름 붙은 구역: [남쪽 이름, 북쪽 이름, 중심, 크기]. 크기의 y는 높이 범위(중심에서 위아래 절반씩).
var half_areas: Array = []
## 가운데 구역: [이름, 중심, 크기]. 앞에 있는 것이 먼저다(위층을 먼저 적는다).
var center_areas: Array = []
## 두 진영의 색(벽의 띠와 글자 판): [남쪽, 북쪽]. 팀 색(파랑, 빨강)과 헷갈리지 않는 색을 쓴다.
var side_colors := [Color(0.93, 0.62, 0.1), Color(0.1, 0.55, 0.5)]

## 0팀(z > 0) 스폰: [위치, 바라보는 방향(도, 0이 -z), (선택) 앞쪽 무리의 번호 1, 2]. 1팀은 짝의 자리를 쓴다.
## 앞쪽 스폰은 서로 다른 옆길에 둔 작은 무리 둘이다. 언제 쓰는지는 game/match/spawn_picker.gd가 정한다.
var half_spawns: Array = []
## 점령전 거점 A(0팀 진영 쪽)와 이름. C는 그 짝이다. B는 보통 가운데이고, 비추는 맵은 z = 0 선 위의 어디든.
var home_zone := Vector3.ZERO
var center_zone := Vector3.ZERO
var zone_names := ["A", "B", "C"]
## 하드포인트가 열리는 자리의 차례(game/match/hardpoint.gd). 비우면 거점 세 곳을 쓴다.
var hills: Array = []
## 폭탄전의 두 자리(game/match/bomb_rules.gd). 0팀 진영 쪽 절반의 것만 적고, 1팀이 지킬 때는 짝을 쓴다. 지키는
## 팀이 10 ~ 18 m 먼저 닿고, 들어오는 길이 둘 이상이고, 숨어서 놓을 곳이 있어야 한다(map_check가 잰다).
var bomb_sites: Array = []
## 봇이 일부러도 지나 보는 옆길의 구역 이름들(남쪽 이름이나 가운데 이름). 늘 가장 빠른 길은 아니라서 그냥 두면
## 아무도 가지 않는다. 북쪽 이름은 저절로 따라온다.
var byways: Array = []
## 곧게 트인 긴 길의 양 끝에 선 자리: [우리 쪽, 상대 쪽]. 먼 총을 든 봇이 고르고, map_check가 서로 보이는지와
## 거리를 잰다.
var long_lanes: Array = []

## 이동 그래프의 절반 지점과, 가운데 지점들(짝도 이 안에 있거나 자기 자신이 짝이다).
var half_nodes: Array = []
var center_nodes: Array = []
## 구워 둔 연결: 전체 지점 번호 쌍(절반, 가운데, 돌린 절반 순). tests/smoke/nav_bake가 만든다.
var links: Array = []
## 뛰어내리는 한쪽 길: [half_nodes 번호, half_nodes 번호].
var half_drops: Array = []

## 미니맵이 읽는 경기장 크기([가로(x), 세로(z)])와 충돌 상자 목록([중심, 크기, 재질 종류, (선택) 각도(도)]).
var arena_size := Vector2.ZERO
var layout_boxes: Array = []
## 사람이 걸어서 닿아도 되는 가장 높은 바닥(m). 이보다 높은 곳에 닿으면 map_check가 실패한다.
var reach_limit := 3.6
## 지금까지 놓은 상자 중 전용 모델이 없는 것: 종류마다 한 메시로 묶어 그린다(그리기 횟수를 줄인다).
var _plain_boxes := {}
var _shadows: Array = []


## 바깥 벽과 구조물을 만든다. size는 경기장의 [가로(x), 세로(z)] 크기.
func build_arena(size: Vector2, wall_height: float, wall_kind: String) -> void:
	arena_size = size
	add_to_group(&"arena")
	if not (half_pits.is_empty() and center_pits.is_empty()):
		_dig_floor(size)
	_add_boundary(size, wall_height, wall_kind)
	for index in half_boxes.size():
		_add_half_box(half_boxes[index], index)
	for box: Array in center_boxes:
		add_box(box[0], box[1], box[2], Turned.yaw_of(box))
	for item: Array in half_rounds:
		add_round(item[0], item[1], item[2], item[3])
		add_round(mirror(item[0]), item[1], item[2], item[4] if item.size() > 4 else item[3])
	for item: Array in half_ramps:
		add_ramp(item[0], item[1], item[2], item[3], item[4])
		add_ramp(mirror(item[0]), mirror(item[1]), item[2], item[3], item[4])
	for rail: Array in half_rails:
		Kit.add_rail(self, rail[0], rail[1])
		Kit.add_rail(self, mirror(rail[0]), mirror(rail[1]))
	for rail: Array in center_rails:
		Kit.add_rail(self, rail[0], rail[1])
	for clip: Array in half_clips:
		Kit.add_clip(self, clip[0], clip[1])
		Kit.add_clip(self, mirror(clip[0]), clip[1])
	for clip: Array in center_clips:
		Kit.add_clip(self, clip[0], clip[1])
	for item: Array in half_signs:
		Kit.add_sign(self, item[0], item[1], item[2], item[4], side_colors[0])
		Kit.add_sign(self, mirror(item[0]), twin_yaw(item[1]), item[3], item[4], side_colors[1])
	for kind: String in _plain_boxes:
		Kit.add_box_batch(self, _plain_boxes[kind], Surfaces.material(kind))
	_plain_boxes.clear()
	Kit.add_contact_shadows(self, _shadows)
	MapLook.dress(self)


## 바깥 벽과 그 안쪽 면에 붙은 보이지 않는 높은 막이. 벽 위로 올라가거나 넘어갈 수 없다.
func _add_boundary(size: Vector2, wall_height: float, wall_kind: String) -> void:
	var half_x := size.x / 2.0 + 0.5
	var half_z := size.y / 2.0 + 0.5
	var y := wall_height / 2.0
	for side: float in [-1.0, 1.0]:
		add_box(Vector3(side * half_x, y, 0.0), Vector3(1.0, wall_height, size.y + 2.0), wall_kind)
		add_box(Vector3(0.0, y, side * half_z), Vector3(size.x + 2.0, wall_height, 1.0), wall_kind)
		Kit.add_clip(self, Vector3(side * (half_x + 0.45), 15.0, 0.0),
			Vector3(2.0, 32.0, size.y + 6.0))
		Kit.add_clip(self, Vector3(0.0, 15.0, side * (half_z + 0.45)),
			Vector3(size.x + 6.0, 32.0, 2.0))
		# 진영을 알아보는 색 띠: 자기 쪽 뒷벽과 양 옆벽의 진영 쪽 끝.
		var color: Color = side_colors[0] if side > 0.0 else side_colors[1]
		Kit.add_side_band(self, size, wall_height, side, color)


func _add_half_box(box: Array, index: int) -> void:
	var kind: String = box[2]
	var other: String = box[3] if box.size() > 3 and box[3] is String else kind
	var yaw := Turned.yaw_of(box)
	var twin := twin_turn(yaw)
	if kind == CONTAINER or kind == STACK:
		# 컨테이너는 색을 섞는다. 2단은 위 칸도 만든다.
		var stacked := kind == STACK
		kind = CONTAINER_KINDS[index % CONTAINER_KINDS.size()]
		other = CONTAINER_KINDS[(index + 1) % CONTAINER_KINDS.size()]
		if stacked:
			var above := Vector3(0.0, (box[1] as Vector3).y, 0.0)
			add_box(box[0] + above, box[1], other, yaw)
			add_box(mirror(box[0]) + above, box[1], kind, twin)
			# 2단 컨테이너 위는 설 자리가 아니다. 가까운 높은 자리에서 뛰어도 올라서지 못하게 막는다.
			Kit.add_clip(self, box[0] + above * 2.0, box[1], yaw)
			Kit.add_clip(self, mirror(box[0]) + above * 2.0, box[1], twin)
	add_box(box[0], box[1], kind, yaw)
	add_box(mirror(box[0]), box[1], other, twin)


func spawn_count() -> int:
	return half_spawns.size() * 2


## 앞쪽 절반 번호는 0팀, 뒤쪽 절반 번호는 1팀 스폰이다.
func spawn_point(index: int) -> Transform3D:
	var wrapped := index % spawn_count()
	var spawn: Array = half_spawns[wrapped % half_spawns.size()]
	var home := wrapped < half_spawns.size()
	var yaw := deg_to_rad(float(spawn[1]) if home else twin_yaw(spawn[1]))
	var at: Vector3 = spawn[0] if home else mirror(spawn[0])
	return Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), at)


## 앞쪽 옆길의 스폰인지.
func spawn_is_front(index: int) -> bool:
	return spawn_group(index) > 0


## 스폰의 무리: 0은 진영, 1과 2는 앞쪽 옆길의 무리.
func spawn_group(index: int) -> int:
	var spawn: Array = half_spawns[index % half_spawns.size()]
	return int(spawn[2]) if spawn.size() > 2 else 0


## 이 팀이 쓸 수 있는 스폰 번호.
func spawn_indices_for(team: int) -> Array:
	var indices: Array = []
	for index in half_spawns.size():
		indices.append(index + team * half_spawns.size())
	return indices


## 점령전 거점 [이름, 중심]: A는 0팀 진영 쪽, B는 가운데 선, C는 1팀 진영 쪽.
func capture_zones() -> Array:
	return [
		[zone_names[0], home_zone], [zone_names[1], center_zone], [zone_names[2], mirror(home_zone)],
	]


## 하드포인트 자리 [이름, 중심]. 열리는 차례대로다.
func hill_zones() -> Array:
	if hills.is_empty():
		return capture_zones()
	var zones: Array = []
	for index in hills.size():
		zones.append([str(index + 1), hills[index]])
	return zones


## 이 자리의 구역 이름(콜아웃). 이름 붙은 구역이 아니면 빈 문자열. HUD와 미니맵이 쓸 수 있다.
func callout_at(at: Vector3) -> String:
	for area: Array in center_areas:
		if _within(at, area[1], area[2]):
			return area[0]
	for area: Array in half_areas:
		if _within(at, area[2], area[3]):
			return area[0]
		if _within(at, mirror(area[2]), area[3]):
			return area[1]
	return ""


static func _within(at: Vector3, center: Vector3, size: Vector3) -> bool:
	var offset := (at - center).abs()
	return offset.x <= size.x * 0.5 and offset.y <= size.y * 0.5 and offset.z <= size.z * 0.5


func nav_points() -> Array:
	return nav_graph()["points"]


## 봇 이동 그래프. points는 지점 목록, edges는 양쪽으로 걸어갈 수 있는 지점 번호 쌍,
## drops는 뛰어내리는 한쪽 길 [위, 아래], byways는 옆길의 지점 번호,
## posts는 먼 총의 자리들.
func nav_graph() -> Dictionary:
	var points: Array = []
	points.append_array(half_nodes)
	points.append_array(center_nodes)
	for node: Vector3 in half_nodes:
		points.append(mirror(node))
	var drops: Array = []
	var shift := half_nodes.size() + center_nodes.size()
	for drop: Array in half_drops:
		drops.append([drop[0], drop[1]])
		drops.append([shift + int(drop[0]), shift + int(drop[1])])
	var aside: Array = []
	var names := _byway_names()
	for index in points.size():
		if callout_at(points[index]) in names:
			aside.append(index)
	return {"points": points, "edges": links, "drops": drops, "byways": aside,
		"posts": _long_posts()}


## 옆길의 구역 이름(북쪽 짝까지).
func _byway_names() -> Array:
	var names := byways.duplicate()
	for area: Array in half_areas:
		if area[0] in byways:
			names.append(area[1])
	return names


## 먼 총의 자리들: 긴 길의 양 끝과 그 짝.
func _long_posts() -> Array:
	var posts: Array = []
	for lane: Array in long_lanes:
		for post: Vector3 in [lane[0], lane[1], mirror(lane[0]), mirror(lane[1])]:
			if not posts.any(func(at: Vector3) -> bool: return at.distance_to(post) < 1.0):
				posts.append(post)
	return posts


## 상대편 짝의 자리.
func mirror(point: Vector3) -> Vector3:
	return Vector3(point.x if reflect else -point.x, point.y, -point.z)


## 상대편 짝이 바라보는 방향(도).
func twin_yaw(yaw: float) -> float:
	return 180.0 - yaw if reflect else yaw + 180.0


## 비스듬히 놓은 상자의 짝이 도는 각도(도). 상자는 반 바퀴 돌려도 같으므로 비출 때만 뒤집힌다.
func twin_turn(yaw: float) -> float:
	return -yaw if reflect else yaw


## 절반으로 짠 모양을 두 번 놓는 자리: 적은 그대로와 그 짝(game/world/sculpt.gd의 at에 준다).
func twin_places() -> Array:
	var turn := Basis.from_scale(Vector3(1.0, 1.0, -1.0)) if reflect else Basis(Vector3.UP, PI)
	return [Transform3D.IDENTITY, Transform3D(turn, Vector3.ZERO)]


## 구덩이를 뺀 바닥판, 구덩이 바닥, 구덩이 벽. 씬에 있던 평평한 바닥은 치운다.
## 바닥판은 layout_boxes에 넣지 않는다(윗면이 땅이다). 구덩이 바닥은 넣어 미니맵과 발소리가 읽는다.
func _dig_floor(size: Vector2) -> void:
	var old := get_node_or_null("Floor")
	if old != null:
		remove_child(old)
		old.queue_free()
	var pits: Array = center_pits.duplicate()
	for pit: Array in half_pits:
		pits.append(pit)
		pits.append([mirror(pit[0]), pit[1], pit[2]])
	var parts := Pits.dig(size + Vector2.ONE * 2.0, pits, FLOOR_THICK, LINING)
	for box: Array in parts["ground"]:
		Kit.add_solid(self, box[0], box[1])
	Kit.add_box_batch(self, parts["ground"], Surfaces.material(pit_kinds[0]))
	for box: Array in parts["bottom"]:
		add_box(box[0], box[1], pit_kinds[0])
	Kit.add_box_batch(self, parts["lining"], Surfaces.material(pit_kinds[1]))


## 충돌이 있는 상자 구조물 하나. 그 크기의 엄폐물 모델이 있으면 모델을, 없으면 상자를 보여 준다.
## build_arena 안에서 놓은 상자는 종류마다 한 메시로 묶는다. 그 뒤에 놓은 상자는 충돌만 생기므로
## 부른 쪽이 Kit.add_box_batch로 그린다. yaw는 비스듬히 놓는 각도(도).
func add_box(center: Vector3, size: Vector3, kind: String, yaw := 0.0) -> void:
	layout_boxes.append([center, size, kind] if yaw == 0.0 else [center, size, kind, yaw])
	Kit.add_solid(self, center, size, yaw)
	_shadows.append([center, size, yaw])
	if kind.ends_with(UNSEEN):
		return
	var model := Crates.prop(kind, size, center)
	if model != null:
		model.position = center
		model.rotation_degrees.y = yaw
		add_child(model)
	else:
		if not _plain_boxes.has(kind):
			_plain_boxes[kind] = []
		_plain_boxes[kind].append([center, size, yaw])


## 둥근 기둥 구조물. 미니맵에는 바닥 넓이만큼의 사각형으로 보인다.
func add_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	var center := base + Vector3.UP * height * 0.5
	var footprint := Vector3(radius * 2.0, height, radius * 2.0)
	layout_boxes.append([center, footprint, kind])
	_shadows.append([center, footprint * Vector3(0.8, 1.0, 0.8)])
	Kit.add_round_solid(self, center, radius, height)
	_show_round(base, radius, height, kind)


## 둥근 구조물의 모양. 맵이 전용 모양을 가지면 덮어쓴다.
func _show_round(base: Vector3, radius: float, height: float, kind: String) -> void:
	Kit.add_cylinder(self, base, radius, height, Surfaces.material(kind))


## 계단 또는 비탈. 충돌은 매끈한 비탈 하나라 걸릴 턱이 없고, 모양만 계단이다.
func add_ramp(low: Vector3, high: Vector3, width: float, kind: String, style: String) -> void:
	var look: Material = null if kind.ends_with(UNSEEN) else Surfaces.material(kind)
	layout_boxes.append_array(Kit.add_ramp(self, low, high, width, look, style))


## 경기장 밖 건물(보이기만 하고 충돌은 없다). 각 항목은 [중심, 크기].
func add_buildings(items: Array, kind: String) -> void:
	for item: Array in items:
		Dressing.add_building(self, item[0], item[1], kind)


## 배경음: 바탕 소리와 자리에서 나는 소리(game/audio/ambience.gd의 표).
func play_ambience(stream: AudioStream, _volume_db: float) -> void:
	Ambience.start(self, stream)
