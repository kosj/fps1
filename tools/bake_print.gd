extends SceneTree
## 내용 지문(game/net/content_print.gd)을 미리 셈해 .godot 폴더에 적어 둔다. 서버 이미지를 만들 때 한 번 돌린다
## (Dockerfile). 약한 서버가 쉬다가 깨어날 때마다 맵 다섯을 열지 않게 한다. 내용을 고친 뒤에는 다시 돌리거나 지운다.
##
##   godot --headless --script res://tools/bake_print.gd

const ContentPrint := preload("res://game/net/content_print.gd")


func _initialize() -> void:
	var found := ContentPrint.of(ContentPrint.contents())
	var file := FileAccess.open(ContentPrint.BAKED, FileAccess.WRITE)
	if file == null:
		push_error("cannot write " + ContentPrint.BAKED)
		quit(1)
		return
	file.store_string(found)
	print("content print: %s" % found)
	quit(0)
