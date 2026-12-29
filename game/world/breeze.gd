extends RefCounted
## 바람에 움직이는 장식: 깃발, 차양 자락, 크레인에 매달린 갈고리, 도는 레이더, 야자수, 하늘을 도는 갈매기.
## 맵 하나의 것을 메시 하나로 모아 그리기 호출이 한 번이고, 움직임은 정점 셰이더(shaders/sway.gdshaderinc)가
## 시각만으로 셈한다. 그래서 스크립트가 프레임마다 하는 일이 없고 저사양에서도 그대로 둔다.
## 충돌이 없으므로 머리 위, 벽에 붙은 곳, 경기장 밖에만 단다.
##
## 쓰는 법: work에 모양을 더한 뒤 그 모양이 어떻게 움직이는지 적는다. 적은 것은 직전에 적은 뒤로 더한 모양에 걸린다.
##   var breeze := Breeze.new()
##   breeze.work.box(자리, 크기, 색)
##   breeze.swing(매단 점, 각도, 빠르기)
##   breeze.finish(map)

## 움직임의 종류. 셰이더가 같은 수를 쓴다(sway.gdshaderinc).
enum Move { STILL, SWING, SPIN, CLOTH, TREE, BIRD }

const Sculpt := preload("res://game/world/sculpt.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
## 바람이 부는 쪽(맵 좌표). 연기와 눈발(plumes.gd, drift.gd)도 이 방향으로 흐른다.
const WIND := Vector3(0.93, 0.0, 0.37)
const CORD := Color(0.10, 0.09, 0.09)
const GULL := Color(0.92, 0.92, 0.90)
const CROW := Color(0.10, 0.10, 0.11)
const STEEL := Color(0.52, 0.54, 0.55)
const SOCK := [Color(0.86, 0.30, 0.12), Color(0.90, 0.89, 0.84)]

var work := Sculpt.new()
var _place := Transform3D.IDENTITY
var _hold := PackedFloat32Array()
var _how := PackedFloat32Array()


## 앞으로 더할 모양과 매단 점에 곱하는 자리(Sculpt.at과 같다).
func at(place: Transform3D) -> void:
	_place = place
	work.at(place)


## 움직이지 않는 것(깃대, 줄).
func still() -> void:
	_mark(Move.STILL, Vector3.ZERO, 0.0, Vector4.ZERO)


## pivot에 매달려 흔들린다. angle은 기우는 각도(라디안), speed는 초당 라디안.
func swing(pivot: Vector3, angle: float, speed: float, phase := 0.0) -> void:
	_mark(Move.SWING, _place * pivot, phase, Vector4(angle, speed, 0.0, 0.0))


## pivot을 지나는 세로축으로 돈다. speed는 초당 라디안.
func spin(pivot: Vector3, speed: float) -> void:
	_mark(Move.SPIN, _place * pivot, 0.0, Vector4(0.0, speed, 0.0, 0.0))


## foot에 뿌리박고 선 나무: 높을수록 크게 휜다. reach는 10 m 높이에서 흔들리는 폭(m).
func tree(foot: Vector3, reach: float, phase := 0.0) -> void:
	_mark(Move.TREE, _place * foot, phase, Vector4(reach, 1.1, 0.0, 0.0))


## 줄에 매단 삼각 깃발들. 줄은 sag만큼 처지고 깃발은 바람에 나풀거린다.
func pennants(from: Vector3, to: Vector3, sag: float, gap: float, colors: Array) -> void:
	var steps := maxi(roundi(from.distance_to(to) / gap), 4)
	var way := (to - from) * Vector3(1.0, 0.0, 1.0)
	way = way.normalized()
	var last := from
	for index in range(1, steps + 1):
		var share := float(index) / steps
		var spot := from.lerp(to, share) + Vector3.DOWN * sag * 4.0 * share * (1.0 - share)
		work.face(
			(last + spot) * 0.5, Vector2(0.022, last.distance_to(spot)), CORD,
			_strip(spot - last)
		)
		still()
		if index < steps:
			var half := way * gap * 0.2
			var tip := spot + Vector3.DOWN * gap * 0.46
			work.patch([spot - half, spot + half, tip], colors[index % colors.size()])
			_cloth(way, [0.0, 0.0, 1.0], Vector4(0.10, 5.2, 0.6, 0.0), share * 3.7)
		last = spot


## 깃대에 단 깃발. top은 깃대에 묶인 위쪽 귀, size는 [길이, 폭], stripes는 위에서부터 띠의 색.
func flag(top: Vector3, size: Vector2, stripes: Array) -> void:
	const PARTS := 6
	var way := _place.basis.inverse() * WIND
	var drop := size.y / stripes.size()
	for row in stripes.size():
		for part in PARTS:
			var shares := [float(part) / PARTS, float(part + 1) / PARTS]
			var corners: Array = []
			for corner: Vector2i in [Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0)]:
				var share: float = shares[corner.x]
				var fall := (row + corner.y) * drop + share * share * size.x * 0.16
				corners.append(top + way * share * size.x + Vector3.DOWN * fall)
			work.patch(corners, stripes[row])
			_cloth(
				way, [shares[0], shares[1], shares[1], shares[0]],
				Vector4(size.x * 0.13, 5.4, 5.2 / size.x, 0.0), 0.0
			)


