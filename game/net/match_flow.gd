extends RefCounted
## 판정 권한이 있는 쪽(서버, 혼자 하는 경기)의 판과 판 사이: 점수와 시계를 굴리고, 판이 끝나면 다음
## 판(next_match.gd가 정한다)으로 넘기고, 빈자리를 봇으로 채운다. game_session.gd에서 떼어 냈다.
## 참가자 목록, 점수, 네트워크 호출은 세션의 것을 쓴다.

const Authority := preload("res://game/net/authority.gd")
const BotLoadout := preload("res://game/bots/bot_loadout.gd")
const MatchClock := preload("res://game/match/match_clock.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const NextMatch := preload("res://game/net/next_match.gd")
const Roster := preload("res://game/match/roster.gd")
const RulesProposal := preload("res://game/match/rules_proposal.gd")
const ServerDoor := preload("res://game/net/server_door.gd")
const SpawnPicker := preload("res://game/match/spawn_picker.gd")
const Participant := preload("res://game/net/participant.gd")
const SessionApi := preload("res://game/net/session_api.gd")

## 실행 인자(--seed, --match-seconds, --no-countdown, --no-overtime). 세션이 읽은 것을 함께 쓴다.
var args := {}
## 봇의 난이도(커스텀 게임은 규칙이 정한다).
var difficulty := "normal"
## 팀마다의 점수. 개인전은 한 사람이 한 팀이라 더 길다.
var scores: Array = [0, 0]
## 서버를 연 사람이 정한 봇 수(사람이 들어오면 그만큼 비켜 준다).
var bots := 0
## 다음 판의 투표와 제안.
var next: NextMatch

var _session: SessionApi
var _clock: MatchClock
var _rules: MatchRules
var _spawns: SpawnPicker
## 봇에게 총을 나눠 주는 쪽(봇이 있을 때만).
var _guns: BotLoadout
## 이번 판을 점수와 상관없이 끝낼지.
var _cut := false


func _init(
	session: SessionApi, clock: MatchClock, rules: MatchRules, spawns: SpawnPicker
) -> void:
	_session = session
	_clock = clock
	_rules = rules
	_spawns = spawns
	next = NextMatch.new(rules)


# ---------------------------------------------------------------- 봇


## 판을 시작하며 봇을 count명 넣는다.
func add_bots(count: int) -> void:
	bots = count
	next.alone = _session.mode == SessionApi.Mode.LOCAL_MATCH
	for index in count:
		_add_bot(index)
	_hand_out_guns(true)
	_rules.players = _session.peers().size()
	_rules.begin(_session.peers())


func _add_bot(index: int) -> void:
	var id := SessionApi.BOT_ID + index
	var entry := _session.add_participant(id, "bot")
	_session.director().add_bot(id, entry, (id + int(args.get("seed", "0"))) * 7919,
		_level_of(index, entry))


## 봇의 총을 나눠 준다. fresh면 새 판이라 모두 새로, 아니면 방금 들어온 봇만.
func _hand_out_guns(fresh: bool) -> void:
	if _guns == null:
		_guns = BotLoadout.new(str(args.get("seed", "")))
	_guns.deal(_session.peers(), _rules, _session.director().orders.roam.is_wide(), fresh)


func _level_of(index: int, entry: Participant) -> String:
	if _rules.custom.custom:
		return _rules.custom.bot_difficulty(index, entry.team == 0)
	return difficulty


## 사람이 드나들 때 봇 수와 두 팀의 수를 맞춘다(서버). coming은 곧 들어올 사람 수.
func fill_with_bots(coming := 0) -> void:
	_seat_bots(coming)
	_hand_out_guns(false)
	var peers := _session.peers()
	for id: int in Roster.even_out(_rules, peers, false):
		peers[id].player.alive = false
		peers[id].respawn = 0.0


## 있어야 할 봇 수로 맞춘다. 커스텀 게임은 정한 봇을 그대로 두지만, 공개 서버에서 제안으로 하는 판은
## 평소처럼 자리를 비켜 준다.
func _seat_bots(coming := 0) -> void:
	if _rules.custom.custom and not next.special:
		return
	var peers := _session.peers()
	var here := peers.keys().filter(
		func(id: int) -> bool: return peers[id].kind == "bot").size()
	# 서버가 벅차면 net_server.gd가 봇을 줄여 둔다(fewer_bots).
	var wanted := RulesProposal.bots_for(_rules.custom,
		Roster.bots_wanted(bots - _session.fewer_bots, peers.size() - here + coming))
	for extra in here - wanted:
		_session.remove_participant(Roster.bot_to_leave(peers))
	for missing in wanted - here:
		var index := 0
		while peers.has(SessionApi.BOT_ID + index):
			index += 1
		_add_bot(index)


# ---------------------------------------------------------------- 판


func clock() -> MatchClock:
	return _clock


## 새 판의 시계. 생존은 첫 물결 전의 쉬는 시간이 있어 카운트다운이 없다.
func start_clock() -> void:
	_cut = false
	_clock.extra = 0.0 if args.has("no-overtime") else MatchClock.OVERTIME
	_clock.start(float(args.get("match-seconds", _rules.custom.value("time"))),
		0.0 if _rules.survival != null or args.has("no-countdown") else MatchClock.COUNTDOWN)


## 지금 판을 여기서 끝낸다(방의 주인이 새 규칙을 골랐을 때).
func cut_short() -> void:
	_cut = true


## 판의 한 틱: 점수, 끝났는지, 비겼는지. ready면 결과 화면을 건너뛴다. 다음 판을 시작할 때면 true.
func tick(delta: float, ready: bool) -> bool:
	var peers := _session.peers()
	if _clock.is_over() and (ready or ServerDoor.everyone_ready(peers)):
		_clock.skip()
	if _clock.scoring():
		_rules.update(delta, peers, scores, _session.stats)
		if _rules.hold_time > 0.0:
			# 새 라운드는 판을 시작할 때처럼 뒤쪽에서 나온다.
			_spawns.reset()
		_clock.hold(_rules.hold_time)
		_rules.hold_time = 0.0
		if _rules.elimination != null and _rules.elimination.unfinished():
			# 시계가 다 돼도 하던 라운드는 끝까지 한다.
			_clock.time_left = maxf(_clock.time_left, delta * 2.0)
	var decided := _clock.scoring() and (_cut or Roster.is_over(_rules, peers, scores))
	# 비겼는지는 시간이 다 됐거나 연장전일 때만 묻는다.
	var tied := _clock.needs_tie(delta) and Roster.is_tied(_rules, peers, scores)
	match _clock.tick(delta, decided, tied):
		MatchClock.FINISHED:
			_session.stats["matches_finished"] += 1
			next.open(_session.map_name(), peers)
			print("match over: %s" % " - ".join(PackedStringArray(scores.map(str))))
		MatchClock.NEXT:
			return true
	return false


## 맵과 규칙을 바꾼 뒤: 방식과 팀을 정하고 모두를 새 판에 세운다. changed는 세부 규칙이 바뀌었는지.
func open_match(map: Node, game_mode: String, changed: bool) -> void:
	var peers := _session.peers()
	scores = [0, 0]
	_rules.next_match(map, game_mode)
	# 팀을 먼저 나눈다: 개인전에서 온 사람의 팀 번호로는 봇이 들어갈 쪽을 고를 수 없다.
	Roster.regroup(
		_rules, peers, SessionApi.BOT_ID, next.alone and _rules.custom.custom, changed)
	_seat_bots()
	Roster.even_out(_rules, peers, true)
	_hand_out_guns(true)
	_rules.players = peers.size()
	if changed:
		for id: int in peers:
			if peers[id].bot != null:
				peers[id].bot.set_difficulty(_level_of(id - SessionApi.BOT_ID, peers[id]))
	start_clock()
	# 지난 판의 자리는 스폰을 고를 때 세지 않는다.
	_spawns.reset()
	for id: int in peers:
		peers[id].player.alive = false
	for id: int in peers:
		var entry: Participant = peers[id]
		Authority.reset_match_stats(entry)
		Roster.enlist(_rules, entry, scores)
		respawn(id, entry)
	_rules.begin(peers)


func respawn(id: int, entry: Participant) -> void:
	if _guns != null:
		_guns.reconsider(entry, _rules)
	_session.place(entry, id)
	Authority.reset_for_spawn(entry, float(_rules.custom.value("protection")))


## 킬을 점수에 반영한다. 판이 끝난 뒤의 킬은 세지 않는다.
func score_kill(killer: Participant, victim: Participant, at: Vector3, cause: String) -> void:
	_spawns.note_death(at)
	if _clock.scoring():
		_rules.on_kill(scores, killer, victim, at, cause)
