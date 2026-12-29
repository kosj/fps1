extends MeshInstance3D
## 총구 화염 하나. 유체로 푼 화염 그림(fx_flash.png, tools/asset_pipeline/make_fx_sheets.py)을 총구를 마주 보는
## 판 한 장과 총열을 따르는 판 두 장에 입힌다. 총마다 모양이 다르고, 두 장면(막 터진 때, 흩어지는 때)을 한
## 화면씩 보인 뒤 사라진다. 연사가 끝나면 총구에서 실연기가 잠깐 오른다.
## 크기와 보이는 시간은 드는 쪽(view_model.gd, remote_avatar.gd)이 정하고, 여기서는 모양만 바꾼다.

const FxHub := preload("res://game/fx/fx_hub.gd")
const Options := preload("res://game/core/options.gd")
const SHEET := "res://game/fx/fx_flash.png"
const SHADER := "res://game/fx/shaders/flash.gdshader"
## 그림의 줄: 화염 종류. 한 줄에 두 벌, 한 벌은 [앞, 옆, 흩어지는 앞, 흩어지는 옆].
const KINDS := ["rifle", "smg", "pistol", "shotgun", "sniper", "quiet"]
const COLUMNS := 8
const TAKES := 2
## 총의 모델 이름 -> [화염 종류, 크기, 한 발이 총구를 달구는 정도].
const GUNS := {
	"rifle_vk7": ["rifle", 1.0, 1.0], "dmr_dr8": ["rifle", 1.15, 1.6],
	"lmg_l75": ["rifle", 1.12, 1.0], "smg_kestrel": ["smg", 0.95, 0.8],
	"pistol_p9": ["pistol", 0.8, 0.7], "revolver_rv6": ["pistol", 1.15, 1.6],
	"shotgun_m90": ["shotgun", 1.1, 3.0], "sniper_lr12": ["sniper", 1.15, 3.0],
}
## 소음기: 드는 쪽이 크게 줄이므로(SUPPRESSED_FLASH) 조금 키워 둔다.
const QUIET := ["quiet", 1.7, 1.2]
## 그림 한 칸의 절반 폭(m)과, 옆 그림에서 총구가 놓인 자리(폭의 비율).
const HALF := 0.25
const MUZZLE := 0.16
## 첫 장면을 보이는 시간(초). 60 Hz에서 한 화면이다.
const FIRST := 0.017
## 총구가 식는 빠르기(1초에 남는 비율은 exp(-COOL))와, 실연기가 나는 온도, 멎고 나서 오르기까지(초).
const COOL := 1.3
const HOT := 2.4
const PAUSE := 0.10
const SMOKING := 0.75
const PUFF_EVERY := 0.09

static var _meshes := {}
static var _shared: ShaderMaterial

var kind := "rifle"
var full_size := 1.0
var _own := 1.0
var _warms := 1.0
var _take := 0
var _heat := 0.0
var _since := 10.0
var _until_puff := 0.0
var _scoped := false


static func shared_material() -> ShaderMaterial:
	if _shared == null:
		_shared = ShaderMaterial.new()
		_shared.shader = load(SHADER)
		_shared.set_shader_parameter("sheet", load(SHEET))
	return _shared


## 그림 한 칸의 왼쪽 위(0~1)와 크기. part는 0 앞, 1 옆, 2 흩어지는 앞, 3 흩어지는 옆.
static func cell(flash_kind: String, take: int, part: int) -> Rect2:
	var size := Vector2(1.0 / COLUMNS, 1.0 / KINDS.size())
	return Rect2(Vector2(take * 4 + part, KINDS.find(flash_kind)) * size, size)


## 이 총의 [화염 종류, 크기, 달구는 정도].
static func of_gun(data: Resource) -> Array:
	if data == null:
		return GUNS["rifle_vk7"]
	if bool(data.get("suppressed")):
		return QUIET
	return GUNS.get(str(data.get("model_path")).get_file().get_basename(), GUNS["rifle_vk7"])


func _init(size := 1.0, data: Resource = null) -> void:
	full_size = size
	material_override = shared_material()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	dress(data)


func _ready() -> void:
	set_process(false)
	# 효과 그림을 총을 드는 때 미리 읽는다: 첫 발에서 화면이 멈칫하지 않는다.
	FxHub.of(self)


## 든 총에 맞춘다.
func dress(data: Resource) -> void:
	var look := of_gun(data)
	kind = look[0]
	_own = look[1]
	_warms = look[2]
	mesh = _mesh(kind, 0, 0)


