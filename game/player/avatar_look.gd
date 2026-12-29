extends RefCounted
## 다른 병사의 겉모습: 편마다 다른 군복(아군은 야전 얼룩무늬, 적은 짙은 도시 차림)과 팀 색 완장과 판, 테두리 빛
## (game/world/shaders/avatar.gdshaderinc), 사람마다 다른 덧장비, 남다른 모습(중화기병, 저거넛, 감염자), 저사양에서
## 발밑에 까는 그림자.
## 색을 못 가려도 윤곽으로 편을 안다: 적은 네모난 어깨 갑옷과 각진 얼굴 가리개, 아군은 둥근 챙 모자와 목의 두건.
## 이것들은 모두 병사 메시 하나에 들어 있고(tools/asset_pipeline/dress_soldier.py) 셰이더가 고른 것만
## 펼치므로 그리기 호출이 늘지 않는다. 동작과 쓰러지기는 remote_avatar.gd가 맡는다.

## 병사 메시의 부품 번호(dress_soldier.py의 PARTS와 같다). 정점 색의 R에 적혀 있다.
enum Part {
	BODY, LEFT_SUPPORT, LEFT_WRAP, ARMOR, NIGHT_VISION, BEDROLL, RADIO, HOLSTER, ALLY, ENEMY, HEAVY,
	HELMET,
}

const Protocol := preload("res://game/net/net_protocol.gd")
const Settings := preload("res://game/core/settings.gd")
const WorldLight := preload("res://game/world/world_light.gd")

## 군복의 그림(soldier_paint.py). 색은 편마다 한 장, 노멀과 ORM은 함께 쓴다. 웹에서는 경기를 고른 뒤에 오므로
## (asset_pack.gd) preload하지 않는다.
const PICTURES := "res://game/player/models/soldier_%s.jpg"

## 사람마다 하나씩 받는 덧장비의 묶음. 편과는 상관없다(야시경만 방탄모에 달려서 적에게만 보인다).
const KITS := [
	[], [Part.NIGHT_VISION], [Part.BEDROLL], [Part.RADIO], [Part.HOLSTER],
	[Part.RADIO, Part.HOLSTER], [Part.NIGHT_VISION, Part.BEDROLL], [Part.BEDROLL, Part.HOLSTER],
]

## 남다른 모습마다 몸을 부풀리는 두께(모델 좌표. 1.8 m 키로는 1.8배)와 눈구멍이 내는 빛의 색(없으면 검정).
## 부풀려도 어깨너비가 맞는 자리(hit_math.gd의 BODY_RADIUS)를 넘지 않는다.
const BULK := {Protocol.Look.HEAVY: 0.006, Protocol.Look.BOSS: 0.014}
const EYES := {
	Protocol.Look.BOSS: Color(1.0, 0.42, 0.08), Protocol.Look.INFECTED: Color(0.75, 1.0, 0.25),
}

## 저사양에서 발밑에 까는 둥근 그림자(실시간 그림자 지도가 없다)의 지름과 띄우는 높이. 모델 좌표다.
const BLOB_SIZE := 0.62
const BLOB_LIFT := 0.009

static var _blob_mesh: PlaneMesh
static var _pictures := {}

var _model: Node3D
var _material: ShaderMaterial
var _blob: MeshInstance3D
var _wrapped := false
var _enemy := false
var _kit := 0
var _look: int = Protocol.Look.PLAIN


## model은 soldier.glb 인스턴스. 텍스처를 팀 색 셰이더로 옮긴다. 병사마다 색이 달라 재질도 따로다.
func _init(model: Node3D) -> void:
	_model = model
	var low := Settings.low_graphics()
	for found in model.find_children("*", "MeshInstance3D", true, false):
		var part := found as MeshInstance3D
		_material = ShaderMaterial.new()
		_material.shader = load(
			"res://game/world/shaders/avatar%s.gdshader" % ("_low" if low else "")
		)
		_material.set_shader_parameter("normal_map", _picture("normal"))
		_material.set_shader_parameter("orm_map", _picture("orm"))
		part.set_surface_override_material(0, _material)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		WorldLight.cast_actor(part)
	_show_parts()
	if low:
		_blob = MeshInstance3D.new()
		_blob.mesh = _blob_shape()
		_blob.position.y = BLOB_LIFT
		_blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(_blob)


