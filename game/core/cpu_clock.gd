extends RefCounted
## CPU를 실제로 쓴 시간. 벽시계와 달리 다른 프로그램에 밀린 시간이 들어가지 않는다.
## 리눅스에서만 나온다(서버와 CI). 알 수 없으면 0.

## /proc/self/stat의 단위(1초에 100).
const JIFFIES := 100.0


## 이 프로세스의 모든 스레드가 지금까지 쓴 시간(초). 0.01초 단위.
static func process_seconds() -> float:
	var file := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if file == null:
		return 0.0
	# "번호 (이름) 상태 ..." 이름에 빈칸이 있을 수 있어 닫는 괄호 뒤부터 센다. 12, 13번째가 user와 system.
	var parts := file.get_line().get_slice(") ", 1).split(" ")
	return (float(parts[11]) + float(parts[12])) / JIFFIES if parts.size() > 12 else 0.0


## 지금 스레드가 쓴 시간(ms). 나노초 단위로 재므로 짧은 일도 잴 수 있다.
static func thread_ms() -> float:
	var file := FileAccess.open("/proc/thread-self/schedstat", FileAccess.READ)
	return float(file.get_line().get_slice(" ", 0)) / 1000000.0 if file != null else 0.0


## 컴퓨터의 빠르기를 재는 고정된 일. 걸린 시간으로 나누면 다른 컴퓨터에서 잰 값과 견줄 수 있다.
## 규칙과 봇이 하는 일(사전 읽기, 벡터 계산, 짧은 목록 만들기)을 섞었다. 바꾸면 예산(tests/)도 다시 잰다.
static func reference_work() -> float:
	var entry := {"position": Vector3.ONE, "health": 100.0, "team": 1}
	var sum := 0.0
	for index in 400:
		var at: Vector3 = entry["position"]
		var way := Vector3(float(index % 7), 0.5, float(index % 5)).normalized()
		entry["position"] = at.lerp(way * 3.0, 0.1)
		if int(entry["team"]) == index % 2 and at.distance_squared_to(way) > 0.5:
			entry["health"] = maxf(float(entry["health"]) - 0.01, 0.0)
		var row: Array = [index, at, float(entry["health"])]
		sum += float(row[2]) * way.dot(at)
	return sum
