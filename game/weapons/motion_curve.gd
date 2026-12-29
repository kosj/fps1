extends RefCounted
## 동작 표를 부드러운 곡선으로 읽는다(3차 에르미트). 애니메이션 도구의 곡선 편집기처럼, 키에서 멈추지 않고 앞뒤 키를
## 보고 기울기를 정해 지나간다. 그래서 동작이 키마다 섰다 가지 않고, 팔이 호를 그리며 휘어 들어간다.
##
## 값 하나짜리 표는 [시각, 값, 시각, 값, ...]: 키 사이에서 두 값의 밖으로 나가지 않는다(단조). 빠진 탄창이 도로
## 올라오거나 0으로 가던 것이 0을 지나치면 소리와 손이 어긋난다.
## 자세 표는 줄마다 [시각, x, y, z(cm), 들기, 돌기, 기울기(도)]이고 지나침을 허락한다. 여덟째 칸은 그 키를 지나는
## 빠르기의 배율이다: 0이면 그 자리에 섰다 가고, 없으면 1.

const CM := 0.01


## 값 하나짜리 표. 표 밖은 끝값.
static func number(keys: Array, at: float) -> float:
	var last := keys.size() - 2
	if at <= float(keys[0]):
		return float(keys[1])
	if at >= float(keys[last]):
		return float(keys[last + 1])
	var index := 0
	while at > float(keys[index + 2]):
		index += 2
	var from := float(keys[index])
	var span := float(keys[index + 2]) - from
	var a := float(keys[index + 1])
	var b := float(keys[index + 3])
	var here := (b - a) / span
	var before := _slope(keys, index - 2) if index > 0 else 0.0
	var after := _slope(keys, index + 2) if index + 2 < last else 0.0
	# 이웃한 두 기울기의 부호가 다르면 꼭대기나 바닥이다: 거기서는 눕힌다.
	var start := _through(before, here)
	var end := _through(here, after)
	return _hermite(a, b, start * span, end * span, (at - from) / span)


## 자세 표의 자리(m).
static func move(rows: Array, at: float) -> Vector3:
	return _row(rows, at, 1) * CM


## 자세 표의 각도(라디안).
static func turn(rows: Array, at: float) -> Vector3:
	var degrees := _row(rows, at, 4)
	return Vector3(deg_to_rad(degrees.x), deg_to_rad(degrees.y), deg_to_rad(degrees.z))


static func _slope(keys: Array, index: int) -> float:
	return (float(keys[index + 3]) - float(keys[index + 1])) \
		/ maxf(float(keys[index + 2]) - float(keys[index]), 0.0001)


## 두 구간의 기울기에서 그 사이 키를 지나는 기울기(조화 평균이라 값이 밖으로 새지 않는다).
static func _through(a: float, b: float) -> float:
	return 0.0 if a * b <= 0.0 else 2.0 * a * b / (a + b)


static func _row(rows: Array, at: float, column: int) -> Vector3:
	var last := rows.size() - 1
	if at <= float(rows[0][0]):
		return _at(rows, 0, column)
	if at >= float(rows[last][0]):
		return _at(rows, last, column)
	var index := 0
	while at > float(rows[index + 1][0]):
		index += 1
	var from := float(rows[index][0])
	var span := float(rows[index + 1][0]) - from
	var now := (at - from) / span
	var start := _speed(rows, index, column) * span
	var end := _speed(rows, index + 1, column) * span
	var a := _at(rows, index, column)
	var b := _at(rows, index + 1, column)
	var square := now * now
	var cube := square * now
	return a * (2.0 * cube - 3.0 * square + 1.0) + start * (cube - 2.0 * square + now) \
		+ b * (3.0 * square - 2.0 * cube) + end * (cube - square)


static func _at(rows: Array, index: int, column: int) -> Vector3:
	var row: Array = rows[index]
	return Vector3(float(row[column]), float(row[column + 1]), float(row[column + 2]))


## 키를 지나는 빠르기: 앞뒤 키를 잇는 기울기. 첫 키와 끝 키에서는 선다.
static func _speed(rows: Array, index: int, column: int) -> Vector3:
	if index == 0 or index == rows.size() - 1:
		return Vector3.ZERO
	var share := float(rows[index][7]) if (rows[index] as Array).size() > 7 else 1.0
	return (_at(rows, index + 1, column) - _at(rows, index - 1, column)) * share \
		/ (float(rows[index + 1][0]) - float(rows[index - 1][0]))


static func _hermite(a: float, b: float, start: float, end: float, now: float) -> float:
	var square := now * now
	var cube := square * now
	return a * (2.0 * cube - 3.0 * square + 1.0) + start * (cube - 2.0 * square + now) \
		+ b * (3.0 * square - 2.0 * cube) + end * (cube - square)
