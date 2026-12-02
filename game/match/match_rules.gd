extends RefCounted
## 경기 방식별 규칙을 한곳에 모은다.
## - 팀 데스매치(tdm): 킬마다 1점, 30점.
## - 점령전(dom): 거점 A·B·C를 차지해 점수, 150점(game/match/domination.gd). 맵에 거점이 있어야 한다.
## - 킬 컨펌드(kc): 쓰러진 자리의 군번줄을 주워야 1점, 25점(game/match/dog_tags.gd).
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)의 세션이 쓴다.

const Domination := preload("res://game/match/domination.gd")
const DogTags := preload("res://game/match/dog_tags.gd")
const MODES := ["tdm", "dom", "kc"]
const TDM_SCORE_LIMIT := 30

var mode := "tdm"
var domination: Domination
var tags: DogTags


## 방식을 정한다. 거점이 없는 맵에서 점령전을 고르면 팀 데스매치로 한다.
func setup(game_mode: String, map: Node) -> void:
	mode = "tdm"
	domination = null
	tags = null
	if game_mode == "dom" and map != null and map.has_method("capture_zones"):
		mode = "dom"
		domination = Domination.new(map.call("capture_zones"))
	elif game_mode == "kc":
		mode = "kc"
		tags = DogTags.new()


## 맵이 바뀌었을 때: 거점은 새 맵 것으로(누적 점령 수는 유지), 군번줄은 비운다.
func change_map(map: Node) -> void:
	if domination != null:
		var captures := domination.captures
		domination = Domination.new(map.call("capture_zones"))
		domination.captures = captures
	if tags != null:
		tags.reset()


static func score_limit_for(game_mode: String) -> int:
	match game_mode:
		"dom":
			return Domination.SCORE_LIMIT
		"kc":
			return DogTags.SCORE_LIMIT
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
		domination.update(delta, positions)
		team_scores[0] = int(domination.scores[0])
		team_scores[1] = int(domination.scores[1])
		stats["zone_captures"] = domination.captures
	if tags != null:
		tags.tick(peers, delta, team_scores)
		stats["tags_confirmed"] = tags.confirmed
		stats["tags_denied"] = tags.denied


func reset() -> void:
	if domination != null:
		domination.reset()
	if tags != null:
		tags.reset()


## 봇이 노릴 목표(거점이나 군번줄). 없으면 null.
func objective():
	return domination if domination != null else tags


## 클라이언트에 보낼 거점 상태(점령전이 아니면 빈 목록).
func zone_state() -> Array:
	return domination.state() if domination != null else []


## 클라이언트에 보낼 군번줄 상태(킬 컨펌드가 아니면 빈 목록).
func tag_status(entry: Dictionary) -> Array:
	return tags.status_for(entry) if tags != null else []
