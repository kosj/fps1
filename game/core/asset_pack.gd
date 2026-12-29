extends Node
## 웹 빌드는 에셋(텍스처, 모델, 소리, 글꼴)을 본 팩과 따로 받는다(tools/web/make_asset_pack.gd).
## - 시작할 때: 가벼운 팩(효과음, UI). 페이지가 미리 받아 두면 다른 무엇이 에셋을 읽기 전에 여기서 끼워 넣는다.
##   그래서 자동 로드 목록의 맨 앞에 둔다.
## - 맵을 고를 때: 그 맵의 팩과 어느 경기에나 필요한 무거운 팩(병사, 팔, 처음 드는 총). fetch_map이 부탁하면
##   페이지의 window.fps1이 받아서 엔진의 파일 시스템에 놓는다(tools/web/stage_site.py). 메뉴는 이것들 없이 뜨므로,
##   병사와 팔 모델은 스크립트가 preload하지 않고 쓸 때 scene으로 꺼낸다.
## - 메뉴와 경기 뒤에서: 음악, 음성, 나머지 총을 하나씩(LATER). 오면 "late_assets" 그룹의 late_asset(팩 이름)을
##   부른다. 그때까지는 없는 채로 돌아야 한다: 음악은 조용하고, 총은 소총이 대신 들린다(gun_models.gd).
## 데스크톱과 서버 빌드는 에셋이 본 팩에 들어 있어서 할 일이 없다.

const OldSave := preload("res://game/core/old_save.gd")
const GunModels := preload("res://game/weapons/gun_models.gd")
const BOOT := ["light"]
## 맵 이름 대신 넘기면 병사와 처음 드는 총만 기다린다: 접속해서 맵을 듣기 전에도, 사격장에서도 몸과 총이 있어야 한다.
const CREW := ""
const CREW_PACKS := ["heavy"]
## 늦게 받는 팩을 살피는 간격(초).
const POLL := 0.25
## 받기에 실패하면 이만큼 쉬고 다시 받는다(초).
const RETRY := 3.0
const TRIES := 5

## 시작 팩을 모두 끼워 넣었는지(웹 빌드에서만 true).
static var mounted := false
static var _mounted_packs := {}
## 맵 이름 -> 필요한 팩 이름들. 웹이 아니면 비어 있다.
static var _maps := {}
static var _scenes := {}

var _until_poll := 0.0


func _init() -> void:
	# 다른 자동 로드가 설정을 읽기 전에 해야 해서 여기서 부른다.
	OldSave.bring(OS.get_user_data_dir())
	if not OS.has_feature("web"):
		return
	mounted = true
	for pack: String in BOOT:
		mounted = _mount(pack) and mounted
	var listed: Variant = JSON.parse_string(
		str(JavaScriptBridge.eval("JSON.stringify(window.fps1 ? fps1.maps : {})", true)))
	if listed is Dictionary and not listed.is_empty():
		_maps = listed
		_maps[CREW] = CREW_PACKS


## 늦게 받을 것이 남아 있는 동안만 돈다(웹에서만).
func _process(delta: float) -> void:
	_until_poll -= delta
	if _until_poll > 0.0:
		return
	_until_poll = POLL
	var news: Variant = null
	if OS.has_feature("web"):
		news = JSON.parse_string(
			str(JavaScriptBridge.eval("window.fps1 ? fps1.background() : 'null'", true)))
	if not news is Dictionary:
		set_process(false)
		return
	for pack: String in news["ready"]:
		if _mounted_packs.has(pack) or not _mount(pack):
			continue
		if pack.begins_with("gun_"):
			GunModels.warm_up([GunModels.path_of(pack)])
		get_tree().call_group(&"late_assets", &"late_asset", pack)
	set_process(int(news["left"]) > 0)


## 팩에 담긴 에셋의 "uid://... res://경로" 목록 경로.
static func uid_list(pack: String) -> String:
	return "res://.godot/asset_uids_%s.txt" % pack


## 무거운 팩의 모델. 한 번 읽으면 들고 있는다. 경기를 시작한 뒤에만 부른다(그 전에는 없을 수 있다).
static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## 이 맵을 지금 바로 지을 수 있는지.
static func has_map(map_name: String) -> bool:
	return _missing(map_name).is_empty()


## 아직 맵을 고른 적이 없는 사람에게 먼저 고를 맵. 웹은 받을 것이 가장 적은 맵(tools/web/stage_site.py), 받을 것이
## 없는 빌드는 usual.
static func first_map(usual: String) -> String:
	if _maps.is_empty():
		return usual
	var lightest := str(JavaScriptBridge.eval("fps1.lightest", true))
	return lightest if _maps.has(lightest) else usual


## 맵의 팩을 받기 시작한다(이미 받는 중이면 그대로 둔다). 다음 판의 맵을 미리 받을 때도 쓴다.
static func prefetch(map_name: String) -> void:
	for pack: String in _missing(map_name):
		JavaScriptBridge.eval("fps1.fetch('%s')" % pack, true)


## 받은 정도(0~1).
static func progress(map_name: String) -> float:
	var packs: Array = _maps.get(map_name, [])
	if packs.is_empty():
		return 1.0
	return float(JavaScriptBridge.eval("fps1.progress(%s)" % JSON.stringify(packs), true))


## 맵의 팩이 모두 올 때까지 기다린다. 끝내 받지 못하면 false. 받을 것이 없으면 기다리지 않는다.
static func fetch_map(tree: SceneTree, map_name: String) -> bool:
	for attempt in TRIES:
		prefetch(map_name)
		while not _missing(map_name).is_empty():
			var states: Array = _missing(map_name).map(func(pack: String) -> String:
				return str(JavaScriptBridge.eval("fps1.state['%s']" % pack, true)))
			if states.has("failed"):
				break
			for pack: String in _missing(map_name):
				if str(JavaScriptBridge.eval("fps1.state['%s']" % pack, true)) == "ready":
					_mount(pack)
			await tree.process_frame
		if _missing(map_name).is_empty():
			return true
		await tree.create_timer(RETRY).timeout
	push_error("could not download the map '%s'" % map_name)
	return false


static func _missing(map_name: String) -> Array:
	return (_maps.get(map_name, []) as Array).filter(
		func(pack: String) -> bool: return not _mounted_packs.has(pack))


static func _mount(pack: String) -> bool:
	if not ProjectSettings.load_resource_pack(pack + ".pck"):
		push_error("web asset pack %s is missing: textures, models and sounds will not load" % pack)
		return false
	_mounted_packs[pack] = true
	register_uids(FileAccess.get_file_as_string(uid_list(pack)))
	return true


## 본 팩의 UID 목록에 없는 에셋 UID를 등록한다. 한 줄에 "uid://... res://경로".
static func register_uids(text: String) -> int:
	var added := 0
	for line in text.split("\n", false):
		var parts := line.split(" ", false)
		if parts.size() != 2:
			continue
		var id := ResourceUID.text_to_id(parts[0])
		if id == ResourceUID.INVALID_ID or ResourceUID.has_id(id):
			continue
		ResourceUID.add_id(id, parts[1])
		added += 1
	return added
