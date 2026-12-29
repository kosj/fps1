extends RefCounted
## 서버와 클라이언트가 주고받는 형식: 스냅샷 바이트, 상태 칸, 그리고 형식이 바뀌면 VERSION을 올렸는지.

const Protocol := preload("res://game/net/net_protocol.gd")
const Codec := preload("res://game/net/snapshot_codec.gd")
const MatchStatus := preload("res://game/net/match_status.gd")
const GameSession := preload("res://game/net/game_session.gd")
const StatusDesk := preload("res://game/net/status_desk.gd")
const TeamRadio := preload("res://game/net/team_radio.gd")
const InputCmd := preload("res://game/player/input_cmd.gd")
const CustomRules := preload("res://game/match/custom_rules.gd")
const MatchScore := preload("res://game/match/match_score.gd")
## 지금 VERSION의 형식 지문(세션, 안내 창구, 팀 신호의 RPC 모두). 아래 테스트가 실패하면 net_protocol.gd의 VERSION을 올리고
## 실패 메시지에 나온 새 지문을 여기에 적는다.
const VERSION := 10
const PRINT := 1529602959


func test_changing_the_wire_format_needs_a_new_version() -> String:
	var found := _fingerprint()
	if found != PRINT or Protocol.VERSION != VERSION:
		return "wire format changed: raise Protocol.VERSION (now %d) and set PRINT := %d" % [
			Protocol.VERSION, found]
	return ""


func test_hello_and_refusal_keep_their_rpc_numbers() -> String:
	# 버전이 다른 상대에게도 이유를 알리려면 이 둘의 번호가 늘 같아야 한다.
	var names := _rpc_names()
	if names.slice(0, 2) != ["_rpc_0_hello", "_rpc_1_refused"]:
		return "first rpcs are %s" % [names.slice(0, 2)]
	return ""


func test_snapshot_round_trip() -> String:
	var own := _own(Vector3(12.3456, 1.5, -7.25), 0.0)
	var others := [
		[1000, Vector3(-31.237, 4.02, 55.5), -2.5, 2 | 4 | (7 << 8), 1, 0.6],
		[2147483600, Vector3(0.0, -3.1, 0.0), 3.1, 1, 0, -1.4],
		# 방금 리스폰한 사람. 플래그 칸이 다 차 있어도 보호 표시와 팀이 함께 온다.
		[77, Vector3(1.0, 0.0, 1.0), 0.0, 0xFFFF | Protocol.FLAG_PROTECTED, 11, 0.0],
	]
	var data := Codec.pack(123456, 789, 14, own, others)
	var back := Codec.unpack(data)
	if back.is_empty() or int(back[0]) != 123456 or int(back[1]) != 789 or int(back[2]) != 14:
		return "header came back as %s" % [back]
	# 예측과 비교하는 내 상태는 한 비트도 달라지면 안 된다.
	if back[3] != own:
		return "own state changed: %s became %s" % [own, back[3]]
	for index in others.size():
		var problem := _row_problem(others[index], back[4][index])
		if not problem.is_empty():
			return "row %d: %s" % [index, problem]
	return ""


## 저거넛과 감염자의 모습은 팀 칸에 얹혀 간다. 사람이 가장 많은 개인전의 팀 번호와 함께여도 섞이지 않는다.
func test_the_look_travels_with_the_team() -> String:
	for team in 12:
		for look: int in Protocol.Look.values():
			var row := [3, Vector3.ONE, 1.0, 2, team | look << Protocol.LOOK_SHIFT, 0.5]
			var back: Array = Codec.unpack(Codec.pack(1, 1, 0, _own(Vector3.ONE, 0.0), [row]))
			var side := int(back[4][0][4])
			if side & Protocol.TEAM_MASK != team:
				return "team %d with look %d became team %d" % [team, look, side & Protocol.TEAM_MASK]
			if side >> Protocol.LOOK_SHIFT & Protocol.LOOK_MASK != look:
				return "look %d of team %d was lost" % [look, team]
	return ""


func test_snapshot_keeps_a_mantle_in_progress() -> String:
	var own := _own(Vector3(1.0, 2.0, 3.0), 0.4)
	var back := Codec.unpack(Codec.pack(1, 1, 0, own, []))
	return "" if back.size() == 5 and back[3] == own else "mantle state became %s" % [back]


