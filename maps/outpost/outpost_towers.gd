extends RefCounted
## Outpost의 언덕마다 하나씩 서는 표지물의 꼭대기. 남쪽은 봉화대, 북쪽은 레이더다. 몸통은 맵이 세운다.
## 팀 색은 띠 하나로만 쓴다. 충돌은 없다(머리보다 훨씬 높다).

const Sculpt := preload("res://game/world/sculpt.gd")

const TIMBER := Color(0.34, 0.26, 0.20)
const SNOW := Color(0.86, 0.88, 0.92)
const IRON := Color(0.20, 0.21, 0.23)
const STEEL := Color(0.46, 0.48, 0.51)
const SHELL := Color(0.80, 0.81, 0.80)
const WARNING := Color(0.92, 0.20, 0.13)
const EMBER := Color(0.95, 0.45, 0.14)


## 봉화대: 들보로 받친 나무 망루, 눈 덮인 지붕, 가운데의 불통.
static func fire_beacon(parent: Node3D, top: Vector3, radius: float, side: Color) -> void:
	var work := Sculpt.new()
	work.at(Transform3D(Basis.IDENTITY, top))
	var wide := radius + 0.75
	for turn in 8:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * turn / 8.0)
		work.beam(way * radius * 0.96 - Vector3.UP * 1.1, way * wide - Vector3.UP * 0.1, 0.13, TIMBER)
	work.tube(Vector3(0, -0.08, 0), Vector3(0, 0.1, 0), wide + 0.1, TIMBER, -1.0, 16)
	work.tube(Vector3(0, -0.75, 0), Vector3(0, -0.45, 0), radius + 0.03, side, -1.0, 20)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var foot := Vector3(corner.x, 0.0, corner.y) * wide * 0.68
		work.beam(foot, foot + Vector3.UP * 2.2, 0.14, TIMBER)
		var next := Vector3(-corner.y, 0.0, corner.x) * wide * 0.68
		for y: float in [0.5, 0.95]:
			work.beam(foot + Vector3.UP * y, next + Vector3.UP * y, 0.08, TIMBER)
	# 지붕: 널과 그 위의 눈
	work.tube(Vector3(0, 2.15, 0), Vector3(0, 3.35, 0), wide * 1.12, TIMBER, 0.05, 4)
	work.tube(Vector3(0, 2.26, 0), Vector3(0, 3.5, 0), wide * 1.08, SNOW, 0.06, 4)
	# 불통
	work.tube(Vector3(0, 0.1, 0), Vector3(0, 0.75, 0), 0.16, IRON, -1.0, 8)
	work.tube(Vector3(0, 0.75, 0), Vector3(0, 1.15, 0), 0.24, IRON, 0.5, 10)
	work.tube(Vector3(0, 1.1, 0), Vector3(0, 1.18, 0), 0.4, EMBER, 0.2, 8)
	work.finish(parent, "FireBeacon", 0.8)


## 레이더: 난간 두른 철제 단 위의, 판을 이어 붙인 흰 덮개와 옆의 접시.
static func radar(parent: Node3D, top: Vector3, radius: float, side: Color) -> void:
	var work := Sculpt.new()
	work.at(Transform3D(Basis.IDENTITY, top))
	var wide := radius + 0.95
	for turn in 10:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * turn / 10.0)
		var next := Vector3.BACK.rotated(Vector3.UP, TAU * (turn + 1) / 10.0)
		work.beam(way * radius * 0.98 - Vector3.UP * 0.9, way * wide - Vector3.UP * 0.06, 0.08, STEEL)
		work.beam(way * wide, way * wide + Vector3.UP * 1.0, 0.05, STEEL)
		for y: float in [0.5, 1.0]:
			work.beam(way * wide + Vector3.UP * y, next * wide + Vector3.UP * y, 0.045, STEEL)
	work.tube(Vector3(0, -0.06, 0), Vector3(0, 0.08, 0), wide + 0.06, STEEL, -1.0, 20)
	work.tube(Vector3(0, -0.75, 0), Vector3(0, -0.45, 0), radius + 0.03, side, -1.0, 20)
	work.tube(Vector3(0, 0.08, 0), Vector3(0, 0.6, 0), 1.15, IRON, 1.2, 16)
	var middle := Vector3(0, 1.0, 0)
	work.tube(Vector3(0, 0.6, 0), middle, 1.3, SHELL, -1.0, 20)
	work.dome(middle, 1.3, SHELL, Vector3.UP, 20)
	# 덮개의 이음매: 세로 여덟 줄과 가로 두 줄
	for seam in 4:
		var way := Vector3.BACK.rotated(Vector3.UP, PI * seam / 4.0)
		var last := middle + way * 1.31
		for step in range(1, 13):
			var angle := PI * step / 12.0
			var spot := middle + (way * cos(angle) + Vector3.UP * sin(angle)) * 1.31
			work.beam(last, spot, 0.03, STEEL)
			last = spot
	for tilt: float in [0.0, 0.62]:
		work.ring(middle + Vector3.UP * sin(tilt) * 1.31, Vector3.UP, cos(tilt) * 1.31, 0.018, STEEL)
	# 옆에 매단 접시와 붉은 등
	work.beam(Vector3(wide, 0.0, 0.0), Vector3(wide, 2.2, 0.0), 0.08, STEEL)
	work.tube(Vector3(wide, 1.7, 0.1), Vector3(wide, 1.75, 0.4), 0.12, SHELL, 0.55, 14)
	work.tube(Vector3(wide, 2.2, 0.0), Vector3(wide, 2.38, 0.0), 0.07, WARNING, 0.05, 8)
	work.finish(parent, "Radar", 0.5)
