extends RefCounted
## 컨테이너의 스텐실: 회사 이름, 번호, 무게 표, 경고 표지, 모서리의 구멍. 맵의 배치 표에서 컨테이너 모델로
## 보이는 상자(game/world/surfaces.gd의 prop)를 찾아 찍는다. 무엇을 찍을지는 자리로 고르므로 상자마다
## 다르고, 모든 화면에서 같다. 기계 상자의 표지와 계기(game/world/fittings.gd)도 여기에 같이 담는다.
## 맵 하나에 메시 하나, 그리기 호출 한 번이다. 보이기만 한다.

const Settings := preload("res://game/core/settings.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const ATLAS := "res://maps/props/container_marks.png"
const SHADER := "res://game/world/shaders/stencil%s.gdshader"
const ATLAS_SIZE := Vector2(1024.0, 768.0)
## 그림의 칸(픽셀). tools/asset_pipeline/make_container_marks.py의 CELLS와 같다.
const CELLS := {
	"logo_0": Rect2(0, 0, 512, 128), "logo_1": Rect2(512, 0, 448, 128),
	"logo_2": Rect2(0, 128, 512, 128), "logo_3": Rect2(512, 128, 512, 128),
	"logo_4": Rect2(0, 448, 512, 64),
	"plate": Rect2(0, 512, 192, 256), "caution": Rect2(192, 512, 192, 192),
	"hole": Rect2(384, 512, 128, 96), "stripes": Rect2(384, 608, 128, 64),
	"vent": Rect2(384, 672, 128, 96), "volt": Rect2(192, 704, 64, 64),
	"gauge": Rect2(256, 704, 64, 64), "label": Rect2(320, 704, 64, 64),
	"paint": Rect2(964, 4, 56, 120),
}
## 번호를 이어 찍는 칸들의 첫 칸: 두 자리 숫자(열여섯), 규격(여덟), 회사의 네 글자(회사마다), 큰 숫자(0~9, 다섯씩 두 줄).
const PAIR := Rect2(0, 256, 64, 64)
const TYPE := Rect2(0, 320, 128, 64)
const OWNER := Rect2(0, 384, 102, 64)
const NUM := Rect2(512, 384, 102, 192)
const PAIRS := 16
const TYPES := 8
const LOGOS := 5
## 이 거리(m)보다 멀면 같은 회사라도 나란해 보이지 않는다.
const APART := 24.0
## 모델의 몸통이 충돌 상자보다 들어간 깊이와 모서리 주물의 자리(tools/asset_pipeline/build_props.py).
const INSET := 0.045
const CASTING := Vector2(0.081, 0.059)
const HOLE := Vector2(0.115, 0.086)
## 칠 색: 짙은 컨테이너에는 바랜 흰색, 밝은 컨테이너에는 짙은 회색.
const PALE := Color(0.86, 0.85, 0.80)
const DARK := Color(0.16, 0.18, 0.20)
const LIGHT_KINDS := ["container_white", "container_sand"]

var _tool := SurfaceTool.new()
var _count := 0
## 지금까지 찍은 컨테이너의 pick 결과.
var _placed: Array = []
## 지금 찍는 컨테이너를 제자리에서 돌리는 움직임.
var _spin := Transform3D.IDENTITY


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## 배치 표의 상자 하나. 컨테이너 모델로 보이는 것에만 찍는다. yaw는 상자를 돌린 각도(도, maps/turned.gd).
func add(center: Vector3, size: Vector3, kind: String, yaw := 0.0) -> void:
	if not kind.begins_with("container") or not Surfaces.has_prop(kind, size):
		return
	_spin = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), center).translated_local(-center)
	_container(center, size, kind)
	_spin = Transform3D.IDENTITY


## 컨테이너에 찍을 것을 자리로 고른다: [가운데, 회사, 번호, 큰 숫자]. placed는 먼저 고른 것들이다.
## 회사는 같은 회사의 컨테이너가 가장 멀리 있는 것으로 하고, 번호와 큰 숫자는 한 맵에서 되풀이하지 않는다.
static func pick(center: Vector3, placed: Array) -> Array:
	var mark := Surfaces.mark_at(center)
	var first := int(mark * 97.0)
	var brand := 0
	var best := -1.0
	for step in LOGOS:
		var one := (first + step) % LOGOS
		var near := APART
		for other: Array in placed:
			if other[1] == one:
				near = minf(near, center.distance_to(other[0]))
		if near > best:
			best = near
			brand = one
	var serial := int(mark * PAIRS * PAIRS * PAIRS)
	while placed.any(func(other: Array) -> bool: return other[2] == serial):
		serial = (serial + 1291) % (PAIRS * PAIRS * PAIRS)
	var number := int(mark * 7919.0) % 100
	while placed.size() < 100 and placed.any(func(other: Array) -> bool: return other[3] == number):
		number = (number + 37) % 100
	return [center, brand, serial, number]


