extends RefCounted
## 경기 방식별 규칙을 한곳에 모은다.
## - 팀 데스매치(tdm): 킬마다 1점, 30점.
## - 점령전(dom): 거점 A·B·C를 차지해 점수, 150점(game/match/domination.gd). 맵에 거점이 있어야 한다.
## - 킬 컨펌드(kc): 쓰러진 자리의 군번줄을 주워야 1점, 25점(game/match/dog_tags.gd).
## - 하드포인트(hp): 거점 하나만 열려 60초마다 옮기고, 혼자 잡은 팀이 초당 1점, 80점
##   (game/match/hardpoint.gd). 맵에 거점이 있어야 한다.
## - 돌아가며(rotate): 공개 서버용. 판마다 방식이 바뀐다(rotation_mode). 맵도 판마다 바뀌므로
##   맵 수와 방식 수가 서로소가 아니면 맵 한 바퀴마다 한 칸씩 밀어, 맵마다 모든 방식을 하게 한다.
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)의 세션이 쓴다.

const Catalog := preload("res://maps/catalog.gd")
const Domination := preload("res://game/match/domination.gd")
const DogTags := preload("res://game/match/dog_tags.gd")
const Hardpoint := preload("res://game/match/hardpoint.gd")
const MODES := ["tdm", "dom", "kc", "hp"]
const TDM_SCORE_LIMIT := 30

var mode := "tdm"
var domination: Domination
var tags: DogTags
var hardpoint: Hardpoint
## 판마다 방식을 바꾸는지와, 지금이 서버를 켠 뒤 몇 번째 판인지(0부터).
var rotating := false
var match_index := 0
## 앞 판들의 하드포인트 점수 시간. 돌아가며 하다 새 하드포인트 판이 열려도 통계가 줄지 않게 한다.
var _hill_before := 0.0


## 방식을 정한다. 거점이 없는 맵에서 점령전을 고르면 팀 데스매치로 한다.
func setup(game_mode: String, map: Node) -> void:
	if game_mode == "rotate":
		rotating = true
		match_index = 0
		game_mode = rotation_mode(0)
	mode = "tdm"
	domination = null
	tags = null
	if hardpoint != null:
		_hill_before += hardpoint.held_time
	hardpoint = null
	var zones: bool = map != null and map.has_method("capture_zones")
	if game_mode == "dom" and zones:
		mode = "dom"
		domination = Domination.new(map.call("capture_zones"))
	elif game_mode == "hp" and zones:
		mode = "hp"
		hardpoint = Hardpoint.new(map.call("capture_zones"))
	elif game_mode == "kc":
		mode = "kc"
		tags = DogTags.new()


## index번째 판의 방식(맵 목록 Catalog와 방식 목록 MODES 기준).
static func rotation_mode(index: int) -> String:
	return MODES[rotation_slot(index, Catalog.MAPS.size(), MODES.size())]


## 판 번호 -> 방식 번호. 맵은 판마다 한 칸씩(index % maps) 돈다.
## 맵 수와 방식 수가 서로소면 방식도 한 칸씩 돌면 모든 짝이 나온다. 아니면(예: 3과 3) 맵 한 바퀴마다
## 한 칸 더 밀어(tdm, dom, kc, dom, kc, tdm, kc, tdm, dom) 맵마다 모든 방식을 한 번씩 한다.
static func rotation_slot(index: int, maps: int, modes: int) -> int:
	if _gcd(maps, modes) == 1:
		return index % modes
	return (index + floori(float(index) / maps)) % modes


static func _gcd(a: int, b: int) -> int:
	while b != 0:
		var rest := a % b
		a = b
		b = rest
	return a


## 새 판을 시작할 때(맵을 바꾼 뒤). 돌아가며 하는 중이면 다음 방식으로 바꾼다.
func next_match(map: Node) -> void:
	if not rotating:
		return
	match_index += 1
	setup(rotation_mode(match_index), map)


