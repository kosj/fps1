extends RefCounted
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)의 판과 판 사이: 점수와 시계를 굴리고, 판이 끝나면 다음 맵과
## 방식으로 넘기고, 빈자리를 봇으로 채운다. game_session.gd에서 떼어 냈다.
## 참가자 목록, 점수, 네트워크 호출은 세션의 것을 쓴다.

const Authority := preload("res://game/net/authority.gd")
const BotDirector := preload("res://game/bots/bot_director.gd")
const Catalog := preload("res://maps/catalog.gd")
const MatchClock := preload("res://game/match/match_clock.gd")
const Roster := preload("res://game/match/roster.gd")
const ServerDoor := preload("res://game/net/server_door.gd")

## 실행 인자(--seed, --match-seconds, --no-countdown). 세션이 읽은 것을 함께 쓴다.
var args := {}
## 봇의 난이도(커스텀 게임은 규칙이 정한다).
var difficulty := "normal"
## 팀마다의 점수. 개인전은 한 사람이 한 팀이라 더 길다.
var scores: Array = [0, 0]
## 서버를 연 사람이 정한 봇 수(사람이 들어오면 그만큼 비켜 준다).
var bots := 0

var _session: Node
var _clock: MatchClock
var _rules: RefCounted
var _spawns: RefCounted


func _init(session: Node, clock: MatchClock, rules: RefCounted, spawns: RefCounted) -> void:
	_session = session
	_clock = clock
	_rules = rules
	_spawns = spawns


# ---------------------------------------------------------------- 봇


## 판을 시작하며 봇을 count명 넣는다.
func add_bots(count: int) -> void:
	bots = count
	for index in count:
		_add_bot(index)
	_rules.players = _session.peers().size()
	_rules.begin(_session.peers())


func _add_bot(index: int) -> void:
	var id: int = _session.BOT_ID + index
	var entry: Dictionary = _session.add_participant(id, "bot")
	var level := difficulty
	if _rules.custom.custom:
		level = _rules.custom.bot_difficulty(index, int(entry["team"]) == 0)
	_session.director().add_bot(id, entry, (id + int(args.get("seed", "0"))) * 7919, level)
	Authority.choose_primary(entry, BotDirector.loadout(index), _rules)


## 사람이 드나들 때 봇 수를 맞춘다(서버). coming은 곧 들어올 사람 수. 커스텀 게임은 정한 봇을 그대로 둔다.
func fill_with_bots(coming := 0) -> void:
	if _rules.custom.custom:
		return
	var peers: Dictionary = _session.peers()
	var here := peers.keys().filter(
		func(id: int) -> bool: return str(peers[id]["kind"]) == "bot").size()
	var wanted := Roster.bots_wanted(bots, peers.size() - here + coming)
	for extra in here - wanted:
		_session.remove_participant(Roster.bot_to_leave(peers))
	for missing in wanted - here:
		var index := 0
		while peers.has(_session.BOT_ID + index):
			index += 1
		_add_bot(index)
	for id: int in Roster.even_out(_rules, peers, false):
		peers[id]["player"].alive = false
		peers[id]["respawn"] = 0.0


# ---------------------------------------------------------------- 판


## 새 판의 시계. 생존은 첫 물결 전의 쉬는 시간이 있어 카운트다운이 없다.
func start_clock() -> void:
	_clock.start(float(args.get("match-seconds", _rules.custom.value("time"))),
		0.0 if _rules.survival != null or args.has("no-countdown") else MatchClock.COUNTDOWN)


## 판의 한 틱: 점수, 끝났는지, 비겼는지. ready면 결과 화면을 건너뛴다. 다음 판을 시작할 때면 true.
func tick(delta: float, ready: bool) -> bool:
	var peers: Dictionary = _session.peers()
	if _clock.is_over() and (ready or ServerDoor.everyone_ready(peers)):
		_clock.skip()
	if _clock.scoring():
		_rules.update(delta, peers, scores, _session.stats)
		_clock.hold(_rules.hold_time)
		_rules.hold_time = 0.0
	var decided := _clock.scoring() and Roster.is_over(_rules, peers, scores)
	# 비겼는지는 시간이 다 됐거나 연장전일 때만 묻는다.
	var tied := _clock.needs_tie(delta) and Roster.is_tied(_rules, peers, scores)
	match _clock.tick(delta, decided, tied):
		MatchClock.FINISHED:
			_session.stats["matches_finished"] += 1
			print("match over: %s" % " - ".join(PackedStringArray(scores.map(str))))
		MatchClock.NEXT:
			return true
	return false


## 다음 판의 맵. 판마다 다음 맵으로 넘어간다. 목록에 없는 맵(테스트용)과 "같은 맵" 규칙은 그대로 둔다.
func following_map() -> String:
	var now: String = _session.map_name()
	return Catalog.next(now) if bool(_rules.custom.value("rotate")) else now


## 맵을 바꾼 뒤: 방식과 팀을 정하고 모두를 새 판에 세운다.
func open_match(map: Node) -> void:
	var peers: Dictionary = _session.peers()
	scores = [0, 0]
	_rules.next_match(map)
	_rules.players = peers.size()
	Roster.even_out(_rules, peers, true)
	start_clock()
	# 지난 판의 자리는 스폰을 고를 때 세지 않는다.
	_spawns.reset()
	for id: int in peers:
		peers[id]["player"].alive = false
	for id: int in peers:
		var entry: Dictionary = peers[id]
		Authority.reset_match_stats(entry)
		Roster.enlist(_rules, entry, scores)
		respawn(id, entry)
	_rules.begin(peers)


func respawn(id: int, entry: Dictionary) -> void:
	_session.place(entry, id)
	Authority.reset_for_spawn(entry, float(_rules.custom.value("protection")))


## 킬을 점수에 반영한다. 판이 끝난 뒤의 킬은 세지 않는다.
func score_kill(killer: Dictionary, victim: Dictionary, at: Vector3, cause: String) -> void:
	_spawns.note_death(at)
	if _clock.scoring():
		_rules.on_kill(scores, killer, victim, at, cause)