## 컨테이너 하나. 긴 옆면 둘에는 이름과 큰 번호, 문이 달린 끝에는 무게 표와 경고를 찍는다.
func _container(center: Vector3, size: Vector3, kind: String) -> void:
	_tool.set_uv2(Vector2.ONE)
	var mark := Surfaces.mark_at(center)
	var paint := DARK if kind in LIGHT_KINDS else PALE
	paint.a = 0.62 + 0.36 * fposmod(mark * 5.3, 1.0)
	var chosen := pick(center, _placed)
	_placed.append(chosen)
	var long := size.x > size.z
	var wide := maxf(size.x, size.z)
	var deep := minf(size.x, size.z)
	var high := size.y
	for side: float in [-1.0, 1.0]:
		var out := Vector3(0.0, 0.0, side) if long else Vector3(side, 0.0, 0.0)
		var face := _face(center, out, deep)
		# 문은 +x 또는 +z 끝에 있다. 번호는 늘 문 쪽 위에 찍는다.
		var door := signf((face.basis.x).dot(Vector3(1.0, 0.0, 1.0)))
		_side(face, Vector2(wide, high), door, [paint, chosen, mark + side * 0.13])
		_holes(center, out, Vector2(wide, high), deep)
	for end: float in [-1.0, 1.0]:
		var out := Vector3(end, 0.0, 0.0) if long else Vector3(0.0, 0.0, end)
		var face := _face(center, out, wide)
		if end > 0.0:
			_door(face, Vector2(deep, high), paint, chosen)
		elif deep > 1.4:
			_code(face, Vector2(0.0, high * 0.5 - 0.42), 0.62, chosen, paint)
			_number(face, Vector2(0.0, -0.1), minf(deep * 0.5, 1.1), chosen[3], paint)
		_holes(center, out, Vector2(deep, high), wide)


func _side(face: Transform3D, size: Vector2, door: float, look: Array) -> void:
	var paint: Color = look[0]
	var chosen: Array = look[1]
	var logo := "logo_%d" % chosen[1]
	var number: int = chosen[3]
	var top := size.y * 0.5
	if size.x > 5.0:
		# 20피트와 40피트: 이름은 문 반대쪽으로 치우치고, 번호는 문 쪽 위에 있다.
		_quad(face, Vector2(-door * (size.x * 0.5 - 2.35), 0.35), 3.2, logo, paint)
		_code(face, Vector2(door * (size.x * 0.5 - 0.85), top - 0.48), 0.95, chosen, paint)
		_number(face, Vector2(door * (size.x * 0.5 - 0.95), -0.45), 1.05, number, paint)
		_quad(face, Vector2(door * (size.x * 0.5 - 0.42), top - 1.05), 0.26, "caution", Color.WHITE)
		if size.x > 9.0:
			_quad(face, Vector2(door * 1.4, 0.35), 3.2, logo, paint)
	elif size.x > 2.4:
		if int(absf(float(look[2])) * 11.0) % 3 == 0:
			_number(face, Vector2(-door * size.x * 0.16, -0.12), 1.35, number, paint)
		else:
			_quad(face, Vector2(-door * size.x * 0.06, 0.12), size.x * 0.66, logo, paint)
		_code(face, Vector2(door * (size.x * 0.5 - 0.60), top - 0.42), 0.72, chosen, paint)
		_quad(face, Vector2(-door * (size.x * 0.5 - 0.34), top - 0.38), 0.24, "vent", Color.WHITE)


func _door(face: Transform3D, size: Vector2, paint: Color, chosen: Array) -> void:
	var top := size.y * 0.5
	var leaf := size.x * 0.25
	var fit := minf(size.x * 0.34, 0.78)
	_code(face, Vector2(leaf, top - 0.42), fit, chosen, paint)
	if size.x > 1.4:
		_quad(face, Vector2(leaf, 0.12), minf(size.x * 0.24, 0.46), "plate", paint)
		_quad(face, Vector2(-leaf, 0.30), minf(size.x * 0.2, 0.34), "caution", Color.WHITE)


## 컨테이너 번호를 폭 wide(m)에 찍는다: 위 줄은 회사의 네 글자와 숫자 여섯, 아래 줄은 규격과 확인 숫자.
func _code(face: Transform3D, at: Vector2, wide: float, chosen: Array, color: Color) -> void:
	var serial: int = chosen[2]
	var cells: Array[Rect2] = [_nth(OWNER, chosen[1])]
	for place: int in [PAIRS * PAIRS, PAIRS, 1]:
		cells.append(_nth(PAIR, serial / place % PAIRS))
	# 그림의 1픽셀이 차지하는 폭(m). 숫자 칸은 폭의 여백을 겹쳐 붙인다.
	var dot := wide / 280.0
	var high := OWNER.size.y * dot
	var left := at.x - wide * 0.5
	for cell in cells:
		var size := cell.size * dot
		_stamp(face, Rect2(Vector2(left, at.y + high * 0.05), size), cell, color)
		left += size.x - dot * (0.0 if cell.size.x > 64.0 else 5.0)
	var kind := _nth(TYPE, (serial / 3) % TYPES)
	var small := kind.size * dot * 0.92
	_stamp(face, Rect2(Vector2(at.x + wide * 0.5 - small.x, at.y - small.y), small), kind, color)


