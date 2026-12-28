extends SceneTree
## 웹 빌드의 에셋 팩을 만든다: game/과 maps/ 아래의 가져온(import) 텍스처·모델·소리·글꼴을 나눠 담는다.
## - heavy: 총·캐릭터 모델, 음악. 어느 경기에나 필요하고 거의 바뀌지 않는다. 시작할 때 받는다.
## - light: 효과음, 아나운서 음성, UI(글꼴, 아이콘, 맵 사진). 기능을 넣을 때 자주 바뀐다. 시작할 때 받는다.
## - map_*: 맵의 하늘과 재질. 맵을 고를 때 받는다. 여러 맵이 함께 쓰는 재질은 "같은 맵들이 쓰는 것"끼리
##   묶어, 한 번 받은 것을 다른 맵에서 다시 받지 않는다. 어떤 맵이 무엇을 쓰는지는 맵을 실제로 지어서 안다.
## 본 팩(index.pck)은 내보내기 설정(Web 프리셋의 exclude_filter)에서 이 파일들을 뺀다.
## 팩 이름은 내용 해시라, 음성 한 줄을 더해도 휴대폰은 가벼운 팩만 다시 받는다.
##
## 실행(가져오기를 마친 프로젝트에서):
##   godot --headless --script res://tools/web/make_asset_pack.gd -- <출력 폴더(절대 경로)>
## 결과: 팩 파일들과 packs.json({"packs": {이름: {"hash", "size"}}, "maps": {맵: [팩 이름, ...]}}).
##   해시는 원본 파일과 .import 파일, 엔진 버전으로 만든 sha256.
##
## 본 팩의 UID 목록에는 빠진 에셋이 없으므로, 팩마다 에셋의 UID와 경로를 목록 파일로 함께 넣어
## game/core/asset_pack.gd가 팩을 끼운 직후 등록한다(그래야 "invalid UID" 경고 없이 바로 찾는다).

const AssetPack := preload("res://game/core/asset_pack.gd")
const Catalog := preload("res://maps/catalog.gd")
const MapFiles := preload("res://game/world/map_files.gd")
const ROOTS := ["res://game", "res://maps"]
const EXTENSIONS := ["jpg", "png", "glb", "ogg", "wav", "ttf"]
## 가벼운 팩에 넣는 폴더.
const LIGHT_ROOTS := ["res://game/audio/sfx", "res://game/audio/voice", "res://game/ui"]
## 여기 있는 것 가운데 맵이 쓰는 것만 맵 팩으로 간다. 아무 맵도 쓰지 않으면 무거운 팩에 남는다.
const MAP_ROOT := "res://maps/"
## 이보다 작은 묶음은 요청을 하나 더 할 값어치가 없어 무거운 팩에 넣는다(바이트).
const SMALL := 300_000

var _seen := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <output folder>")
		quit(2)
		return
	var sources: Array[String] = []
	for root_dir: String in ROOTS:
		_collect(root_dir, sources)
	sources.sort()
	var users := {}
	for map_name: String in Catalog.names():
		for source: String in await _used_by(map_name):
			users.get_or_add(source, []).append(map_name)
	var groups := merge_small(split(sources, users), _imported_size)
	var manifest := {"packs": {}, "maps": {}}
	for map_name: String in Catalog.names():
		manifest["maps"][map_name] = []
	for pack: String in groups:
		var file := args[0].path_join(pack + ".pck")
		var hash_text := _pack(groups[pack], file, AssetPack.uid_list(pack))
		if hash_text.is_empty():
			quit(1)
			return
		manifest["packs"][pack] = {"hash": hash_text,
			"size": FileAccess.get_file_as_bytes(file).size()}
		for map_name: String in users.get(groups[pack][0], []):
			if pack.begins_with("map_"):
				manifest["maps"][map_name].append(pack)
	var writer := FileAccess.open(args[0].path_join("packs.json"), FileAccess.WRITE)
	writer.store_string(JSON.stringify(manifest, "  "))
	writer.close()
	quit(0)


static func is_light(source: String) -> bool:
	for root_dir: String in LIGHT_ROOTS:
		if source.begins_with(root_dir + "/"):
			return true
	return false


## 팩 이름 -> 원본 파일들. users는 원본 경로 -> 그것을 쓰는 맵 이름들(맵 목록 순).
static func split(sources: Array[String], users: Dictionary) -> Dictionary:
	var groups := {"heavy": [], "light": []}
	for source: String in sources:
		var pack := "light" if is_light(source) else "heavy"
		if source.begins_with(MAP_ROOT) and users.has(source):
			pack = "map_" + "_".join(PackedStringArray(users[source]))
		groups.get_or_add(pack, []).append(source)
	return groups


## 작은 맵 묶음을 무거운 팩으로 옮긴다. size_of(원본 경로)는 가져온 결과의 크기.
static func merge_small(groups: Dictionary, size_of: Callable) -> Dictionary:
	for pack: String in groups.keys():
		var total := 0
		for source: String in groups[pack]:
			total += int(size_of.call(source))
		if pack.begins_with("map_") and total < SMALL:
			groups["heavy"].append_array(groups[pack])
			groups.erase(pack)
	(groups["heavy"] as Array).sort()
	return groups


