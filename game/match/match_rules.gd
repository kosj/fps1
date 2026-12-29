extends RefCounted
## 경기 방식별 규칙을 한곳에 모은다.
## - 팀 데스매치(tdm): 킬마다 1점, 6명이면 45점, 10명부터 75점.
## - 점령전(dom): 거점 A·B·C를 차지해 점수, 200점(game/match/domination.gd). 맵에 거점이 있어야 한다.
## - 킬 컨펌드(kc): 쓰러진 자리의 군번줄을 주워야 1점, 6명이면 20점, 10명이면 30점(game/match/dog_tags.gd).
## - 하드포인트(hp): 거점 하나만 열려 45초마다 옮기고, 혼자 잡은 팀이 초당 1점, 100점
##   (game/match/hardpoint.gd). 맵에 거점이 있어야 한다.
## - 개인전(ffa, 모두가 적이고 킬마다 1점, 8명이면 20점)과 건 게임(gun, game/match/gun_game.gd)은
##   한 사람이 한 팀이다(is_solo).
## - 폭탄전(bomb): 라운드마다 목숨 하나. 한 팀은 두 자리 가운데 하나에 폭탄을 놓고 한 팀은 막는다. 4라운드
##   (game/match/bomb_rules.gd). 맵에 거점이 있어야 한다.
## - 돌아가며(rotate): 공개 서버용. 판마다 방식이 바뀐다(rotation_mode). 맵도 판마다 바뀌므로
##   맵 수와 방식 수가 서로소가 아니면 맵 한 바퀴마다 한 칸씩 밀어, 맵마다 모든 방식을 하게 한다.
##   사람들이 투표로 다른 판을 고르면(next_vote.gd) 그 판만 그렇게 하고 차례는 그대로 간다.
## - 커스텀 게임에서만: 생존(surv, game/match/survival.gd), 감염(inf, game/match/infection.gd: 쓰러진
##   생존자가 감염자 팀으로 넘어간다), 섬멸전(elim, game/match/elimination.gd: 라운드마다 목숨 하나).
## 거점을 두고 싸우는 두 방식(dom, hp)에서 크게 뒤진 팀은 조금 돕는다(behind): 빨리 되살아나고, 봇이 한 명 더
## 공격하며(bot_orders.gd), 앞선 팀은 가진 거점 곁에서 나오는 이득을 잃는다(spawn_picker.gd). 체력과 피해는
## 건드리지 않는다. 사람이 섞인 판에서도 똑같다.
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)의 세션이 쓴다.