## 두 자리의 큰 숫자를 폭 wide(m)에 찍는다.
func _number(face: Transform3D, at: Vector2, wide: float, number: int, color: Color) -> void:
	var size := Vector2(wide * 0.42, wide * 0.42 * NUM.size.y / NUM.size.x)
	for place in 2:
		var digit := number / 10 if place == 0 else number % 10
		var cell := Rect2(NUM.position + Vector2(digit % 5, digit / 5) * NUM.size, NUM.size)
		var spot := at + Vector2((place - 0.5) * size.x * 0.96, 0.0) - size * 0.5
		_stamp(face, Rect2(spot, size), cell, color)


## 한 줄로 늘어선 칸들의 index번째.
static func _nth(first: Rect2, index: int) -> Rect2:
	return Rect2(first.position + Vector2(first.size.x * index, 0.0), first.size)


## 모서리 주물의 타원 구멍 넷. 구멍은 모델의 가장 바깥 면(충돌 상자의 면)에 있다.
func _holes(center: Vector3, out: Vector3, size: Vector2, deep: float) -> void:
	var face := _face(center, out, deep + INSET * 2.0)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var at := Vector2(x * (size.x * 0.5 - CASTING.x), y * (size.y * 0.5 - CASTING.y))
			_quad(face, at, HOLE.x, "hole", Color.WHITE)


## 옆면 하나: 가운데가 원점이고 x가 보는 사람의 오른쪽, y가 위, z가 바깥인 자세.
static func _face(center: Vector3, out: Vector3, deep: float) -> Transform3D:
	var turn := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	return Transform3D(turn, center + out * (deep * 0.5 - INSET))


## 평평한 면에 붙이는 표지. face의 z가 바깥이고 at은 그 면 위의 자리(m)다.
func stick(face: Transform3D, at: Vector2, wide: float, cell: String) -> void:
	_tool.set_uv2(Vector2.ZERO)
	_quad(face, at, wide, cell, Color.WHITE)


## 닳은 칠 한 조각(바닥의 통로 선). face의 가운데에 size(m) 크기로 칠한다.
func patch(face: Transform3D, size: Vector2, color: Color) -> void:
	_tool.set_uv2(Vector2.ZERO)
	_stamp(face, Rect2(-size * 0.5, size), CELLS["paint"], color)


## 칸 하나를 폭 wide(m)로 찍는다. 높이는 칸의 비율을 따른다.
func _quad(face: Transform3D, at: Vector2, wide: float, cell: String, color: Color) -> void:
	var spot: Rect2 = CELLS[cell]
	var size := Vector2(wide, wide * spot.size.y / spot.size.x)
	_stamp(face, Rect2(at - size * 0.5, size), spot, color)


## 그림의 자리 spot(픽셀)을 면 위의 네모 area(m, y가 위)에 찍는다.
func _stamp(face: Transform3D, area: Rect2, spot: Rect2, color: Color) -> void:
	face = _spin * face
	_tool.set_normal(face.basis.z)
	_tool.set_color(color)
	for corner: Vector2 in [
		Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1),
		Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1),
	]:
		var share := Vector2(corner.x * 0.5 + 0.5, 0.5 - corner.y * 0.5)
		_tool.set_uv((spot.position + share * spot.size) / ATLAS_SIZE)
		var at := area.position + Vector2(share.x, 1.0 - share.y) * area.size
		_tool.add_vertex(face * Vector3(at.x, at.y, 0.0))
	_count += 1


func finish(map: Node3D) -> void:
	if _count == 0:
		return
	var low := Settings.low_graphics()
	var look := ShaderMaterial.new()
	look.shader = load(SHADER % ("_low" if low else ""))
	look.set_shader_parameter("atlas", load(ATLAS))
	var plate: String = Surfaces.TEXTURE_DIR + Surfaces.PAINTED_STEEL
	look.set_shader_parameter("panel", load(plate + "_diff.jpg"))
	if not low:
		look.set_shader_parameter("panel_normal", load(plate + "_nor.jpg"))
	var instance := MeshInstance3D.new()
	instance.name = "ContainerMarks"
	instance.mesh = _tool.commit()
	instance.material_override = look
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(instance)
