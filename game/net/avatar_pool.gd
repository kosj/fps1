extends RefCounted
## 화면에 나올 다른 참가자의 몸(RemoteAvatar)을 모아 둔다(클라이언트). 서버는 보이거나 들리는 사람만 보내므로
## (sight.gd) 몸은 자주 나왔다 들어간다. 새로 만드는 것은 비싸서(뼈대, 동작, 소리) 숨겨 두었다가 다시 쓰고,
## 아직 못 본 사람의 몸도 하나씩 미리 만들어 싸우다 처음 마주칠 때 화면이 멈칫하지 않게 한다.

const RemoteAvatar := preload("res://game/player/remote_avatar.gd")

## 숨겨 둔 몸(id -> RemoteAvatar).
var _hidden := {}


## id의 몸을 꺼내 at에 세운다.
func take(parent: Node, id: int, at: Vector3) -> RemoteAvatar:
	var avatar: RemoteAvatar = _hidden[id] if _hidden.has(id) else _build(parent)
	_hidden.erase(id)
	avatar.rest(false, at)
	return avatar


## 나와 있는 몸 하나를 치운다.
func put(avatars: Dictionary, id: int) -> void:
	avatars[id].rest(true)
	_hidden[id] = avatars[id]
	avatars.erase(id)


func put_all(avatars: Dictionary) -> void:
	for id: int in avatars.keys():
		put(avatars, id)


## 점수판(rows)에서 사라진 사람의 몸은 지우고, 아직 몸이 없는 사람의 것은 한 번에 하나씩 만들어 둔다.
func tidy(parent: Node, avatars: Dictionary, rows: Array, own_id: int) -> void:
	var here := {}
	for row: Array in rows:
		here[int(row[0])] = true
	for id: int in _hidden.keys():
		if not here.has(id):
			_hidden[id].queue_free()
			_hidden.erase(id)
	for id: int in here:
		if own_id != 0 and id != own_id and not avatars.has(id) and not _hidden.has(id):
			_hidden[id] = _build(parent)
			_hidden[id].rest(true)
			return


static func _build(parent: Node) -> RemoteAvatar:
	var created := RemoteAvatar.new()
	parent.add_child(created)
	return created
