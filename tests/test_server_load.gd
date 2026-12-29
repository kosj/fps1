extends RefCounted
## 서버의 형편을 보는 부분(game/net/server_load.gd)과, 나쁜 회선 흉내(game/net/test_line.gd).

const ServerLoad := preload("res://game/net/server_load.gd")
const SessionReport := preload("res://game/net/session_report.gd")
const TestLine := preload("res://game/net/test_line.gd")
const CpuQuota := preload("res://tests/telemetry/cpu_quota.gd")
const SnapshotCodec := preload("res://game/net/snapshot_codec.gd")
const PeerLink := preload("res://game/net/peer_link.gd")
const People := preload("res://tests/people.gd")


func test_a_busy_server_sheds_bots_and_takes_them_back() -> String:
	var asked: Array = []
	var load_log := _load(asked)
	# 열 틱에 하나씩 50ms 늦는 30초: CPU를 뺏기는 서버.
	for tick in 1800:
		load_log._on_tick(3.0, 50.0 if tick % 10 == 0 else 16.7)
	var shed := asked.duplicate()
	asked.clear()
	# 그 뒤 3분 넘게 제때 돈다.
	for tick in 60 * 200:
		load_log._on_tick(1.0, 16.7)
	load_log.free()
	if shed != [-1, -1, -1]:
		return "30 busy seconds asked for %s" % [shed]
	return "" if asked == [1] else "3 calm minutes asked for %s" % [asked]


func test_one_hiccup_does_not_cost_a_bot() -> String:
	var asked: Array = []
	var load_log := _load(asked)
	for tick in 3600:
		load_log._on_tick(1.0, 400.0 if tick == 1000 else 16.7)
	load_log.free()
	return "" if asked.is_empty() else "one hiccup in a minute asked for %s" % [asked]


func test_time_spent_waiting_for_the_cpu_is_not_work() -> String:
	# 3600틱에 틱마다 8 ms가 걸렸는데 프로세스는 CPU를 14.4초만 썼다: 한 틱의 일은 4 ms다.
	if not is_equal_approx(ServerLoad.work_ms(8.0, 14.4, 3600), 4.0):
		return "waiting counted as work"
	if not is_equal_approx(ServerLoad.work_ms(3.0, 14.4, 3600), 3.0):
		return "work outside the tick counted"
	return "" if is_equal_approx(ServerLoad.work_ms(8.0, 0.0, 3600), 8.0) else "no clock, no answer"


func test_an_empty_server_is_not_measured() -> String:
	var asked: Array = []
	var load_log := _load(asked)
	load_log.peers = People.crowd({1000: {"link": null}})
	for tick in 1800:
		load_log._on_tick(9.0, 100.0)
	var share: float = load_log.totals()["late_share"]
	load_log.free()
	return "" if asked.is_empty() and share == 0.0 else "bots alone counted as load"


func test_a_bad_line_delays_but_never_reorders_or_loses() -> String:
	seed(5)
	var line := TestLine.new({"net-delay-ms": "50", "net-jitter-ms": "40", "net-stall-ms": "400"})
	var last := 0
	var together := 0
	var longest := 0
	for tick in 1200:
		var due := line.due(TestLine.Way.IN, tick)
		if due < last or due < tick + 3:
			return "sent at %d, arrived at %d after one that arrived at %d" % [tick, due, last]
		together = together + 1 if due == last else 0
		longest = maxi(longest, together)
		last = due
	# 막혔던 0.4초(24틱) 동안 보낸 것은 풀릴 때 한꺼번에 온다.
	return "" if longest >= 20 else "a 400 ms stall delivered at most %d at once" % longest


func test_chosen_rows_arrive_whole_and_in_order() -> String:
	var rows: Array = []
	for index in 4:
		rows.append([100 + index, Vector3(index, 0, 0), 0.0, 0, index % 2, 0.0])
	var bytes := SnapshotCodec.encode_rows(rows)
	var own := [Vector3.ZERO, Vector3.ZERO, 0, false, 0.0, Vector3.ZERO, Vector3.ZERO, 0.0, 0, 1.8,
		1.6, false, 0.0, 0.0]
	for chosen: Array in [[], [0], [3], [1, 2, 3], [0, 2, 3], [0, 1, 3], [0, 1, 2, 3]]:
		var picked := SnapshotCodec.pick_rows(bytes, PackedInt32Array(chosen))
		var data := SnapshotCodec.pack_rows(1, 1, 0, own, picked, chosen.size())
		var ids: Array = SnapshotCodec.unpack(data)[4].map(func(row: Array) -> int: return row[0])
		if ids != chosen.map(func(index: int) -> int: return 100 + index):
			return "asked for %s, got %s" % [chosen, ids]
	return ""


func _load(asked: Array) -> ServerLoad:
	var load_log := ServerLoad.new()
	load_log.peers = People.crowd({1: {"link": PeerLink.new()}, 1000: {"link": null}})
	load_log.bots_should_change.connect(func(by: int) -> void: asked.append(by))
	return load_log


func test_a_tenth_of_a_core_holds_small_matches_only() -> String:
	# 0.1초에 틱이 여섯 번. 1.2ms짜리는 몫(9.25ms) 안에 들고, 3ms짜리는 늘 넘친다.
	var light := PackedFloat32Array()
	light.resize(3600)
	light.fill(1.2)
	var heavy := light.duplicate()
	heavy.fill(3.0)
	if CpuQuota.late_share(light, 0.1) > 0.0:
		return "a tick well inside its share came late"
	if CpuQuota.late_share(heavy, 0.1) < 5.0:
		return "twice the share is late only %.1f %% of the time" % CpuQuota.late_share(heavy, 0.1)
	return "" if CpuQuota.late_share(heavy, 0.25) == 0.0 else "3 ms ticks do not fit a quarter core"


func test_a_starved_machine_is_not_blamed_on_the_line() -> String:
	var asked := {"max-stale": "15", "max-rejected": "0", "expect-kills": "3"}
	if SessionReport.fair(asked, 115.0, 120.0) != asked:
		return "limits were dropped although the game kept its speed"
	var rest := SessionReport.fair(asked, 60.0, 120.0)
	return "" if rest == {"max-rejected": "0", "expect-kills": "3"} else "half speed kept %s" % [rest]
