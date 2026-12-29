extends RefCounted
## 경기 정보를 화면에 그리는 부분(점수판, 거점 표시, 킬 로그, 팀 색).
## 경기 진행(game_session.gd)과 분리해, 로컬 대전과 네트워크 클라이언트가 함께 쓴다.

const AssetPack := preload("res://game/core/asset_pack.gd")
const CallingCard := preload("res://game/core/calling_card.gd")
const Catalog := preload("res://maps/catalog.gd")
const ZoneMarker := preload("res://game/match/zone_marker.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const Participant := preload("res://game/net/participant.gd")
const AT := MatchStatus.Field
const RemoteAvatar := preload("res://game/player/remote_avatar.gd")
const AvatarPool := preload("res://game/net/avatar_pool.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const XpTracker := preload("res://game/match/xp_tracker.gd")
const Announcer := preload("res://game/audio/announcer.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const Authority := preload("res://game/net/authority.gd")
const Killstreaks := preload("res://game/match/killstreaks.gd")
const AirstrikeFx := preload("res://game/fx/airstrike_fx.gd")
const MatchRules := preload("res://game/match/match_rules.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const ModeLine := preload("res://game/match/mode_line.gd")
const Playlist := preload("res://game/match/playlist.gd")
const CustomCode := preload("res://game/match/custom_code.gd")
const CustomPresets := preload("res://game/match/custom_presets.gd")
const TagMarker := preload("res://game/match/tag_marker.gd")
const HillView := preload("res://game/match/hill_view.gd")
const BombView := preload("res://game/match/bomb_view.gd")
const MatchScore := preload("res://game/match/match_score.gd")
const Medals := preload("res://game/match/medals.gd")
const DeathView := preload("res://game/net/death_view.gd")
const CareerData := preload("res://game/ui/menu/career_data.gd")
const Grenades := preload("res://game/combat/grenades.gd")
const SmokeField := preload("res://game/combat/smoke_field.gd")
const HitMath := preload("res://game/combat/hit_math.gd")
const HitEcho := preload("res://game/net/hit_echo.gd")
const Effects := preload("res://game/fx/effects.gd")
## 킬스트릭 상태가 오르면 알릴 것: [상태 칸, 문구, 효과음].
const STREAK_EVENTS := [
	[2, "UAV ONLINE", "uav"], [3, "ENEMY UAV SPOTTED", "alarm"],
	[5, "COUNTER-UAV ONLINE", "jam"], [4, "ENEMY COUNTER-UAV", "jam"],
]
## 판이 시작하고 이 시간(초) 안이면 막 시작한 판으로 본다.
const FRESH_TIME := 5.0
## 이 시간(초)이 남았을 때 "1분 남았다"고 알린다.
const LAST_MINUTE := 60.0

## 서버가 잰 내 왕복 지연(밀리초). 혼자 하는 판이면 -1.
var own_ping := -1
## 화면 주인의 팀. 색은 항상 이 팀을 기준으로 아군은 파랑, 적군은 빨강이다.
var own_team := 0:
	set(value):
		own_team = value
		Grenades.viewer_team = value
## 피어 있는 연기(game/combat/smoke_field.gd). 그 너머의 적에게는 조준 보조가 붙지 않는다.
var smoke: SmokeField
## 화면 주인의 경험치. 사람이 하는 경기에서만 있다(테스트 봇, 연습장, 서버는 null).
var xp: XpTracker
## 참가자 이름(id -> 이름). 점수판 줄에서 배운다.
var names := {}
## 아나운서. 사람이 화면을 보는 경기에서만 있다.
var announcer: Announcer
## 화면 주인의 메달(더블 킬, 복수 같은 것).
var medals := Medals.new()
## 내가 죽은 사정(Authority.death_info: 죽인 사람, 원인, 무기, 그 사람의 체력, 거리, 헤드샷, 팀).
## 살아 있거나, 자폭했거나, 옛 서버라 모르면 빈 목록. 사망 카드와 데스캠이 쓴다.
var death_info: Array = []
## 내가 마지막으로 죽인 사정(같은 꼴). 킬 수가 늘 때 LONGSHOT 메달을 정한다.
var last_kill: Array = []
## 경기의 세부 규칙과, 서버가 함께 보내는 그 밖의 상태(Roster.extra_status).
var custom := CustomRules.new()
var extra := {}
## 죽어 있는 동안의 화면: 데스캠과 관전.
var death_view := DeathView.new()
## 서버가 지금은 보내지 않는 사람들의 몸.
var pool := AvatarPool.new()

## 참가자가 고른 것(id -> calling_card.gd의 badge). 든 총의 위장을 여기서 읽는다.
var _badges := {}
var _markers: Array = []
## 나를 마지막으로 죽인 사람. 리스폰을 기다리는 동안 보여 준다.
var _killed_by := ""
## 지난번에 본 판 상태(아나운서가 바뀐 순간을 알아채는 데 쓴다). 남은 시간이 음수면 아직 못 봤다.
var _was_over := false
## 지금 맵의 짧은 이름(다음 맵을 미리 받을 때 쓴다).
var _map_name := ""
var _last_time := -1.0
var _zone_owners: Array = []
## 점령전인지(거점 상태를 한 번이라도 받았으면).
var _domination := false
var _kill_confirmed := false
var _mode_logged := ""
var _last_extra := {}
## 바닥의 군번줄 표시(번호 -> TagMarker)와 지금까지 센 내 확인·거부 수.
var _tag_markers := {}
var _tag_counts := [-1, -1]
var _streak_status: Array = []
## 같은 알림이 몇 초 안에 겹치지 않게 마지막으로 알린 시각(ms).
var _streak_said := {}
## 연출을 시작한 공습 번호.
var _strikes_seen := {}
## 하드포인트 표시.
var _hill := HillView.new()
## 폭탄전 표시.
var _bomb := BombView.new()
## 지난 점수판에서 본 내 목표 기록(점령 경험치를 셀 기준). 음수면 아직 못 봤다.
var _own_objective := -1
## 지난 점수판에서 본 내 도움의 [수, 점수]. 음수면 아직 못 봤다.
var _own_assists := [-1, 0]
## 지난번에 본 내 킬 수(LONGSHOT을 셀 기준). 음수면 아직 못 봤다.
var _own_kills := -1
## 지난 점수판 줄(메달의 KINGSLAYER, 결과 화면의 상위 3명)과 화면 주인 id.
var _rows: Array = []
var _own_id := 0
## 클라이언트가 그리고 있는 다른 플레이어들(id -> RemoteAvatar).
var _avatars := {}
## 서버가 답하기 전에 미리 보인 명중.
var _echo := HitEcho.new()
## 지금 죽어 있는지.
var _dead := false
## 다음 판의 투표와 제안(상태의 NEXT 칸), 미리 받기 시작한 맵.
var _next := {}
var _prefetched := ""


func relative_color(team: int) -> Color:
	return UiStyle.cloth(0 if team < 0 else (1 if team == own_team else -1))


## HUD 글자와 막대에 쓰는 팀 색(어두운 배경에서 잘 읽히는 밝은 색).
func hud_color(team: int) -> Color:
	if team < 0:
		return UiStyle.NEUTRAL
	return UiStyle.ally() if team == own_team else UiStyle.enemy()


## 킬 알림에 쓰는 이름. 나는 YOU, 모르는 사람은 번호.
func name_of(id: int, own_id: int) -> String:
	if id == own_id:
		return "YOU"
	if names.has(id):
		return str(names[id])
	if id >= 1000:
		return "BOT-%d" % (id - 999)
	return "P-%d" % (id % 1000)


## 점수판 줄([id, 팀, 킬, 데스, 봇 여부, 이름])에서 이름을 배운다.
func learn_names(rows: Array) -> void:
	_rows = rows
	for row: Array in rows:
		if row.size() > 5:
			names[int(row[0])] = str(row[5])
		_badges[int(row[0])] = MatchScore.row_badge(row)


## 거점 표시와 HUD를 갱신한다. zones는 맵의 거점 목록([이름, 중심]),
## states의 각 항목은 [소유 팀, 진행도, 점령 중인 팀]. hud는 없을 수 있다.
## 판의 흐름에 맞춰 아나운서에게 말을 시킨다: 시작, 1분 남음, 결과.
func _announce(over: bool, time_left: float, own: int, other: int) -> void:
	var first := _last_time < 0.0
	if not over and (first or _was_over) and time_left >= _fresh_time():
		announcer.announce("start")
	elif not over and _last_time > LAST_MINUTE and time_left <= LAST_MINUTE:
		announcer.announce("one_minute")
	if over and not _was_over and not first:
		announcer.announce(_outcome(own, other))


## 서버가 움직임을 막고 있는지(카운트다운, 결과 화면).
func is_frozen() -> bool:
	return float(extra.get("start", 0.0)) > 0.0 or extra.has("next")


## 이 값보다 많이 남았으면 막 시작한 판이다.
func _fresh_time() -> float:
	return float(custom.value("time")) - FRESH_TIME


## 결과: victory, defeat, draw. 서버가 이긴 팀을 알려 주면 그것을 따른다(목숨이 다해 끝난 판, 생존).
func _outcome(own: int, other: int) -> String:
	if extra.has("winner"):
		var winner := int(extra["winner"])
		if winner < 0:
			return "draw"
		return "victory" if winner == own_team else "defeat"
	if own == other:
		return "draw"
	return "victory" if own > other else "defeat"


## 거점의 주인이 바뀌면 알린다. 판이 막 시작했거나 끝났을 때(초기화)는 말하지 않는다.
func _announce_zones(states: Array) -> void:
	announcer.domination = true
	var owners: Array = states.map(func(row: Array) -> int: return int(row[0]))
	var settled := not _was_over and _last_time >= 0.0 and _last_time < _fresh_time()
	if settled and owners.size() == _zone_owners.size():
		for index in owners.size():
			if owners[index] == _zone_owners[index]:
				continue
			if int(owners[index]) == own_team:
				announcer.announce("zone_taken", index)
			elif int(_zone_owners[index]) == own_team:
				announcer.announce("zone_lost", index)
	_zone_owners = owners


## 점령전이 끝나고 다른 방식의 판이 되었을 때(서버가 판마다 방식을 바꾼다).
func _leave_domination(hud) -> void:
	_domination = false
	clear_zones()
	if announcer != null:
		announcer.domination = false
	if hud != null:
		hud.set_zones([])
		hud.minimap.set_zones([])


## 맵이 바뀌면 거점 표시를 지운다. 다음 show_zones가 새 맵의 거점으로 다시 만든다.
func clear_zones() -> void:
	_hill.clear_markers()
	_bomb.clear_markers()
	_zone_owners.clear()
	for marker: Node in _markers:
		marker.queue_free()
	_markers.clear()


## 점령전 거점. states가 비어 있으면(점령전이 아닌 판) 남아 있던 거점 표시를 지운다.
## 거점 위치는 map의 capture_zones에서 읽는다.
func show_zones(parent: Node, hud, map: Node, states: Array) -> void:
	if states.is_empty():
		if _domination:
			_leave_domination(hud)
		return
	var zones: Array = map.call("capture_zones")
	_domination = true
	if announcer != null:
		_announce_zones(states)
	while _markers.size() < zones.size():
		var zone: Array = zones[_markers.size()]
		var marker := ZoneMarker.new()
		marker.position = zone[1]
		parent.add_child(marker)
		_markers.append(marker)
	var items: Array = []
	for index in states.size():
		var row: Array = states[index]
		var color := relative_color(int(row[0]))
		# 두 팀이 함께 서 있으면 깜빡인다.
		var blink: bool = row.size() > 3 and row[3] and Time.get_ticks_msec() % 600 < 300
		if float(row[1]) > 0.0:
			_markers[index].set_state(relative_color(int(row[2])), float(row[1]))
		else:
			_markers[index].set_state(color, 0.0)
		var owner := int(row[0])
		items.append([str(zones[index][0]), UiStyle.ACCENT if blink else hud_color(owner), owner >= 0,
			hud_color(int(row[2])), float(row[1])])
	if hud != null:
		hud.set_zones(items)
		var spots: Array = []
		for index in items.size():
			spots.append([items[index][0], zones[index][1], items[index][1], items[index][2]])
		hud.minimap.set_zones(spots)


func show_kill(
	hud, killer: int, victim: int, killer_team: int, headshot: bool, own_id: int, how := []
) -> void:
	Grenades.viewer_id = own_id
	if _avatars.has(victim):
		var from: Vector3 = hud.get_parent().global_position if hud != null else Vector3.ZERO
		if killer != own_id and _avatars.has(killer):
			from = _avatars[killer].global_position
		_avatars[victim].hit_from(_avatars[victim].global_position - from, headshot, true)
	if xp != null and killer == own_id and victim != own_id:
		xp.on_kill(headshot)
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	var victim_team := _team_of(victim, killer_team if killer == victim else 1 - killer_team)
	var leader := _leader(victim_team)
	# 메달은 죽은 사람이 우리 편일 때만 복수(AVENGER)를 센다. 개인전에서 남들끼리 싸운 것은 아니다.
	var medal_team := killer_team if victim_team == own_team or killer == own_id else own_team
	for medal: String in medals.on_kill(killer, victim, medal_team, own_id, own_team, leader, now):
		if xp != null:
			xp.on_medal(medal, Medals.xp_for(medal))
	if _avatars.has(killer) and victim_team != killer_team:
		_avatars[killer].got_kill()
	if victim == own_id:
		_killed_by = "" if killer == own_id else name_of(killer, own_id)
	if hud == null:
		return
	hud.add_kill(
		name_of(killer, own_id), hud_color(killer_team), name_of(victim, own_id),
		hud_color(victim_team), headshot, killer == own_id or victim == own_id, how
	)


## 내 탄(광선)이 화면의 살아 있는 적에 닿는 곳: [거리(없으면 -1), 막혔는지]. 탄의 줄을 몸에서 끊고, 피를 보일지
## 정한다.
func touch(origin: Vector3, direction: Vector3) -> Array:
	var bodies: Array = []
	for id: int in _avatars:
		var avatar: RemoteAvatar = _avatars[id]
		if avatar.alive and int(avatar.get_meta("team", -1)) != own_team:
			bodies.append(
				[avatar.global_position, avatar.low, bool(avatar.get_meta("shielded", false))])
	return HitMath.first_touched(bodies, origin, direction, bool(custom.value("headshots")))


## 내가 쏜 탄이 맞았다. 화면의 몸(at)에 닿은 순간(confirmed가 false)에는 서버의 답을 기다리지 않고 피가 튀고
## 움찔한다. 서버가 확인해 주면(true) 미리 보인 것은 되풀이하지 않는다. 헤드샷은 이제야 알았으므로 고개를 젖힌다.
func show_own_hit(
	parent: Node, at: Vector3, from: Vector3, headshot: bool, confirmed: bool
) -> void:
	var now := Time.get_ticks_msec() * 0.001
	var fresh := not _echo.confirm(at, now) if confirmed else _echo.show(at, now)
	if fresh:
		Effects.hit_puff(parent, at)
	if fresh or headshot:
		_flinch_at(at, from, headshot)


## 맞은 자리(at)에 있는 아바타를 움찔하게 한다. from은 쏜 사람의 위치.
func _flinch_at(at: Vector3, from: Vector3, headshot: bool) -> void:
	for avatar: RemoteAvatar in _avatars.values():
		if avatar.global_position.distance_to(at) < 2.2:
			avatar.hit_from(avatar.global_position - from, headshot, false)
			return


## 내 킬 수가 늘었으면 서버가 알려 준 마지막 킬(last_kill)로 거리 메달을 정한다.
## 처음 본 킬 수와 판이 바뀌어 줄어든 수는 기준으로만 삼는다.
func _check_kill_detail(kills: int) -> void:
	if _own_kills >= 0 and kills > _own_kills and last_kill.size() > 6 and xp != null:
		for medal: String in medals.on_kill_detail(str(last_kill[1]), int(last_kill[4])):
			xp.on_medal(medal, Medals.xp_for(medal))
		xp.on_kill_detail(last_kill)
	_own_kills = kills


## 결과 화면의 상위 3명. 팀은 화면 주인 기준 아군인지로 바꾼다.
func _podium() -> Array:
	var top := MatchScore.podium(_rows, names, _own_id)
	for entry: Array in top:
		entry[1] = int(entry[1]) == own_team
	return top


## 점수판 줄에서 본 id의 팀. 모르면 fallback.
func _team_of(id: int, fallback: int) -> int:
	for row: Array in _rows:
		if int(row[0]) == id:
			return int(row[1])
	return fallback


## 점수판 줄에서 본 id의 레벨과 칭호와 명함. 봇이거나 모르면 0.
func _badge_of(id: int) -> int:
	for row: Array in _rows:
		if int(row[0]) == id:
			return MatchScore.row_badge(row)
	return 0


## team에서 점수가 가장 높은 사람(KINGSLAYER 메달). 개인전은 모두 가운데서 찾는다. 모두 0점이면 -1.
func _leader(team: int) -> int:
	var best := -1
	var best_score := 0
	for row: Array in _rows:
		if (is_solo() or int(row[1]) == team) and MatchScore.row_score(row) > best_score:
			best = int(row[0])
			best_score = MatchScore.row_score(row)
	return best


## 받은 상태(match_status.gd)를 화면에 모두 반영한다. 혼자 하는 경기와 접속한 쪽이 함께 쓴다.
func present(parent: Node, hud, map: Node, status: Array, rows: Array, own_id: int) -> void:
	_map_name = Catalog.name_of(map.scene_file_path)
	own_team = int(status[AT.TEAM])
	death_info = status[AT.DEATH]
	last_kill = status[AT.LAST_KILL]
	extra = status[AT.EXTRA]
	_follow_next(hud, status[AT.NEXT])
	show_zones(parent, hud, map, status[AT.ZONES])
	show_hill(parent, hud, map, status[AT.HILL])
	_bomb.show(self, parent, hud, map, extra)
	show_tags(parent, hud, status[AT.TAGS])
	show_match(hud, [
		own_team, status[AT.SCORE_A], status[AT.SCORE_B], status[AT.TIME],
		status[AT.OVER], status[AT.KILLS], status[AT.DEATHS], status[AT.ALIVE],
	])
	var out: bool = not status[AT.ALIVE] or status[AT.OVER]
	show_scores(hud, rows, own_id, out)
	show_streaks(parent, hud, status[AT.STREAKS])
	if announcer != null:
		announcer.present(status, extra, _current_mode(_kill_confirmed))
	if hud != null:
		hud.follow(_hud_info(status))


## 다음 판: 결과를 보는 동안 지금 앞서는 맵을 받아 두고(웹. 다른 빌드는 받을 것이 없다), 누가 규칙을
## 제안하면 알린다.
func _follow_next(hud, next: Dictionary) -> void:
	var following := str(next.get("map", ""))
	if not following.is_empty() and following != _prefetched:
		AssetPack.prefetch(following)
	_prefetched = following
	var proposal: Array = next.get("proposal", [])
	var fresh := not proposal.is_empty() and not _next.has("proposal")
	_next = next
	var offered: CustomRules = CustomCode.decode(proposal[0]) if fresh else null
	if offered != null and hud != null:
		hud.show_notice("%s proposed %s for the next match" % [
			proposal[1], CustomPresets.title_of(offered)])


## 지금 판이 모두가 적인 방식인지.
func is_solo() -> bool:
	return _current_mode(_kill_confirmed) in Playlist.SOLO


## 화면(hud.gd의 follow)이 결과, 내 성적, 남은 시간을 보이는 데 쓰는 것.
func _hud_info(status: Array) -> Dictionary:
	var mode := _current_mode(_kill_confirmed)
	var ranked := _rows.duplicate()
	MatchScore.sort_rows(ranked)
	var rank := 0
	while rank < ranked.size() and int(ranked[rank][0]) != _own_id:
		rank += 1
	var first: bool = own_team == 0
	return {
		"mode": mode, "limit": int(extra.get("limit", MatchRules.limit_with(custom, mode))),
		"map": _map_name, "next": _next,
		"own": status[AT.SCORE_A if first else AT.SCORE_B],
		"other": status[AT.SCORE_B if first else AT.SCORE_A],
		"over": status[AT.OVER], "time": status[AT.TIME], "zones": status[AT.ZONES],
		"team": own_team, "row": ranked[rank] if rank < ranked.size() else [], "rank": rank + 1,
		"players": ranked.size(), "objective": MatchScore.objective_title(mode),
		"medals": medals.earned, "career": CareerData.report(xp), "custom": custom.custom,
		"extra": extra,
	}


## 점수판과 가운데 안내 문구. status는 [팀, 0팀 점수, 1팀 점수, 남은 시간, 종료 여부, 킬, 데스, 생존].
func show_match(hud, status: Array) -> void:
	var team: int = status[0]
	var score_a: int = status[1]
	var score_b: int = status[2]
	var own := score_a if team == 0 else score_b
	var other := score_b if team == 0 else score_a
	# 경험치와 아나운서는 화면이 없어도(테스트) 판의 흐름을 따라간다.
	if xp != null:
		xp.follow(bool(status[4]), _outcome(own, other), int(status[6]),
			_current_mode(_kill_confirmed), extra, custom, team)
	_check_kill_detail(int(status[5]))
	# 판이 시작하는 것을 보면(앞 판이 끝났거나 막 시작한 판에 들어오면) 메달을 새로 센다.
	var fresh := _last_time < 0.0 and float(status[3]) >= _fresh_time()
	if not bool(status[4]) and (_was_over or fresh):
		medals.reset()
	if announcer != null:
		_announce(bool(status[4]), float(status[3]), own, other)
	_was_over = bool(status[4])
	_last_time = float(status[3])
	if hud == null:
		return
	var seconds := int(ceilf(float(status[3])))
	var mode := _current_mode(_kill_confirmed)
	var limit := int(extra.get("limit", MatchRules.limit_with(custom, mode)))
	hud.set_match_score(own, other, seconds, limit, ModeLine.text(mode, limit, extra))
	if extra.has("limit"):
		hud.banner.show_state(mode, limit, extra)
	_show_events(hud)
	if bool(status[4]):
		hud.set_result(_outcome(own, other), own, other, _podium())
	else:
		hud.set_result("", 0, 0)
	_show_death(hud, not bool(status[4]) and not bool(status[7]))


## 몇몇 방식에서만 생기는 일(생존의 물결, 건 게임의 단계, 남은 목숨)을 알린다.
func _show_events(hud) -> void:
	var event := ModeLine.event(_last_extra, extra)
	if not event.is_empty():
		hud.show_notice(event)
	hud.set_rule("out", int(extra.get("lives", -1)) == 0)
	_last_extra = extra


## 점수판. rows는 Authority.score_rows 줄(칸 번호는 match_score.gd의 ROW_...).
## 죽었거나 판이 끝났을 때(force), 또는 Tab을 누르는 동안 보인다.
func show_scores(hud: Node, rows: Array, own_id: int, force: bool) -> void:
	learn_names(rows)
	_own_id = own_id
	_check_own_row(rows, own_id)
	var shown := (force and not _death_focus()) or Input.is_action_pressed("scoreboard")
	var lines := _score_lines() if shown else []
	var objective := MatchScore.objective_title(_current_mode(_kill_confirmed))
	hud.set_rule("solo", is_solo())
	hud.set_scoreboard(shown, lines, own_team, objective)


## 지금의 순위(일시 정지 화면의 MATCH). friends는 신호를 끌 수 있는 접속한 우리 편 [번호, 이름].
func standings() -> Dictionary:
	if _rows.is_empty():
		return {}
	var friends: Array = []
	for row: Array in _rows:
		if int(row[0]) != _own_id and int(row[1]) == own_team and not bool(row[4]) and not is_solo():
			friends.append([int(row[0]), str(names.get(int(row[0]), ""))])
	return {"lines": _score_lines(), "team": own_team, "solo": is_solo(), "friends": friends,
		"objective": MatchScore.objective_title(_current_mode(_kill_confirmed))}


func _score_lines() -> Array:
	var lines: Array = []
	for row: Array in _rows:
		var id := int(row[0])
		var player_name := str(names.get(id, name_of(id, -1)))
		lines.append([int(row[1]), player_name, int(row[2]), int(row[3]), id == _own_id,
			bool(row[4]), MatchScore.row_score(row), MatchScore.row_objective(row),
			MatchScore.row_assists(row), MatchScore.row_ping(row), MatchScore.row_badge(row)])
	return lines


## 점수판의 내 줄에서 오른 것에 경험치를 준다: 도움, 점령전의 점령 수, 감염에서 버틴 시간(목표 칸).
## 처음 본 수와 판이 바뀌어 줄어든 수는 기준으로만 삼는다.
func _check_own_row(rows: Array, own_id: int) -> void:
	for row: Array in rows:
		if int(row[0]) != own_id:
			continue
		own_ping = MatchScore.row_ping(row)
		var objective := MatchScore.row_objective(row)
		if _own_objective >= 0 and xp != null:
			if _domination:
				for capture in maxi(objective - _own_objective, 0):
					xp.on_capture()
			elif extra.has("bomb") and objective > _own_objective:
				xp.on_bomb(int(extra["bomb"][0]) == own_team)
			elif str(extra.get("mode", "")) == "inf":
				xp.on_held(_own_objective, objective)
		_own_objective = objective
		var assists := [MatchScore.row_assists(row), MatchScore.row_assist_xp(row)]
		if int(_own_assists[0]) >= 0 and assists[0] > _own_assists[0] and xp != null:
			xp.on_assist(assists[0] - _own_assists[0], assists[1] - _own_assists[1])
		_own_assists = assists


## 서버 스냅샷의 다른 참가자 줄로 아바타를 움직인다. 서버는 보이거나 들리는 사람만 보내므로(sight.gd) 줄이 없는
## 사람은 숨겨 두고(쓰러진 몸은 다 보인 뒤에), 점수판에도 없으면 떠난 것이라 지운다.
## avatars는 id -> RemoteAvatar 사전이고 이 함수가 내용을 바꾼다.
func update_avatars(parent: Node, avatars: Dictionary, tick: int, others: Array) -> void:
	_avatars = avatars
	var seen := {}
	for row: Array in others:
		var id: int = row[0]
		seen[id] = true
		if not avatars.has(id):
			# 못 본 사이에 쓰러진 사람은 이제 와서 쓰러뜨리지 않는다.
			if (int(row[3]) & Protocol.FLAG_ALIVE) == 0:
				continue
			avatars[id] = pool.take(parent, id, row[1])
		var avatar: RemoteAvatar = avatars[id]
		var flags: int = row[3]
		var is_low := (flags & Protocol.FLAG_LOW) != 0
		var is_alive := (flags & Protocol.FLAG_ALIVE) != 0
		avatar.push(tick, row[1], row[2], is_low, is_alive, row[5])
		var team: int = int(row[4]) & Protocol.TEAM_MASK
		avatar.set_look(int(row[4]) >> Protocol.LOOK_SHIFT & Protocol.LOOK_MASK)
		avatar.set_color(relative_color(team))
		avatar.set_meta("team", team)
		avatar.set_meta("shielded", (flags & Protocol.FLAG_PROTECTED) != 0)
		avatar.set_tag(str(names.get(id, "")), team == own_team)
		avatar.aiming = (flags & Protocol.FLAG_AIMING) != 0
		var weapon := (flags >> Protocol.SLOT_SHIFT) & Protocol.SLOT_MASK
		avatar.set_weapon(weapon, (flags >> Protocol.BUILD_SHIFT) & Protocol.BUILD_MASK)
		avatar.set_camo(CallingCard.camo_of(int(_badges.get(id, 0)), weapon))
		if (flags & Protocol.FLAG_HURT) != 0:
			avatar.hurt()
		avatar.set_reloading((flags & Protocol.FLAG_RELOADING) != 0)
		if (flags & Protocol.FLAG_FIRED) != 0:
			# 소음기는 작은 소리만 나고 미니맵에 뜨지 않는다.
			var quiet := (flags & Protocol.FLAG_SUPPRESSED) != 0
			avatar.play_shot(quiet)
			if not quiet:
				avatar.set_meta("fired_at", Time.get_ticks_msec())
	for id: int in avatars.keys():
		if not seen.has(id) and not avatars[id].is_lying():
			pool.put(avatars, id)
	pool.tidy(parent, avatars, _rows, _own_id)


## 매 틱 다른 참가자를 살펴 터치 조준 보조 대상과 미니맵을 갱신한다.
## others는 클라이언트면 원격 아바타(id → RemoteAvatar), 아니면 참가자 목록(id → 항목)이다.
func track_others(local, others: Dictionary, avatars: bool) -> void:
	death_view.follow(self, local, others, avatars, death_info, _was_over)
	if local.touch != null or local.input.assisted():
		var eye: Vector3 = local.eye_position()
		local.assist_targets = Authority.assist_targets(local, others, avatars, own_team).filter(
			func(at: Vector3) -> bool: return smoke == null or not smoke.blocks(eye, at))
	var hud = local.hud
	if hud == null or hud.minimap == null:
		return
	var rows: Array = []
	for id: int in others:
		if avatars:
			var avatar: Node3D = others[id]
			rows.append([id, avatar.global_position, avatar.rotation.y,
				int(avatar.get_meta("team", -1)) == own_team, avatar.get("alive"),
				int(avatar.get_meta("fired_at", 0))])
		else:
			var entry: Participant = others[id]
			var player: Node3D = entry.player
			if player == local:
				continue
			rows.append([id, player.global_position, player.rotation.y,
				entry.team == own_team, player.get("alive"), entry.fired_at])
	var center: Node3D = death_view.watched_body(others, avatars)
	if center == null:
		center = local
	hud.minimap.set_view(center.global_position, center.rotation.y)
	hud.minimap.set_others(rows)


## 킬스트릭 상태(Killstreaks.status_for)를 HUD와 미니맵에 보이고, 새로 생긴 일을 알린다.
## 새 공습은 parent 아래에 연출(제트기와 폭발)을 만든다.
func show_streaks(parent: Node, hud, status: Array) -> void:
	if hud == null or hud.streaks == null or status.size() < 6:
		return
	# 처음 받은 상태(접속 직후)는 알리지 않고 기준으로만 삼는다.
	var first := _streak_status.is_empty()
	var before := _streak_status if not first else status
	_streak_status = status.duplicate()
	hud.streaks.set_status(status)
	hud.minimap.set_radar(float(status[2]) > 0.0, float(status[4]) > 0.0)
	var gained := int(status[1]) & ~int(before[1])
	for index in Killstreaks.KINDS.size():
		if (gained & (1 << index)) != 0:
			var text: String = hud.streaks.ready_text(Killstreaks.KINDS[index])
			if not text.is_empty():
				hud.show_notice(text)
				hud.streaks.cue("ready")
	if status.size() > 7 and int(status[7]) > int(before[7]):
		hud.show_notice("RESUPPLIED  ·  ARMOR, AMMO AND GRENADES")
		hud.streaks.cue("tag")
	# 효과가 새로 켜지거나 늘어난 것(1초 넘게 오른 것)만 알린다.
	var now := Time.get_ticks_msec()
	for event: Array in STREAK_EVENTS:
		var said := int(_streak_said.get(event[1], -100000))
		if float(status[event[0]]) > float(before[event[0]]) + 1.0 and now - said > 4000:
			_streak_said[event[1]] = now
			hud.show_notice(event[1])
			hud.streaks.cue(event[2])
	_show_strikes(parent, hud, status[6] if status.size() > 6 else [], first)


## 공습: 미니맵에 폭격 줄을 그리고, 처음 보는 공습이면 연출을 띄우고 알린다.
func _show_strikes(parent: Node, hud, rows: Array, first: bool) -> void:
	var marks: Array = []
	for row: Array in rows:
		var ally := int(row[1]) == own_team
		marks.append([row[2], ally, float(row[3])])
		var id := int(row[0])
		if _strikes_seen.has(id):
			continue
		_strikes_seen[id] = true
		if parent != null and float(row[3]) > -0.5:
			var fx := AirstrikeFx.new()
			fx.setup(row[2], float(row[3]))
			parent.add_child(fx)
		if not first:
			var what := "CARPET BOMBING" if (row[2] as Array).size() > Killstreaks.BOMBS else "AIRSTRIKE"
			hud.show_notice("%s INBOUND" % (what if ally else "ENEMY " + what))
			hud.streaks.cue("uav" if ally else "alarm")
	hud.minimap.set_strikes(marks)


## 킬 컨펌드: 군번줄을 바닥에 그리고(미니맵에도), 내가 주운 수가 늘면 경험치를 준다.
## data는 DogTags.status_for의 결과. 비어 있으면 킬 컨펌드가 아니다.
func show_tags(parent: Node, hud, data: Array) -> void:
	_log_mode(data.size() >= 3)
	if data.size() < 3:
		if _kill_confirmed:
			_kill_confirmed = false
			_tag_counts = [-1, -1]
			_clear_tags()
			if hud != null and hud.minimap != null:
				hud.minimap.set_tags([])
		return
	_kill_confirmed = true
	var seen := {}
	var marks: Array = []
	for row: Array in data[0]:
		var id := int(row[0])
		var ally := int(row[2]) == own_team
		seen[id] = true
		marks.append([row[1], ally])
		if not _tag_markers.has(id) and parent != null:
			var marker := TagMarker.new()
			parent.add_child(marker)
			marker.position = row[1]
			marker.set_ally(ally)
			_tag_markers[id] = marker
	for id: int in _tag_markers.keys():
		if not seen.has(id):
			(_tag_markers[id] as Node).queue_free()
			_tag_markers.erase(id)
	if hud != null and hud.minimap != null:
		hud.minimap.set_tags(marks)
	var counts := [int(data[1]), int(data[2])]
	# 처음 받은 수는 기준으로만 삼는다(접속 직후).
	if _tag_counts[0] >= 0:
		for confirm in maxi(counts[0] - int(_tag_counts[0]), 0):
			_on_tag(hud, true)
		for deny in maxi(counts[1] - int(_tag_counts[1]), 0):
			_on_tag(hud, false)
	_tag_counts = counts


func _clear_tags() -> void:
	for marker: Node in _tag_markers.values():
		marker.queue_free()
	_tag_markers.clear()


func _on_tag(hud, confirmed: bool) -> void:
	if xp != null:
		xp.on_tag(confirmed)
	if hud != null and hud.streaks != null:
		hud.streaks.cue("tag")


## 방식이 바뀔 때 한 줄 남긴다(공개 서버가 판마다 방식을 바꾸는지 휴대폰 접속 검사에서 본다).
## 한 번의 상태에서 거점(show_zones)을 본 뒤, 마지막인 군번줄 차례에 부른다.
func _log_mode(kill_confirmed: bool) -> void:
	var mode := _current_mode(kill_confirmed)
	if mode != _mode_logged:
		_mode_logged = mode
		print("mode: %s" % mode)


## 하드포인트(Hardpoint.status_for 결과). 비어 있으면 하드포인트 판이 아니다. show_tags보다 먼저 부른다.
func show_hill(parent: Node, hud, map: Node, data: Array) -> void:
	_hill.show(self, parent, hud, map, data)


## 받은 상태로 본 지금 판의 방식.
func _current_mode(kill_confirmed: bool) -> String:
	if extra.has("mode"):
		return str(extra["mode"])
	if _domination:
		return "dom"
	if _hill.active:
		return "hp"
	return "kc" if kill_confirmed else "tdm"


## 죽었을 때의 카드: 죽인 사람(팀 색)과 무기·남은 체력·거리·헤드샷.
func _show_death(hud, dead: bool) -> void:
	_dead = dead
	var info := death_info if dead and death_info.size() > 6 else []
	var killer := _killed_by
	var color := UiStyle.enemy()
	if not info.is_empty():
		color = hud_color(int(info[6]))
		if killer.is_empty():
			killer = name_of(int(info[0]), -1)
	hud.set_death(dead, killer, info, color, _badge_of(int(info[0])) if not info.is_empty() else 0)


## 죽은 뒤 데스캠이 죽인 사람을 비추는 동안. Call of Duty처럼 점수판을 저절로 띄우지 않는다
## (Tab이나 점수판 버튼으로는 볼 수 있다). 자폭이나 사정을 모르면(옛 서버) 예전처럼 띄운다.
func _death_focus() -> bool:
	return _dead and (death_info.size() > 6 or death_view.watched != 0) and not _was_over