## 쏘았다. scoped면 배율 조준경으로 보는 내 총이다: 표적을 덮는 별은 그리지 않고 side_glow.gd에 맡긴다.
func fire(scoped := false) -> void:
	_take = randi() % TAKES
	_scoped = scoped
	# 번쩍임을 줄이면 하얗게 터지는 첫 장면을 건너뛴다.
	mesh = null if scoped else _mesh(kind, _take, 1 if Options.on("calm_flashes") else 0)
	visible = true
	# 저격총의 제퇴기는 좌우로 뿜으므로 눕히지 않는다.
	rotation.z = randf_range(-0.14, 0.14) + PI * (randi() % 2) if kind == "sniper" else randf() * TAU
	scale = Vector3.ONE * randf_range(0.85, 1.15) * full_size * _own
	_heat += _warms
	_since = 0.0
	set_process(true)
	if not scoped:
		_blow()


## 화염 뒤로 밀려 나온 가스. 큰 총일수록 짙다.
func _blow() -> void:
	var hub := FxHub.of(self)
	if hub == null:
		return
	var ahead := -global_basis.z.normalized()
	for index in 2 if _warms >= HOT and not hub.call("is_low") else 1:
		var wide := randf_range(0.8, 1.2) * full_size * (0.7 + 0.35 * _warms)
		hub.call("volume",
			global_position + ahead * (0.10 + 0.16 * index), ahead * (1.6 + 1.4 * index) + Vector3.UP * 0.15,
			Vector2(0.02, randf_range(0.45, 0.6) + 0.12 * _warms), Vector2(0.10, 0.34) * wide,
			FxHub.PUFF, Color(0.74, 0.73, 0.71, 0.10 * pow(_warms, 1.2)),
			Vector3(-0.1, 5.0, randf_range(-0.8, 0.8))
		)


func _process(delta: float) -> void:
	_since += delta
	_heat *= exp(-COOL * delta)
	if visible and _since >= FIRST and not _scoped:
		mesh = _mesh(kind, _take, 1)
	if _since < PAUSE:
		return
	if _heat < HOT * 0.35 or _since > PAUSE + SMOKING:
		if not visible:
			set_process(false)
		return
	_until_puff -= delta
	if _until_puff <= 0.0 and (_heat >= HOT or _since > PAUSE + PUFF_EVERY):
		_until_puff = PUFF_EVERY
		_smoke()


## 달궈진 총구에서 오르는 가는 연기 한 토막.
func _smoke() -> void:
	var hub := FxHub.of(self)
	if hub == null:
		return
	hub.call("volume",
		global_position, Vector3(randf_range(-0.05, 0.05), 0.08, randf_range(-0.05, 0.05)),
		Vector2(0.0, randf_range(0.7, 1.0)), Vector2(0.16, 0.34) * full_size, FxHub.WISP,
		Color(0.86, 0.87, 0.89, 0.95 * minf(_heat / HOT, 1.0)),
		Vector3(0.0, 1.0, FxHub.STAND * (1 + randi() % 2))
	)


static func _mesh(flash_kind: String, take: int, moment: int) -> ArrayMesh:
	var key := "%s%d%d" % [flash_kind, take, moment]
	if not _meshes.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		plate(tool, cell(flash_kind, take, moment * 2), Vector3(0.0, 0.0, -0.04),
			Vector3.RIGHT * HALF, Vector3.UP * HALF)
		for turn in 2:
			var across := Vector3.UP.rotated(Vector3.FORWARD, turn * PI * 0.5) * HALF
			plate(tool, cell(flash_kind, take, moment * 2 + 1),
				Vector3.FORWARD * HALF * (1.0 - 2.0 * MUZZLE), Vector3.FORWARD * HALF, across)
		_meshes[key] = tool.commit()
	return _meshes[key]


## 그림 한 칸을 입힌 사각형. right 쪽이 그림의 오른쪽이다.
static func plate(
	tool: SurfaceTool, spot: Rect2, center: Vector3, right: Vector3, up: Vector3
) -> void:
	for corner: Vector2 in [
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
	]:
		tool.set_uv(spot.position + (corner * 0.97 + Vector2.ONE * 0.015) * spot.size)
		tool.add_vertex(center + right * (corner.x * 2.0 - 1.0) - up * (corner.y * 2.0 - 1.0))
