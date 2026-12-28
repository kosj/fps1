extends RefCounted
## 클라이언트 예측 보정. game_session.gd에서 떼어 낸 순수 계산이다.
## pending의 각 항목은 [입력 번호, 입력, 그 입력을 적용한 뒤의 예측 상태, 장비]이고 이 함수가 내용을 바꾼다.
## 장비(kit_of)는 [무기 칸, 탄, 수류탄, 섬광탄].
## stats의 max_error와 corrections를 갱신한다.

const Protocol := preload("res://game/net/net_protocol.gd")


## 서버가 last_seq까지 적용한 결과(own)를 그 시점의 내 예측과 비교한다.
## 다르면 서버 상태로 되돌리고, 그 뒤에 보낸 입력을 다시 돌려 현재 상태를 새로 계산한다.
## coasted는 그 뒤로 입력이 끊겨 서버가 마지막 이동을 대신 이은 틱 수다. 그만큼 뒤의 예측과 비교한다.
## placed면 서버가 몸을 새 자리에 세운 것이라(태어남) 따라가기만 하고, 예측이 틀린 것으로 세지 않는다.
static func reconcile(
	local, pending: Array, last_seq: int, own: Array, delta: float, stats: Dictionary, coasted := 0,
	placed := false
) -> void:
	while not pending.is_empty() and int(pending[0][0]) < last_seq:
		pending.pop_front()
	if pending.is_empty() or int(pending[0][0]) != last_seq:
		# 비교할 예측이 없으면(접속 직후) 서버 상태에서 다시 시작한다.
		if last_seq == 0:
			_replay(local, pending, 0, own, delta)
		return
	var at := coasted if coasted < pending.size() else 0
	var predicted: Array = pending[at][2]
	var predicted_position: Vector3 = predicted[0]
	var server_position: Vector3 = own[0]
	var error := predicted_position.distance_to(server_position)
	if not placed:
		stats["max_error"] = maxf(stats["max_error"], error)
	if error <= Protocol.RECONCILE_TOLERANCE and int(predicted[2]) == int(own[2]):
		return
	stats["corrections"] += 0 if placed else 1
	var before: Vector3 = local.global_position
	_replay(local, pending, at + 1, own, delta)
	# 여기까지의 예측은 서버의 답으로 바꿔 둔다. 새 입력이 닿기 전에 같은 답이 또 오면(회선이 고르지 않을 때)
	# 이미 고친 예전 자리와 다시 견주게 된다.
	for index in at + 1:
		pending[index][2] = own.duplicate()
	local.add_visual_offset(before - local.global_position)


## 서버 상태로 되돌리고 from번째부터의 입력을 다시 돌린다.
static func _replay(local, pending: Array, from: int, own: Array, delta: float) -> void:
	local.restore_state(own)
	for index in range(from, pending.size()):
		local.simulate(pending[index][1], delta, true)
		pending[index][2] = local.capture_state()


## 지금 들고 있는 것: [무기 칸, 탄, 수류탄, 섬광탄].
static func kit_of(local) -> Array:
	return [local.weapon.slot, local.weapon.state.ammo, local.grenades, local.flashes]


## 서버가 last_seq까지 적용했을 때의 장비(kit_of와 같은 칸)를 그 시점의 내 예측과 비교해, 어긋난 만큼만
## 지금 값에 더한다. 그 뒤에 쏘고 던진 것은 그대로 두므로 방금 쓴 탄과 수류탄이 되돌아와 보이지 않는다.
## 탄은 무기가 다르면 비교하지 않는다.
static func reconcile_kit(local, pending: Array, last_seq: int, server: Array) -> void:
	for item: Array in pending:
		if int(item[0]) != last_seq:
			continue
		var kit: Array = item[3]
		var same_gun: bool = int(kit[0]) == int(server[0]) and int(kit[0]) == local.weapon.slot
		var off := [0, int(server[1]) - int(kit[1]) if same_gun else 0,
			int(server[2]) - int(kit[2]), int(server[3]) - int(kit[3])]
		if off == [0, 0, 0, 0]:
			return
		if off[1] != 0:
			local.weapon.shift_ammo(off[1])
		local.grenades = maxi(local.grenades + off[2], 0)
		local.flashes = maxi(local.flashes + off[3], 0)
		for later: Array in pending:
			for index in range(1, 4):
				if index > 1 or int(later[3][0]) == int(server[0]):
					later[3][index] = int(later[3][index]) + int(off[index])
		return
	# 비교할 예측이 없으면(접속 직후) 서버의 값을 따른다.
	local.grenades = int(server[2])
	local.flashes = int(server[3])
