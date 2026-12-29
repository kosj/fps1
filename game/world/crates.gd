extends RefCounted
## 맵의 상자를 대신하는 모델을 고른다. 나무 궤짝만 모습이 셋이다. 맵마다 같은 궤짝(maps/props/crate_*.glb)이 되풀이되어, 놓인 자리에 따라 세 가지
## 가운데 하나를 쓴다: 가새를 댄 것(모델 파일), 세로 띠장을 댄 것, 가로 널을 성기게 두른 것.
## 크기는 충돌 상자와 같고, 삼각형 수와 재질 두 가지(판, 틀)도 모델 파일과 같아 합칠 때 호출이 늘지 않는다.

const Sculpt := preload("res://game/world/sculpt.gd")
const Surfaces := preload("res://game/world/surfaces.gd")

const STYLES := 3
const POST := 0.11
## 틀이 판에서 나온 두께.
const PROUD := 0.045

static var _meshes := {}


## 배치 표의 상자를 대신할 모델. 궤짝은 놓인 자리에 따라 다른 모습이 되고, 맞는 모델이 없으면 null이다.
static func prop(kind: String, size: Vector3, center: Vector3) -> Node3D:
	var style := int(Surfaces.mark_at(center) * 541.0) % STYLES
	if kind != "crate" or style == 0 or not Surfaces.has_prop(kind, size):
		return Surfaces.prop(kind, size)
	var crate := MeshInstance3D.new()
	crate.mesh = mesh(size, style)
	crate.set_surface_override_material(0, Surfaces.look(kind, ""))
	crate.set_surface_override_material(1, Surfaces.frame(kind))
	return crate


## 표면 0은 판, 1은 틀인 메시. style은 1(세로 띠장)이나 2(가로 널).
static func mesh(size: Vector3, style: int) -> ArrayMesh:
	var key := "%s/%d" % [size, style]
	if not _meshes.has(key):
		var made := ArrayMesh.new()
		for work: Sculpt in [_panel(size), _frame(size, style)]:
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, work.arrays())
		_meshes[key] = made
	return _meshes[key]


static func _panel(size: Vector3) -> Sculpt:
	var work := Sculpt.new()
	work.box(Vector3.ZERO, size - Vector3.ONE * PROUD * 2.0, Color.WHITE)
	return work


static func _frame(size: Vector3, style: int) -> Sculpt:
	var work := Sculpt.new()
	var half := size * 0.5
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var post := Vector3(x * (half.x - POST * 0.5), 0.0, z * (half.z - POST * 0.5))
			work.box(post, Vector3(POST, size.y, POST), Color.WHITE)
	for side in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * side)
		var long := size.x if side % 2 == 0 else size.z
		var out := half.z if side % 2 == 0 else half.x
		# 기둥보다 조금 안쪽이라 두 면이 같은 평면에서 깜박이지 않는다.
		var deep := out - PROUD * 0.5 - 0.004
		var span := long - POST * 2.0
		if style == 1:
			for y: float in [-1.0, 1.0]:
				var rail := Vector3(0.0, y * (half.y - 0.07), deep)
				work.plate(turn * rail, Vector3(span, 0.14, PROUD), Color.WHITE, turn)
			for index in 2:
				var batten := Vector3((index - 0.5) * span * 0.36, 0.0, deep)
				work.plate(
					turn * batten, Vector3(0.12, size.y - 0.28, PROUD * 0.8), Color.WHITE, turn
				)
		else:
			var step := size.y / 4.0
			for index in 4:
				var slat := Vector3(0.0, -half.y + step * (index + 0.5), deep)
				work.plate(turn * slat, Vector3(span, step - 0.055, PROUD), Color.WHITE, turn)
	# 뚜껑: 가장자리 둘과 가로지르는 널 둘
	var lay := Basis(Vector3.RIGHT, -PI * 0.5)
	var lid := half.y - PROUD * 0.5 - 0.002
	for index in 4:
		var share := (index / 3.0 - 0.5) if style == 1 else ((index + 0.5) / 4.0 - 0.5)
		var wide := 0.13 if style == 1 else size.z / 4.0 - 0.04
		var z := share * (size.z - (wide if style == 1 else 0.0))
		var board := Vector3(size.x - POST * 0.1, wide, PROUD)
		work.plate(Vector3(0.0, lid, z), board, Color.WHITE, lay)
	return work
