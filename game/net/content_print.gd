extends RefCounted
## 게임 내용의 지문. 서버와 클라이언트가 같은 총, 같은 움직임, 같은 맵으로 계산하는지 접속할 때 견준다
## (server_door.gd). 형식의 번호(net_protocol.gd의 VERSION)가 같아도 내용이 다를 수 있다: 새 빌드를 올린 뒤에도
## 열려 있던 탭은 옛 맵과 옛 반동으로 예측해, 이유도 모른 채 자꾸 되돌려지고 벽에 대고 쏘게 된다.
##
## 담는 것은 판정과 예측에 쓰는 숫자뿐이다: 무기 데이터(모델과 소리의 묶음은 뺀다), 부착물, 이동·몸·수류탄의
## 상수, 맵 다섯의 배치. 글, 색, 그림은 달라도 함께 놀 수 있으므로 세지 않는다. 계산하는 방법(함수)을 바꾸면 값이
## 같아 여기서는 모르므로, 그때는 VERSION을 올린다(tests/test_content_print.gd가 이동 계산이 바뀐 것을 알린다).
##
## 맵 다섯을 여느라 CPU를 1초쯤 쓰므로 빌드할 때 셈해 둔다: 서버 이미지는 BAKED에(Dockerfile), 웹은 페이지에
## (tools/web/stage_site.py의 fps1.print. 아직 받지 않은 맵은 열 수도 없다). 없으면 처음 물을 때 셈한다.

const Armory := preload("res://game/weapons/armory.gd")
const Attachments := preload("res://game/weapons/attachments.gd")
const Catalog := preload("res://maps/catalog.gd")
## 숫자 상수가 이동이나 판정에 쓰이는 스크립트.
const RULES := [
	"res://game/movement/move_math.gd",
	"res://game/player/player.gd",
	"res://game/combat/hit_math.gd",
	"res://game/combat/grenades.gd",
	"res://game/combat/grenade_throw.gd",
	"res://game/weapons/attachments.gd",
	"res://game/weapons/weapon_controller.gd",
]
## 무기 데이터에서 보이고 들리는 것만 정하는 묶음(@export_group).
const LOOKS := ["Sound", "Model", "Feel"]
## 맵이 배치를 적어 두는 변수(maps/arena_base.gd).
const LAYOUT := [
	"reflect", "half_pits", "center_pits", "half_boxes", "center_boxes", "half_rounds", "half_ramps",
	"half_rails", "center_rails", "half_clips", "center_clips", "half_spawns", "home_zone",
	"center_zone", "hills", "bomb_sites",
]
const LENGTH := 16
## 빌드할 때 적어 두는 자리(tools/bake_print.gd). 저장소에는 없는 폴더다.
const BAKED := "res://.godot/content_print.txt"

static var _value := ""


## 이 빌드의 지문(16진수 열여섯 자리). 한 번만 읽거나 셈한다.
static func value() -> String:
	if _value.is_empty():
		if OS.has_feature("web"):
			_value = str(JavaScriptBridge.eval("(window.fps1 && fps1.print) || 'none'", true))
		elif FileAccess.file_exists(BAKED):
			_value = FileAccess.get_file_as_string(BAKED).strip_edges()
		else:
			_value = of(contents())
	return _value


static func of(parts: Dictionary) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	var names := parts.keys()
	names.sort()
	for name: String in names:
		hashing.update(name.to_utf8_buffer())
		hashing.update(var_to_bytes(numbers(parts[name])))
	return hashing.finish().hex_encode().left(LENGTH)


## 견줄 것: 이름 -> 값.
static func contents() -> Dictionary:
	var parts := {}
	for index in Armory.WEAPONS.size():
		parts["weapon %d" % index] = weapon(Armory.WEAPONS[index])
	for path: String in RULES:
		parts[path] = (load(path) as Script).get_script_constant_map()
	for map_name: String in Catalog.names():
		parts["map " + map_name] = layout(map_name)
	return parts


## 무기 데이터 가운데 판정에 쓰는 칸.
static func weapon(data: Resource) -> Dictionary:
	var fields := {}
	var group := ""
	for property: Dictionary in data.get_property_list():
		if (int(property["usage"]) & PROPERTY_USAGE_GROUP) != 0:
			group = str(property["name"])
		elif (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0 and not group in LOOKS:
			fields[str(property["name"])] = data.get(property["name"])
	return fields


## 맵의 배치. 장면을 짓지 않고(무겁다) 맵 스크립트가 _init에서 채운 목록과 상수만 읽는다.
static func layout(map_name: String) -> Dictionary:
	var script := load(Catalog.path(map_name).get_basename() + ".gd") as Script
	var map: Node = script.new()
	var fields := {"constants": script.get_script_constant_map()}
	for field: String in LAYOUT:
		fields[field] = map.get(field)
	map.free()
	return fields


## 숫자, 벡터, 참거짓과 그 목록만 남긴다. 글과 리소스는 null이 된다(리소스의 번호는 켤 때마다 다르다).
static func numbers(value_in: Variant) -> Variant:
	match typeof(value_in):
		TYPE_ARRAY:
			return (value_in as Array).map(numbers)
		TYPE_DICTIONARY:
			var kept: Array = []
			var keys := (value_in as Dictionary).keys()
			keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
			for key: Variant in keys:
				var number: Variant = numbers(value_in[key])
				if number != null:
					kept.append([str(key), number])
			return kept
		TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH, TYPE_OBJECT, TYPE_RID, TYPE_CALLABLE, TYPE_SIGNAL:
			return null
	return value_in
