extends RefCounted
## 단위 테스트와 화면 촬영이 쓰는 참가자. 시험에 필요한 칸만 적어 만들고, 나머지는 participant.gd의 기본값이다.
##   People.make({"team": 1, "player": FakePlayer.new()})
##   People.crowd({1: {"team": 0}, 1000: People.make({"team": 1})})

const Participant := preload("res://game/net/participant.gd")


## 없는 칸을 적었거나 형식이 맞지 않으면 스크립트 오류로 알린다(set은 말없이 넘어간다). 테스트는 실패한다.
static func make(values := {}) -> Participant:
	var entry := Participant.new()
	for key: String in values:
		assert(key in entry, "participant.gd has no field named '%s'" % key)
		entry.set(key, values[key])
		assert(entry.get(key) == values[key], "the field '%s' did not take %s" % [key, values[key]])
	return entry


## 번호 -> 참가자. 값은 make의 칸들이나 이미 만든 참가자.
static func crowd(rows := {}) -> Dictionary[int, Participant]:
	var peers: Dictionary[int, Participant] = {}
	for id: int in rows:
		peers[id] = rows[id] if rows[id] is Participant else make(rows[id])
	return peers


## 참가자의 칸들을 글자로(실패 문장에 쓴다).
static func text(entry: Participant) -> String:
	var parts: PackedStringArray = []
	for property: Dictionary in entry.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			parts.append("%s=%s" % [property["name"], entry.get(property["name"])])
	return ", ".join(parts)
