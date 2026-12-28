extends RefCounted
## 클라이언트 예측 보정(game/net/prediction.gd): 이동과 탄.

const Prediction := preload("res://game/net/prediction.gd")
const TICK := 1.0 / 60.0


## 한 입력에 x로 1m씩 가는 몸.
class FakeBody:
	extends RefCounted
	var global_position := Vector3.ZERO
	var offset := Vector3.ZERO
	var replayed := 0

	func simulate(cmd: float, _delta: float, _replay: bool) -> void:
		global_position.x += cmd
		replayed += 1

	func capture_state() -> Array:
		return [global_position, Vector3.ZERO, 0]

	func restore_state(state: Array) -> void:
		global_position = state[0]

	func add_visual_offset(by: Vector3) -> void:
		offset = by


class FakeWeapon:
	extends RefCounted
	var slot := 0
	var ammo := 30

	func shift_ammo(by: int) -> void:
		ammo += by


class FakeLocal:
	extends RefCounted
	var weapon := FakeWeapon.new()
	var grenades := 2
	var flashes := 1


func _stats() -> Dictionary:
	return {"max_error": 0.0, "corrections": 0}


## 1~count번 입력을 적용한 몸과 확인을 기다리는 목록.
func _run(count: int) -> Array:
	var body := FakeBody.new()
	var pending: Array = []
	for seq in range(1, count + 1):
		body.simulate(1.0, TICK, false)
		pending.append([seq, 1.0, body.capture_state(), [0, 30]])
	body.replayed = 0
	return [body, pending]


