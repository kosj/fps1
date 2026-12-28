extends RefCounted
## 접속한 쪽에서 쏜 탄이 화면의 몸에 닿으면 서버의 답을 기다리지 않고 바로 피가 튀고 움찔한다(match_view.gd).
## 여기서는 그렇게 미리 보인 자리를 기억해, 서버가 맞았다고 알려 오면 같은 연출을 두 번 하지 않게 한다.
## 맞았다는 표시(히트마커)는 미리 보이지 않는다. 그것은 서버만 정한다.

## 이 시간(초) 안에 답이 없으면 빗나간 것으로 치고 잊는다(되감기 상한과 나쁜 회선을 더한 것보다 길다).
const WAIT := 1.0
## 서버가 알려 준 자리가 이만큼(m) 안이면 같은 탄이다. 되감은 위치와 화면의 위치는 조금 다르다.
const SAME_SHOT := 1.5

## 기다리는 것: [보인 시각(초), 자리].
var _waiting: Array = []


## 맞은 것을 미리 보였다. 산탄처럼 한 번에 여러 알이 닿으면 false: 이미 이번 틱에 보였으니 또 보이지 않는다.
func show(at: Vector3, now: float) -> bool:
	_forget(now)
	for row: Array in _waiting:
		if is_equal_approx(float(row[0]), now) and (row[1] as Vector3).distance_to(at) < SAME_SHOT:
			return false
	_waiting.append([now, at])
	return true


## 서버가 맞았다고 알려 왔다. 미리 보인 것이면 true이고, 그 하나를 잊는다(오래된 것부터).
func confirm(at: Vector3, now: float) -> bool:
	_forget(now)
	for index in _waiting.size():
		if (_waiting[index][1] as Vector3).distance_to(at) < SAME_SHOT:
			_waiting.remove_at(index)
			return true
	return false


func _forget(now: float) -> void:
	while not _waiting.is_empty() and now - float(_waiting[0][0]) > WAIT:
		_waiting.pop_front()
