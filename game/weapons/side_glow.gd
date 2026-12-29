extends MeshInstance3D
## 정조준하고 쏠 때 총구 양옆으로 뿜는 불길 두 줄기. 정조준의 화염은 조준선을 가리지 않게 작아서 총에 묻히므로,
## 쐈다는 것을 이 불길이 보인다. 위쪽 끝이 늘 조준선 아래에 머문다(shape). 모양은 총마다 다르고(muzzle_flash.gd의
## 그림), 재질은 총구 화염의 것을 같이 쓴다.

const MuzzleFlash := preload("res://game/fx/muzzle_flash.gd")
## 조준선 아래로 비워 두는 높이(m).
const CLEAR := 0.014
## 한쪽으로 뻗는 길이(m): 소리 큰 총과 소음기.
const WIDE := 0.27
const QUIET := 0.45
## 번쩍임 줄이기를 켰을 때의 크기.
const CALM := 0.55
## 이보다(m) 납작하면 그리지 않는다.
const THIN := 0.008
## 불길의 절반 높이(m).
const TALLEST := 0.085
## 시야각이 이보다(도) 좁으면 배율 조준경이다. 확대된 만큼 줄이고, 표적이 있는 가운데를 비우게 내린다: 화면
## 절반 높이의 SCOPE_DROP보다 위로는 올라오지 않는다.
const PLAIN_FOV := 50.0
const SCOPE_FOV := 35.0
const SCOPE_DROP := 0.55

static var _meshes := {}

var _kind := "rifle"
var _take := 0
var _since := 0.0


func _init(material: Material) -> void:
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## 든 총에 맞춘다.
func dress(data: Resource) -> void:
	_kind = MuzzleFlash.of_gun(data)[0]


## 불길의 모양: [총구 기준 가운데의 높이, 한쪽 길이, 절반 높이](m). gap은 총구에서 조준선까지의 높이, aimed는 정조준한
## 정도(0~1), size는 크기 배율. 지향 사격에서는 큰 화염이 보이므로 그리지 않는다(길이 0).
static func shape(gap: float, aimed: float, size: float) -> Vector3:
	var top := gap - CLEAR
	var tall := TALLEST * size
	if tall < THIN or aimed < 0.5:
		return Vector3.ZERO
	# 조준선이 총열에 붙은 총은 불길을 납작하게 누르지 않고 아래로 내린다.
	return Vector3(minf(top - tall, 0.0), WIDE * size * aimed, tall)


## 배율 조준경 속의 모양: 확대된 만큼 작고, 화면 아래쪽에만 있다. away는 눈에서 총구까지(m).
static func scoped(gap: float, aimed: float, size: float, fov: float, away: float) -> Vector3:
	var form := shape(gap, aimed, size * clampf(fov / PLAIN_FOV, 0.2, 1.0))
	if fov >= SCOPE_FOV or form.y <= 0.0:
		return form
	var half := tan(deg_to_rad(fov * 0.5)) * away
	form.x = minf(form.x, gap - half * SCOPE_DROP - form.z)
	return form


## 쏘았다. at은 총구 위치.
func flash(at: Vector3, gap: float, aimed: float, size: float) -> void:
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	var form := shape(gap, aimed, size)
	if eye != null:
		form = scoped(gap, aimed, size, eye.fov, eye.global_position.distance_to(to_global(at)))
	visible = form.y > 0.0
	position = at + Vector3.UP * form.x
	set_process(visible)
	if visible:
		_take = randi() % MuzzleFlash.TAKES
		_since = 0.0
		mesh = _jets(_kind, _take, 0)
		scale = Vector3(form.y * randf_range(0.85, 1.0), form.z, 1.0)


## 다음 화면에서는 흩어지는 그림으로 바꾼다. 보이는 시간은 총구 화염과 같다(view_model.gd).
func _process(delta: float) -> void:
	_since += delta
	if _since >= MuzzleFlash.FIRST:
		mesh = _jets(_kind, _take, 1)
		set_process(false)


## 좌우로 하나씩, 다른 벌의 그림을 입힌 판 두 장. 총구 쪽 끝이 가운데에서 겹친다.
static func _jets(kind: String, take: int, moment: int) -> ArrayMesh:
	var key := "%s%d%d" % [kind, take, moment]
	if not _meshes.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == "sniper":
			# 제퇴기의 불길은 앞에서 본 그림이 곧 좌우로 뻗은 모양이다. 납작하므로 위아래로 편다.
			MuzzleFlash.plate(tool, MuzzleFlash.cell(kind, take, moment * 2), Vector3.ZERO,
				Vector3.RIGHT, Vector3.UP * 2.2)
			_meshes[key] = tool.commit()
			return _meshes[key]
		# 그림에서 총구는 왼쪽 MUZZLE 자리에 있다. 길이 1이 총구에서 그림 오른쪽 끝까지다.
		var half := 0.5 / (1.0 - MuzzleFlash.MUZZLE)
		for side: float in [-1.0, 1.0]:
			var other := (take + int(side > 0.0)) % MuzzleFlash.TAKES
			var spot := MuzzleFlash.cell(kind, other, moment * 2 + 1)
			MuzzleFlash.plate(tool, spot, Vector3(side * (1.0 - half), 0.0, 0.0),
				Vector3(side * half, 0.0, 0.0), Vector3.UP)
		_meshes[key] = tool.commit()
	return _meshes[key]
