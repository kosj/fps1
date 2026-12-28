extends RefCounted
## 코어 하나의 일부만 받는 서버(컨테이너)에서 틱이 얼마나 밀리는지 셈한다. 실제로 느리게 돌려 보지 않으므로
## 재는 컴퓨터가 바쁜 것과 상관없다.
##
## 리눅스는 컨테이너의 CPU 몫을 0.1초마다 나눠 준다. 몫이 0.1이면 0.1초에 10ms를 쓰고, 다 쓰면 다음 0.1초까지
## 멈춘다. 그래서 평균이 몫보다 조금만 많아도 틱이 뭉텅이로 밀린다.

const PERIOD := 100.0
const TICK := 1000.0 / 60.0
## 서버의 기록(server_load.gd)과 같은 기준: 앞의 틱에서 이보다(ms) 늦게 시작한 틱.
const LATE := 34.0
## 엔진과 소켓이 틱 밖에서 쓰는 몫(빈 서버를 재면 코어의 0.75 %).
const IDLE_SHARE := 0.0075


## 틱마다 든 CPU 시간(ms)과 몫(코어 하나가 1)을 넣으면 늦은 틱의 비율(%)이 나온다.
static func late_share(costs: PackedFloat32Array, quota: float) -> float:
	var allowance := maxf(quota - IDLE_SHARE, 0.001) * PERIOD
	var period := 0
	var left := allowance
	var now := 0.0
	var last_start := -TICK
	var late := 0
	for index in costs.size():
		now = maxf(now, index * TICK)
		if int(now / PERIOD) > period:
			period = int(now / PERIOD)
			left = allowance
		if left <= 0.0:
			period += 1
			now = period * PERIOD
			left = allowance
		late += int(now - last_start > LATE)
		last_start = now
		var need := costs[index]
		while need > left:
			need -= left
			period += 1
			now = period * PERIOD
			left = allowance
		left -= need
		now += need
	return 100.0 * late / maxi(costs.size(), 1)
