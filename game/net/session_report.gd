extends RefCounted
## 자동 테스트용 검증. 세션 통계가 명령줄의 --expect 조건을 만족하는지 확인한다.


## 실제 시간의 이만큼도 돌지 못했으면(다른 프로그램이 CPU를 쓰느라) 회선과 서버의 품질은 판단하지 않는다.
const FAIR_SPEED := 0.9
## 컴퓨터가 바쁘면 나빠지는 한도.
const QUALITY := ["max-corrections", "max-stale", "max-tick-ms", "max-late", "max-error"]


## 끝날 때만 아는 통계를 더한다. remote_span은 화면에서 본 원격 플레이어가 바닥에서 움직인 폭(없으면 음수).
static func collect(stats: Dictionary, local, view, streaks_used: int, remote_span: float) -> void:
	if local != null:
		stats["primary"] = local.primary
		stats["build"] = local.build
		stats["magazine"] = local.weapon.loadout[0].magazine_size
	if view.xp != null:
		stats["xp"] = view.xp.earned
	stats["medals"] = view.medals.earned
	stats["streaks_used"] = streaks_used
	if not view.names.is_empty():
		stats["names"] = view.names.values()
	if remote_span > 0.0:
		stats["remote_travel"] = remote_span
	stats["death_cams"] = view.death_view.death_cams


## 이 프로세스가 제 속도로 돌지 못했으면 QUALITY를 뺀 조건을, 아니면 그대로 돌려준다. seconds는 게임에서
## 지난 시간, real은 벽시계로 지난 시간(엔진은 밀린 시간을 버리므로 바쁘면 seconds가 작다).
static func fair(args: Dictionary, seconds: float, real: float) -> Dictionary:
	var speed := seconds / maxf(real, 0.001)
	if speed >= FAIR_SPEED:
		return args
	print("NETTEST this machine ran the game at %d %% speed: not judging %s" % [
		roundi(speed * 100.0), ", ".join(QUALITY)])
	var rest := args.duplicate()
	for key: String in QUALITY:
		rest.erase(key)
	return rest


