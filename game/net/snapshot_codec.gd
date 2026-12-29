extends RefCounted
## 스냅샷을 바이트로 줄인다. 초당 30번 보내므로 여기서 아끼는 만큼 서버와 휴대폰의 통신량이 준다.
## - 머리: 서버 틱, 서버가 마지막으로 처리한 내 입력 번호, 입력 없이 대신 움직인 틱 수(peer_link.gd),
##   다른 참가자 수, 내 상태의 추가 칸 여부.
## - 내 상태(player.capture_state): 예측과 비교해야 하므로 위치와 속도를 32비트 그대로 보낸다.
## - 다른 참가자 한 사람 16바이트: 번호, 위치(1 cm 단위), 방향, 고개 각도, 플래그, 팀과 리스폰 보호.
## 그 밖의 경기 상태는 match_status.gd의 달라진 칸으로 따로 간다.

const Protocol := preload("res://game/net/net_protocol.gd")
const POSITION_STEP := 0.01
const PITCH_STEP := 0.0125
const ROW_BYTES := 16
const HEAD_BYTES := 11
## capture_state의 앞쪽 고정 칸 수. 넘으면 나머지를 일반 형식으로 덧붙인다.
const OWN_FIELDS := 14
const OWN_BYTES := 50
const MANTLE_BYTES := 28
const FLAG_CROUCH := 1
const FLAG_SPRINT := 2
const FLAG_MANTLE := 4
## 팀 칸(1바이트)의 맨 윗비트에는 FLAG_PROTECTED를 싣는다. 팀은 많아야 사람 수(개인전)라 7비트면 넉넉하다.
const TEAM_MASK := 0x7F
const TEAM_PROTECTED := 0x80


## others의 줄은 [id, 위치, 방향, 플래그, 팀, 고개 각도](Authority.snapshot_rows).
static func pack(
	tick: int, last_seq: int, coasted: int, own: Array, others: Array
) -> PackedByteArray:
	return pack_rows(tick, last_seq, coasted, own, encode_rows(others), others.size())


## 참가자 줄을 바이트로. 한 사람은 늘 ROW_BYTES라, 서버는 한 번만 만들어 사람마다 보일 줄만 골라 쓴다.
static func encode_rows(others: Array) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	for row: Array in others:
		buffer.put_u32(int(row[0]))
		_put_position(buffer, row[1])
		buffer.put_u16(int(wrapf(float(row[2]), 0.0, TAU) / TAU * 65535.0))
		buffer.put_8(clampi(roundi(float(row[5]) / PITCH_STEP), -127, 127))
		var flags := int(row[3])
		buffer.put_u16(flags & 0xFFFF)
		buffer.put_u8(clampi(int(row[4]), 0, TEAM_MASK)
			| (TEAM_PROTECTED if (flags & Protocol.FLAG_PROTECTED) != 0 else 0))
	return buffer.data_array


## 고른 줄들만(sight.gd의 shown_to). 이어진 줄은 한꺼번에 옮긴다.
static func pick_rows(rows: PackedByteArray, chosen: PackedInt32Array) -> PackedByteArray:
	var picked := PackedByteArray()
	var from := 0
	while from < chosen.size():
		var to := from + 1
		while to < chosen.size() and chosen[to] == chosen[to - 1] + 1:
			to += 1
		picked.append_array(rows.slice(chosen[from] * ROW_BYTES, (chosen[to - 1] + 1) * ROW_BYTES))
		from = to
	return picked


static func pack_rows(
	tick: int, last_seq: int, coasted: int, own: Array, rows: PackedByteArray, count: int
) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.put_u32(tick)
	buffer.put_u32(last_seq)
	buffer.put_u8(clampi(coasted, 0, 255))
	buffer.put_u8(count)
	buffer.put_u8(1 if own.size() > OWN_FIELDS else 0)
	_put_own(buffer, own)
	buffer.put_data(rows)
	if own.size() > OWN_FIELDS:
		buffer.put_var(own.slice(OWN_FIELDS))
	return buffer.data_array