## 위 변이 from에서 to까지 묶여 늘어진 천 자락(차양 끝, 좌판, 창고 문의 발). 칸마다 색을 번갈아 쓴다.
func valance(
	from: Vector3, to: Vector3, drop: float, parts: int, colors: Array, reach := 0.05
) -> void:
	var way := (to - from).normalized()
	for part in parts:
		var a := from.lerp(to, float(part) / parts)
		var b := from.lerp(to, float(part + 1) / parts)
		var down := Vector3.DOWN * drop
		work.patch([a + down, b + down, b, a], colors[part % colors.size()])
		_cloth(way, [1.0, 1.0, 0.0, 0.0], Vector4(reach, 3.4, 2.3, 0.0), 0.3)


## 장대 끝의 바람 자루: 붉고 흰 고리 넷이 바람 부는 쪽으로 처져 흔들린다.
func sock(top: Vector3, length: float) -> void:
	var way := (_place.basis.inverse() * WIND + Vector3.DOWN * 0.28).normalized()
	for part in 4:
		var from := top + way * length * part / 4.0
		var wide := Vector2(0.17 - part * 0.028, 0.142 - part * 0.028) * length * 0.62
		work.tube(from, from + way * length / 4.0, wide.x, SOCK[part % 2], wide.y, 7)
	swing(top, 0.2, 1.9)


## 지붕의 도는 환기통. 움직이는 것이 보이게 날개를 밝고 어둡게 번갈아 칠한다.
func ventilator(foot: Vector3, radius: float, speed: float) -> void:
	const BLADES := 10
	work.stub(foot, foot + Vector3.UP * radius * 1.1, radius * 0.72, STEEL, -1.0, 8)
	still()
	var middle := foot + Vector3.UP * radius * 1.8
	for blade in BLADES:
		var turn := Basis(Vector3.UP, TAU * blade / BLADES)
		var tint := STEEL.lightened(0.35) if blade % 2 == 0 else STEEL.darkened(0.55)
		work.face(
			middle + turn * Vector3(0.0, 0.0, radius * 0.95), Vector2(radius * 0.66, radius * 1.4), tint,
			turn * Basis(Vector3.UP, 0.45)
		)
	var roof := middle + Vector3.UP * radius * 0.7
	work.tube(roof, roof + Vector3.UP * radius * 0.35, radius, STEEL, 0.02, 10)
	spin(foot, speed)


## 하늘을 도는 새 떼. 멀리 높이 두어 적으로 잘못 보이지 않게 한다. 한 마리가 삼각형 여섯 개다.
func birds(center: Vector3, radius: float, count: int, feather := GULL) -> void:
	for index in count:
		var spread := float(index) / count
		var middle := center + Vector3(sin(index * 2.4) * 6.0, cos(index * 1.7) * 3.0, index * 2.0)
		var place := func(spots: Array) -> Array:
			return spots.map(func(spot: Vector3) -> Vector3: return middle + spot)
		work.patch(place.call([Vector3(0, 0, 0.5), Vector3(-0.1, 0, 0), Vector3(0.1, 0, 0)]), feather)
		work.patch(place.call([Vector3(-0.1, 0, 0), Vector3(0, 0, -0.45), Vector3(0.1, 0, 0)]), feather)
		var weights := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for side: float in [-1.0, 1.0]:
			var root := Vector3(side * 0.05, 0.02, 0.18)
			var back := Vector3(side * 0.05, 0.02, -0.12)
			var elbow := Vector3(side * 0.62, 0.02, 0.14)
			var tip := Vector3(side * 1.25, 0.02, -0.22)
			work.patch(place.call([root, elbow, back]), feather)
			work.patch(place.call([elbow, tip, back]), feather.darkened(0.6))
			weights.append_array([0.0, 0.45, 0.0, 0.45, 1.0, 0.0])
		var turn := 0.17 + 0.03 * (index % 3)
		_mark(
			Move.BIRD, _place * middle, spread, Vector4(radius * (0.7 + 0.5 * spread), turn, 7.0, 0.0),
			weights
		)


## 모은 것을 메시 하나로 만들어 단다. 삼각형이 없으면 아무것도 하지 않는다.
func finish(parent: Node3D, title := "Breeze") -> MeshInstance3D:
	if work.triangles() == 0:
		return null
	if work.count() * 4 > _hold.size():
		still()
	var arrays := work.arrays()
	arrays[Mesh.ARRAY_CUSTOM0] = _hold
	arrays[Mesh.ARRAY_CUSTOM1] = _how
	var made := ArrayMesh.new()
	var shape := (
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		| Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	)
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, shape)
	var instance := MeshInstance3D.new()
	instance.name = title
	instance.mesh = made
	instance.material_override = Surfaces.swaying()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 셰이더가 옮긴 자리는 엔진이 모르므로 늘 보이는 것으로 둔다.
	instance.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 200, 800))
	parent.add_child(instance)
	return instance


func _cloth(way: Vector3, weights: Array, how: Vector4, phase: float) -> void:
	_mark(Move.CLOTH, _place.basis * way, phase, how, weights)


## 직전에 적은 뒤로 더한 정점에 움직임을 적는다. weights는 정점마다 움직이는 몫(없으면 모두 how.w).
func _mark(move: Move, hold: Vector3, phase: float, how: Vector4, weights: Array = []) -> void:
	var first := _hold.size() / 4
	for index in work.count() - first:
		_hold.append_array([hold.x, hold.y, hold.z, move + fposmod(phase, 1.0) * 0.99])
		var weight: float = weights[index] if index < weights.size() else how.w
		_how.append_array([how.x, how.y, how.z, weight])


## 줄을 이루는 얇은 띠의 자세: 세로 축이 줄을 따른다.
func _strip(way: Vector3) -> Basis:
	var up := way.normalized()
	var out := up.cross(Vector3.UP).normalized()
	return Basis(up.cross(out), up, out)
