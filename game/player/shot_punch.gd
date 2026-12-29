extends RefCounted
## 내가 쏠 때 화면이 받는 충격: 총마다 다른 만큼 옆으로 살짝 기울고 시야가 순간 넓어졌다가 0.1초 안에 돌아온다.
## 기울기는 화면 가운데를 축으로 돌고 시야각은 가운데를 두고 넓어지므로 조준점은 움직이지 않는다(조준점을 옮기는
## 것은 weapon_controller.gd의 반동뿐이다). 크기는 무기 데이터의 "Feel" 묶음에 있고, player_feedback.gd가 카메라에
## 입히면서 화면 흔들림 설정을 곱한다.

## 무기 데이터의 시야각 값이 기준으로 삼는 시야각(도). 조준경으로 좁아진 화면에서는 그만큼 덜 넓힌다.
const PLAIN_FOV := 80.0

var _roll := 0.0
var _fov := 0.0
var _return := 0.1
## 남은 몫(1에서 0으로).
var _left := 0.0
var _side := 1.0


## 쏘았다. kick은 이번 반동(도). 반동이 튄 쪽으로 기울고, 곧게 튀면 번갈아 기운다. 앞의 충격에 쌓이지 않고 처음부터
## 다시 시작하므로 연사해도 정해진 크기를 넘지 않는다.
func fire(kick: Vector2, roll_deg: float, fov_deg: float, seconds: float) -> void:
	var leans := absf(kick.x) > absf(kick.y) * 0.05
	_side = -signf(kick.x) if leans else -_side
	_roll = roll_deg
	_fov = fov_deg
	_return = maxf(seconds, 0.01)
	_left = 1.0


## 이번 프레임의 [기울기(라디안), 지금 시야각에 더할 몫(배)]. 쏜 바로 다음 화면이 가장 크다.
func update(delta: float) -> Vector2:
	if _left <= 0.0:
		return Vector2.ZERO
	var share := smoothstep(0.0, 1.0, _left)
	_left -= delta / _return
	return Vector2(deg_to_rad(_roll) * _side, _fov / PLAIN_FOV) * share
