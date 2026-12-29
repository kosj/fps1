extends RefCounted
## 물리 엔진을 거치지 않는 탄 판정 계산.
## 서버가 지연 보상으로 과거 위치를 되감아 판정할 때 쓴다. 순수 계산이라 결과가 항상 같고 테스트하기 쉽다.

## 몸은 세로로 선 원기둥 둘(몸통, 머리)이다. 상자와 달리 어느 쪽에서 쏘아도 폭이 같다. 병사 모델의 어깨는
## 0.7 m, 방탄모는 0.32 m쯤이라 둘 다 보이는 몸 안쪽에 있다: 맞은 것은 늘 몸에 맞은 것으로 보인다.
const STAND_HEIGHT := 1.8
const LOW_HEIGHT := 1.1
const BODY_RADIUS := 0.3
const HEAD_RADIUS := 0.14
const HEAD_HEIGHT := 0.28
## 가슴 위쪽(어깨에서 명치까지)의 아래 끝 높이(m). 몸통에서 이보다 위를 맞히면 가슴이다.
const CHEST_BOTTOM := 1.1
const LOW_CHEST_BOTTOM := 0.5


## 광선과 세로로 선 원기둥(아래 뚜껑의 가운데가 base)의 교차 거리. 맞지 않으면 -1, 안에서 쏘면 0.
static func ray_cylinder(
	origin: Vector3, direction: Vector3, base: Vector3, radius: float, height: float
) -> float:
	var offset := origin - base
	var near := 0.0
	var far := INF
	# 위아래 뚜껑 사이를 지나는 구간.
	if absf(direction.y) < 0.0000001:
		if offset.y < 0.0 or offset.y > height:
			return -1.0
	else:
		var first := -offset.y / direction.y
		var second := (height - offset.y) / direction.y
		near = maxf(near, minf(first, second))
		far = minf(far, maxf(first, second))
	# 위에서 본 원 안을 지나는 구간.
	var across := direction.x * direction.x + direction.z * direction.z
	var beyond := offset.x * offset.x + offset.z * offset.z - radius * radius
	if across < 0.0000001:
		if beyond > 0.0:
			return -1.0
	else:
		var toward := offset.x * direction.x + offset.z * direction.z
		var depth := toward * toward - across * beyond
		if depth < 0.0:
			return -1.0
		near = maxf(near, (-toward - sqrt(depth)) / across)
		far = minf(far, (-toward + sqrt(depth)) / across)
	return near if near <= far else -1.0


## 발 위치가 feet인 플레이어에 대한 판정. [거리, 헤드샷 여부, 가슴 위쪽인지]를 돌려주고 빗나가면 거리가 -1.
## 머리와 몸통을 모두 지나면 먼저 닿는 쪽을 택한다.
static func player_hit(origin: Vector3, direction: Vector3, feet: Vector3, low: bool) -> Array:
	var neck := (LOW_HEIGHT if low else STAND_HEIGHT) - HEAD_HEIGHT
	var body := ray_cylinder(origin, direction, feet, BODY_RADIUS, neck)
	var head := ray_cylinder(
		origin, direction, feet + Vector3(0.0, neck, 0.0), HEAD_RADIUS, HEAD_HEIGHT)
	if head >= 0.0 and (body < 0.0 or head <= body):
		return [head, true, false]
	return [body, false, body >= 0.0 and is_chest(origin.y + direction.y * body - feet.y, low)]


## 발에서 잰 높이(m)가 가슴 위쪽인지.
static func is_chest(height: float, low: bool) -> bool:
	return height >= (LOW_CHEST_BOTTOM if low else CHEST_BOTTOM)


## 탄이 지나간 줄(from에서 to까지)이 point에 가장 가까웠던 거리(m)와 그 자리: [거리, 위치].
## 귓가를 스친 탄을 알아내는 데 쓴다.
static func closest_pass(from: Vector3, to: Vector3, point: Vector3) -> Array:
	var along := to - from
	var span := along.length_squared()
	var at := from
	if span > 0.000001:
		at = from + along * clampf((point - from).dot(along) / span, 0.0, 1.0)
	return [at.distance_to(point), at]


## 위치 기록([틱, 위치, low] 목록)에서 특정 틱의 [위치, low]를 보간해 구한다. 기록이 없으면 빈 배열.
static func history_at(history: Array, tick: float) -> Array:
	if history.is_empty():
		return []
	var newer: Array = history.back()
	var older: Array = history.front()
	for index in range(history.size() - 1, -1, -1):
		var entry: Array = history[index]
		if float(entry[0]) <= tick:
			older = entry
			newer = history[mini(index + 1, history.size() - 1)]
			break
		newer = entry
	var span := float(newer[0]) - float(older[0])
	var weight := 0.0
	if span > 0.0:
		weight = clampf((tick - float(older[0])) / span, 0.0, 1.0)
	var from: Vector3 = older[1]
	var to: Vector3 = newer[1]
	return [from.lerp(to, weight), older[2]]


## bodies([발 위치, 앉았는지, 리스폰 보호 중인지]) 가운데 탄이 닿는 곳. 서버와 같은 규칙이다: 방금 리스폰한 적은
## 맞지 않고(그 뒤에 선 적이 맞는다), 헤드샷만 세는 규칙에서는 몸통이 맞지 않는다.
static func first_touched(
	bodies: Array, origin: Vector3, direction: Vector3, heads_only: bool
) -> Array:
	var hit := [-1.0, false]
	var shield := -1.0
	for body: Array in bodies:
		var found := player_hit(origin, direction, body[0], body[1])
		var distance: float = found[0]
		if distance < 0.0:
			continue
		if body[2]:
			shield = distance if shield < 0.0 else minf(shield, distance)
		elif float(hit[0]) < 0.0 or distance < float(hit[0]):
			hit = [distance, heads_only and not bool(found[1])]
	return hit if float(hit[0]) >= 0.0 or shield < 0.0 else [shield, true]
