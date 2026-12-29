extends RefCounted
## 참가자 명단에 관한 규칙: 어느 팀에 들어가는지, 다시 나올 수 있는지, 판이 끝났는지, 누가 이겼는지.
## 보통은 두 팀에 목숨 제한이 없고, 개인전·건 게임(한 사람이 한 팀)과 커스텀 게임의 목숨·생존이 갈린다.
## 참가자 기록(entry)의 lives는 앞으로 더 나올 수 있는 횟수다(-1이면 제한이 없다).

const MatchRules := preload("res://game/match/match_rules.gd")
const Survival := preload("res://game/match/survival.gd")
const MatchClock := preload("res://game/match/match_clock.gd")
const Infection := preload("res://game/match/infection.gd")
const WeaponPool := preload("res://game/match/weapon_pool.gd")
const Participant := preload("res://game/net/participant.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
## 비겼을 때의 이긴 팀(winner).
const NOBODY := -1


## 참가자가 들어갈 팀. 개인전은 비어 있는 가장 작은 번호, 생존은 사람이 0팀, 혼자 하는 커스텀 게임은
## 정한 아군 봇 수만큼 0팀, 나머지는 인원이 적은 팀.
static func team_for(
	rules: MatchRules, kind: String, index: int, peers: Dictionary[int, Participant], local: bool
) -> int:
	if rules.is_solo():
		var taken := {}
		for id: int in peers:
			taken[peers[id].team] = true
		var free := 0
		while taken.has(free):
			free += 1
		return free
	if rules.infection != null:
		return rules.infection.team_for_new()
	if rules.mode == "surv" or (rules.custom.custom and local):
		return 0 if kind != "bot" or index < int(rules.custom.value("allies")) else 1
	var counts := [0, 0]
	for id: int in peers:
		counts[peers[id].team] += 1
	return 0 if counts[0] <= counts[1] else 1


## 공개 서버에 있어야 할 봇 수. 사람이 없을 때 bots명이 놀고, 첫 사람은 거기 더해지며, 그다음부터는
## 사람이 들어올 때마다 봇이 하나씩 비켜 준다. 봇이 다 나간 뒤에도 사람이 홀수면 한 명이 남아 짝을 맞춘다.
static func bots_wanted(bots: int, humans: int) -> int:
	if bots <= 0 or humans <= 0:
		return maxi(bots, 0)
	return maxi(bots + 1 - humans, humans % 2)


## 사람에게 자리를 내줄 봇: 인원이 많은 팀에서, 죽어 있는 봇을 먼저, 그다음은 점수가 낮은 봇. 없으면 0.
static func bot_to_leave(peers: Dictionary[int, Participant]) -> int:
	var counts := {}
	for id: int in peers:
		var team := peers[id].team
		counts[team] = int(counts.get(team, 0)) + 1
	var leaving := 0
	var lowest := INF
	for id: int in peers:
		var entry: Participant = peers[id]
		if entry.kind != "bot":
			continue
		var worth := -1000000.0 * int(counts[entry.team]) + float(entry.kills)
		if entry.player.alive:
			worth += 10000.0
		if worth < lowest:
			lowest = worth
			leaving = id
	return leaving


## 새 판의 방식에 맞게 팀을 처음부터 다시 나눈다: 개인전으로 들어가거나 거기서 나올 때, 사람을 한편에
## 모으는 생존에서, 그리고 규칙이 바뀐 판에서(changed. 감염이 끝나면 모두 한 팀이다). 사람을 먼저 넣고
## 봇을 그다음에 넣는다. 나눌 일이 없으면 그대로 둔다.
static func regroup(
	rules: MatchRules, peers: Dictionary[int, Participant], first_bot: int, local: bool,
	changed := false
) -> void:
	var scattered := peers.values().any(
		func(entry: Participant) -> bool: return entry.team > 1)
	if not (changed or scattered or rules.is_solo() or rules.survival != null):
		return
	var dealt: Dictionary[int, Participant] = {}
	for bots: bool in [false, true]:
		for id: int in peers:
			var kind := peers[id].kind
			if (kind == "bot") == bots:
				peers[id].team = team_for(rules, kind, id - first_bot, dealt, local)
				dealt[id] = peers[id]
	rules.teams_changed = true


## 두 팀의 수가 둘 넘게 차이 나면(사람이 나갔을 때) 많은 쪽에서 옮긴다. 싸우는 중에는 봇만,
## 판 사이(between)에는 봇이 없으면 가장 늦게 들어온 사람도 옮긴다. 옮긴 참가자들의 id를 돌려준다.
static func even_out(
	rules: MatchRules, peers: Dictionary[int, Participant], between: bool
) -> Array:
	var moved: Array = []
	if rules.custom.custom or rules.is_solo():
		return moved
	while true:
		var members := [[], []]
		for id: int in peers:
			members[peers[id].team].append(id)
		var bigger := 0 if members[0].size() > members[1].size() else 1
		if absi(members[0].size() - members[1].size()) < 2:
			break
		var bots: Array = members[bigger].filter(
			func(id: int) -> bool: return peers[id].kind == "bot")
		if bots.is_empty() and not between:
			break
		var chosen: int = members[bigger].back() if bots.is_empty() else bots[0]
		peers[chosen].team = 1 - bigger
		moved.append(chosen)
		rules.teams_changed = true
	return moved


## 새 판의 참가자 기록: 목숨과 건 게임 단계. 개인전에서 나간 사람의 번호를 물려받아도 점수는 0부터다.
static func enlist(rules: MatchRules, entry: Participant, team_scores: Array) -> void:
	if rules.infection != null:
		entry.team = rules.infection.team_for_new()
		rules.teams_changed = true
		if entry.base_speed != Participant.UNSET:
			entry.player.speed_scale = entry.base_speed
	entry.carrier = false
	entry.held = 0.0
	while team_scores.size() <= entry.team:
		team_scores.append(0)
	if rules.is_solo():
		team_scores[entry.team] = 0
	entry.lives = rules.custom.spare_lives()
	entry.tier = 0
	entry.max_health = 0.0
	entry.look = Protocol.Look.PLAIN
	arm(rules, entry)


## 이번 목숨에 들 무기를 정한다. 고른 것은 wanted에 그대로 남는다.
static func arm(rules: MatchRules, entry: Participant) -> void:
	if entry.wanted == Participant.UNSET:
		entry.wanted = entry.primary
	entry.primary = WeaponPool.code_for(rules, entry, entry.wanted)
	if rules.infection != null and entry.team == Infection.INFECTED:
		rules.infection.turn(entry)


## 죽은 참가자가 지금 다시 나와도 되는지(기다리는 시간은 이미 지났다). 되면 목숨을 하나 쓰고
## 이번 목숨의 무기를 정한다.
static func may_respawn(rules: MatchRules, entry: Participant) -> bool:
	if rules.survival != null and entry.team == Survival.ENEMIES:
		return rules.survival.admit(entry)
	if rules.infection != null:
		rules.infection.turn(entry)
		rules.teams_changed = true
		return true
	if rules.elimination != null:
		var ready := rules.elimination.admit(entry)
		if ready:
			arm(rules, entry)
		return ready
	var lives := entry.lives
	if lives == 0:
		return false
	if lives > 0:
		entry.lives = lives - 1
	arm(rules, entry)
	return true


## 판이 끝났는지: 목표 점수, 또는 목숨을 다 써서 한 팀만 남았거나 사람이 모두 빠졌을 때.
static func is_over(
	rules: MatchRules, peers: Dictionary[int, Participant], team_scores: Array
) -> bool:
	if rules.survival != null:
		return rules.survival.cleared >= rules.score_limit() or _humans_out(peers) \
			or _defenders_out(peers)
	if rules.infection != null:
		return rules.infection.is_over(peers)
	if int(team_scores.max()) >= rules.score_limit():
		return true
	if int(rules.custom.value("lives")) == 0:
		return false
	return peers.size() > 1 and (_standing_teams(peers).size() <= 1 or _humans_out(peers))


## 이 팀이 맵 전체에서 태어나는지(모두가 적인 방식, 생존의 적, 감염자).
static func spawns_anywhere(rules: MatchRules, team: int) -> bool:
	return rules.is_solo() or (rules.mode in ["surv", "inf"] and team == 1)


## 끝난 판의 이긴 팀. 비겼으면 NOBODY.
static func winner(
	rules: MatchRules, peers: Dictionary[int, Participant], team_scores: Array
) -> int:
	if rules.survival != null:
		# 시계가 다 됐을 때 아직 버티고 있으면 막아 낸 것이다. 지는 길은 모두 쓰러지는 것뿐이다.
		var held: bool = rules.survival.cleared >= rules.score_limit() \
			or not (_humans_out(peers) or _defenders_out(peers))
		return Survival.PLAYERS if held else Survival.ENEMIES
	if rules.infection != null:
		return rules.infection.winner(peers)
	var contenders := range(team_scores.size())
	if int(rules.custom.value("lives")) > 0:
		var standing := _standing_teams(peers)
		if standing.size() == 1:
			return standing[0]
		if standing.size() > 1:
			contenders = standing
	var best := NOBODY
	var best_score := -1
	for team: int in contenders:
		if int(team_scores[team]) > best_score:
			best = team
			best_score = int(team_scores[team])
		elif int(team_scores[team]) == best_score:
			best = NOBODY
	return best


## 지금 끝나면 비기는지(연장전을 할지).
static func is_tied(
	rules: MatchRules, peers: Dictionary[int, Participant], team_scores: Array
) -> bool:
	return rules.survival == null and winner(rules, peers, team_scores) == NOBODY


## 한 팀이 볼 점수판의 [0팀 칸, 1팀 칸]. 두 팀 경기는 그대로, 모두가 적이면 내 점수와 가장 앞선 상대.
static func score_pair(rules: MatchRules, team_scores: Array, team: int) -> Array:
	if not rules.is_solo():
		return [team_scores[0], team_scores[1]]
	var rival := 0
	for other in team_scores.size():
		if other != team:
			rival = maxi(rival, int(team_scores[other]))
	var own := int(team_scores[team]) if team < team_scores.size() else 0
	return [own, rival] if team == 0 else [rival, own]


## 스냅샷에 함께 싣는 상태. 목표 점수는 늘, 판의 흐름(시작·연장·다음 판까지)은 그때만,
## 단계는 건 게임에서만, 목숨과 물결은 커스텀 게임에서만 싣는다.
static func extra_status(
	rules: MatchRules, entry: Participant, peers: Dictionary[int, Participant],
	clock: MatchClock, team_scores: Array
) -> Dictionary:
	var extra := {"limit": rules.score_limit(), "mode": rules.mode}
	match clock.phase:
		MatchClock.Phase.COUNTDOWN:
			extra["start"] = snappedf(clock.wait_left, 0.1)
		MatchClock.Phase.OVERTIME:
			extra["overtime"] = true
		MatchClock.Phase.OVER:
			extra["next"] = snappedf(clock.wait_left, 0.1)
			extra["winner"] = winner(rules, peers, team_scores)
	if not entry.player.alive:
		extra["respawn"] = snappedf(maxf(entry.respawn, 0.0), 0.1)
	if rules.elimination != null:
		extra["round"] = rules.elimination.status()
		if rules.bomb != null:
			extra["bomb"] = rules.bomb_status(entry, peers)
		if not entry.player.alive:
			extra["lives"] = 0
		return extra
	if rules.infection != null:
		extra["outbreak"] = ceili(rules.infection.outbreak_left)
		extra["last"] = rules.infection.last_stand()
		return extra
	if rules.mode == "gun":
		extra["tier"] = entry.tier
	if not rules.custom.custom:
		return extra
	extra["lives"] = entry.lives
	if rules.survival != null:
		extra["wave"] = rules.survival.status(peers)
	return extra


## 아직 살아 있거나 다시 나올 수 있는 팀 번호들.
static func _standing_teams(peers: Dictionary[int, Participant]) -> Array:
	var teams: Array = []
	for id: int in peers:
		var entry: Participant = peers[id]
		var out: bool = not entry.player.alive and entry.lives == 0
		if not out and not teams.has(entry.team):
			teams.append(entry.team)
	return teams


## 생존을 지키는 쪽이 있는데 모두 쓰러졌는지. 아무도 없는 서버는 사람을 기다린다.
static func _defenders_out(peers: Dictionary[int, Participant]) -> bool:
	var defended: bool = peers.values().any(
		func(entry: Participant) -> bool: return entry.team == Survival.PLAYERS)
	return defended and not _standing_teams(peers).has(Survival.PLAYERS)


## 사람이 있는데 모두 목숨을 다 썼는지.
static func _humans_out(peers: Dictionary[int, Participant]) -> bool:
	var humans := 0
	for id: int in peers:
		var entry: Participant = peers[id]
		if entry.kind == "bot":
			continue
		humans += 1
		if entry.player.alive or entry.lives != 0:
			return false
	return humans > 0
