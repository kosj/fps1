extends RefCounted
## 서버가 접속한 사람의 입력을 심사하는 규칙(game/net/peer_link.gd): 속도, 번호, 끊긴 동안의 움직임,
## 되감는 양, 밀린 사람에게 보내는 스냅샷. 서버 틱마다 도착하는 입력을 흉내 내어 확인한다.

const PeerLink := preload("res://game/net/peer_link.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const Protocol := preload("res://game/net/net_protocol.gd")
const TICK := 1.0 / 60.0


func test_doubling_inputs_does_not_double_the_speed() -> String:
	# 1초에 60개가 아니라 120개를 보내는 사람: 처음 몰아 둔 몫을 빼면 서버 시간만큼만 처리된다.
	var honest := _play(PeerLink.new(), 600, func(_tick: int) -> int: return 1)
	var cheat := _play(PeerLink.new(), 600, func(_tick: int) -> int: return 2)
	if int(honest["steps"]) != 600 or not str(honest["reason"]).is_empty():
		return "an honest player got %s" % [honest]
	if int(cheat["steps"]) > 600 * PeerLink.BUDGET_RATE + PeerLink.BUDGET_CAP + 1:
		return "sending twice the input gave %d steps in 600 ticks" % int(cheat["steps"])
	return "" if str(cheat["reason"]) == PeerLink.TOO_FAST else "a speed cheat was never sent away"


func test_a_slow_server_does_not_slow_the_players_down() -> String:
	# 서버가 벅차 1초에 60번이 아니라 40번 돈다. 입력은 틱마다 한두 개씩 온다.
	var link := PeerLink.new()
	var steps := 0
	var seq := 0
	for tick in 1200:
		for index in 1 + tick % 2:
			seq += 1
			link.receive(_input(seq), tick)
		steps += link.take().size()
		link.tick(1.0 / 40.0)
	if link.rejected > 0:
		return "%d of %d inputs were thrown away" % [link.rejected, seq]
	return "" if steps > seq - 24 else "only %d of %d inputs were played" % [steps, seq]


func test_a_server_that_freezes_lets_the_players_catch_up() -> String:
	# 서버가 0.25초씩 멈췄다가 엔진이 여덟 틱만 돌고 나머지 시간은 버린다(CPU 몫을 다 쓴 컨테이너).
	var link := PeerLink.new()
	var steps := 0
	var seq := 0
	for freeze in 100:
		for index in 15:
			seq += 1
			link.receive(_input(seq), freeze * 8)
		for tick in 8:
			steps += link.take().size()
			link.tick(0.25 if tick == 0 else 0.0)
	if link.rejected > 0:
		return "%d of %d inputs were thrown away" % [link.rejected, seq]
	return "" if steps > seq - 24 else "only %d of %d inputs were played" % [steps, seq]


func test_a_blocked_connection_is_not_called_cheating() -> String:
	# 5초 막혔다가 300개가 한꺼번에 와도, 실제 시간보다 많이 보낸 것은 아니다.
	var burst := func(tick: int) -> int:
		if tick < 300:
			return 0
		return 300 if tick == 300 else 1
	var link := PeerLink.new()
	link.receive(_input(1), 0)
	var seen := _play(link, 900, burst, 2)
	return "" if str(seen["reason"]).is_empty() else "sent away: %s" % seen["reason"]


func test_input_numbers_cannot_be_skipped() -> String:
	# 번호가 탄 퍼짐을 정하므로, 번호를 건너뛰며 좋은 퍼짐을 고를 수 있으면 안 된다.
	var link := PeerLink.new()
	for seq: int in [11, 12, 206, 5000000, 12]:
		link.receive(_input(seq), 0)
	if link.queue.size() != 2 or link.rejected != 3:
		return "took %d inputs and refused %d" % [link.queue.size(), link.rejected]
	link.receive(_input(13), 0)
	if link.queue.size() != 3:
		return "the next number in line was refused after a wrong one"
	for index in PeerLink.BAD_LIMIT:
		link.receive(_input(900 + index), 0)
	return "" if link.tick(TICK) == PeerLink.BAD_INPUT else "someone who only sends junk may stay"


func test_a_quiet_player_keeps_moving_and_then_stands() -> String:
	# 앞으로 달리다가 입력이 끊겼다: 잠깐 기다린 뒤 이동을 잇고, 오래 끊기면 제자리에 선다.
	var link := PeerLink.new()
	link.receive(_input(1, Vector2(0.0, -1.0), InputCmd.FIRE), 0)
	var moving := 0
	var standing := 0
	for tick in 120:
		link.tick(TICK)
		link.take()
		var stand_in := link.coast()
		if stand_in != null and stand_in.move.y < 0.0:
			moving += 1
		elif stand_in != null:
			standing += 1
	if absi(moving - PeerLink.COAST_TICKS) > 6:
		return "kept running for %d ticks" % moving
	return "" if moving + standing >= 110 else "the body hung still for %d ticks" % (
		120 - moving - standing)


func test_a_burst_does_not_replay_time_that_has_passed() -> String:
	# 200ms(12틱)마다 몰아서 보내는 사람: 서버의 틱마다 몸이 한 번쯤 움직여야 한다. 멈췄다가 두 배로
	# 달려 나오면 상대가 맞히지 못한다.
	var link := PeerLink.new()
	var burst := func(tick: int) -> int: return 12 if tick % 12 == 11 else 0
	_play(link, 120, burst)
	var still := 0
	var steps := 0
	var worst := 0
	for tick in range(120, 720):
		var moved := _step(link, tick, int(burst.call(tick)))
		steps += moved
		worst = maxi(worst, moved)
		still += 1 if moved == 0 else 0
	if absi(steps - 600) > 12:
		return "moved %d steps in 600 ticks" % steps
	return "" if still <= 30 and worst <= 2 else "stood still in %d of 600 ticks" % still


func test_a_single_stall_does_not_leave_the_player_late() -> String:
	# 100ms 한 번 막힌 뒤로는 고르게 온다. 밀린 입력을 1초 안에 따라잡아, 뒤로도 늦게 움직이지 않는다.
	var link := PeerLink.new()
	for tick in 60:
		_step(link, tick, 1)
	for tick in 9:
		_step(link, 60 + tick, 0)
	_step(link, 69, 10)
	for tick in 70:
		_step(link, 70 + tick, 1)
	return "" if link.queue.size() <= 2 else "%d inputs still wait a second later" % link.queue.size()


func test_the_server_tells_how_far_it_ran_ahead() -> String:
	# 스냅샷의 (last_seq, coasted)는 늘 "몇 번째 입력까지의 시간이 지났는지"를 가리켜야 한다.
	var link := PeerLink.new()
	for tick in 20:
		_step(link, tick, 1)
	for tick in 16:
		_step(link, 20 + tick, 0)
	if link.last_seq != 20 or link.coasted != 16 - PeerLink.PATIENCE:
		return "after 16 quiet ticks: input %d, %d ahead" % [link.last_seq, link.coasted]
	# 밀린 16개와 이번 틱의 하나가 한꺼번에 온다.
	_step(link, 36, 17)
	if link.last_seq + link.coasted < 30:
		return "the late inputs were played again from input %d" % link.last_seq
	for tick in 60:
		_step(link, 37 + tick, 1)
	if link.coasted != 0 or link.queue.size() > 2:
		return "%d still ahead, %d waiting" % [link.coasted, link.queue.size()]
	return "" if link.last_seq >= 95 else "stopped at input %d of 97" % link.last_seq


func test_a_paused_client_is_not_frozen_when_it_returns() -> String:
	# 탭을 숨겼던 사람은 그동안의 입력을 만들지 않았다. 돌아오면 첫 입력부터 바로 움직여야 한다.
	var link := PeerLink.new()
	for tick in 20:
		_step(link, tick, 1)
	for tick in 200:
		_step(link, 20 + tick, 0)
	var steps := 0
	for tick in 10:
		steps += _step(link, 220 + tick, 1)
	return "" if steps == 10 else "%d of the first 10 inputs were used" % steps


func test_rewind_follows_the_measured_delay() -> String:
	var link := PeerLink.new()
	# 왕복 4틱인 사람. 화면은 받은 스냅샷보다 6틱 옛것을 그린다.
	for tick in range(100, 400):
		var honest := _view(link, tick, 4, 10)
		if tick > 160 and absf(honest - 10.0) > 0.01:
			return "an honest view of 10 ticks ago was taken as %.1f" % honest
	# 갑자기 18틱 전을 봤다고 우긴다. 스냅샷도 늦게 받은 척한다.
	var claimed := 0.0
	for tick in range(400, 430):
		claimed = _view(link, tick, 12, 18)
	if claimed > 4.0 + Protocol.INTERP_TICKS + PeerLink.VIEW_SLACK + 1.6:
		return "half a second of lying moved the rewind to %.1f ticks" % claimed
	# 받지도 않은 스냅샷보다 새것을 봤다고 할 수 없다.
	if _view(link, 430, 4, 0) < 4.0 - 0.01:
		return "saw something newer than the last snapshot"
	if _view(PeerLink.new(), 500, 60, 60) > PeerLink.TRIP_START + 9.01:
		return "the first shot looked back %.1f ticks" % _view(PeerLink.new(), 500, 60, 60)
	# 지연이 정말로 늘었으면 몇 초 안에 따라간다.
	for tick in range(431, 800):
		claimed = _view(link, tick, 10, 16)
	return "" if absf(claimed - 16.0) < 0.5 else "a real delay of 16 is taken as %.1f" % claimed


func test_ping_is_the_time_a_snapshot_takes_to_come_back() -> String:
	var link := PeerLink.new(100)
	if link.ping() != -1:
		return "nothing was measured yet, but the ping is %d" % link.ping()
	var seq := 0
	# 왕복 7틱(약 100 ms)인 사람: 두 틱마다 온 스냅샷을 7틱 뒤에 확인해 준다.
	for tick in range(110, 400):
		seq += 1
		var cmd := _input(seq)
		cmd.seen = floori((tick - 7) / 2.0) * 2
		link.receive(cmd, tick)
		link.take()
	if absi(link.ping() - 100) > 12:
		return "a round trip of 7 ticks shows as %d ms" % link.ping()
	# 스냅샷을 새로 받지 못해 같은 번호만 되풀이하는 동안에는 늘어나지 않는다(그것은 접속 경고가 알린다).
	var before := link.ping()
	for tick in range(400, 430):
		seq += 1
		var cmd := _input(seq)
		cmd.seen = 392
		link.receive(cmd, tick)
		link.take()
	return "" if link.ping() == before else "repeated answers moved it to %d ms" % link.ping()


func test_snapshots_slow_down_for_a_blocked_player() -> String:
	var link := PeerLink.new(100)
	var sent := 0
	for tick in range(100, 700, Protocol.SNAPSHOT_INTERVAL):
		sent += 1 if link.wants_snapshot(tick) else 0
	# 확인이 오지 않는 10초 동안 300개 대신 60개 안팎.
	if sent > 75:
		return "%d snapshots were piled up" % sent
	var cmd := _input(1)
	cmd.seen = 699
	link.receive(cmd, 701)
	return "" if link.wants_snapshot(702) else "the player caught up but gets no snapshots"


## 화면에서 본 시점을 ago틱 전이라고 말하는 입력 하나. 서버가 인정한 만큼(틱 전)을 돌려준다.
func _view(link: PeerLink, now: int, trip: int, ago: int) -> float:
	var cmd := InputCmd.new()
	cmd.seen = now - trip
	cmd.view_tick = now - ago
	return now - link.view_tick(cmd, now)


## arrivals(틱)만큼 입력이 도착하는 연결을 ticks 동안 돌린다. 처리한 걸음 수와 쫓겨난 이유.
func _play(link: PeerLink, ticks: int, arrivals: Callable, first := 1) -> Dictionary:
	var steps := 0
	var reason := ""
	link.set_meta("next", first)
	for tick in ticks:
		var said := link.tick(TICK)
		reason = said if reason.is_empty() else reason
		steps += _step(link, tick, int(arrivals.call(tick)), false)
	return {"steps": steps, "reason": reason}


## 입력 count개가 도착한 한 틱. 몸이 움직인 걸음 수(대신 움직인 것 포함)를 돌려준다.
func _step(link: PeerLink, tick: int, count: int, clock := true) -> int:
	var next := int(link.get_meta("next", 1))
	for index in count:
		link.receive(_input(next + index, Vector2(0.0, -1.0)), tick)
	link.set_meta("next", next + count)
	if clock:
		link.tick(TICK)
	var steps := link.take().size()
	return steps + (1 if link.coast() != null else 0)


func _input(seq: int, move := Vector2.ZERO, buttons := 0) -> InputCmd:
	var cmd := InputCmd.new()
	cmd.seq = seq
	cmd.move = move
	cmd.buttons = buttons
	cmd.yaw = seq * 0.001
	return cmd
