extends SceneTree
## 맵의 배치 표(상자, 비탈)를 JSON으로 적는다. 바위와 눈을 깎는 make_ridge.py가 읽는다.
## 실행: godot --headless --script res://tools/asset_pipeline/dump_layout.gd -- \
##   --map=outpost --out=/tmp/outpost.json

const Catalog := preload("res://maps/catalog.gd")
const Turned := preload("res://maps/turned.gd")


func _initialize() -> void:
	var args := {}
	for text in OS.get_cmdline_user_args():
		args[text.get_slice("=", 0)] = text.get_slice("=", 1)
	var map := (load(Catalog.path(args["--map"])) as PackedScene).instantiate()
	root.add_child(map)
	await process_frame
	var boxes := []
	for box: Array in map.get("layout_boxes"):
		boxes.append({"at": _plain(box[0]), "size": _plain(box[1]), "kind": box[2],
			"yaw": Turned.yaw_of(box)})
	var ramps := []
	for ramp: Array in map.get("half_ramps"):
		ramps.append({"low": _plain(ramp[0]), "high": _plain(ramp[1]), "width": ramp[2],
			"kind": ramp[3], "style": ramp[4]})
	var size: Vector2 = map.get("arena_size")
	var file := FileAccess.open(args["--out"], FileAccess.WRITE)
	file.store_string(JSON.stringify({"arena": [size.x, size.y], "boxes": boxes, "ramps": ramps}))
	file.close()
	print("layout %s: %d boxes" % [args["--map"], boxes.size()])
	quit()


static func _plain(at: Vector3) -> Array:
	return [at.x, at.y, at.z]