## [틱, 입력 번호, 대신 움직인 틱 수, 내 상태, 다른 참가자 줄]. 길이가 맞지 않으면 빈 목록.
static func unpack(data: PackedByteArray) -> Array:
	if data.size() < HEAD_BYTES + OWN_BYTES:
		return []
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = data
	var tick := buffer.get_u32()
	var last_seq := buffer.get_u32()
	var coasted := buffer.get_u8()
	var count := buffer.get_u8()
	var has_more := buffer.get_u8() == 1
	var own := _get_own(buffer)
	if own.is_empty() or buffer.get_available_bytes() < count * ROW_BYTES:
		return []
	var others: Array = []
	for index in count:
		var id := buffer.get_u32()
		var at := _get_position(buffer)
		var yaw := wrapf(buffer.get_u16() / 65535.0 * TAU, -PI, PI)
		var pitch := buffer.get_8() * PITCH_STEP
		var flags := buffer.get_u16()
		var team := buffer.get_u8()
		if (team & TEAM_PROTECTED) != 0:
			flags |= Protocol.FLAG_PROTECTED
		others.append([id, at, yaw, flags, team & TEAM_MASK, pitch])
	if has_more:
		var more: Variant = buffer.get_var()
		if more is Array:
			own.append_array(more)
	return [tick, last_seq, coasted, own, others]


static func _put_position(buffer: StreamPeerBuffer, at: Vector3) -> void:
	for axis in 3:
		buffer.put_16(clampi(roundi(at[axis] / POSITION_STEP), -32767, 32767))


static func _get_position(buffer: StreamPeerBuffer) -> Vector3:
	return Vector3(buffer.get_16(), buffer.get_16(), buffer.get_16()) * POSITION_STEP


## 칸 순서는 player.gd의 capture_state와 같다. 난간을 넘는 중이 아니면 그 칸들은 보내지 않는다.
static func _put_own(buffer: StreamPeerBuffer, own: Array) -> void:
	_put_vector(buffer, own[0])
	_put_vector(buffer, own[1])
	buffer.put_u8(int(own[2]))
	var mantling: bool = float(own[7]) != 0.0 or own[5] != Vector3.ZERO or own[6] != Vector3.ZERO
	buffer.put_u8((FLAG_CROUCH if own[3] else 0) | (FLAG_SPRINT if own[11] else 0)
		| (FLAG_MANTLE if mantling else 0))
	buffer.put_float(float(own[4]))
	buffer.put_u32(int(own[8]))
	buffer.put_float(float(own[9]))
	buffer.put_float(float(own[10]))
	buffer.put_float(float(own[12]))
	buffer.put_float(float(own[13]))
	if mantling:
		_put_vector(buffer, own[5])
		_put_vector(buffer, own[6])
		buffer.put_float(float(own[7]))


static func _get_own(buffer: StreamPeerBuffer) -> Array:
	var position := _get_vector(buffer)
	var velocity := _get_vector(buffer)
	var state := buffer.get_u8()
	var flags := buffer.get_u8()
	var slide := buffer.get_float()
	var buttons := buffer.get_u32()
	var height := buffer.get_float()
	var head := buffer.get_float()
	var aim := buffer.get_float()
	var lunge := buffer.get_float()
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var progress := 0.0
	if (flags & FLAG_MANTLE) != 0:
		if buffer.get_available_bytes() < MANTLE_BYTES:
			return []
		from = _get_vector(buffer)
		to = _get_vector(buffer)
		progress = buffer.get_float()
	return [position, velocity, state, (flags & FLAG_CROUCH) != 0, slide, from, to, progress,
		buttons, height, head, (flags & FLAG_SPRINT) != 0, aim, lunge]


static func _put_vector(buffer: StreamPeerBuffer, value: Vector3) -> void:
	buffer.put_float(value.x)
	buffer.put_float(value.y)
	buffer.put_float(value.z)


static func _get_vector(buffer: StreamPeerBuffer) -> Vector3:
	return Vector3(buffer.get_float(), buffer.get_float(), buffer.get_float())