## 만족하지 못한 조건의 설명 목록을 돌려준다. 비어 있으면 통과.
static func check(is_client: bool, args: Dictionary, stats: Dictionary) -> PackedStringArray:
	var failures := PackedStringArray()
	if is_client:
		if args.has("expect-refused"):
			# 서버가 이유를 알려 주며 돌려보내야 한다(버전이 다르거나 자리가 찼을 때).
			var reason := str(stats.get("refused", ""))
			if not reason.contains(str(args["expect-refused"]).replace("_", " ")):
				failures.append("wanted to be refused, got '%s'" % reason)
			return failures
		if not stats["connected"]:
			failures.append("never connected")
		if int(stats["snapshots"]) < 30:
			failures.append("received only %d snapshots" % int(stats["snapshots"]))
		# 들어오자마자 점수판을 받아야 한다(첫 킬을 기다리지 않는다).
		if int(stats["score_rows"]) < 1:
			failures.append("never received the scoreboard")
	_at_least(failures, args, stats, "expect-players", "peak_players", "players")
	_at_least(failures, args, stats, "expect-rejected", "rejected_inputs", "rejected inputs")
	_at_least(failures, args, stats, "expect-kills", "total_kills", "kills")
	_at_least(failures, args, stats, "expect-hits", "hits", "hits")
	_at_least(failures, args, stats, "expect-server-hits", "server_hits", "hits by guns")
	_at_least(failures, args, stats, "expect-connects", "connects", "connections")
	_at_least(failures, args, stats, "expect-grenades", "grenades", "grenades thrown")
	_at_least(failures, args, stats, "expect-blast-hits", "blast_hits", "grenade hits")
	_at_least(failures, args, stats, "expect-smokes", "smokes", "smoke clouds heard of")
	_at_least(failures, args, stats, "expect-zone-captures", "zone_captures", "zone captures")
	_at_least(failures, args, stats, "expect-streaks", "streaks_used", "killstreaks used")
	_at_least(failures, args, stats, "expect-tags", "tags_confirmed", "dog tags confirmed")
	_at_least(failures, args, stats, "expect-plants", "plants", "bombs planted")
	_at_least(failures, args, stats, "expect-defuses", "defuses", "bombs defused")
	_at_least(failures, args, stats, "expect-hill-time", "hill_time", "seconds of hardpoint held")
	_at_least(failures, args, stats, "expect-matches", "matches_finished", "matches finished")
	_at_least(failures, args, stats, "expect-death-cams", "death_cams", "death cams shown")
	var held := int(stats.get("primary", -1))
	if args.has("expect-primary") and held != int(args["expect-primary"]):
		failures.append("holding primary %d, wanted %s" % [held, args["expect-primary"]])
	# 부착물(빌드 코드)도 서버가 돌려준 값이어야 한다.
	var build := int(stats.get("build", -1))
	if args.has("expect-build") and build != int(args["expect-build"]):
		failures.append("primary build %d, wanted %s" % [build, args["expect-build"]])
	if args.has("max-corrections"):
		var allowed := int(args["max-corrections"])
		if int(stats["corrections"]) > allowed:
			failures.append(
				"%d prediction corrections (limit %d)" % [int(stats["corrections"]), allowed]
			)
	if args.has("max-stale"):
		# 스냅샷이 끊겨 낡은 화면을 본 시간의 비율(%).
		var stale := 100.0 * int(stats["stale_ticks"]) / maxf(float(stats["ticks"]), 1.0)
		if stale > float(args["max-stale"]):
			failures.append("stale %.1f %% of the time (limit %s)" % [stale, args["max-stale"]])
	for limit: Array in [["max-tick-ms", "tick_ms"], ["max-late", "late_share"],
			["max-rejected", "rejected_inputs"], ["max-error", "max_error"]]:
		# 서버의 한 틱의 일(ms, 기다린 시간은 뺀다), 늦게 시작한 틱의 비율(%), 버린 입력의 수, 예측이 가장 크게 틀린 거리(m).
		if args.has(limit[0]) and float(stats.get(limit[1], 0.0)) > float(args[limit[0]]):
			failures.append("%s is %s (limit %s)" % [limit[1], stats[limit[1]], args[limit[0]]])
	var shots := int(stats["shots"])
	var ratio := float(stats["hits"]) / maxf(float(shots), 1.0)
	if args.has("expect-hit-ratio"):
		var wanted_ratio := float(args["expect-hit-ratio"])
		if shots < 10 or ratio < wanted_ratio:
			failures.append(
				"hit ratio %.2f over %d shots (wanted %.2f)" % [ratio, shots, wanted_ratio]
			)
	if args.has("max-hit-ratio") and ratio > float(args["max-hit-ratio"]):
		failures.append("hit ratio %.2f is above %.2f" % [ratio, float(args["max-hit-ratio"])])
	if args.has("expect-remote-moving") and float(stats["remote_travel"]) < 2.0:
		failures.append(
			"remote player moved only %.2f m on screen" % float(stats["remote_travel"])
		)
	return failures


static func _at_least(
	failures: PackedStringArray, args: Dictionary, stats: Dictionary,
	arg: String, stat: String, what: String
) -> void:
	if not args.has(arg):
		return
	var wanted := int(args[arg])
	var seen := int(stats[stat])
	if seen < wanted:
		failures.append("expected %d %s, saw %d" % [wanted, what, seen])


## 통계와 판정 결과를 찍는다(NETSTATS, NETTEST 줄). 통과했으면 true.
static func report(role: String, client: bool, args: Dictionary, stats: Dictionary) -> bool:
	var failures := check(client, args, stats)
	print("NETSTATS %s %s" % [role, JSON.stringify(stats)])
	for failure in failures:
		printerr("NETTEST FAIL %s: %s" % [role, failure])
	print("NETTEST %s %s" % [role, "ok" if failures.is_empty() else "failed"])
	return failures.is_empty()
