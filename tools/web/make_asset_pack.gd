extends SceneTree
## 웹 빌드의 에셋 팩을 만든다: game/과 maps/ 아래의 가져온(import) 텍스처·모델·소리·글꼴을 두 팩에 담는다.
## - 무거운 팩: 맵 재질, 총·캐릭터 모델, 음악. 크고 거의 바뀌지 않는다(약 26 MB).
## - 가벼운 팩: 효과음, 아나운서 음성, UI(글꼴, 아이콘, 맵 사진). 기능을 넣을 때 자주 바뀐다(1 MB 안팎).
## 본 팩(index.pck)은 내보내기 설정(Web 프리셋의 exclude_filter)에서 이 파일들을 뺀다.
## 팩 이름은 내용 해시라, 음성 한 줄을 더해도 휴대폰은 가벼운 팩만 다시 받는다.
##
## 실행(가져오기를 마친 프로젝트에서):
##   godot --headless --script res://tools/web/make_asset_pack.gd -- <무거운.pck> <가벼운.pck>
## 출력: ASSET_HASH <무거운 팩 해시>, LIGHT_HASH <가벼운 팩 해시>
##   (원본 파일과 .import 파일, 엔진 버전으로 만든 sha256)
##
## 본 팩의 UID 목록에는 빠진 에셋이 없으므로, 팩마다 에셋의 UID와 경로를 목록 파일로 함께 넣어
## game/core/asset_pack.gd가 팩을 끼운 직후 등록한다(그래야 "invalid UID" 경고 없이 바로 찾는다).

const ROOTS := ["res://game", "res://maps"]
const EXTENSIONS := ["jpg", "png", "glb", "ogg", "wav", "ttf"]
## 가벼운 팩에 넣는 폴더.
const LIGHT_ROOTS := ["res://game/audio/sfx", "res://game/audio/voice", "res://game/ui"]
## 팩마다 넣는 UID 목록의 경로. game/core/asset_pack.gd의 PACKS와 같아야 한다.
const UIDS := "res://.godot/asset_uids.txt"
const LIGHT_UIDS := "res://.godot/asset_uids_light.txt"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <heavy.pck> <light.pck>")
		quit(2)
		return
	var sources: Array[String] = []
	for root: String in ROOTS:
		_collect(root, sources)
	sources.sort()
	var heavy: Array[String] = []
	var light: Array[String] = []
	for source: String in sources:
		(light if is_light(source) else heavy).append(source)
	var heavy_hash := _pack(heavy, args[0], UIDS, "asset_uids.txt")
	var light_hash := _pack(light, args[1], LIGHT_UIDS, "asset_uids_light.txt")
	if heavy_hash.is_empty() or light_hash.is_empty():
		quit(1)
		return
	print("ASSET_HASH ", heavy_hash)
	print("LIGHT_HASH ", light_hash)
	quit(0)


static func is_light(source: String) -> bool:
	for root: String in LIGHT_ROOTS:
		if source.begins_with(root + "/"):
			return true
	return false


## 팩 하나를 쓰고 내용 해시를 돌려준다(실패하면 빈 문자열).
func _pack(sources: Array[String], output: String, uid_path: String, uid_name: String) -> String:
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
	var uid_file := output.get_base_dir().path_join(uid_name)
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