func _imported_size(source: String) -> int:
	var total := 0
	for file in _imported_files(source + ".import"):
		total += FileAccess.get_file_as_bytes(file).size()
	return total


## 맵을 지어 보고, 화면에 쓰인 텍스처와 모델의 원본 경로를 모은다.
func _used_by(map_name: String) -> Array[String]:
	_seen = {}
	var map: Node = load(Catalog.path(map_name)).instantiate()
	root.add_child(map)
	await process_frame
	_crawl(map)
	for node in map.find_children("*", "", true, false):
		_crawl(node)
	map.queue_free()
	await process_frame
	var found: Array[String] = []
	for path: String in _seen.values():
		if path.begins_with(MAP_ROOT) and path.get_extension().to_lower() in EXTENSIONS \
				and not found.has(path):
			found.append(path)
	# 창 없이 지으면 그릴 때만 읽는 파일(빛 볼륨, 소품, 자국)이 빠지므로 맵이 적어 둔 목록을 더한다.
	for path: String in MapFiles.collect(map_name, root):
		if not found.has(path):
			found.append(path)
	# 저사양 설정이면 색 텍스처만 쓴다. 같은 재질의 나머지 텍스처도 함께 담는다.
	for path: String in found.duplicate():
		for suffix: String in ["_diff", "_nor", "_arm"]:
			var sibling := path.replace("_diff.", suffix + ".")
			if not found.has(sibling) and FileAccess.file_exists(sibling + ".import"):
				found.append(sibling)
	return found


## 물체에 달린 리소스를 따라가며 경로를 모은다(메시 -> 재질 -> 텍스처, 환경 -> 하늘 -> 사진).
func _crawl(object: Object) -> void:
	for property: Dictionary in object.get_property_list():
		if int(property["type"]) in [TYPE_OBJECT, TYPE_ARRAY, TYPE_DICTIONARY]:
			_follow(object.get(property["name"]))
	if object is ArrayMesh:
		for surface in (object as ArrayMesh).get_surface_count():
			_follow((object as ArrayMesh).surface_get_material(surface))
	var script: Script = object.get_script()
	if script != null:
		_follow(script.get_script_constant_map())


func _follow(value: Variant) -> void:
	if value is Array:
		for item: Variant in value:
			_follow(item)
	elif value is Dictionary:
		for item: Variant in (value as Dictionary).values():
			_follow(item)
	elif value is Resource and not value is Script:
		var resource := value as Resource
		if _seen.has(resource.get_instance_id()):
			return
		_seen[resource.get_instance_id()] = resource.resource_path.get_slice("::", 0)
		_crawl(resource)


## 팩 하나를 쓰고 내용 해시를 돌려준다(실패하면 빈 문자열).
func _pack(sources: Array, output: String, uid_path: String) -> String:
	var packer := PCKPacker.new()
	if packer.pck_start(output) != OK:
		push_error("cannot write " + output)
		return ""
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(Engine.get_version_info()["string"].to_utf8_buffer())
	var count := 0
	var uids := PackedStringArray()
	for source: String in sources:
		var import_path := source + ".import"
		var outputs := _imported_files(import_path)
		if outputs.is_empty():
			push_error("no imported files for " + source)
			return ""
		hashing.update(source.to_utf8_buffer())
		hashing.update(FileAccess.get_file_as_bytes(source))
		hashing.update(FileAccess.get_file_as_bytes(import_path))
		var uid := _uid(import_path)
		if not uid.is_empty():
			uids.append("%s %s" % [uid, source])
		packer.add_file(import_path, ProjectSettings.globalize_path(import_path))
		for imported: String in outputs:
			packer.add_file(imported, ProjectSettings.globalize_path(imported))
			count += 1
	var uid_file := output.get_base_dir().path_join(uid_path.get_file())
	var writer := FileAccess.open(uid_file, FileAccess.WRITE)
	writer.store_string("\n".join(uids) + "\n")
	writer.close()
	packer.add_file(uid_path, uid_file)
	packer.flush()
	print("asset pack: %d sources, %d imported files -> %s" % [sources.size(), count, output])
	return hashing.finish().hex_encode()


func _collect(dir: String, into: Array[String]) -> void:
	for name in DirAccess.get_files_at(dir):
		var path := dir.path_join(name)
		if name.get_extension().to_lower() in EXTENSIONS and FileAccess.file_exists(path + ".import"):
			into.append(path)
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), into)


## 가져오기 결과 파일들([deps] dest_files).
func _imported_files(import_path: String) -> Array[String]:
	var config := ConfigFile.new()
	var result: Array[String] = []
	if config.load(import_path) != OK:
		return result
	for path: String in config.get_value("deps", "dest_files", []):
		if FileAccess.file_exists(path):
			result.append(path)
	return result


func _uid(import_path: String) -> String:
	var config := ConfigFile.new()
	if config.load(import_path) != OK:
		return ""
	return str(config.get_value("remap", "uid", ""))
