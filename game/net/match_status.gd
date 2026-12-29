extends RefCounted
## 한 참가자에게 보여 줄 경기 상태. 권한이 있는 쪽이 만들고(build), 서버는 지난번과 달라진 칸만
## 보내며(diff), 클라이언트는 받은 칸을 자기 사본에 덮어쓴다(merge). 혼자 하는 경기는 만든 것을 그대로
## 화면에 넘긴다. 그리는 쪽은 match_view.gd의 present 하나다.
## 칸을 더하거나 순서를 바꾸면 net_protocol.gd의 VERSION을 올린다(tests/test_wire.gd가 확인한다).

enum Field {
	HEALTH, ALIVE, AMMO, SLOT, GRENADES, FLASHES, LOADOUT, KILLS, DEATHS, TEAM, SCORE_A, SCORE_B,
	TIME, OVER, ZONES, STREAKS, TAGS, HILL, DEATH, LAST_KILL, LIFE, EXTRA,
	NEXT,
}

const Roster := preload("res://game/match/roster.gd")
const Participant := preload("res://game/net/participant.gd")


## entry는 참가자 기록(participant.gd), clock은 MatchClock, next는 다음 판의 투표와 제안
## (next_match.gd의 status_for).
static func build(
	entry: Participant, peers: Dictionary[int, Participant], rules, streaks, clock,
	team_scores: Array, next := {}
) -> Array:
	var player = entry.player
	var pair := Roster.score_pair(rules, team_scores, entry.team)
	var status: Array = []
	status.resize(Field.size())
	status[Field.HEALTH] = snappedf(player.health, 0.01)
	status[Field.ALIVE] = player.alive
	status[Field.AMMO] = player.weapon.state.ammo
	status[Field.SLOT] = player.weapon.slot
	status[Field.GRENADES] = player.grenades
	status[Field.FLASHES] = player.flashes
	status[Field.LOADOUT] = player.loadout_code
	status[Field.KILLS] = entry.kills
	status[Field.DEATHS] = entry.deaths
	status[Field.TEAM] = entry.team
	status[Field.SCORE_A] = pair[0]
	status[Field.SCORE_B] = pair[1]
	status[Field.TIME] = snappedf(clock.time_left, 0.1)
	status[Field.OVER] = clock.is_over()
	status[Field.ZONES] = rules.zone_state()
	status[Field.STREAKS] = streaks.status_for(entry)
	status[Field.TAGS] = rules.tag_status(entry)
	status[Field.HILL] = rules.hill_status(entry)
	status[Field.DEATH] = entry.death
	status[Field.LAST_KILL] = entry.last_kill
	status[Field.LIFE] = player.weapon.spread_seed
	status[Field.EXTRA] = Roster.extra_status(rules, entry, peers, clock, team_scores)
	status[Field.NEXT] = next
	return status


## 달라진 칸을 [칸 번호, 값, 칸 번호, 값, ...]으로. before가 비어 있으면 모든 칸.
static func diff(before: Array, now: Array) -> Array:
	var changes: Array = []
	for index in now.size():
		if index >= before.size() or before[index] != now[index]:
			changes.append(index)
			changes.append(now[index])
	return changes


## 받은 칸을 덮어쓴다. 모든 칸을 한 번이라도 받았으면 true.
static func merge(status: Array, changes: Array) -> bool:
	if status.size() != Field.size():
		status.resize(Field.size())
	for at in range(0, changes.size() - 1, 2):
		var index := int(changes[at])
		if index >= 0 and index < status.size():
			status[index] = changes[at + 1]
	return status[Field.HEALTH] != null and status[Field.EXTRA] != null
