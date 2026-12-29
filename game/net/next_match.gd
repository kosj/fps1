extends RefCounted
## 다음 판을 정하는 일(판정 권한이 있는 쪽): 투표(next_vote.gd)를 열고, 사람이 낸 규칙 코드
## (rules_proposal.gd)를 받고, 판이 넘어갈 때 어느 맵·방식·규칙으로 할지 하나로 정한다(take).
## - 커스텀 게임은 규칙을 그대로 두고 맵만 고른다(맵을 돌리는 규칙일 때).
## - 서버를 한 방식으로 켰으면 방식은 그대로고 맵만 고른다.
## - 돌아가며 하는 서버와 혼자 하는 경기는 방식도 고른다.
## - 제안이 받아들여지면 한 판만 그 규칙으로 하고(special), 그다음은 원래대로 돌아간다.
## - 친구끼리 쓰는 방(hosted, 서버의 --room)에서는 먼저 들어온 사람이 주인이다. 주인이 낸 규칙은 투표 없이
##   바로 다음 판이 되고, 다른 규칙을 낼 때까지 이어진다. 주인이 나가면 그다음에 들어온 사람이 잇는다.

const Catalog := preload("res://maps/catalog.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const NextVote := preload("res://game/match/next_vote.gd")
const Playlist := preload("res://game/match/playlist.gd")
const RulesProposal := preload("res://game/match/rules_proposal.gd")
const Participant := preload("res://game/net/participant.gd")
const ONE_SET := "This server plays one set of rules"
const TOO_LATE := "The vote has started. Propose again in the next match"
const NOT_HOST := "Only the host sets the rules in this room"

var vote := NextVote.new()
var proposal := RulesProposal.new()
## 지금 판이 사람이 제안한 규칙으로 하는 판인지.
var special := false
## 혼자 하는 경기인지. 방식도 고를 수 있고, 제안은 없다(규칙은 CUSTOM에서 마음대로 고른다).
var alone := false
## 친구끼리 쓰는 방인지.
var hosted := false

var _rules: MatchRules
## 제안한 판을 하기 전의 방식(한 방식으로 켠 서버가 돌아갈 곳).
var _home := "tdm"
var _rng := RandomNumberGenerator.new()


func _init(rules: MatchRules) -> void:
	_rules = rules
	_rng.randomize()


## 판이 끝났다: 후보를 뽑아 투표를 연다. 목록에 없는 맵(테스트용)과 맵을 돌리지 않는 규칙은 고를 것이
## 없다. 제안한 사람은 제안에 표를 던진 것으로 친다.
func open(map_name: String, peers: Dictionary[int, Participant]) -> void:
	var options: Array = []
	if _decreed():
		vote.open(options, peers)
		return
	if Catalog.names().has(map_name) and (special or bool(_rules.custom.value("rotate"))):
		var first := default_plan(map_name)
		var modes: Array = [first["mode"]]
		if _rules.rotating or (alone and not _rules.custom.custom):
			modes = Playlist.MODES
		options = Playlist.choices([first["map"], first["mode"]], [map_name, _rules.mode],
			Catalog.names(), modes, _rng)
	vote.open(options, peers)
	if proposal.rules != null and peers.has(proposal.by):
		vote.cast(peers[proposal.by], NextVote.PROPOSAL, true)


## 아무도 다른 것을 고르지 않았을 때의 다음 판: {map, mode, rules}. 목록에 없는 맵은 그대로 둔다.
func default_plan(map_name: String) -> Dictionary:
	if _rules.custom.custom and not special:
		var turning := bool(_rules.custom.value("rotate"))
		return {"map": Catalog.next(map_name) if turning else map_name, "mode": _rules.mode,
			"rules": _rules.custom}
	var mode := _home if special and not _rules.rotating else _rules.upcoming_mode()
	return _plain(Catalog.next(map_name), mode)


## 지금 끝나면 하게 될 판.
func plan(map_name: String, peers: Dictionary[int, Participant]) -> Dictionary:
	var made := default_plan(map_name)
	var leading := vote.leading(peers)
	if _decreed() or leading == NextVote.PROPOSAL and proposal.rules != null:
		var wanted: CustomRules = proposal.rules
		return {"map": str(wanted.value("map")), "mode": str(wanted.value("mode")), "rules": wanted}
	if leading < vote.options.size():
		var option: Array = vote.options[leading]
		if str(option[1]) != str(made["mode"]):
			return _plain(option[0], option[1])
		made["map"] = option[0]
	return made


## 표를 세어 다음 판을 정하고 투표를 닫는다. 받아들여지지 않은 제안은 버린다.
func take(map_name: String, peers: Dictionary[int, Participant]) -> Dictionary:
	var made := plan(map_name, peers)
	if not special:
		_home = _rules.mode
	special = not hosted and proposal.rules != null and made["rules"] == proposal.rules
	proposal.clear()
	vote.close()
	return made


## 규칙 코드를 제안받는다. 받아들이지 않으면 이유를 그 사람에게만 알린다(status_for의 told).
func propose(peers: Dictionary[int, Participant], id: int, code: String, now: float) -> void:
	var entry: Participant = peers[id]
	if hosted:
		entry.told = proposal.decree(id, code) if id == host(peers) else NOT_HOST
	elif alone or (_rules.custom.custom and not special):
		entry.told = ONE_SET
	elif vote.is_open:
		entry.told = TOO_LATE
	else:
		entry.told = proposal.submit(entry, id, code, now, _rules.match_index, special)


## 방의 주인: 지금 있는 사람 가운데 가장 먼저 들어온 사람(기록은 들어온 차례로 쌓인다). 없으면 0.
static func host(peers: Dictionary[int, Participant]) -> int:
	for id: int in peers:
		if peers[id].kind != "bot":
			return id
	return 0


## 방의 주인이 정해 둔 다음 판이 있는지.
func _decreed() -> bool:
	return hosted and proposal.rules != null


## 한 사람에게 보여 줄 것. 방이면 주인의 이름과 내가 주인인지(host). 판이 끝났을 때는 투표와 다음 판, 제안이 있으면 그 내용
## (코드, 낸 사람, 준비한 사람 수, 필요한 수).
func status_for(
	entry: Participant, map_name: String, peers: Dictionary[int, Participant]
) -> Dictionary:
	var made := {}
	if special:
		made["special"] = true
	if hosted and peers.has(host(peers)):
		var first: Participant = peers[host(peers)]
		made["host"] = [first.name, first == entry]
	if not entry.told.is_empty():
		made["told"] = entry.told
	if proposal.rules != null and peers.has(proposal.by):
		made["proposal"] = [proposal.code, peers[proposal.by].name,
			NextVote.count(peers, NextVote.PROPOSAL), NextVote.needed(peers)]
	if vote.is_open:
		var following := plan(map_name, peers)
		made["map"] = following["map"]
		made["mode"] = following["mode"]
		made["options"] = vote.options
		made["votes"] = range(vote.options.size()).map(
			func(index: int) -> int: return NextVote.count(peers, index))
		made["mine"] = entry.vote
		made["lead"] = vote.leading(peers)
	return made


static func _plain(map_name: String, mode: String) -> Dictionary:
	return {"map": map_name, "mode": mode, "rules": Playlist.rules_for(mode)}


## 두 규칙이 같은지(같으면 모두의 몸에 다시 적용하지 않는다).
static func same(one: CustomRules, other: CustomRules) -> bool:
	return one.custom == other.custom and CustomCode.encode(one) == CustomCode.encode(other)
