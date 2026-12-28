extends RefCounted
## 연막탄이 만든 연기 덩이들. 누가 누구를 볼 수 있는지를 정하므로 노드 없는 순수 계산이고, 서버와 접속한 쪽이
## 같은 것을 하나씩 갖는다(서버가 터진 자리를 알려 준다). 봇의 눈(bot_director.gd)과 터치·패드의 조준 보조
## (authority.gd)가 blocks로 묻는다. 보이는 모습(game/fx/smoke_cloud.gd)도 여기의 크기를 그대로 따른다.
##
## 덩이는 높이가 조금 낮은 공이다. GROW초 동안 부풀고, 끝의 THIN초 동안 옅어진다. 옅어지기 시작하면
## 더는 시선을 막지 않는다: 눈에 비치기 시작한 뒤에도 봇만 못 보는 일이 없다.

## 연기가 남는 시간, 다 퍼지기까지의 시간, 끝에 옅어지는 시간(초).
const LIFE := 10.0
const GROW := 0.9
const THIN := 1.4
## 반지름(m)과, 반지름에 견준 높이. 가운데는 터진 자리에서 이만큼(m) 위다.
const RADIUS := 4.6
const FLATTEN := 0.75
const LIFT := 1.1
## 시선이 연기를 이만큼(m) 넘게 지나면 보이지 않는다. 바로 앞의 사람은 연기 속에서도 보인다.
const SEE_THROUGH := 1.6
## 눈에 보이는 가장자리는 옅으므로, 시선을 막는 공은 조금 작게 본다.
const SOLID := 0.88

## 연기 덩이마다 [터진 자리, 지난 시간(초), 번호].
var clouds: Array = []
var _made := 0


## 새 연기. age는 이미 지난 시간(늦게 들어온 사람에게 알려 줄 때). 번호를 돌려준다.
func add(at: Vector3, age := 0.0) -> int:
	_made += 1
	clouds.append([at, age, _made])
	return _made


func clear() -> void:
	clouds.clear()


func tick(delta: float) -> void:
	for cloud: Array in clouds:
		cloud[1] = float(cloud[1]) + delta
	while not clouds.is_empty() and float(clouds[0][1]) >= LIFE:
		clouds.pop_front()


## 다 퍼졌을 때의 크기에 견준 지금의 크기(0~1).
static func size_at(age: float) -> float:
	return 1.0 - pow(1.0 - clampf(age / GROW, 0.0, 1.0), 2.0)


## 짙은 정도(0~1). 끝에서 옅어진다.
static func density_at(age: float) -> float:
	return 1.0 - smoothstep(LIFE - THIN, LIFE, age)


static func center_of(at: Vector3) -> Vector3:
	return at + Vector3.UP * LIFT


## from에서 to를 볼 때 연기에 가리는지.
func blocks(from: Vector3, to: Vector3) -> bool:
	var hidden := 0.0
	for cloud: Array in clouds:
		var age := float(cloud[1])
		if age < LIFE - THIN:
			hidden += _inside(from, to, center_of(cloud[0]), RADIUS * SOLID * size_at(age))
	return hidden > SEE_THROUGH


## at이 연기 속으로 얼마나 깊이 들어와 있는지(0: 밖, 1: 한가운데). 짙은 정도를 곱한다.
func depth(at: Vector3) -> float:
	var deepest := 0.0
	for cloud: Array in clouds:
		var age := float(cloud[1])
		var away := _squash(at - center_of(cloud[0])).length()
		var inside := 1.0 - away / maxf(RADIUS * size_at(age), 0.01)
		deepest = maxf(deepest, inside * density_at(age))
	return deepest


## 선분이 공 안을 지나는 길이(m).
static func _inside(from: Vector3, to: Vector3, center: Vector3, radius: float) -> float:
	var start := _squash(from - center)
	var along := _squash(to - from)
	var span := along.length()
	if span < 0.001 or radius <= 0.0:
		return 0.0
	along /= span
	var nearest := -start.dot(along)
	var off := start.length_squared() - nearest * nearest
	var half := radius * radius - off
	if half <= 0.0:
		return 0.0
	half = sqrt(half)
	var length := minf(nearest + half, span) - maxf(nearest - half, 0.0)
	# 눌린 공 안에서 잰 길이를 실제 길이로 되돌린다.
	return maxf(length, 0.0) * from.distance_to(to) / span


static func _squash(offset: Vector3) -> Vector3:
	return Vector3(offset.x, offset.y / FLATTEN, offset.z)
