extends RefCounted
## 화면 밖의 거점을 가리키는 표시(objective_markers.gd)를 붙일 고리의 순수 계산.
## 터치 단추가 있으면 단추에 가리지 않아야 하고, 그렇다고 조준선에 달라붙어도 안 된다. 그래서 방향마다
## 따로 잰다: 단추가 없는 쪽은 넉넉히 멀리, 단추가 있는 쪽만 그 앞까지. 아무리 좁아도 LEAST는 떨어진다.

## 고리를 나누어 재는 방향의 수. 사이의 방향은 이웃한 둘을 섞는다.
const RAYS := 64
## 단추가 없을 때의 고리: 화면 절반에 대한 비율(가로로 든 화면, 세로로 든 화면).
const OVAL := Vector2(0.55, 0.42)
const OVAL_TALL := Vector2(0.55, 0.3)
## 고리의 가로세로 반지름은 아무리 작은 화면에서도 이만큼은 된다.
const OVAL_LEAST := 100.0
## 표시의 가운데가 조준선에서 떨어져 있어야 하는 거리.
const LEAST := 90.0
## 표시의 가운데가 단추의 둘레에서 떨어져 있어야 하는 거리(칸 절반과 화살표).
const ROOM := 28.0
const STEP := 4.0


## 방향마다의 반지름(px). 0번이 오른쪽이고 시계 방향으로 돈다. buttons는 화면 좌표의 단추(touch_layout.gd).
static func around(buttons: Dictionary, canvas: Vector2) -> PackedFloat32Array:
	var half := canvas * 0.5
	var oval := (half * (OVAL_TALL if canvas.y > canvas.x else OVAL)).max(
		Vector2(OVAL_LEAST, OVAL_LEAST))
	var radii := PackedFloat32Array()
	for index in RAYS:
		var way := Vector2.RIGHT.rotated(TAU * index / RAYS)
		var far := 1.0 / (way / oval).length()
		while far > LEAST and is_blocked(buttons, half + way * far):
			far = maxf(far - STEP, LEAST)
		radii.append(far)
	return radii


## 이 자리에 둔 표시가 단추에 닿는지.
static func is_blocked(buttons: Dictionary, at: Vector2) -> bool:
	for button: String in buttons:
		var near := float(buttons[button][1]) + ROOM
		if at.distance_squared_to(buttons[button][0]) < near * near:
			return true
	return false


## 이 방향으로 고리가 얼마나 먼지.
static func radius_at(radii: PackedFloat32Array, way: Vector2) -> float:
	var turn := fposmod(way.angle(), TAU) / TAU * radii.size()
	var index := floori(turn) % radii.size()
	return lerpf(radii[index], radii[(index + 1) % radii.size()], turn - floorf(turn))
