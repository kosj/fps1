extends RefCounted
## 맵의 네모난 엄폐물에 꼭 맞는 트럭 겉모양. 충돌은 맵의 상자 그대로이고 겉만 2 cm 두껍게 입힌다.
## 운전석이 앞바퀴 위에 있는 꼴이라 상자의 윤곽과 실제 가림이 같다.

const Sculpt := preload("res://game/world/sculpt.gd")

const RUBBER := Color(0.10, 0.10, 0.10)
const FRAME := Color(0.14, 0.14, 0.14)
const GLASS := Color(0.05, 0.075, 0.085)
const LAMP := Color(0.98, 0.95, 0.86)
const BRAKE := Color(0.46, 0.10, 0.08)
const TURN := Color(0.74, 0.34, 0.08)
const STEEL := Color(0.40, 0.41, 0.42)
## 차 밑과 바퀴집, 그릴 속의 그늘.
const HOLLOW := Color(0.035, 0.035, 0.04)
const SKIN := 0.02
const CAB := 1.5
const WHEEL := 0.44
## 운전석과 짐칸 사이의 틈.
const GAP := 0.08


## work의 지금 자리(Sculpt.at) 안에서, 바닥 가운데 spot에 크기 size(폭, 높이, 길이)의 트럭을 세운다.
## 앞이 +z다. paint는 차체, cover는 짐칸 덮개. ribs면 천 덮개, 아니면 탑차.
static func truck(
	work: Sculpt, spot: Vector3, size: Vector3, paint: Color, cover: Color, ribs := true
) -> void:
	var half := size * 0.5
	var width := size.x + SKIN * 2.0
	var front := half.z + SKIN
	var split := half.z - CAB
	_underside(work, spot, size)
	_bed(work, spot, size, paint, cover, ribs)
	_cab(work, spot, width, size.y + SKIN, split, front, paint)
	# 바퀴: 앞 한 쌍, 뒤 두 쌍(겹바퀴). 바퀴집은 바퀴보다 큰 어두운 반달이다.
	for side: float in [-1.0, 1.0]:
		for z: float in [half.z - 0.8, -half.z + 0.62, -half.z + 1.58]:
			var hub := spot + Vector3(side * (half.x - 0.24), WHEEL, z)
			var out := Vector3(side, 0, 0)
			_arch(work, hub + out * 0.262, side, HOLLOW)
			work.stub(hub, hub + out * 0.25, WHEEL, RUBBER, WHEEL - 0.015, 16)
			work.stub(hub + out * 0.2, hub + out * 0.262, 0.25, STEEL, 0.2, 10)
			work.stub(hub + out * 0.2, hub + out * 0.29, 0.08, FRAME, 0.06, 6)
	# 뒤: 문짝 금과 손잡이, 등, 흙받이, 뒤 범퍼
	var top := size.y + SKIN
	var rear := spot + Vector3(0, 0, -front)
	work.box(rear + Vector3(0, (1.06 + top) * 0.5, 0), Vector3(0.04, top - 1.1, 0.03), FRAME)
	work.box(rear + Vector3(0, 0.6, 0.05), Vector3(width - 0.3, 0.12, 0.1), STEEL)
	for side: float in [-1.0, 1.0]:
		work.pane(rear + Vector3(side * (half.x - 0.2), 0.78, -0.02), Vector3(0.26, 0.1, 0.05), BRAKE)
		work.box(rear + Vector3(side * 0.1, 1.5, -0.01), Vector3(0.05, 0.5, 0.05), STEEL)
		work.box(rear + Vector3(side * (half.x - 0.3), 0.34, 0.09), Vector3(0.42, 0.36, 0.03), RUBBER)