const Catalog := preload("res://maps/catalog.gd")
const Domination := preload("res://game/match/domination.gd")
const DogTags := preload("res://game/match/dog_tags.gd")
const Hardpoint := preload("res://game/match/hardpoint.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const GunGame := preload("res://game/match/gun_game.gd")
const Survival := preload("res://game/match/survival.gd")
const Infection := preload("res://game/match/infection.gd")
const Elimination := preload("res://game/match/elimination.gd")
const BombRules := preload("res://game/match/bomb_rules.gd")
const Playlist := preload("res://game/match/playlist.gd")
const Authority := preload("res://game/net/authority.gd")
const Participant := preload("res://game/net/participant.gd")
## 메뉴와 공개 서버의 방식(나머지는 커스텀 게임에서만 한다).
const MODES := Playlist.MODES
## 기본 목표 점수. 사람이 많을수록 킬이 빨리 쌓이므로 킬로 이기는 방식은 참가자 수에 맞춘다
## (어떤 인원이든 한 판이 4~6분이 되게 텔레메트리로 정했다).
const TDM_PER_PLAYER := 7.5
const KC_PER_PLAYER := 3.0
const FFA_PER_PLAYER := 2.5
## 참가자 수와 상관없는 목표 점수(감염은 시간으로만 끝난다).
const FIXED_LIMITS := {
	"dom": Domination.SCORE_LIMIT, "hp": Hardpoint.SCORE_LIMIT,
	"surv": Survival.DEFAULT_WAVES, "elim": Elimination.WIN_ROUNDS, "inf": 0,
	"bomb": Elimination.WIN_ROUNDS,
}
## 목표 점수의 이만큼 뒤지면 크게 뒤진 것이다. 그 팀은 되살아나는 시간이 이만큼으로 준다.
const BEHIND := 0.25
const BEHIND_RESPAWN := 0.75
const NOBODY := -1
const MIN_KILL_LIMIT := 20
const MIN_SOLO_LIMIT := 10
const MAX_KILL_LIMIT := 75

## 세부 규칙. 기본값이면 원래 경기와 같다.
var custom := CustomRules.new()
var survival: Survival
var infection: Infection
## 섬멸전과 폭탄전의 라운드. 폭탄전이면 bomb과 같은 것이다.
var elimination: Elimination
var bomb: BombRules
var mode := "tdm"
var domination: Domination
var tags: DogTags
var hardpoint: Hardpoint
## 판마다 방식을 바꾸는지와, 지금이 서버를 켠 뒤 몇 번째 판인지(0부터).
var rotating := false
## 목표 점수를 정할 때의 참가자 수. 판을 시작할 때 센다(판 도중에 목표가 바뀌지 않게).
var players := 6
var match_index := 0
## 거점을 두고 싸우는 방식에서 크게 뒤진 팀. 없으면 NOBODY.
var behind := NOBODY
## 세션이 읽고 끈다: 팀이 바뀐 사람이 있는지(몸의 색을 다시 칠한다)와, 모두를 세워 둘 시간(초).
var teams_changed := false
var hold_time := 0.0
## 앞 판들의 하드포인트 점수 시간. 돌아가며 하다 새 하드포인트 판이 열려도 통계가 줄지 않게 한다.
var _hill_before := 0.0


## 방식을 정한다. 거점이 없는 맵에서 거점이 필요한 방식을 고르면 팀 데스매치로 한다.
func setup(game_mode: String, map: Node) -> void:
	if game_mode == "rotate":
		rotating = true
		match_index = 0
		game_mode = rotation_mode(0)
	mode = "tdm"
	behind = NOBODY
	domination = null
	tags = null
	if hardpoint != null:
		_hill_before += hardpoint.held_time
	hardpoint = null
	survival = null
	infection = null
	elimination = null
	bomb = null
	var zones: bool = map != null and map.has_method("capture_zones")
	if game_mode == "dom" and zones:
		mode = "dom"
		domination = Domination.new(map.call("capture_zones"))
	elif game_mode == "hp" and zones:
		mode = "hp"
		hardpoint = Hardpoint.new(Hardpoint.zones_of(map))
	elif game_mode == "bomb" and zones:
		mode = "bomb"
		bomb = BombRules.new(map)
		elimination = bomb
	elif game_mode == "kc":
		mode = "kc"
		tags = DogTags.new()
	elif game_mode in ["ffa", "gun", "surv", "inf", "elim"]:
		mode = game_mode
		if game_mode == "surv":
			survival = Survival.new(str(custom.value("difficulty")))
		infection = Infection.new() if game_mode == "inf" else null
		elimination = Elimination.new() if game_mode == "elim" else null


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


## 모두가 적인 방식인지. 돌아가며 하는 서버에서는 판마다 달라진다.
func is_solo() -> bool:
	return mode in Playlist.SOLO


## 아무도 다른 것을 고르지 않았을 때 다음 판의 방식.
func upcoming_mode() -> String:
	return rotation_mode(match_index + 1) if rotating else mode


## 새 판을 시작할 때(맵과 세부 규칙을 바꾼 뒤). wanted는 이번 판의 방식. 그대로면 쌓은 통계를 남긴다.
func next_match(map: Node, wanted: String) -> void:
	match_index += 1
	if wanted != mode:
		setup(wanted, map)
	elif survival != null:
		survival.level = str(custom.value("difficulty"))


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
		hardpoint = Hardpoint.new(Hardpoint.zones_of(map))
		hardpoint.held_time = held
		hardpoint.activations = activations
	if bomb != null:
		bomb = BombRules.new(map)
		elimination = bomb


static func score_limit_for(game_mode: String, count := 6) -> int:
	match game_mode:
		"tdm":
			return _kill_limit(TDM_PER_PLAYER, count)
		"kc":
			return _kill_limit(KC_PER_PLAYER, count)
		"ffa":
			return _kill_limit(FFA_PER_PLAYER, count, MIN_SOLO_LIMIT)
	return int(FIXED_LIMITS.get(game_mode, 0)) if game_mode != "gun" else GunGame.size()


## 참가자 수에 맞춘 목표 점수(5점 단위).
static func _kill_limit(per_player: float, count: int, least := MIN_KILL_LIMIT) -> int:
	return clampi(roundi(per_player * count / 5.0) * 5, least, MAX_KILL_LIMIT)


## 이 규칙에서 game_mode의 목표 점수. 커스텀 규칙이 정했으면 그 값.
static func limit_with(rules: CustomRules, game_mode: String, count := 6) -> int:
	var wanted := int(rules.value("score"))
	return wanted if wanted > 0 and rules.applies("score") else score_limit_for(game_mode, count)


func score_limit() -> int:
	return limit_with(custom, mode, players)


## 적을 쓰러뜨렸을 때(자살과 아군 사격 제외): 팀 데스매치와 개인전은 1점, 킬 컨펌드는 그 자리에
## 군번줄, 건 게임은 단계를 옮긴다. cause는 총이면 빈 글자(Authority.death_info의 원인).
func on_kill(
	team_scores: Array, killer: Participant, victim: Participant, at: Vector3, cause := ""
) -> void:
	var team := killer.team
	if mode in ["tdm", "ffa"]:
		team_scores[team] = int(team_scores[team]) + 1
	elif mode == "gun":
		var tiers := GunGame.on_kill(killer, victim, cause)
		team_scores[team] = int(tiers[0])
		team_scores[victim.team] = int(tiers[1])
		if int(tiers[0]) < GunGame.size():
			killer.primary = GunGame.code(tiers[0])
			Authority.arm(killer)
	elif tags != null:
		tags.drop(at, victim.team, killer)


## 한 틱(판이 진행 중일 때만): 거점 점령과 군번줄 줍기. team_scores와 stats를 그 자리에서 고친다.
func update(
	delta: float, peers: Dictionary[int, Participant], team_scores: Array, stats: Dictionary
) -> void:
	_refill(peers, delta)
	if domination != null:
		domination.pace = float(custom.value("capture"))
		var positions := [[], []]
		for id: int in peers:
			var player = peers[id].player
			if player.alive:
				positions[peers[id].team].append(player.global_position)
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
		stats["tags_expired"] = tags.expired
	if hardpoint != null:
		hardpoint.pace = float(custom.value("capture"))
		hardpoint.tick(peers, delta, team_scores)
		stats["hill_time"] = int(_hill_before + hardpoint.held_time)
		stats["hill_activations"] = hardpoint.activations
	if domination != null or hardpoint != null:
		behind = _far_behind(team_scores)
	if infection != null:
		teams_changed = infection.tick(peers, delta, team_scores) or teams_changed
		stats["infected"] = infection.turned
	if elimination != null:
		_tick_round(peers, delta, team_scores, stats)
	if survival != null:
		if survival.tick(peers, delta):
			stats["waves_cleared"] = int(stats.get("waves_cleared", 0)) + 1
			_revive(peers)
		team_scores[0] = survival.cleared
		team_scores[1] = survival.remaining(peers)


## 크게 뒤진 팀(없으면 NOBODY).
func _far_behind(team_scores: Array) -> int:
	var gap := int(team_scores[0]) - int(team_scores[1])
	if absi(gap) < score_limit() * BEHIND:
		return NOBODY
	return 1 if gap > 0 else 0


## 라운드로 하는 방식의 한 틱. 새 라운드면 모두를 잠깐 세워 둔다.
func _tick_round(
	peers: Dictionary[int, Participant], delta: float, team_scores: Array, stats: Dictionary
) -> void:
	var before := [bomb.plants, bomb.defuses, bomb.blasts] if bomb != null else []
	if bomb != null:
		bomb.pace = float(custom.value("capture"))
	if elimination.tick(peers, delta, team_scores):
		hold_time = Elimination.READY
	if bomb == null:
		return
	var after := [bomb.plants, bomb.defuses, bomb.blasts]
	for index in after.size():
		var key: String = ["plants", "defuses", "blasts"][index]
		stats[key] = int(stats.get(key, 0)) + int(after[index]) - int(before[index])


## 수류탄이 다시 채워지는 규칙: 다 쓴 사람은 정한 시간마다 하나씩 돌려받는다.
func _refill(peers: Dictionary[int, Participant], delta: float) -> void:
	var wait := float(custom.value("refill"))
	if wait <= 0.0:
		return
	for id: int in peers:
		var entry: Participant = peers[id]
		var player = entry.player
		var short: bool = player.grenades < int(custom.value("frags")) \
			or player.flashes < int(custom.value("flashes"))
		if not player.alive or not short:
			entry.refill = 0.0
			continue
		entry.refill += delta
		if entry.refill >= wait:
			entry.refill = 0.0
			player.grenades = mini(player.grenades + 1, maxi(int(custom.value("frags")), player.grenades))
			player.flashes = mini(
				player.flashes + 1, maxi(int(custom.value("flashes")), player.flashes))


## 물결을 막으면 우리 편은 목숨을 하나씩(쉬움이면 둘씩) 돌려받고(처음 수까지), 쓰러진 사람은 바로 돌아오고, 서 있던
## 사람은 체력과 수류탄을 채운다.
func _revive(peers: Dictionary[int, Participant]) -> void:
	for id: int in peers:
		var entry: Participant = peers[id]
		if entry.team != Survival.PLAYERS:
			continue
		if entry.lives >= 0:
			entry.lives = mini(
				entry.lives + survival.lives_back(), maxi(custom.spare_lives(), 1))
		if not entry.player.alive:
			entry.respawn = 0.0
			continue
		var player = entry.player
		player.health = custom.max_health()
		player.grenades = maxi(player.grenades, int(custom.value("frags")))
		player.flashes = maxi(player.flashes, int(custom.value("flashes")))


## 거점 주인이 바뀐 순간 그 거점 안에 살아 있던 새 주인 팀 사람에게 점령 1회를 준다(점수판 CAPS).
func _credit_captures(owners_before: Array, peers: Dictionary[int, Participant]) -> void:
	for index in owners_before.size():
		var team := int(domination.owners[index])
		if team == Domination.NEUTRAL or team == int(owners_before[index]):
			continue
		for id: int in peers:
			var entry: Participant = peers[id]
			var player = entry.player
			if entry.team == team and player.alive \
					and domination.zone_at(player.global_position) == index:
				entry.captures += 1


func reset() -> void:
	behind = NOBODY
	if domination != null:
		domination.reset()
	if tags != null:
		tags.reset()
	if hardpoint != null:
		hardpoint.reset()
	if infection != null:
		infection.reset()
	if elimination != null:
		elimination.reset()


## 참가자가 모두 자리를 잡은 뒤(판의 시작).
func begin(peers: Dictionary[int, Participant]) -> void:
	if survival != null:
		survival.begin(peers)
	if elimination != null:
		elimination.use_rules(custom)
		elimination.begin(peers)
	if infection != null:
		infection.use_rules(custom)


## 쓰러진 사람이 다시 나올 때까지의 시간(초). team은 그 사람의 팀.
func respawn_delay(team := NOBODY) -> float:
	var delay := float(custom.value("respawn"))
	if infection != null:
		return maxf(delay + infection.rest(), minf(delay, 1.0))
	return delay * BEHIND_RESPAWN if team != NOBODY and team == behind else delay


## 클라이언트에 보낼 거점 상태(점령전이 아니면 빈 목록).
func zone_state() -> Array:
	return domination.state() if domination != null else []


## 클라이언트에 보낼 폭탄 상태(폭탄전이 아니면 빈 목록).
func bomb_status(entry: Participant, peers: Dictionary[int, Participant]) -> Array:
	return bomb.status_for(entry, peers) if bomb != null else []


## 클라이언트에 보낼 군번줄 상태(킬 컨펌드가 아니면 빈 목록).
func tag_status(entry: Participant) -> Array:
	return tags.status_for(entry) if tags != null else []


## 클라이언트에 보낼 하드포인트 상태(하드포인트가 아니면 빈 목록).
func hill_status(entry: Participant) -> Array:
	return hardpoint.status_for(entry) if hardpoint != null else []