func test_snapshot_is_small() -> String:
	var others: Array = []
	for index in 11:
		others.append([1000 + index, Vector3.ONE * index, 0.1, 2, 0, 0.0])
	var size := Codec.pack(1, 1, 0, _own(Vector3.ZERO, 0.0), others).size()
	return "" if size <= 240 else "a 12-player snapshot takes %d bytes" % size


func test_broken_snapshots_are_ignored() -> String:
	var data := Codec.pack(5, 5, 0, _own(Vector3.ONE, 0.3), [[7, Vector3.ZERO, 0.0, 2, 1, 0.0]])
	for size in data.size():
		var back := Codec.unpack(data.slice(0, size))
		if not back.is_empty():
			return "accepted %d of %d bytes" % [size, data.size()]
	return ""


func test_status_sends_only_what_changed() -> String:
	var before := _status()
	var now := before.duplicate(true)
	now[MatchStatus.Field.AMMO] = 12
	now[MatchStatus.Field.TAGS] = [[[1, Vector3.ZERO, 0]], 0, 0]
	var changes := MatchStatus.diff(before, now)
	if changes.size() != 4:
		return "two changes were sent as %s" % [changes]
	if not MatchStatus.diff(now, now.duplicate(true)).is_empty():
		return "an unchanged status was sent again"
	var copy := before.duplicate(true)
	if not MatchStatus.merge(copy, changes) or copy != now:
		return "merged status is %s" % [copy]
	return ""


func test_status_waits_for_the_first_full_copy() -> String:
	var status: Array = []
	if MatchStatus.merge(status, [MatchStatus.Field.AMMO, 5]):
		return "a partial status counted as complete"
	if not MatchStatus.merge(status, MatchStatus.diff([], _status())):
		return "a full status did not count as complete"
	# 없는 칸 번호는 무시한다.
	MatchStatus.merge(status, [99, 1, -1, 1])
	return "" if status.size() == MatchStatus.Field.size() else "status grew to %d" % status.size()


func _row_problem(sent: Array, got: Array) -> String:
	if int(got[0]) != int(sent[0]) or int(got[3]) != int(sent[3]) or int(got[4]) != int(sent[4]):
		return "came back as %s" % [got]
	if (got[1] as Vector3).distance_to(sent[1]) > 0.01:
		return "moved to %s" % [got[1]]
	if absf(angle_difference(float(got[2]), float(sent[2]))) > 0.001:
		return "yaw became %f" % float(got[2])
	return "" if absf(float(got[5]) - float(sent[5])) < 0.01 else "pitch became %f" % float(got[5])


func _status() -> Array:
	var status: Array = []
	for index in MatchStatus.Field.size():
		status.append(index)
	status[MatchStatus.Field.TAGS] = []
	return status


func _own(at: Vector3, mantle: float) -> Array:
	var from := Vector3(0.5, 0.25, 0.125) if mantle > 0.0 else Vector3.ZERO
	return [at, Vector3(0.5, -0.25, 6.5), 1, true, 0.25, from, from * 2.0,
		Vector2(mantle, 0.0).x, 37, 1.25, 1.5, true, 0.5, 0.125]


func _rpc_names(script: Script = GameSession) -> Array:
	var names: Array = script.get_rpc_config().keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	return names.map(func(name: Variant) -> String: return str(name))


## RPC의 이름과 인자, 상태 칸, 입력, 규칙 칸, 스냅샷 바이트를 한 수로 줄인다.
func _fingerprint() -> int:
	var parts := PackedStringArray()
	for script: Script in [GameSession, StatusDesk, TeamRadio]:
		var rpcs := _rpc_names(script)
		for method: Dictionary in script.get_script_method_list():
			if str(method["name"]) in rpcs:
				var types: Array = (method["args"] as Array).map(
					func(arg: Dictionary) -> int: return int(arg["type"]))
				parts.append("%s%s" % [method["name"], types])
	parts.sort()
	parts.append(str(MatchStatus.Field))
	parts.append(str(InputCmd.new().to_array().size()))
	parts.append(str(CustomRules.FIELDS))
	parts.append(Codec.pack(1, 2, 3, _own(Vector3.ONE, 0.5),
		[[3, Vector3.ONE, 1.0, 0xF0F | Protocol.FLAG_PROTECTED, 1, 0.5]]).hex_encode())
	parts.append(str(MatchScore.ROW_PING))
	return "|".join(parts).hash()