func test_matching_prediction_is_left_alone() -> String:
	var made := _run(6)
	var stats := _stats()
	Prediction.reconcile(made[0], made[1], 3, [Vector3(3.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats)
	if int(stats["corrections"]) != 0 or (made[0] as FakeBody).replayed != 0:
		return "a correct prediction was corrected"
	return "" if (made[1] as Array).size() == 4 else "%d inputs kept" % (made[1] as Array).size()


func test_being_placed_is_not_a_wrong_prediction() -> String:
	# 접속 직후: 서버는 다른 자리에 세웠고 아직 내 입력을 하나도 받지 못했다. 그 자리에서 다시 시작한다.
	var made := _run(4)
	var body: FakeBody = made[0]
	var stats := _stats()
	Prediction.reconcile(body, made[1], 0, [Vector3(50.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats)
	if not is_equal_approx(body.global_position.x, 54.0):
		return "started at %f" % body.global_position.x
	Prediction.reconcile(body, made[1], 2, [Vector3(52.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats)
	# 태어나서 옮겨진 것(placed)은 따라가되 세지 않는다.
	Prediction.reconcile(
		body, made[1], 3, [Vector3(9.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats, 0, true)
	if not is_equal_approx(body.global_position.x, 10.0):
		return "did not follow the respawn: %f" % body.global_position.x
	return "" if stats["max_error"] == 0.0 and stats["corrections"] == 0 else "counted %s" % stats


func test_wrong_prediction_is_replayed_from_the_server_state() -> String:
	# 서버에서는 3번 입력까지 2m만 갔다(벽에 막혔다). 남은 입력 셋을 다시 돌려 5m가 된다.
	var made := _run(6)
	var body: FakeBody = made[0]
	var stats := _stats()
	Prediction.reconcile(body, made[1], 3, [Vector3(2.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats)
	if not is_equal_approx(body.global_position.x, 5.0) or body.replayed != 3:
		return "ended at %f after %d replays" % [body.global_position.x, body.replayed]
	if not is_equal_approx(body.offset.x, 1.0):
		return "the camera was not eased over the 1 m jump"
	# 다시 계산한 예측이 목록에도 들어가, 같은 오차로 두 번 보정하지 않는다.
	Prediction.reconcile(body, made[1], 4, [Vector3(3.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats)
	return "" if int(stats["corrections"]) == 1 else "%d corrections" % int(stats["corrections"])


func test_the_same_answer_twice_is_one_correction() -> String:
	# 새 입력이 닿기 전에 서버가 같은 답을 한 번 더 보냈다. 입력 다음을 이은 틱(coasted)이 있어도 같다.
	for coasted: int in [0, 2]:
		var made := _run(6)
		var stats := _stats()
		var own := [Vector3(40.0, 0.0, 0.0), Vector3.ZERO, 0]
		Prediction.reconcile(made[0], made[1], 3, own, TICK, stats, coasted, true)
		Prediction.reconcile(made[0], made[1], 3, own, TICK, stats, coasted)
		if int(stats["corrections"]) != 0 or float(stats["max_error"]) > 0.001:
			return "the second answer counted: %s" % stats
	return ""


func test_a_change_of_move_state_is_corrected() -> String:
	var made := _run(2)
	var stats := _stats()
	Prediction.reconcile(made[0], made[1], 1, [Vector3(1.0, 0.0, 0.0), Vector3.ZERO, 2], TICK, stats)
	return "" if int(stats["corrections"]) == 1 else "a different move state was ignored"


func test_time_the_server_ran_ahead_is_not_a_mistake() -> String:
	# 입력이 끊긴 사이 서버가 3번 입력 뒤로 두 틱을 대신 움직였다. 5번까지의 예측과 같으면 맞은 것이다.
	var made := _run(8)
	var stats := _stats()
	Prediction.reconcile(
		made[0], made[1], 3, [Vector3(5.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats, 2)
	if int(stats["corrections"]) != 0:
		return "a correct prediction was corrected"
	# 그사이 방향을 바꿔 서버와 어긋났으면, 서버 자리에서 그 뒤의 입력(6, 7, 8)만 다시 돌린다.
	Prediction.reconcile(
		made[0], made[1], 3, [Vector3(4.0, 0.0, 0.0), Vector3.ZERO, 0], TICK, stats, 2)
	var at := (made[0] as FakeBody).global_position.x
	return "" if is_equal_approx(at, 7.0) else "ended at %f" % at


func test_shots_in_flight_are_not_given_back() -> String:
	# 1~4번 입력에 한 발씩 쐈고 서버는 2번까지 확인했다: 탄 수는 그대로 26이어야 한다.
	var local := FakeLocal.new()
	Prediction.reconcile_kit(local, _shoot_four(local), 2, [0, 28, 2, 1])
	return "" if local.weapon.ammo == 26 else "ammo became %d" % local.weapon.ammo


func test_ammo_follows_the_server_once() -> String:
	# 서버는 2번 입력에서 한 발을 못 쐈다고 본다: 지금 탄에 한 발만 돌려주고 되풀이하지 않는다.
	var local := FakeLocal.new()
	var pending := _shoot_four(local)
	Prediction.reconcile_kit(local, pending, 2, [0, 29, 2, 1])
	Prediction.reconcile_kit(local, pending, 3, [0, 28, 2, 1])
	if local.weapon.ammo != 27:
		return "ammo became %d" % local.weapon.ammo
	# 다른 무기를 든 서버 값은 쓰지 않는다.
	Prediction.reconcile_kit(local, pending, 4, [1, 7, 2, 1])
	return "" if local.weapon.ammo == 27 else "the pistol's ammo went into the rifle"


func test_a_thrown_grenade_does_not_come_back() -> String:
	# 3번 입력에 던졌고 서버는 아직 2번까지만 봤다. 화면의 수가 2로 되돌아갔다 다시 줄면 안 된다.
	var local := FakeLocal.new()
	var pending: Array = []
	for seq in range(1, 5):
		if seq == 3:
			local.grenades -= 1
		pending.append([seq, 1.0, [], [0, 30, local.grenades, 1]])
	Prediction.reconcile_kit(local, pending, 2, [0, 30, 2, 1])
	if local.grenades != 1:
		return "the counter went back to %d" % local.grenades
	# 서버가 던지지 못했다고 하면(쓰러진 뒤) 돌려받는다. 새 목숨의 수류탄도 서버를 따른다.
	Prediction.reconcile_kit(local, pending, 3, [0, 30, 2, 1])
	if local.grenades != 2:
		return "the refused grenade was not given back: %d" % local.grenades
	Prediction.reconcile_kit(local, [], 9, [0, 30, 4, 0])
	return "" if local.grenades == 4 and local.flashes == 0 else "did not follow the server"


## 1~4번 입력에 한 발씩 쏜 기록.
func _shoot_four(local: FakeLocal) -> Array:
	var pending: Array = []
	for seq in range(1, 5):
		local.weapon.ammo -= 1
		pending.append([seq, 1.0, [], [0, local.weapon.ammo, local.grenades, local.flashes]])
	return pending
