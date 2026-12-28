extends RefCounted
## 게임 이름이 바뀌면 저장 폴더(user://)도 바뀐다. 예전 이름의 폴더에 저장이 있고 새 폴더가 비어 있으면
## 옮겨 와서, 하던 사람의 경험치와 설정이 이어지게 한다. 원래 파일은 지우지 않는다.

const OLD_NAMES := ["FPS1"]
const FILE := "settings.cfg"


## folder는 지금의 user:// 폴더. 옮겨 왔으면 true.
static func bring(folder: String) -> bool:
	if FileAccess.file_exists(folder.path_join(FILE)):
		return false
	for old_name: String in OLD_NAMES:
		var old := folder.get_base_dir().path_join(old_name).path_join(FILE)
		if FileAccess.file_exists(old):
			DirAccess.make_dir_recursive_absolute(folder)
			return DirAccess.copy_absolute(old, folder.path_join(FILE)) == OK
	return false