## 맵이 바뀌었을 때: 거점은 새 맵 것으로(누적 점령 수는 유지), 군번줄은 비운다.
func change_map(map: Node) -> void:
	if domination != null:
		var captures := domination.captures
		domination = Domination.new(map.call("capture_zones"))
		domination.captures = captures
	if tags != null:
		tags.reset()
	if hardpoint != null:
		var held := hardpoint.held_time
		var activations := hardpoint.activations
		hardpoint = Hardpoint.new(map.call("capture_zones"))
		hardpoint.held_time = held
		hardpoint.activations = activations


static func score_limit_for(game_mode: String) -> int:
	match game_mode:
		"dom":
			return Domination.SCORE_LIMIT
		"kc":
			return DogTags.SCORE_LIMIT
		"hp":
			return Hardpoint.SCORE_LIMIT
	return TDM_SCORE_LIMIT


func score_limit() -> int:
	return score_limit_for(mode)


## 적을 쓰러뜨렸을 때(자살 제외): 팀 데스매치는 1점, 킬 컨펌드는 그 자리에 군번줄.
func on_kill(team_scores: Array, killer: Dictionary, victim: Dictionary, at: Vector3) -> void:
	if mode == "tdm":
		var team := int(killer["team"])
		team_scores[team] = int(team_scores[team]) + 1
	elif tags != null:
		tags.drop(at, int(victim["team"]))


## 한 틱(판이 진행 중일 때만): 거점 점령과 군번줄 줍기. team_scores와 stats를 그 자리에서 고친다.
func update(delta: float, peers: Dictionary, team_scores: Array, stats: Dictionary) -> void:
	if domination != null:
		var positions := [[], []]
		for id: int in peers:
			var player = peers[id]["player"]
			if player.alive:
				positions[int(peers[id]["team"])].append(player.global_position)
		var owners_before := domination.owners.duplicate()
		domination.update(delta, positions)
		_credit_captures(owners_before, peers)
		team_scores[0] = int(domination.scores[0])
		team_scores[1] = int(domination.scores[1])
		stats["zone_captures"] = domination.captures
	if tags != null:
		tags.tick(peers, delta, team_scores)
		stats["tags_confirmed"] = tags.confirmed
		stats["tags_denied"] = tags.denied
	if hardpoint != null:
		hardpoint.tick(peers, delta, team_scores)
		stats["hill_time"] = int(_hill_before + hardpoint.held_time)
		stats["hill_activations"] = hardpoint.activations


## 거점 주인이 바뀐 순간 그 거점 안에 살아 있던 새 주인 팀 사람에게 점령 1회를 준다(점수판 CAPS).
func _credit_captures(owners_before: Array, peers: Dictionary) -> void:
	for index in owners_before.size():
		var team := int(domination.owners[index])
		if team == Domination.NEUTRAL or team == int(owners_before[index]):
			continue
		for id: int in peers:
			var entry: Dictionary = peers[id]
			var player = entry["player"]
			if int(entry["team"]) == team and player.alive \
					and domination.zone_at(player.global_position) == index:
				entry["captures"] = int(entry.get("captures", 0)) + 1


func reset() -> void:
	if domination != null:
		domination.reset()
	if tags != null:
		tags.reset()
	if hardpoint != null:
		hardpoint.reset()


## 봇이 노릴 목표(거점, 군번줄, 하드포인트). 없으면 null.
func objective():
	if domination != null:
		return domination
	return hardpoint if hardpoint != null else tags


## 클라이언트에 보낼 거점 상태(점령전이 아니면 빈 목록).
func zone_state() -> Array:
	return domination.state() if domination != null else []


## 클라이언트에 보낼 군번줄 상태(킬 컨펌드가 아니면 빈 목록).
func tag_status(entry: Dictionary) -> Array:
	return tags.status_for(entry) if tags != null else []


## 클라이언트에 보낼 하드포인트 상태(하드포인트가 아니면 빈 목록).
func hill_status(entry: Dictionary) -> Array:
	return hardpoint.status_for(entry) if hardpoint != null else []
