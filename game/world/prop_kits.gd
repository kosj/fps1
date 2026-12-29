extends RefCounted
## 소품과 엄폐물 모델의 꾸러미 목록. 꾸러미 하나는 모델 파일(들)과 시트 두 장(색과 칠 가면, 노멀·거칠기·금속)이고
## 재질이 하나라 그리기 호출을 함께 쓴다. 모델의 이름은 "꾸러미/메시"이고, 꾸러미를 적지 않으면 "kit"이다.
## 메시마다 먼 모습(<메시>_far)이 있으면 멀리서는 그것을 쓴다(game/world/prop_field.gd).

const Settings := preload("res://game/core/settings.gd")
const Surfaces := preload("res://game/world/surfaces.gd")
const DIR := "res://maps/props/"
const SHADERS := "res://game/world/shaders/"
const FAR := "_far"
## 꾸러미마다: models 모델 파일들, sheet와 relief 시트, metals 금속을 읽을지, dust 앉는 먼지를
## 얼마나 줄일지(팔 물건은 턴다).
const KITS := {
	"kit": {"models": ["kit.glb"], "sheet": "kit_diff.jpg", "relief": "kit_nrm.jpg", "metals": 0.0},
	"cover": {"models": ["cover.glb", "container.glb"], "sheet": "cover_diff.png",
		"relief": "cover_nrm.png"},
	# 컨테이너 몸통의 골판: 시트 대신 maps/textures의 칠한 철판을 되풀이해 입힌다.
	"skin": {"models": ["container.glb"], "shader": "container"},
	"yard": {"models": ["yard.glb"], "sheet": "yard_diff.png", "relief": "yard_nrm.png"},
	"goods": {"models": ["goods.glb"], "sheet": "goods_diff.png", "relief": "goods_nrm.png",
		"dust": 0.35},
}
## 맵마다 위를 보는 면에 앉은 것과 땅에서 튄 흙: [색, 양, 튄 흙의 색, 양].
const PLAIN := [Color(0.44, 0.41, 0.36), 0.32, Color(0.24, 0.21, 0.18), 0.5]
const WEATHER := {
	"compound": [Color(0.60, 0.51, 0.38), 0.50, Color(0.46, 0.36, 0.25), 0.75],
	"outpost": [Color(0.84, 0.87, 0.92), 0.95, Color(0.50, 0.50, 0.51), 0.45],
	"harbor": [Color(0.38, 0.38, 0.37), 0.22, Color(0.17, 0.16, 0.15), 0.6],
	"refinery": [Color(0.50, 0.46, 0.39), 0.42, Color(0.28, 0.25, 0.20), 0.6],
}

static var _meshes := {}


static func kit_of(kind: String) -> String:
	return kind.get_slice("/", 0) if kind.contains("/") else "kit"


## 이름에 맞는 메시. 먼 모습이 따로 없으면 가까운 것을 준다. 없는 이름이면 null.
static func mesh(kind: String, far := false) -> Mesh:
	var kit := kit_of(kind)
	if not _meshes.has(kit):
		_meshes[kit] = _read(kit)
	var found: Dictionary = _meshes[kit]
	var name := kind.get_slice("/", 1) if kind.contains("/") else kind
	if far and found.has(name + FAR):
		return found[name + FAR]
	return found.get(name)


static func _read(kit: String) -> Dictionary:
	var found := {}
	for file: String in KITS[kit]["models"]:
		if not ResourceLoader.exists(DIR + file):
			continue
		var scene := (load(DIR + file) as PackedScene).instantiate()
		for one in scene.find_children("*", "MeshInstance3D", true, false):
			found[String(one.name)] = (one as MeshInstance3D).mesh
		scene.free()
	return found


## 꾸러미의 재질. merged면 먼 모습을 합친 메시의 것이다. weather는 WEATHER의 한 줄.
static func material(kit: String, merged: bool, weather: Array = PLAIN) -> ShaderMaterial:
	var low := Settings.low_graphics()
	var spec: Dictionary = KITS[kit]
	var made := ShaderMaterial.new()
	made.shader = load("%s%s%s%s.gdshader" % [
		SHADERS, spec.get("shader", "prop"), "_far" if merged else "", "_low" if low else ""
	])
	made.set_shader_parameter("settled", weather[0])
	made.set_shader_parameter("settled_amount", float(weather[1]) * float(spec.get("dust", 1.0)))
	made.set_shader_parameter("splash", weather[2])
	made.set_shader_parameter("splash_amount", weather[3])
	made.set_shader_parameter("grunge", load(Surfaces.GRUNGE))
	if spec.has("sheet"):
		made.set_shader_parameter("sheet", load(DIR + str(spec["sheet"])))
		if not low:
			made.set_shader_parameter("relief", load(DIR + str(spec["relief"])))
			made.set_shader_parameter("metals", spec.get("metals", 1.0))
		return made
	var plate := Surfaces.TEXTURE_DIR + Surfaces.PAINTED_STEEL
	made.set_shader_parameter("albedo_map", load(plate + "_diff.jpg"))
	if not low:
		made.set_shader_parameter("normal_map", load(plate + "_nor.jpg"))
		made.set_shader_parameter("orm_map", load(plate + "_arm.jpg"))
	return made


## 이 꾸러미들이 읽는 파일 모두(맵 팩의 목록, game/world/map_files.gd). 저사양에서 읽지 않는 것도 들어 있다.
static func files_of(kits: Array) -> PackedStringArray:
	var files := PackedStringArray()
	for kit: String in kits:
		var spec: Dictionary = KITS[kit]
		var names: Array = (spec["models"] as Array).map(func(file: String) -> String: return DIR + file)
		if spec.has("sheet"):
			names.append_array([DIR + str(spec["sheet"]), DIR + str(spec["relief"])])
		else:
			for part: String in ["_diff.jpg", "_nor.jpg", "_arm.jpg"]:
				names.append(Surfaces.TEXTURE_DIR + Surfaces.PAINTED_STEEL + part)
		for path: String in names:
			if not files.has(path):
				files.append(path)
	return files


static func weather_of(scene_path: String) -> Array:
	return WEATHER.get(scene_path.get_base_dir().get_file(), PLAIN)