## 차대: 옆에서 보면 바퀴 사이가 비어 보이게 안쪽으로 물려 어둡게 칠한다. 한쪽에 연료통, 다른 쪽에 공구함.
static func _underside(work: Sculpt, spot: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	work.box(spot + Vector3(0, 0.3, 0), Vector3(size.x - 0.72, 0.6, size.z - 0.3), HOLLOW)
	work.box(spot + Vector3(0, 0.66, 0), Vector3(size.x - 0.2, 0.14, size.z - 0.1), FRAME)
	var middle := spot + Vector3(0, 0.42, 0.35)
	var tank := middle + Vector3(half.x - 0.24, 0.0, 0.0)
	work.tube(tank + Vector3(0, 0, -0.45), tank + Vector3(0, 0, 0.45), 0.22, STEEL)
	for z: float in [-0.28, 0.28]:
		work.box(tank + Vector3(0, 0, z), Vector3(0.47, 0.47, 0.05), FRAME)
	work.box(middle - Vector3(half.x - 0.22, 0.0, 0.0), Vector3(0.4, 0.36, 0.8), FRAME)
	work.box(middle - Vector3(half.x - 0.01, -0.06, 0.0), Vector3(0.03, 0.05, 0.16), STEEL)


## 짐칸: 옆판과 아래 보, 천 덮개의 갈비(또는 탑차의 골).
static func _bed(
	work: Sculpt, spot: Vector3, size: Vector3, paint: Color, cover: Color, ribs: bool
) -> void:
	var half := size * 0.5
	var width := size.x + SKIN * 2.0
	var top := size.y + SKIN
	var split := half.z - CAB
	var bed := split + half.z - GAP
	var middle := split - GAP - bed * 0.5
	work.box(
		spot + Vector3(0, (1.06 + top) * 0.5, middle - SKIN * 0.5),
		Vector3(width, top - 1.06, bed + SKIN), cover
	)
	work.box(spot + Vector3(0, 0.95, middle), Vector3(width + 0.04, 0.3, bed), paint)
	work.box(spot + Vector3(0, 0.77, middle), Vector3(width - 0.1, 0.08, bed), FRAME)
	var count := maxi(int(bed / 0.75), 2)
	for index in count + 1:
		var z := middle + (bed - 0.1) * (0.5 - float(index) / count)
		for side: float in [-1.0, 1.0]:
			var x := side * (width * 0.5 + 0.005)
			var shade := cover.darkened(0.22) if ribs else cover.lightened(0.12)
			work.box(spot + Vector3(x, (1.1 + top) * 0.5, z), Vector3(0.04, top - 1.1, 0.06), shade)
			var post := spot + Vector3(x + side * 0.02, 0.95, z)
			work.box(post, Vector3(0.03, 0.26, 0.05), paint.darkened(0.3))
		if ribs:
			work.box(spot + Vector3(0, top, z), Vector3(width, 0.03, 0.06), cover.darkened(0.22))


## 바퀴 위의 바퀴집: 반달을 부채꼴 상자로 짠다.
static func _arch(work: Sculpt, hub: Vector3, side: float, color: Color) -> void:
	for step in 5:
		var angle := PI * (step + 0.5) / 5.0
		var way := Vector3(0.0, sin(angle), cos(angle))
		var turn := Basis(Vector3.RIGHT, PI * 0.5 - angle)
		var at := hub + way * (WHEEL + 0.07) - Vector3(side * 0.02, 0, 0)
		work.box(at, Vector3(0.05, 0.14, 0.34), color, turn)


## 운전석: 모서리를 접은 철판 몸통, 하늘이 비치는 유리, 와이퍼, 볼록한 전조등과 방향등.
static func _cab(
	work: Sculpt, spot: Vector3, width: float, top: float, split: float, front: float, paint: Color
) -> void:
	var deep := front - split
	var center := spot + Vector3(0, 0, split + deep * 0.5)
	# 창 아래와 위를 나누고, 유리는 그 사이에 살짝 물려 창틀이 보이게 한다.
	work.bevelled(center + Vector3(0, 1.04, 0), Vector3(width, 0.68, deep), 0.045, paint)
	work.bevelled(
		center + Vector3(0, (1.98 + top) * 0.5, 0), Vector3(width, top - 1.98, deep), 0.085, paint
	)
	work.pane(center + Vector3(0, 1.68, 0), Vector3(width - 0.1, 0.62, deep - 0.1), GLASS)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 0.1, 1.0]:
			work.box(
				center + Vector3(x * (width * 0.5 - 0.05), 1.68, z * (deep * 0.5 - 0.055)),
				Vector3(0.09, 0.64, 0.1), paint
			)
	# 앞유리 가운데 기둥과 와이퍼
	work.box(center + Vector3(0, 1.68, deep * 0.5 - 0.045), Vector3(0.05, 0.62, 0.03), HOLLOW)
	for side: float in [-1.0, 1.0]:
		var wiper := spot + Vector3(side * 0.12, 1.39, front - 0.03)
		work.beam(wiper, wiper + Vector3(side * width * 0.3, 0.2, 0.0), 0.022, RUBBER)
	# 앞면이 위의 칠과 같은 평면이면 두 색이 번갈아 깜박인다.
	work.box(center + Vector3(0, 0.74, 0), Vector3(width - 0.12, 0.1, deep + 0.03), FRAME)
	var visor := spot + Vector3(0, 2.06, front + 0.05)
	work.box(visor, Vector3(width - 0.2, 0.05, 0.16), paint.darkened(0.35), Basis(Vector3.RIGHT, 0.3))
	for side: float in [-1.0, 1.0]:
		var x := side * width * 0.5
		# 문의 금과 손잡이, 발판, 거울
		for z: float in [-0.6, 0.12]:
			work.box(center + Vector3(x, 1.05, z), Vector3(0.02, 0.58, 0.025), HOLLOW)
		work.box(center + Vector3(x, 1.22, -0.44), Vector3(0.05, 0.04, 0.18), STEEL)
		work.box(center + Vector3(x - side * 0.1, 0.5, -0.3), Vector3(0.24, 0.05, 0.5), STEEL)
		var mirror := center + Vector3(x + side * 0.16, 1.72, deep * 0.5 - 0.12)
		work.beam(mirror + Vector3(-side * 0.16, 0.26, 0), mirror + Vector3(0, 0.26, 0), 0.03, FRAME)
		work.box(mirror, Vector3(0.14, 0.42, 0.07), FRAME)
		work.pane(mirror + Vector3(0, 0, -0.04), Vector3(0.11, 0.36, 0.01), STEEL)
		var lamp := spot + Vector3(side * (width * 0.5 - 0.32), 0.99, front)
		work.box(lamp, Vector3(0.44, 0.28, 0.05), HOLLOW)
		work.stub(lamp + Vector3(-side * 0.05, 0, 0.02), lamp + Vector3(-side * 0.05, 0, 0.04), 0.125,
			STEEL, 0.115, 12)
		work.lens(lamp + Vector3(-side * 0.05, 0, 0.041), Vector3.BACK, 0.105, LAMP)
		work.pane(lamp + Vector3(side * 0.155, 0, 0.03), Vector3(0.09, 0.2, 0.02), TURN)
	# 그릴, 어두운 틈, 범퍼
	work.box(spot + Vector3(0, 1.0, front), Vector3(width * 0.44, 0.44, 0.03), HOLLOW)
	for bar in 5:
		var slat := spot + Vector3(0, 0.82 + bar * 0.09, front + 0.02)
		work.box(slat, Vector3(width * 0.42, 0.035, 0.03), STEEL)
	work.bevelled(
		spot + Vector3(0, 0.5, front + 0.02), Vector3(width - 0.04, 0.24, 0.14), 0.035, STEEL
	)
	work.box(spot + Vector3(0, 0.5, front + 0.09), Vector3(0.52, 0.13, 0.02), LAMP)
