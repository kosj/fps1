extends RefCounted
## 상태가 바뀐 순간을 짧은 글로 알린다: 1분 남음, 거점을 얻거나 잃음. 소리로 말하는 것(announcer.gd)을
## 소리 없이도 알 수 있게 한다. 순수 계산이다.

const LAST_MINUTE := 60.0

var _time := -1.0
var _owners: Array = []


## time은 남은 시간(초), live는 판이 진행 중인지, states는 점령전 거점([소유 팀, 진행도, 점령 중인 팀]).
func read(time: float, live: bool, states: Array, own_team: int) -> PackedStringArray:
	var lines := PackedStringArray()
	if live and _time > LAST_MINUTE and time <= LAST_MINUTE:
		lines.append("One minute left")
	var owners: Array = states.map(func(row: Array) -> int: return int(row[0]))
	# 판이 새로 시작하며 비워진 것은 알리지 않는다(시간이 거꾸로 늘었을 때).
	if live and owners.size() == _owners.size() and time <= _time:
		for index in owners.size():
			var letter := char(65 + index)
			if owners[index] == _owners[index]:
				continue
			if owners[index] == own_team:
				lines.append("%s captured" % letter)
			elif owners[index] >= 0:
				lines.append("Enemy took %s" % letter)
			elif _owners[index] == own_team:
				lines.append("%s lost" % letter)
	_owners = owners
	_time = time
	return lines