func set_color(color: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("team", color)
	# 아군은 푸른색, 적은 붉은색 계열이다(game/net/match_view.gd).
	_enemy = color.r > color.b
	if _material != null:
		_material.set_shader_parameter("albedo_map", _picture("foe" if _enemy else "friend"))
	_show_parts()


## 이름이 같으면 어느 판에서나 같은 장비를 단다.
func set_person(name: String) -> void:
	var kit := absi(name.hash()) % KITS.size()
	if kit != _kit:
		_kit = kit
		_show_parts()


## 남다른 모습(net_protocol.gd의 Look)으로 바꾼다. 매 스냅샷 부르므로 달라졌을 때만 고친다.
func set_look(look: int) -> void:
	if look == _look or _material == null:
		return
	_look = look
	_material.set_shader_parameter("bulk", BULK.get(look, 0.0))
	_material.set_shader_parameter("eyes", EYES.get(look, Color.BLACK))
	_material.set_shader_parameter("sick", 1.0 if look == Protocol.Look.INFECTED else 0.0)
	_show_parts()


## 왼손의 모양: 권총을 쥔 오른손을 감싸는 손(true)과 총열 덮개를 받치는 손(false).
func show_wrap(on: bool) -> void:
	_wrapped = on
	_show_parts()


## 셰이더에 넘기는 비트: 켜진 자리의 부품만 펼친다.
static func part_mask(wrapped: bool, enemy: bool, kit: int, look: int = Protocol.Look.PLAIN) -> int:
	var mask := 1 << Part.BODY
	mask |= 1 << (Part.LEFT_WRAP if wrapped else Part.LEFT_SUPPORT)
	if enemy:
		mask |= 1 << Part.ARMOR
	if look == Protocol.Look.INFECTED:
		# 장비를 다 잃고 얼굴이 드러난다. 방탄모는 턱끈에 매달려 남는다.
		return mask | 1 << Part.HELMET
	# 아군은 방탄모 대신 챙 모자를 쓴다.
	mask |= (1 << Part.ENEMY | 1 << Part.HELMET) if enemy else 1 << Part.ALLY
	if look != Protocol.Look.PLAIN:
		return mask | 1 << Part.HEAVY
	for part: int in KITS[kit]:
		if enemy or part != Part.NIGHT_VISION:
			mask |= 1 << part
	return mask


static func _picture(kind: String) -> Texture2D:
	if not _pictures.has(kind):
		_pictures[kind] = load(PICTURES % kind)
	return _pictures[kind]


func _show_parts() -> void:
	if _material != null:
		_material.set_shader_parameter("shown_parts", part_mask(_wrapped, _enemy, _kit, _look))


## 저사양 그림자를 두 발 사이에 놓는다. middle은 모델 좌표에서 몸의 가운데.
func put_shadow(middle: Vector3) -> void:
	if _blob != null:
		_blob.position = middle + Vector3.UP * BLOB_LIFT


func show_shadow(on: bool) -> void:
	if _blob != null:
		_blob.visible = on


## 가운데가 짙고 가장자리로 풀리는 둥근 그림자 한 장. 병사 모두가 함께 쓴다.
static func _blob_shape() -> PlaneMesh:
	if _blob_mesh != null:
		return _blob_mesh
	var fade := Gradient.new()
	fade.set_color(0, Color(0.0, 0.0, 0.0, 0.62))
	fade.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	fade.set_offset(0, 0.15)
	var picture := GradientTexture2D.new()
	picture.gradient = fade
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(1.0, 0.5)
	picture.width = 32
	picture.height = 32
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_texture = picture
	_blob_mesh = PlaneMesh.new()
	_blob_mesh.size = Vector2.ONE * BLOB_SIZE
	_blob_mesh.material = paint
	return _blob_mesh
