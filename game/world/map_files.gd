extends RefCounted
## 맵 하나가 읽는 그림과 모델 파일의 목록. 웹 내려받기를 맵마다 나눠 담을 때 쓴다(tools/web).
## 목록을 손으로 적지 않고 맵을 실제로 지어 보며 모으므로, 배치나 재질이 바뀌어도 어긋나지 않는다.

const Surfaces := preload("res://game/world/surfaces.gd")
const WorldLight := preload("res://game/world/world_light.gd")
const Props := preload("res://game/world/props.gd")
const ContainerMarks := preload("res://game/world/container_marks.gd")
const Crates := preload("res://game/world/crates.gd")
const Kits := preload("res://game/world/prop_kits.gd")


## map_name("depot" 등)이 쓰는 파일(res:// 경로, 가나다순). host는 씬 트리에 있는 아무 노드나 된다.
## 여러 맵이 함께 쓰는 파일도 들어 있다: 공용 팩에 넣을 것은 부르는 쪽이 맵마다의 목록을 견줘 고른다.
static func collect(map_name: String, host: Node) -> PackedStringArray:
	Surfaces.forget_used()
	var path := "res://maps/%s/%s.tscn" % [map_name, map_name]
	var map := (load(path) as PackedScene).instantiate()
	host.add_child(map)
	var files := Surfaces.used_files()
	var constants: Dictionary = map.get_script().get_script_constant_map()
	if constants.has("SKY"):
		files.append(constants["SKY"])
	if ResourceLoader.exists(WorldLight.volume_path(path)):
		files.append(WorldLight.volume_path(path))
	if ResourceLoader.exists(Props.decor_path(path)):
		files.append_array(PackedStringArray([Props.DECALS, ContainerMarks.ATLAS]))
	for file in Kits.files_of(_kits(map, Props.decor_path(path))):
		if not files.has(file):
			files.append(file)
	map.free()
	files.sort()
	return files


## 이 맵이 쓰는 소품 꾸러미: 배치 표의 엄폐물과 꾸밈 파일의 소품 목록에서 모은다.
static func _kits(map: Node, decor: String) -> Array:
	var kits := Crates.kits_of(map.get("layout_boxes"))
	if ResourceLoader.exists(decor):
		var table := (load(decor) as Script).get_script_constant_map()
		for item: Array in table.get("HALF", []) + table.get("CENTER", []) + table.get("GOODS", []):
			var kit := Kits.kit_of(item[0])
			if not kit in kits:
				kits.append(kit)
	return kits
