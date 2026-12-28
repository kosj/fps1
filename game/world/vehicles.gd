extends RefCounted
## 맵의 네모난 엄폐물에 꼭 맞는 트럭 겉모양. 충돌은 맵의 상자 그대로이고 겉만 2 cm 두껍게 입힌다.
## 운전석이 앞바퀴 위에 있는 꼴이라 상자의 윤곽과 실제 가림이 같다.

const Sculpt := preload("res://game/world/sculpt.gd")

const RUBBER := Color(0.10, 0.10, 0.10)
const FRAME := Color(0.14, 0.14, 0.14)
const GLASS := Color(0.09, 0.13, 0.15)
const LAMP := Color(0.90, 0.86, 0.72)
const BRAKE := Color(0.46, 0.10, 0.08)
const STEEL := Color(0.40, 0.41, 0.42)
const SKIN := 0.02
const CAB := 1.5


## work의 지금 자리(Sculpt.at) 안에서, 바닥 가운데 spot에 크기 size(폭, 높이, 길이)의 트럭을 세운다.
## 앞이 +z다. paint는 차체, cover는 짐칸 덮개. ribs면 천 덮개, 아니면 탑차.
static func truck(
	work: Sculpt, spot: Vector3, size: Vector3, paint: Color, cover: Color, ribs := true
) -> void:
	var half := size * 0.5
	var width := size.x + SKIN * 2.0
	var front := half.z + SKIN
	var split := half.z - CAB
	var bed := split + half.z
	# 바닥 그늘과 차대
	work.box(spot + Vector3(0, 0.21, 0), Vector3(width, 0.42, size.z + SKIN * 2.0), RUBBER)
	work.box(spot + Vector3(0, 0.56, 0), Vector3(width + 0.01, 0.28, size.z + SKIN * 2.0), FRAME)
	# 짐칸
	var top := size.y + SKIN
	var middle := spot + Vector3(0, (0.7 + top) * 0.5, split - bed * 0.5 - SKIN * 0.5)
	work.box(middle, Vector3(width, top - 0.7, bed + SKIN), cover)
	work.box(
		spot + Vector3(0, 0.88, split - bed * 0.5 - 0.02), Vector3(width + 0.04, 0.36, bed), paint
	)
	var count := maxi(int(bed / 0.75), 2)
	for index in count + 1:
		var z := split - 0.05 - (bed - 0.1) * index / count
		for side: float in [-1.0, 1.0]:
			var x := side * (width * 0.5 + 0.005)
			var shade := cover.darkened(0.22) if ribs else cover.lightened(0.12)
			work.box(spot + Vector3(x, (1.06 + top) * 0.5, z), Vector3(0.04, top - 1.06, 0.06), shade)
		if ribs:
			work.box(spot + Vector3(0, top, z), Vector3(width, 0.03, 0.06), cover.darkened(0.22))
	_cab(work, spot, width, top, split, front, paint)
	# 바퀴: 앞 한 쌍, 뒤 두 쌍
	for side: float in [-1.0, 1.0]:
		for z: float in [half.z - 0.75, -half.z + 0.6, -half.z + 1.5]:
			var hub := spot + Vector3(side * (half.x - 0.05), 0.42, z)
			var out := Vector3(side, 0, 0)
			work.tube(hub, hub + out * 0.13, 0.42, RUBBER, -1.0, 14)
			work.tube(hub, hub + out * 0.145, 0.2, STEEL, 0.17, 8)
	# 뒤: 문짝 금과 등
	var rear := spot + Vector3(0, 0, -front)
	work.box(rear + Vector3(0, (1.06 + top) * 0.5, 0), Vector3(0.04, top - 1.1, 0.03), FRAME)
	for side: float in [-1.0, 1.0]:
		work.box(rear + Vector3(side * (half.x - 0.2), 0.62, -0.02), Vector3(0.22, 0.12, 0.05), BRAKE)
		work.box(rear + Vector3(side * 0.1, 1.5, -0.01), Vector3(0.05, 0.34, 0.05), STEEL)


static func _cab(
	work: Sculpt, spot: Vector3, width: float, top: float, split: float, front: float, paint: Color
) -> void:
	var deep := front - split
	var center := spot + Vector3(0, 0, split + deep * 0.5)
	work.box(center + Vector3(0, (0.7 + top) * 0.5, 0), Vector3(width, top - 0.7, deep), paint)
	var seam := center + Vector3(0, (0.7 + top) * 0.5, -deep * 0.5)
	work.box(seam, Vector3(width + 0.02, top - 0.7, 0.05), FRAME)
	# 앞창과 옆창
	work.box(spot + Vector3(0, 1.68, front), Vector3(width - 0.26, 0.62, 0.03), GLASS)
	work.box(spot + Vector3(0, 1.68, front + 0.005), Vector3(0.05, 0.62, 0.035), paint.darkened(0.2))
	var visor := spot + Vector3(0, 2.05, front + 0.05)
	work.box(visor, Vector3(width - 0.1, 0.06, 0.14), paint.darkened(0.3))
	for side: float in [-1.0, 1.0]:
		var x := side * width * 0.5
		work.box(center + Vector3(x, 1.68, 0.12), Vector3(0.03, 0.56, 0.86), GLASS)
		work.box(center + Vector3(x, 1.16, -0.18), Vector3(0.05, 0.04, 0.2), STEEL)
		work.box(center + Vector3(x, 1.25, -0.5), Vector3(0.03, 1.1, 0.03), paint.darkened(0.35))
		work.box(center + Vector3(x, 1.25, 0.6), Vector3(0.03, 1.1, 0.03), paint.darkened(0.35))
		var lamp := spot + Vector3(side * (width * 0.5 - 0.3), 0.94, front)
		work.tube(lamp, lamp + Vector3(0, 0, 0.04), 0.13, STEEL, -1.0, 10)
		work.tube(lamp, lamp + Vector3(0, 0, 0.05), 0.10, LAMP, -1.0, 10)
	# 그릴과 범퍼
	for bar in 4:
		work.box(
			spot + Vector3(0, 0.82 + bar * 0.09, front + 0.01), Vector3(width * 0.42, 0.045, 0.03), FRAME
		)
	work.box(spot + Vector3(0, 0.52, front + 0.02), Vector3(width + 0.02, 0.24, 0.08), STEEL)
