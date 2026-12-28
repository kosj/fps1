extends RefCounted
## 총 모델(GLB)을 꺼내 준다. 웹에서는 처음 드는 소총과 권총, 칼만 시작할 때 받고, 나머지는 메뉴 뒤에서 한 자루씩
## 받는다(game/core/asset_pack.gd). 아직 오지 않은 총은 소총 모델로(권총류는 권총 모델로) 대신 들린다: 색은 그
## 총의 것이고(gun_look.gd), 소리와 성능도 그 총 그대로다. 모델이 오면 들고 있던 쪽이 바꿔 든다(late_asset).

## 시작할 때 받는 총. 대신 들리는 총도 여기 있어야 한다(tools/web/make_asset_pack.gd가 이 목록을 따른다).
const BOOT := ["rifle_vk7", "pistol_p9", "knife_k7"]
## 대신 들리는 총과 그 조준선 높이(data/*.tres의 sight_height). HANDGUNS에는 권총이, 나머지에는 소총이 선다.
const STAND_IN := "res://game/weapons/models/rifle_vk7.glb"
const STAND_IN_SIGHT := 0.0825
const SMALL_STAND_IN := "res://game/weapons/models/pistol_p9.glb"
const SMALL_STAND_IN_SIGHT := 0.0235
const HANDGUNS := ["revolver_rv6"]

static var _scenes := {}


## 이 모델이 와 있는지(데스크톱은 늘 그렇다).
static func arrived(path: String) -> bool:
	return _scenes.has(path) or ResourceLoader.exists(path)


## 모델의 장면. 비운 경로면 null, 아직 오지 않았으면 대신할 소총.
static func scene(path: String) -> PackedScene:
	if path.is_empty():
		return null
	if not arrived(path):
		# 눈앞에 필요한 총부터 받는다.
		if OS.has_feature("web"):
			JavaScriptBridge.eval("window.fps1 && fps1.hurry('%s')" % pack_of(path), true)
		path = SMALL_STAND_IN if _is_handgun(path) else STAND_IN
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]


## 이 모델이 담긴 팩의 이름(BOOT가 아닌 총). make_asset_pack.gd와 함께 쓴다.
static func pack_of(path: String) -> String:
	return "gun_" + path.get_file().get_basename()


static func path_of(pack: String) -> String:
	return "res://game/weapons/models/%s.glb" % pack.trim_prefix("gun_")


## 대신 든 총을 올리거나 내릴 높이(m). 정조준했을 때 소총의 조준선이 이 총의 조준선 자리에 오게 한다.
static func lift(path: String, sight_height: float) -> float:
	if path.is_empty() or arrived(path):
		return 0.0
	return sight_height - (SMALL_STAND_IN_SIGHT if _is_handgun(path) else STAND_IN_SIGHT)


## 총 모델을 모두 미리 읽어 둔다. 경기 중에 처음 보는 총 때문에 화면이 멈칫하지 않게.
static func warm_up(paths: Array) -> void:
	for path: String in paths:
		if arrived(path):
			scene(path)


static func _is_handgun(path: String) -> bool:
	return path.get_file().get_basename() in HANDGUNS
