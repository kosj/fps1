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


func test_a_change_of_move_state_is_corrected() -> String:
	var made := _run(2)
	var stats := _stats()
	Prediction.reconcile(made[0], made[1], 1, [Vector3(1.0, 0.0, 0.0), Vector3.ZERO, 2], TICK, stats)
	return "" if int(stats["corrections"]) == 1 else "a different move state was ignored"


func test_shots_in_flight_are_not_given_back() -> String:
	# 1~4번 입력에 한 발씩 쐈고 서버는 2번까지 확인했다: 탄 수는 그대로 26이어야 한다.
	var weapon := FakeWeapon.new()
	var pending: Array = []
	for seq in range(1, 5):
		weapon.ammo -= 1
		pending.append([seq, 1.0, [], [0, weapon.ammo]])
	Prediction.reconcile_ammo(weapon, pending, 2, 0, 28)
	return "" if weapon.ammo == 26 else "ammo became %d" % weapon.ammo


func test_ammo_follows_the_server_once() -> String:
	# 서버는 2번 입력에서 한 발을 못 쐈다고 본다: 지금 탄에 한 발만 돌려주고 되풀이하지 않는다.
	var weapon := FakeWeapon.new()
	var pending: Array = []
	for seq in range(1, 5):
		weapon.ammo -= 1
		pending.append([seq, 1.0, [], [0, weapon.ammo]])
	Prediction.reconcile_ammo(weapon, pending, 2, 0, 29)
	Prediction.reconcile_ammo(weapon, pending, 3, 0, 28)
	if weapon.ammo != 27:
		return "ammo became %d" % weapon.ammo
	# 다른 무기를 든 서버 값은 쓰지 않는다.
	Prediction.reconcile_ammo(weapon, pending, 4, 1, 7)
	return "" if weapon.ammo == 27 else "the pistol's ammo went into the rifle"
