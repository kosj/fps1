extends RefCounted
## 수류탄 던지기 동작의 시간표. 버튼을 누르면 팔을 뒤로 젖혔다가 RELEASE초 뒤에 손을 놓고,
## 팔을 거둘 때까지(BUSY초) 총을 쓸 수 없다. 플레이어 틱에서 같은 순서로 돌기 때문에
## 서버와 클라이언트의 예측이 같은 틱에 손을 놓는다(놓는 순간의 시선 방향으로 날아간다).

const RELEASE := 0.3
const BUSY := 0.62
## 틱 간격을 여러 번 더할 때 생기는 소수점 오차.
const EPSILON := 0.0001

## 지금 던지는 것: "frag" 또는 "flash".
var kind := ""

var _release_left := 0.0
var _busy_left := 0.0


func busy() -> bool:
	return _busy_left > EPSILON


## 새로 던지기 시작한다. 이미 던지는 중이면 false.
func start(new_kind: String) -> bool:
	if busy():
		return false
	kind = new_kind
	_release_left = RELEASE
	_busy_left = BUSY
	return true


## 한 틱 진행한다. 이번 틱에 손을 놓았으면 종류를, 아니면 빈 글자를 돌려준다.
func tick(delta: float) -> String:
	_busy_left = maxf(_busy_left - delta, 0.0)
	if _release_left <= 0.0:
		return ""
	_release_left -= delta
	if _release_left > EPSILON:
		return ""
	_release_left = 0.0
	return kind


## 죽으면 던지던 수류탄은 사라진다.
func cancel() -> void:
	_release_left = 0.0
	_busy_left = 0.0
