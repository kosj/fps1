extends RefCounted
## 한 사람의 경험치와 전적을 경기 중에 쌓는다. 킬과 판 결과를 받아 화면에 알린다.
## - 경기 중에는 메모리에만 쌓고, 판이 끝나거나 경기를 나가거나 창을 떠날 때 저장한다(flush).
## - 커스텀 게임은 규칙이 쉬울수록 적게 주고 1분에 얻는 양에 끝이 있다(reward_policy.gd).
## - 킬마다 도전 과제와 무기 레벨도 함께 센다(career.gd). 결과 화면은 report()를 쓴다.
## 경기 화면(game/net/match_view.gd)이 킬 알림과 판의 상태를 넘겨준다.

const Progression := preload("res://game/core/progression.gd")
const XpFeed := preload("res://game/ui/xp_feed.gd")
const Armory := preload("res://game/weapons/armory.gd")
const Career := preload("res://game/match/career.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const GoalXp := preload("res://game/match/goal_xp.gd")
const RewardPolicy := preload("res://game/match/reward_policy.gd")
const Settings := preload("res://game/core/settings.gd")
const WeaponMastery := preload("res://game/core/weapon_mastery.gd")
## 이 거리(m)보다 먼 킬은 먼 킬로 센다(Medals.LONGSHOT_DISTANCE와 같다).
const FAR := 30
## 하드포인트 경험치 한 번이 뜻하는 시간(초).
const HILL_SECONDS := 5

var xp := 0
## 이번 경기(접속)에서 얻은 경험치와 이번 판에서 얻은 경험치.
var earned := 0
var earned_this_match := 0
## 꺼 두면 저장하지 않는다(자동 테스트).
var persist := true
var career: Career
## 이번 판에서 흐른 시간(초). 판이 짧으면 결과 경험치가 줄어든다.
var played := 0.0

var _feed: XpFeed
var _match_over := false
var _factor := 1.0
var _counts := true
var _rules: CustomRules
var _dirty := false
## 이번 판의 내역: 이유 -> [횟수, 경험치]. 그리고 끝낸 과제, 오른 무기 레벨, 시작할 때의 레벨.
var _sources := {}
var _finished: Array = []
var _weapon_ups: Array = []
var _level_before := 1
var _streak := 0
var _match_kills := 0
var _deaths := -1
var _wave := 0
## 지난번에 본 판의 상태(라운드와 단계가 오른 순간을 알아채는 데 쓴다).
var _extra := {}
var _last_frame := -1
var _minute := 0.0
var _minute_xp := 0


## hud가 있으면 그 위에 경험치 알림을 띄운다.
func _init(hud: Node, keep: bool) -> void:
	persist = keep
	xp = Progression.saved_xp() if keep else 0
	career = Career.saved() if keep else Career.new()
	_level_before = level()
	if hud != null:
		_feed = XpFeed.new()
		hud.add_child(_feed)
		# 점수판과 결과 화면이 알림을 덮도록 맨 아래에 둔다.
		hud.move_child(_feed, 0)
		# 경기를 나가거나(알림이 사라진다) 다른 창으로 가면(웹에서는 탭을 닫기 전에도) 저장한다.
		_feed.tree_exiting.connect(flush)
		if _feed.is_inside_tree():
			_feed.get_window().focus_exited.connect(flush)


func level() -> int:
	return Progression.level_for(xp)


func on_kill(headshot: bool) -> void:
	_add(Progression.KILL_XP, "KILL")
	_count("kills")
	_streak += 1
	_match_kills += 1
	if headshot:
		_add(Progression.HEADSHOT_XP, "HEADSHOT")
		_count("headshots")
	if _counts:
		career.record("best_streak", _streak)
		career.record("best_kills", _match_kills)


## 서버가 알려 준 내 마지막 킬의 사정(Authority.death_info): 무기와 거리로 무기 레벨과 과제를 센다.
func on_kill_detail(info: Array) -> void:
	if info.size() < 7 or not _counts:
		return
	var cause := str(info[1])
	if cause != "gun":
		_count("melee" if cause == "melee" else "explosive")
		return
	var weapon := int(info[2])
	var distance := int(info[4])
	_count("gun:%d" % weapon)
	if distance >= FAR:
		_count("longshots")
	career.record("longest_kill", distance)
	var up := career.weapon_kill(weapon, bool(info[5]), distance, _factor)
	if up.is_empty():
		return
	_weapon_ups.append(up)
	if _feed != null and not (up[2] as Array).is_empty():
		_feed.show_award("%s  %s CAMO" % [Armory.title(weapon), WeaponMastery.CAMOS[up[2][0]][0]])


## 킬 컨펌드에서 군번줄을 주웠을 때. confirmed면 적 군번줄(킬 확인), 아니면 아군 군번줄(킬 거부).
func on_tag(confirmed: bool) -> void:
	if confirmed:
		_add(Progression.CONFIRM_XP, "KILL CONFIRMED")
	else:
		_add(Progression.DENY_XP, "KILL DENIED")
	_count("tags")


## 점령전에서 거점을 점령했을 때(그 순간 거점 안에 있었으면).
func on_capture() -> void:
	_add(Progression.CAPTURE_XP, "CAPTURE")
	_count("captures")


## 폭탄전에서 폭탄을 놓았거나(planted) 해체했을 때.
func on_bomb(planted: bool) -> void:
	_add(Progression.CAPTURE_XP, "BOMB PLANTED" if planted else "BOMB DEFUSED")
	_count("bombs")


## 도움(game/match/assists.gd). count번에 모두 amount점을 받았다.
func on_assist(count: int, amount: int) -> void:
	_add(amount, "ASSIST")
	_count("assists", count)


## 감염에서 생존자로 버틴 시간(초)이 before에서 now가 되었다.
func on_held(before: int, now: int) -> void:
	for step in GoalXp.held_steps(before, now):
		_add(GoalXp.HELD, "SURVIVED")


## 메달(game/match/medals.gd). 경험치 알림 줄에 메달 모양으로 뜬다.
func on_medal(medal: String, amount: int) -> void:
	_add(amount, medal, true)
	_count("medals")
	_count(medal)


## 하드포인트 위에서 점수를 얻은 시간이 5초 쌓일 때마다.
func on_hill() -> void:
	_add(Progression.HILL_XP, "HARDPOINT")
	_count("hill", HILL_SECONDS)


## 판의 상태를 받는다(화면을 고칠 때마다). outcome은 지금 끝나면의 결과(victory, draw, defeat),
## deaths는 내 데스 수, extra는 Roster.extra_status, team은 내 팀. 판이 끝나는 순간 한 번만 결과를 정산한다.
func follow(
	over: bool, outcome: String, deaths: int, mode: String, extra: Dictionary, rules: CustomRules,
	team := 0
) -> void:
	if rules != _rules:
		_rules = rules
		_factor = RewardPolicy.factor(rules)
		_counts = RewardPolicy.counts(rules)
	_tick(over)
	if _deaths >= 0 and deaths > _deaths:
		_streak = 0
		_count("deaths", deaths - _deaths)
	_deaths = deaths
	if extra.has("wave"):
		_follow_waves(int(extra["wave"][0]) - 1, over and outcome == "victory")
	if not _match_over:
		for award: Array in GoalXp.earned(_extra, extra, team):
			_add(award[0], award[1])
	_extra = extra
	if over and not _match_over:
		_settle(outcome, mode)
	elif not over and _match_over:
		_open_match()
	_match_over = over


## 결과 화면에 붙일 한 줄: 이번 판 경험치, 레벨 진행, 다음에 풀리는 것.
func summary() -> String:
	var progress := Progression.progress_in_level(xp)
	var line := "+%d XP    LEVEL %d" % [earned_this_match, level()]
	if int(progress[1]) > 0:
		line += "  (%d / %d)" % [progress[0], progress[1]]
	var next := Progression.next_unlock(level(), xp)
	if not next.is_empty():
		line += "    NEXT: %s AT LEVEL %d" % [next["title"], next["level"]]
	if _factor < 1.0:
		line += "    (CUSTOM RULES: %d %% XP)" % roundi(_factor * 100.0)
	return line


## 결과 화면이 자세히 보여 줄 내역.
## sources는 [이유, 횟수, 경험치]의 목록(많은 차례), challenges는 이번 판에 끝낸 [문구, 경험치],
## weapon_ups는 [무기 번호, 새 레벨, 새로 풀린 위장들], unlocked는 이번 판에 풀린 REWARDS의 줄,
## next는 Progression.next_unlock.
func report() -> Dictionary:
	var sources: Array = []
	for reason: String in _sources:
		sources.append([reason, _sources[reason][0], _sources[reason][1]])
	sources.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	var unlocked: Array = []
	for reached in range(_level_before + 1, level() + 1):
		unlocked.append_array(Progression.rewards_at(reached))
	return {
		"earned": earned_this_match, "factor": _factor, "sources": sources,
		"level_before": _level_before, "level": level(),
		"progress": Progression.progress_in_level(xp), "unlocked": unlocked,
		"next": Progression.next_unlock(level(), xp), "challenges": _finished.duplicate(),
		"weapon_ups": _weapon_ups.duplicate(),
	}


## 쌓인 것을 저장한다(바뀐 것이 있을 때만).
func flush() -> void:
	if not _dirty or not persist:
		return
	_dirty = false
	Settings.write(Progression.XP_KEY, xp)
	career.save()


## 흐른 시간을 잰다.
func _tick(over: bool) -> void:
	var frame := Engine.get_physics_frames()
	var passed := 0.0
	if _last_frame >= 0:
		passed = float(frame - _last_frame) / Engine.physics_ticks_per_second
	_last_frame = frame
	if not over:
		played += passed
	_minute += passed
	if _minute >= 60.0:
		_minute = 0.0
		_minute_xp = 0


## 생존에서 막은 물결. 마지막 물결은 번호가 오르기 전에 판이 끝난다.
func _follow_waves(cleared: int, won: bool) -> void:
	var now := cleared + (1 if won and cleared == _wave else 0)
	if now > _wave:
		_add(GoalXp.WAVE * (now - _wave), "WAVE CLEARED")
		_count("waves", now - _wave)
		if _counts:
			career.record("best_wave", now)
	_wave = now


func _settle(outcome: String, mode: String) -> void:
	var won := outcome == "victory"
	_add(Progression.match_xp(outcome, played / 60.0), "VICTORY" if won else "MATCH")
	if _counts:
		career.finish_match(mode, won)
		_count("seconds", int(played))
		_count("matches")
		if won:
			_count("wins")
			if mode in ["ffa", "gun"]:
				_count("solo_wins")
	flush()


func _open_match() -> void:
	earned_this_match = 0
	played = 0.0
	_streak = 0
	_match_kills = 0
	_wave = 0
	_sources.clear()
	_finished.clear()
	_weapon_ups.clear()
	_level_before = level()


## 전적과 과제에 센다. 끝낸 과제의 경험치도 준다.
func _count(key: String, amount := 1) -> void:
	if not _counts or amount <= 0:
		return
	_dirty = true
	for done: Array in career.count(key, amount):
		_finished.append(done)
		_pay(int(done[1]), "CHALLENGE")
		if _feed != null:
			_feed.show_award("+%d  %s" % [done[1], str(done[0]).to_upper()], true)


func _add(amount: int, reason: String, medal := false) -> void:
	amount = roundi(amount * _factor)
	if _factor != 1.0 or (_rules != null and _rules.custom):
		amount = mini(amount, maxi(RewardPolicy.CAP_PER_MINUTE - _minute_xp, 0))
	_minute_xp += amount
	# 판 결과 경험치는 결과 화면의 한 줄이 대신 알린다(가운데 결과 글씨와 겹치지 않게).
	if _feed != null and amount > 0 and not reason in ["VICTORY", "MATCH"]:
		_feed.show_award("+%d  %s" % [amount, reason], medal)
	_pay(amount, reason)


func _pay(amount: int, reason: String) -> void:
	if amount <= 0:
		return
	var before := level()
	xp += amount
	earned += amount
	earned_this_match += amount
	_dirty = true
	var row: Array = _sources.get(reason, [0, 0])
	_sources[reason] = [int(row[0]) + 1, int(row[1]) + amount]
	if _feed == null:
		return
	for reached in range(before + 1, level() + 1):
		_feed.show_level_up(reached, Progression.rewards_at(reached).map(Progression.reward_title))
